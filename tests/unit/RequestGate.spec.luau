--!strict

local RequestGate = require("../../src/ServerScriptService/Server/Domain/RequestGate")

return function(t: any)
	local assert = t.assert

	local function newGate(nowRef: { number }, actions: { [string]: number }, capacity: number, refillPerSecond: number)
		return RequestGate.new({
			Actions = actions,
			Capacity = capacity,
			RefillPerSecond = refillPerSecond,
			MaxActionLength = 32,
			Clock = function()
				return nowRef[1]
			end,
		})
	end

	t.test("rejects an unknown action as BadValue without recording a cooldown key", function()
		local now = { 100 }
		local gate = newGate(now, { HitDummy = 0.15 }, 12, 6)
		local ok, reason = gate:check("hunter", "NotARealAction")
		assert.falsy(ok)
		assert.equal(reason, "BadValue")
		assert.equal(gate:keyCount("hunter"), 0)

		local allowed = gate:check("hunter", "HitDummy")
		assert.truthy(allowed)
		assert.equal(gate:keyCount("hunter"), 1)
		assert.equal(gate:userCount(), 1)
	end)

	t.test("rejects an action inside its cooldown and allows it after the clock advances", function()
		local now = { 0 }
		local gate = newGate(now, { HitDummy = 1 }, 8, 1)
		assert.truthy(gate:check(7, "HitDummy"))
		local blocked, reason = gate:check(7, "HitDummy")
		assert.falsy(blocked)
		assert.equal(reason, "Cooldown")
		assert.equal(gate:keyCount(7), 1)

		now[1] = 1
		assert.truthy(gate:check(7, "HitDummy"))
		assert.equal(gate:rejected(), 1)
	end)

	t.test("rejects a burst past capacity as RateLimited and refills over time", function()
		local now = { 0 }
		local gate = newGate(now, { PlaceStarterEgg = 0 }, 3, 2)
		for _ = 1, 3 do
			assert.truthy(gate:check("hunter", "PlaceStarterEgg"))
		end
		local blocked, reason = gate:check("hunter", "PlaceStarterEgg")
		assert.falsy(blocked)
		assert.equal(reason, "RateLimited")

		now[1] = 0.5
		assert.truthy(gate:check("hunter", "PlaceStarterEgg"))
		local emptyAgain, emptyReason = gate:check("hunter", "PlaceStarterEgg")
		assert.falsy(emptyAgain)
		assert.equal(emptyReason, "RateLimited")

		now[1] = 1.5
		assert.truthy(gate:check("hunter", "PlaceStarterEgg"))
	end)

	t.test("forget drops the user and clears cooldown keys", function()
		local now = { 0 }
		local gate = newGate(now, { TogglePvp = 0.5 }, 4, 1)
		assert.truthy(gate:check("hunter", "TogglePvp"))
		assert.equal(gate:userCount(), 1)
		assert.equal(gate:keyCount("hunter"), 1)

		gate:forget("hunter")
		assert.equal(gate:userCount(), 0)
		assert.equal(gate:keyCount("hunter"), 0)

		gate:forget("hunter")
		assert.equal(gate:userCount(), 0)
		assert.truthy(gate:check("hunter", "TogglePvp"))
		assert.equal(gate:userCount(), 1)
	end)
end
