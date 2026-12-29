--!strict

local fs = require("@lune/fs")
local UIThemeTokens = require("../../src/ReplicatedStorage/Shared/Config/UIThemeTokens")
local UiMotionRules = require("../../src/ReplicatedStorage/Shared/Rules/UiMotionRules")

return function(t: any)
	local assert = t.assert

	t.test("setBlurOwner is idempotent per owner and ignores empty or non-string ids", function()
		local ledger = UiMotionRules.createBlurLedger()
		assert.equal(ledger.count, 0)
		assert.truthy(UiMotionRules.setBlurOwner(ledger, "A", true))
		assert.equal(ledger.count, 1)
		assert.falsy(UiMotionRules.setBlurOwner(ledger, "A", true))
		assert.equal(ledger.count, 1)
		assert.equal(ledger.owners.A, true)

		assert.falsy(UiMotionRules.setBlurOwner(ledger, "", true))
		assert.falsy((UiMotionRules.setBlurOwner :: any)(ledger, nil, true))
		assert.falsy((UiMotionRules.setBlurOwner :: any)(ledger, 7, true))
		assert.equal(ledger.count, 1)

		assert.falsy(UiMotionRules.setBlurOwner(ledger, "Missing", false))
		assert.equal(ledger.count, 1)
		assert.truthy(UiMotionRules.setBlurOwner(ledger, "A", false))
		assert.equal(ledger.count, 0)
		assert.falsy(UiMotionRules.setBlurOwner(ledger, "A", false))
		assert.equal(ledger.count, 0)
	end)

	t.test("overlapping modal owners keep blur until both release", function()
		local ledger = UiMotionRules.createBlurLedger()
		assert.truthy(UiMotionRules.setBlurOwner(ledger, "Equipment", true))
		assert.equal(UiMotionRules.computeBlurTarget(ledger, false), UIThemeTokens.MOTION.blurSize)
		assert.falsy(UiMotionRules.setBlurOwner(ledger, "Confirm", true))
		assert.equal(ledger.count, 2)
		assert.equal(UiMotionRules.computeBlurTarget(ledger, false), 14)

		assert.falsy(UiMotionRules.setBlurOwner(ledger, "Equipment", false))
		assert.equal(ledger.count, 1)
		assert.equal(UiMotionRules.computeBlurTarget(ledger, false), 14)

		assert.truthy(UiMotionRules.setBlurOwner(ledger, "Confirm", false))
		assert.equal(ledger.count, 0)
		assert.equal(UiMotionRules.computeBlurTarget(ledger, false), 0)
	end)

	t.test("clearBlurLedger reports whether blur was active and reducedVfx suppresses blur", function()
		local ledger = UiMotionRules.createBlurLedger()
		assert.falsy(UiMotionRules.clearBlurLedger(ledger))
		assert.equal(ledger.count, 0)

		UiMotionRules.setBlurOwner(ledger, "Equipment", true)
		UiMotionRules.setBlurOwner(ledger, "Confirm", true)
		assert.equal(UiMotionRules.computeBlurTarget(ledger, true), 0)
		assert.equal(UiMotionRules.computeBlurTarget(ledger, false), UIThemeTokens.MOTION.blurSize)

		assert.truthy(UiMotionRules.clearBlurLedger(ledger))
		assert.equal(ledger.count, 0)
		assert.equal(ledger.owners.Equipment, nil)
		assert.equal(ledger.owners.Confirm, nil)
		assert.equal(UiMotionRules.computeBlurTarget(ledger, false), 0)
		assert.falsy(UiMotionRules.clearBlurLedger(ledger))
	end)

	t.test("computeInteractiveScale covers disabled, pressed, hovered, idle, and reducedVfx", function()
		assert.equal(
			UiMotionRules.computeInteractiveScale({
				enabled = false,
				hovered = true,
				pressed = true,
			}),
			1.0
		)
		assert.equal(
			UiMotionRules.computeInteractiveScale({
				enabled = true,
				hovered = true,
				pressed = true,
			}),
			UIThemeTokens.MOTION.pressScale
		)
		assert.equal(
			UiMotionRules.computeInteractiveScale({
				enabled = true,
				hovered = true,
				pressed = false,
			}),
			UIThemeTokens.MOTION.hoverScale
		)
		assert.equal(
			UiMotionRules.computeInteractiveScale({
				enabled = true,
				hovered = false,
				pressed = false,
			}),
			1.0
		)
		assert.equal(
			UiMotionRules.computeInteractiveScale({
				enabled = true,
				hovered = true,
				pressed = true,
				reducedVfx = true,
			}),
			0.97
		)
		assert.equal(
			UiMotionRules.computeInteractiveScale({
				enabled = true,
				hovered = true,
				pressed = false,
				reducedVfx = true,
			}),
			1.0
		)
		assert.equal(
			UiMotionRules.computeInteractiveScale({
				enabled = true,
				hovered = false,
				pressed = false,
				reducedVfx = true,
			}),
			1.0
		)
	end)

	t.test("canTriggerCooldown handles nil, non-finite inputs, negative cooldown, and clock rewind", function()
		assert.truthy(UiMotionRules.canTriggerCooldown(nil, 10, 0.06))
		assert.falsy(UiMotionRules.canTriggerCooldown(10, 10 + 0.05, 0.06))
		assert.truthy(UiMotionRules.canTriggerCooldown(10, 10.06, 0.06))
		assert.truthy(UiMotionRules.canTriggerCooldown(10, 9.5, 0.06))

		assert.falsy(UiMotionRules.canTriggerCooldown(nil, 0 / 0, 0.06))
		assert.falsy(UiMotionRules.canTriggerCooldown(nil, math.huge, 0.06))
		assert.falsy(UiMotionRules.canTriggerCooldown(nil, -math.huge, 0.06))
		assert.falsy(UiMotionRules.canTriggerCooldown(10, 10.1, 0 / 0))
		assert.falsy(UiMotionRules.canTriggerCooldown(10, 10.1, math.huge))
		assert.falsy(UiMotionRules.canTriggerCooldown(10, 10.1, -math.huge))

		assert.truthy(UiMotionRules.canTriggerCooldown(10, 10, -1))
		assert.truthy(UiMotionRules.canTriggerCooldown(10, 10.001, -4))
	end)

	t.test("rules module stays pure Luau with strict mode and no Roblox globals", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Rules/UiMotionRules.luau") :: string
		assert.equal(string.sub(source, 1, 9), "--!strict")
		local code = string.gsub(source, "%-%-[^\n]*", "")
		for _, banned in ipairs({
			"game",
			"workspace",
			"RunService",
			"Players",
			"Instance",
			"task",
			"tick",
			"os",
			"Random",
			"Enum",
			"Vector3",
			"CFrame",
		}) do
			assert.falsy(string.find(code, "%f[%w_]" .. banned .. "%f[^%w_]"), "forbidden global " .. banned)
		end
		assert.falsy(string.find(code, "math.random", 1, true), "forbidden math.random")
		assert.truthy(string.find(code, 'loadModule("../Config/UIThemeTokens")', 1, true) ~= nil)
	end)
end
