--!strict

local CheatRules = require("../../src/ReplicatedStorage/Shared/Rules/CheatRules")

local NAN = 0 / 0

return function(t: any)
	local assert = t.assert

	t.test("catalog lists both cheats with unique ids and fresh tables", function()
		local first = CheatRules.catalog()
		assert.equal(#first, 2)
		assert.equal(first[1].id, "ResetAccountData")
		assert.equal(first[2].id, "ZeroDamage")
		first[1].id = "ZeroDamage" :: any
		local second = CheatRules.catalog()
		assert.equal(second[1].id, "ResetAccountData")
		assert.truthy(CheatRules.find("ZeroDamage") ~= nil)
		assert.falsy(CheatRules.find("Nope"))
		assert.falsy(CheatRules.find(12))
	end)

	t.test("reset requires the confirm word and a sane starting gold", function()
		local ok, reason, spec = CheatRules.parseResetAccountData("  reset ", "")
		assert.truthy(ok)
		assert.equal(reason, nil)
		assert.equal((spec :: any).startingGold, 0)

		local withGold, _, goldSpec = CheatRules.parseResetAccountData("RESET", "2500")
		assert.truthy(withGold)
		assert.equal((goldSpec :: any).startingGold, 2500)

		assert.falsy((CheatRules.parseResetAccountData("", "0")))
		assert.falsy((CheatRules.parseResetAccountData("yes", "0")))
		assert.falsy((CheatRules.parseResetAccountData("RESET", "-1")))
		assert.falsy((CheatRules.parseResetAccountData("RESET", "abc")))
		assert.falsy((CheatRules.parseResetAccountData("RESET", "1e30")))
		assert.falsy((CheatRules.parseResetAccountData("RESET", NAN)))
		assert.falsy((CheatRules.parseResetAccountData("RESET", math.huge)))
		assert.falsy((CheatRules.parseResetAccountData({}, "0")))
		assert.falsy((CheatRules.parseResetAccountData(string.rep("x", 64), "0")))
	end)

	t.test("zero damage parses mode and toggle with defaults", function()
		local ok, _, both = CheatRules.parseZeroDamage("", "")
		assert.truthy(ok)
		assert.deepEqual(both, { dealZero = true, takeZero = true, enabled = true })

		local _, _, deal = CheatRules.parseZeroDamage("0", "1")
		assert.deepEqual(deal, { dealZero = true, takeZero = false, enabled = true })
		local _, _, take = CheatRules.parseZeroDamage("Take", "off")
		assert.deepEqual(take, { dealZero = false, takeZero = true, enabled = false })
		local _, _, bothOff = CheatRules.parseZeroDamage(2, 0)
		assert.deepEqual(bothOff, { dealZero = true, takeZero = true, enabled = false })

		assert.falsy((CheatRules.parseZeroDamage("3", "1")))
		assert.falsy((CheatRules.parseZeroDamage("2", "maybe")))
		assert.falsy((CheatRules.parseZeroDamage(NAN, "1")))
		assert.falsy((CheatRules.parseZeroDamage(true, "1")))
		assert.falsy((CheatRules.parseZeroDamage(string.rep("1", 40), "1")))
	end)

	t.test("applyZeroDamage only touches the selected channels", function()
		local state = CheatRules.createZeroDamageState()
		state = CheatRules.applyZeroDamage(state, { dealZero = true, takeZero = false, enabled = true })
		assert.deepEqual(state, { dealZero = true, takeZero = false })
		state = CheatRules.applyZeroDamage(state, { dealZero = false, takeZero = true, enabled = true })
		assert.deepEqual(state, { dealZero = true, takeZero = true })
		state = CheatRules.applyZeroDamage(state, { dealZero = true, takeZero = false, enabled = false })
		assert.deepEqual(state, { dealZero = false, takeZero = true })
		local original: any = { dealZero = false, takeZero = false }
		CheatRules.applyZeroDamage(original, { dealZero = true, takeZero = true, enabled = true })
		assert.deepEqual(original, { dealZero = false, takeZero = false }, "input is never mutated")
	end)

	t.test("resolveDamage pins the matching channel to 0 and sanitizes input", function()
		local state = { dealZero = true, takeZero = false }
		assert.equal(CheatRules.resolveDamage(state, "Deal", 120), 0)
		assert.equal(CheatRules.resolveDamage(state, "Take", 120), 120)
		assert.falsy(CheatRules.isTakeZero(state))
		assert.truthy(CheatRules.isTakeZero({ dealZero = false, takeZero = true }))
		assert.falsy(CheatRules.isTakeZero(nil))
		assert.equal(CheatRules.resolveDamage(nil, "Deal", 50), 50)
		assert.equal(CheatRules.resolveDamage(nil, "Deal", NAN), 0)
		assert.equal(CheatRules.resolveDamage(nil, "Take", -5), 0)
		assert.equal(CheatRules.resolveDamage(nil, "Take", math.huge), 0)
	end)
end
