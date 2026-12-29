--!strict

local LootToastRules = require("../../src/ReplicatedStorage/Shared/Rules/LootToastRules")

return function(t: any)
	local assert = t.assert

	local function input(title: string, gradeId: number): LootToastRules.ToastInput
		return {
			kind = "Equipment",
			title = title,
			subtitle = "Lv.1",
			gradeId = gradeId,
			iconKind = "Equip",
			iconId = 101,
		}
	end

	t.test("inserts toasts in FIFO order and assigns increasing ids", function()
		local state = LootToastRules.createState()
		local first = LootToastRules.push(state, input("A", 1), 10, false)
		local second = LootToastRules.push(state, input("B", 2), 11, false)
		assert.truthy(first ~= nil and second ~= nil)
		assert.equal((first :: LootToastRules.ActiveToast).id, 1)
		assert.equal((second :: LootToastRules.ActiveToast).id, 2)
		assert.equal(#state.items, 2)
		assert.equal(state.items[1].title, "A")
		assert.equal(state.items[2].title, "B")
	end)

	t.test("rejects empty titles and non-finite nowSec", function()
		local state = LootToastRules.createState()
		assert.equal(LootToastRules.push(state, input("", 1), 1, false), nil)
		assert.equal(LootToastRules.push(state, input("Ok", 1), 0 / 0, false), nil)
		assert.equal(LootToastRules.push(state, input("Ok", 1), math.huge, false), nil)
		assert.equal(#state.items, 0)
	end)

	t.test("uses 3.2s TTL for grades 1-3 and 4.2s for grades 4-5", function()
		local state = LootToastRules.createState()
		local common = LootToastRules.push(state, input("Common", 1), 5, false) :: LootToastRules.ActiveToast
		local mythic = LootToastRules.push(state, input("Mythic", 5), 5, false) :: LootToastRules.ActiveToast
		assert.near(common.expiresAt, 5 + LootToastRules.DEFAULT_TTL_SEC, 1e-6)
		assert.near(mythic.expiresAt, 5 + LootToastRules.HIGH_GRADE_TTL_SEC, 1e-6)
		assert.equal(common.gradeId, 1)
		assert.equal(mythic.gradeId, 5)
	end)

	t.test("clamps gradeId into 1..5 before TTL and eviction", function()
		local state = LootToastRules.createState()
		local low = LootToastRules.push(state, input("Low", 0), 1, false) :: LootToastRules.ActiveToast
		local high = LootToastRules.push(state, input("High", 9), 1, false) :: LootToastRules.ActiveToast
		assert.equal(low.gradeId, 1)
		assert.equal(high.gradeId, 5)
		assert.near(high.expiresAt, 1 + LootToastRules.HIGH_GRADE_TTL_SEC, 1e-6)
	end)

	t.test("caps visible items at 3 and evicts the lowest-grade oldest toast", function()
		local state = LootToastRules.createState()
		LootToastRules.push(state, input("C1", 1), 1, false)
		LootToastRules.push(state, input("R1", 2), 2, false)
		LootToastRules.push(state, input("C2", 1), 3, false)
		local legendary = LootToastRules.push(state, input("L1", 4), 4, false)
		assert.truthy(legendary ~= nil)
		assert.equal(#state.items, 3)
		assert.equal(state.items[1].title, "R1")
		assert.equal(state.items[2].title, "C2")
		assert.equal(state.items[3].title, "L1")
	end)

	t.test("caps visible items at 2 when reducedVfx is true", function()
		local state = LootToastRules.createState()
		LootToastRules.push(state, input("A", 2), 1, true)
		LootToastRules.push(state, input("B", 2), 2, true)
		LootToastRules.push(state, input("C", 3), 3, true)
		assert.equal(#state.items, 2)
		assert.equal(state.items[1].title, "B")
		assert.equal(state.items[2].title, "C")
	end)

	t.test("drops a lower-grade incoming toast when every visible item is higher grade", function()
		local state = LootToastRules.createState()
		LootToastRules.push(state, input("L1", 4), 1, false)
		LootToastRules.push(state, input("M1", 5), 2, false)
		LootToastRules.push(state, input("L2", 4), 3, false)
		local dropped = LootToastRules.push(state, input("Common", 1), 4, false)
		assert.equal(dropped, nil)
		assert.equal(#state.items, 3)
		assert.equal(state.items[1].title, "L1")
		assert.equal(state.items[3].title, "L2")
	end)

	t.test("never evicts a Mythic or Legendary toast to make room for a Common drop", function()
		local state = LootToastRules.createState()
		LootToastRules.push(state, input("Mythic", 5), 1, false)
		LootToastRules.push(state, input("Legendary", 4), 2, false)
		LootToastRules.push(state, input("Epic", 3), 3, false)
		local dropped = LootToastRules.push(state, input("Common", 1), 4, false)
		assert.equal(dropped, nil)
		assert.equal(state.items[1].title, "Mythic")
		assert.equal(state.items[2].title, "Legendary")
	end)

	t.test("step removes expired toasts and ignores non-finite nowSec", function()
		local state = LootToastRules.createState()
		local common = LootToastRules.push(state, input("Common", 1), 0, false) :: LootToastRules.ActiveToast
		LootToastRules.push(state, input("Mythic", 5), 0, false)
		local none = LootToastRules.step(state, 0 / 0)
		assert.equal(#none, 0)
		assert.equal(#state.items, 2)
		local expired = LootToastRules.step(state, LootToastRules.DEFAULT_TTL_SEC)
		assert.equal(#expired, 1)
		assert.equal(expired[1], common.id)
		assert.equal(#state.items, 1)
		assert.equal(state.items[1].title, "Mythic")
		local later = LootToastRules.step(state, LootToastRules.HIGH_GRADE_TTL_SEC)
		assert.equal(#later, 1)
		assert.equal(#state.items, 0)
	end)

	t.test("clear empties the queue without resetting future ids", function()
		local state = LootToastRules.createState()
		LootToastRules.push(state, input("A", 1), 1, false)
		LootToastRules.clear(state)
		assert.equal(#state.items, 0)
		local nextToast = LootToastRules.push(state, input("B", 1), 2, false) :: LootToastRules.ActiveToast
		assert.equal(nextToast.id, 2)
	end)
end
