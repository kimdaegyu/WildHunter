--!strict

local FieldBudgetRules = require("../../src/ReplicatedStorage/Shared/Rules/FieldBudgetRules")

local function pack(
	packId: number,
	lane: string,
	x: number,
	z: number,
	lifecycle: string,
	waitSince: number,
	spawnCount: number
)
	return {
		packId = packId,
		lane = lane,
		x = x,
		z = z,
		triggerRadius = 95,
		lifecycle = lifecycle,
		waitSince = waitSince,
		spawnCount = spawnCount,
	}
end

local function hunter(userId: number, x: number, z: number)
	return {
		userId = userId,
		x = x,
		z = z,
	}
end

local function attack(mobId: number, distance: number, waitSince: number, wantsShot: boolean?)
	return {
		mobId = mobId,
		distance = distance,
		waitSince = waitSince,
		wantsShot = wantsShot == true,
	}
end

return function(t: any)
	local assert = t.assert

	t.test("forParty returns 16/22/26/32 engaged and 16/24/32/40 shots", function()
		assert.deepEqual(FieldBudgetRules.forParty(1), { engaged = 16, shots = 16 })
		assert.deepEqual(FieldBudgetRules.forParty(2), { engaged = 22, shots = 24 })
		assert.deepEqual(FieldBudgetRules.forParty(3), { engaged = 26, shots = 32 })
		assert.deepEqual(FieldBudgetRules.forParty(4), { engaged = 32, shots = 40 })
	end)

	t.test("forParty clamps integers to 1..4 and falls back to 1", function()
		assert.deepEqual(FieldBudgetRules.forParty(0), { engaged = 16, shots = 16 })
		assert.deepEqual(FieldBudgetRules.forParty(-3), { engaged = 16, shots = 16 })
		assert.deepEqual(FieldBudgetRules.forParty(2.9), { engaged = 22, shots = 24 })
		assert.deepEqual(FieldBudgetRules.forParty(9), { engaged = 32, shots = 40 })
		assert.deepEqual(FieldBudgetRules.forParty(0 / 0), { engaged = 16, shots = 16 })
		assert.deepEqual(FieldBudgetRules.forParty(math.huge), { engaged = 16, shots = 16 })
	end)

	t.test("uniqueCount ignores duplicate hunter ids", function()
		assert.equal(FieldBudgetRules.uniqueCount({ 1, 1, 2, 2, 2, 3 }), 3)
		assert.equal(FieldBudgetRules.uniqueCount({}), 0)
	end)

	t.test("selectStarts always wakes immediate aggro and occupied empty lanes", function()
		local packs = {
			pack(1, "Center", 0, 40, "Pending", 1, 6),
			pack(2, "Left", -80, 40, "Pending", 1, 6),
			pack(3, "Right", 80, 40, "Pending", 1, 6),
		}
		local starts = FieldBudgetRules.selectStarts(packs, { hunter(1, 0, 40) }, 0, 16, 1)
		assert.equal(starts[1], 1)
		local delayed = FieldBudgetRules.selectStarts(packs, { hunter(1, 0, 120) }, 16, 16, 2)
		local sawCenter = false
		for _, packId in delayed do
			if packId == 1 then
				sawCenter = true
			end
		end
		assert.truthy(sawCenter, "occupied center lane stays filled")
	end)

	t.test("selectStarts delays distant optional packs while the room is busy", function()
		local packs = {
			pack(1, "Center", 0, 40, "Active", 0, 6),
			pack(2, "Center", 0, 140, "Pending", 1, 6),
		}
		local starts = FieldBudgetRules.selectStarts(packs, { hunter(1, 0, 70) }, 16, 16, 2)
		assert.equal(#starts, 0)
		local freed = FieldBudgetRules.selectStarts(packs, { hunter(1, 0, 70) }, 8, 16, 3)
		assert.equal(freed[1], 2)
	end)

	t.test("selectStarts gives each split group at least one pack", function()
		local packs = {
			pack(1, "Left", -50, 40, "Pending", 1, 5),
			pack(2, "Right", 50, 40, "Pending", 1, 5),
			pack(3, "Center", 0, 160, "Pending", 1, 5),
		}
		local starts = FieldBudgetRules.selectStarts(packs, {
			hunter(1, -50, 40),
			hunter(2, 50, 40),
		}, 16, 16, 1)
		local seen = {}
		for _, packId in starts do
			seen[packId] = true
		end
		assert.truthy(seen[1], "left group pack")
		assert.truthy(seen[2], "right group pack")
	end)

	t.test("selectStarts prefers nearer packs, then older waits, then packId", function()
		local packs = {
			pack(4, "Center", 0, 90, "Pending", 1, 4),
			pack(2, "Center", 0, 88, "Pending", 4, 4),
			pack(3, "Center", 0, 88, "Pending", 2, 4),
		}
		local starts = FieldBudgetRules.selectStarts(packs, { hunter(1, 0, 20) }, 0, 16, 5)
		assert.equal(starts[1], 3)
		assert.equal(starts[2], 2)
		assert.equal(starts[3], 4)
	end)

	t.test("grantAttacks reserves shots against in-flight plus winding fire", function()
		local budget = FieldBudgetRules.forParty(1)
		local granted = FieldBudgetRules.grantAttacks({
			attack(1, 10, 1, true),
			attack(2, 11, 1, true),
			attack(3, 12, 1, true),
		}, 0, 0, 15, budget)
		assert.truthy(granted[1])
		assert.falsy(granted[2])
		assert.falsy(granted[3])
		local melee = FieldBudgetRules.grantAttacks({
			attack(4, 4, 1, false),
		}, 0, 1, 15, budget)
		assert.truthy(melee[4], "melee ignores shot reservation")
	end)

	t.test("grantAttacks prefers older waiters so distant mobs are not starved", function()
		local budget = { engaged = 1, shots = 16 }
		local granted = FieldBudgetRules.grantAttacks({
			attack(9, 3, 5, false),
			attack(2, 18, 1, false),
		}, 0, 0, 0, budget)
		assert.truthy(granted[2], "older waiter wins")
		assert.falsy(granted[9])
	end)

	t.test("grantAttacks never grants past the engaged cap", function()
		local budget = FieldBudgetRules.forParty(1)
		local granted = FieldBudgetRules.grantAttacks({
			attack(1, 4, 1, false),
			attack(2, 5, 1, false),
		}, 16, 0, 0, budget)
		assert.falsy(granted[1])
		assert.falsy(granted[2])
	end)
end
