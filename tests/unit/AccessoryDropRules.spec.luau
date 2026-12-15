--!strict

local AccessoryDropRules = require("../../src/ReplicatedStorage/Shared/Rules/AccessoryDropRules")
local EquipmentAffixRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentAffixRules")

return function(t: any)
	local assert = t.assert

	local SLOTS = { "Ring", "Earring", "Necklace", "Charm" }

	local function template(slot: string, gradeId: number, tier: number?)
		return {
			id = 3001,
			slot = slot,
			tier = tier,
			sourceBossId = 101,
			dropWeight = 10,
			gradeWeights = { { id = gradeId, weight = 1 } },
			damageMin = 1,
			damageMax = 3,
			hpMin = 2,
			hpMax = 4,
			criRateMin = 0.125,
			criRateMax = 0.25,
		}
	end

	local function zeroRng()
		return function()
			return 0
		end
	end

	-- Deterministic LCG in [0, 1).
	local function seeded(seed: number)
		local state = seed
		return function()
			state = (state * 1103515245 + 12345) % 2147483648
			return state / 2147483648
		end
	end

	local function countingRng()
		local calls = 0
		return function()
			calls += 1
			return 0
		end, function()
			return calls
		end
	end

	t.test("rejects a boss with no positive-weight drop pool", function()
		local rng, calls = countingRng()
		local emptyOk, emptyReason = AccessoryDropRules.rollBossDrop(101, {}, { [5] = 4.5 }, "none", rng)
		assert.equal(emptyOk, false)
		assert.equal(emptyReason, "NoBossDropPool")
		assert.equal(calls(), 0)

		local blocked = {
			{
				id = 3001,
				slot = "Ring",
				sourceBossId = 101,
				dropWeight = 0,
				gradeWeights = { { id = 1, weight = 1 } },
				damageMin = 1,
				damageMax = 1,
				hpMin = 1,
				hpMax = 1,
				criRateMin = 0,
				criRateMax = 0,
			},
			{
				id = 3002,
				slot = "Earring",
				sourceBossId = 50,
				dropWeight = 8,
				gradeWeights = { { id = 1, weight = 1 } },
				damageMin = 1,
				damageMax = 1,
				hpMin = 1,
				hpMax = 1,
				criRateMin = 0,
				criRateMax = 0,
			},
		}
		local blockedOk, blockedReason = AccessoryDropRules.rollBossDrop(101, blocked, {}, "blocked", rng)
		assert.equal(blockedOk, false)
		assert.equal(blockedReason, "NoBossDropPool")
		assert.equal(calls(), 0)
	end)

	t.test("rolls valid slot-identity affixes for every slot across grades 1..5", function()
		for _, slot in SLOTS do
			local identity = EquipmentAffixRules.getSlotIdentity(slot)
			assert.truthy(identity ~= nil)
			local allowed: { [string]: boolean } = {}
			for _, statKey in (identity :: any).random do
				allowed[statKey] = true
			end
			for gradeId = 1, 5 do
				local ok, drop = AccessoryDropRules.rollBossDrop(
					101,
					{ template(slot, gradeId) },
					{},
					"acc-" .. slot .. gradeId,
					seeded(gradeId * 97 + #slot)
				)
				assert.equal(ok, true)
				assert.equal(drop.uid, "acc-" .. slot .. gradeId)
				assert.equal(drop.slot, slot)
				assert.equal(drop.gradeId, gradeId)
				assert.truthy(drop.affixes ~= nil)
				assert.equal(#drop.affixes, EquipmentAffixRules.getGradeProfile(gradeId).randomAffixCount)

				local seen: { [string]: boolean } = {}
				local damage, hp, criRate = 0, 0, 0
				for _, entry in drop.affixes do
					assert.truthy(allowed[entry.statKey] == true, slot .. " rolled " .. entry.statKey)
					assert.falsy(seen[entry.statKey])
					seen[entry.statKey] = true
					assert.equal(entry.isFixed, false)
					assert.truthy(EquipmentAffixRules.isValidStatKey(entry.statKey))
					assert.truthy(entry.value > 0)
					if EquipmentAffixRules.isStagedStat(entry.statKey) then
						assert.equal(entry.value % 1, 0)
					end
					if entry.statKey == "CritRate" then
						assert.truthy(entry.value >= 0.01 and entry.value <= 0.25)
						criRate += entry.value
					elseif entry.statKey == "AttackPower" then
						damage += entry.value
					elseif entry.statKey == "MaxHP" then
						hp += entry.value
					end
				end
				-- Legacy mirrors equal the continuous totals carried by the affixes.
				assert.equal(drop.damage, damage)
				assert.equal(drop.hp, hp)
				assert.near(drop.criRate, criRate, 1e-9)
			end
		end
	end)

	t.test("scales affixes with the grade multiplier and falls back to the default profile", function()
		local ok, drop = AccessoryDropRules.rollBossDrop(
			101,
			{ template("Ring", 5) },
			{ [5] = 4.5 },
			"acc-min",
			zeroRng()
		)
		assert.equal(ok, true)
		assert.equal(drop.gradeId, 5)
		assert.equal(drop.templateId, 3001)
		-- Zero RNG draws every Ring affix in pool order with minimum rolls: 8 * 4.5 attack, 0.02 * 2 crit.
		assert.deepEqual(drop.affixes, {
			{ statKey = "AttackPower", value = 36, isFixed = false },
			{ statKey = "CritRate", value = 0.04, isFixed = false },
			{ statKey = "MoveSpeed", value = 2, isFixed = false },
			{ statKey = "EnclosureGoldRate", value = 2, isFixed = false },
		})
		assert.equal(drop.damage, 36)
		assert.equal(drop.hp, 0)
		assert.near(drop.criRate, 0.04, 1e-9)

		local customOk, custom = AccessoryDropRules.rollBossDrop(
			101,
			{ template("Ring", 5) },
			{ [5] = 2 },
			"c",
			zeroRng()
		)
		assert.equal(customOk, true)
		assert.equal(custom.damage, 16)

		local defaultOk, defaulted = AccessoryDropRules.rollBossDrop(101, { template("Ring", 5) }, {}, "d", zeroRng())
		assert.equal(defaultOk, true)
		assert.equal(defaulted.damage, 36)
	end)

	t.test("scales continuous affixes with the template tier and rolls Charm as staged only", function()
		local _, tier1 = AccessoryDropRules.rollBossDrop(101, { template("Necklace", 1, 1) }, {}, "t1", zeroRng())
		local _, tier3 = AccessoryDropRules.rollBossDrop(101, { template("Necklace", 1, 3) }, {}, "t3", zeroRng())
		-- 8 * 1.5^(3-1) = 18.
		assert.equal(tier1.damage, 8)
		assert.equal(tier3.damage, 18)

		local ok, charm = AccessoryDropRules.rollBossDrop(101, { template("Charm", 5) }, {}, "charm", seeded(7))
		assert.equal(ok, true)
		assert.equal(charm.damage, 0)
		assert.equal(charm.hp, 0)
		assert.equal(charm.criRate, 0)
		for _, entry in charm.affixes do
			assert.truthy(EquipmentAffixRules.isStagedStat(entry.statKey))
		end
	end)

	t.test("is deterministic for a fixed rng and consumes no rng without a pool", function()
		local _, first = AccessoryDropRules.rollBossDrop(101, { template("Necklace", 4) }, {}, "a", seeded(42))
		local _, second = AccessoryDropRules.rollBossDrop(101, { template("Necklace", 4) }, {}, "a", seeded(42))
		assert.deepEqual(first, second)
	end)
end
