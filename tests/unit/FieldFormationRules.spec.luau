--!strict

local FieldFormationRules = require("../../src/ReplicatedStorage/Shared/Rules/FieldFormationRules")

local function candidate(mobId: number, targetId: number, weaponId: number, distance: number, wasAttacking: boolean?)
	return {
		mobId = mobId,
		targetId = targetId,
		weaponId = weaponId,
		distance = distance,
		range = 12,
		wasAttacking = wasAttacking == true,
	}
end

return function(t: any)
	local assert = t.assert

	t.test("oldest ready waiters rotate without moving flank reservations", function()
		local list = {}
		for id = 1, 9 do
			local item = candidate(id, 1, if id <= 5 then 1 else 6, id)
			item.ready = true
			table.insert(list, item)
		end
		local first = FieldFormationRules.plan(list)
		assert.falsy(first[5].canStart)
		assert.falsy(first[9].canStart)
		list[5].waitSince = 1
		list[9].waitSince = 1
		list[1].ready = false
		list[1].waitSince = 0
		list[6].wasAttacking = true
		list[6].ready = false
		list[7].waitSince = 1
		list[8].waitSince = 0 / 0
		local second = FieldFormationRules.plan(list)
		assert.truthy(second[5].canStart and second[9].canStart)
		assert.truthy(second[6].canStart and second[7].canStart)
		assert.falsy(second[1].canStart or second[8].canStart)
		for id, slot in second do
			assert.equal(slot.angle, first[id].angle)
			assert.equal(slot.radius, first[id].radius)
		end
	end)

	t.test("continuous contention rotates five melee and four shooters across releases", function()
		local list, starts = {}, {}
		for id = 1, 9 do
			list[id] = candidate(id, 1, if id <= 5 then 1 else 6, 5)
			starts[id] = 0
		end
		for turn = 1, 12 do
			local slots = FieldFormationRules.plan(list)
			local melee, ranged = 0, 0
			for id, slot in slots do
				if slot.canStart then
					starts[id] += 1
					list[id].waitSince = nil
					if id <= 5 then
						melee += 1
					else
						ranged += 1
					end
				else
					list[id].waitSince = list[id].waitSince or turn
				end
				if turn % 2 == 0 then
					assert.truthy(starts[id] > 0, "skipped two releases")
					starts[id] = 0
				end
			end
			assert.equal(melee, 4)
			assert.equal(ranged, 3)
		end
	end)

	t.test("plan is deterministic across input permutations", function()
		local base = {
			candidate(3, 7, 1, 8),
			candidate(1, 7, 1, 6),
			candidate(2, 7, 3, 20),
			candidate(4, 7, 1, 6),
		}
		local first = FieldFormationRules.plan(base)
		local shuffled = { base[3], base[1], base[4], base[2] }
		local second = FieldFormationRules.plan(shuffled)
		for mobId, slot in first do
			assert.equal(second[mobId].canStart, slot.canStart)
			assert.near(second[mobId].angle, slot.angle, 1e-9)
			assert.near(second[mobId].radius, slot.radius, 1e-9)
		end
	end)

	t.test("honors committed attacks and releases overflow slots", function()
		local attacking = {
			candidate(1, 1, 1, 5, true),
			candidate(2, 1, 1, 5, true),
			candidate(3, 1, 1, 5, true),
			candidate(4, 1, 1, 5, true),
			candidate(5, 1, 1, 4, false),
		}
		local busy = FieldFormationRules.plan(attacking)
		assert.equal(busy[1].canStart, true)
		assert.equal(busy[5].canStart, false)
		attacking[1].wasAttacking = false
		local freed = FieldFormationRules.plan(attacking)
		assert.equal(freed[5].canStart, true)
	end)

	t.test("caps simultaneous melee and ranged windups independently", function()
		local list = {}
		for mobId = 1, 6 do
			table.insert(list, candidate(mobId, 9, 1, mobId))
		end
		for mobId = 7, 11 do
			table.insert(list, candidate(mobId, 9, 3, 20 + mobId))
		end
		local slots = FieldFormationRules.plan(list)
		local melee, ranged = 0, 0
		for mobId = 1, 6 do
			if slots[mobId].canStart then
				melee += 1
			end
		end
		for mobId = 7, 11 do
			if slots[mobId].canStart then
				ranged += 1
			end
		end
		assert.equal(melee, 4)
		assert.equal(ranged, 3)
	end)

	t.test("different targets keep independent slot budgets", function()
		local slots = FieldFormationRules.plan({
			candidate(1, 1, 1, 5),
			candidate(2, 1, 1, 5),
			candidate(3, 1, 1, 5),
			candidate(4, 1, 1, 5),
			candidate(5, 2, 1, 5),
		})
		assert.equal(slots[4].canStart, true)
		assert.equal(slots[5].canStart, true)
	end)

	t.test("desired radius stays inside weapon range", function()
		assert.near(FieldFormationRules.desiredRadius(1, 5.5), 5, 1e-9)
		assert.near(FieldFormationRules.desiredRadius(6, 32), 28, 1e-9)
		assert.near(FieldFormationRules.desiredRadius(7, 11), 10, 1e-9)
		assert.truthy(FieldFormationRules.isMelee(2))
		assert.falsy(FieldFormationRules.isMelee(4))
	end)

	t.test("authored crowds keep waiting points on the approach side and within reach", function()
		local list = {}
		for id = 1, 24 do
			local item = candidate(id, 4, if id <= 16 then 1 else 3, if id <= 16 then 5 else 20)
			item.range = if id <= 16 then 6 else 26
			item.bearing = if id % 2 == 0 then 0.01 else -0.01
			table.insert(list, item)
		end
		local slots = FieldFormationRules.plan(list)
		local sides = {}
		for id, slot in slots do
			assert.truthy(slot.radius < list[id].range)
			assert.truthy(math.cos(slot.angle - list[id].bearing) >= 0.5 - 1e-6)
			if id <= 16 then
				sides[math.sign(slot.angle)] = true
			end
		end
		assert.truthy(sides[-1] and sides[1])
	end)

	t.test("assigns unique spaced slots and overflow rings", function()
		local slots = FieldFormationRules.plan({
			candidate(1, 1, 1, 5),
			candidate(7, 1, 1, 5),
			candidate(2, 1, 1, 6),
			candidate(3, 1, 1, 7),
			candidate(4, 1, 1, 8),
			candidate(5, 1, 1, 9),
			candidate(6, 1, 1, 10),
			candidate(8, 1, 1, 11),
		})
		local seen: { [string]: boolean } = {}
		local overflow = false
		for _, mobId in { 1, 2, 3, 4, 5, 6, 7, 8 } do
			local slot = slots[mobId]
			local key = string.format("%.4f:%.4f", slot.angle, slot.radius)
			assert.falsy(seen[key], "duplicate slot " .. key)
			seen[key] = true
			if slot.radius > 5.1 then
				overflow = true
			end
		end
		assert.truthy(slots[1].angle ~= slots[7].angle or slots[1].radius ~= slots[7].radius)
		assert.truthy(overflow, "overflow ring")
	end)
end
