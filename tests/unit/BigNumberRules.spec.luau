--!strict

local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")

return function(t: any)
	local assert = t.assert

	t.test("formats short numbers and standard suffixes", function()
		assert.equal(BigNumberRules.format(0), "0")
		assert.equal(BigNumberRules.format(999), "999")
		assert.equal(BigNumberRules.format(1000), "1K")
		assert.equal(BigNumberRules.format(10000), "10K")
		assert.equal(BigNumberRules.format(1250000), "1.25M")
		assert.equal(BigNumberRules.format(1e9), "1B")
		assert.equal(BigNumberRules.format(1e12), "1T")
	end)

	t.test("formats two-letter suffixes through 10^200", function()
		assert.equal(BigNumberRules.format(1e15), "1aa")
		assert.equal(BigNumberRules.format(1e18), "1ab")
		assert.equal(BigNumberRules.format(10e18), "10ab")
		assert.equal(BigNumberRules.format(1e90), "1az")
		assert.equal(BigNumberRules.format(1e93), "1ba")
		assert.equal(BigNumberRules.format(1e198), "1cj")
		local atTarget = BigNumberRules.format(1e200)
		assert.equal(atTarget, "100cj")
		assert.falsy(string.find(atTarget, "inf", 1, true))
		assert.falsy(string.find(string.lower(atTarget), "nan", 1, true))
		assert.equal(BigNumberRules.format(1e250), "10da")
	end)

	t.test("rejects non-finite display values and clamps arithmetic", function()
		assert.equal(BigNumberRules.format(0 / 0), "0")
		assert.equal(BigNumberRules.format(-100), "0")
		assert.equal(BigNumberRules.format(math.huge), BigNumberRules.format(BigNumberRules.MAX_CAP))
		assert.equal(BigNumberRules.MAX_CAP, 1e250)

		assert.truthy(BigNumberRules.isFinite(1e200))
		assert.falsy(BigNumberRules.isFinite(0 / 0))
		assert.falsy(BigNumberRules.isFinite(math.huge))
		assert.falsy(BigNumberRules.isFinite("10"))

		assert.equal(BigNumberRules.clamp(0 / 0), 0)
		assert.equal(BigNumberRules.clamp(-100), 0)
		assert.equal(BigNumberRules.clamp(math.huge), 1e250)
		assert.equal(BigNumberRules.clamp(1e251), 1e250)
		assert.equal(BigNumberRules.clamp(50, 10), 10)

		assert.equal(BigNumberRules.sub(10, 4), 6)
		assert.equal(BigNumberRules.sub(3, 10), 0)
		assert.equal(BigNumberRules.sub(5, 0 / 0), 5)
		assert.equal(BigNumberRules.add(-5, 10), 10)
		assert.equal(BigNumberRules.add(0 / 0, 10), 10)
		assert.equal(BigNumberRules.add(BigNumberRules.MAX_CAP, BigNumberRules.MAX_CAP), BigNumberRules.MAX_CAP)
		assert.equal(BigNumberRules.mul(-2, 5), 0)
		assert.equal(BigNumberRules.mul(1e200, 1e200), BigNumberRules.MAX_CAP)
	end)
end
