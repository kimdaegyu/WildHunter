--!strict

local fs = require("@lune/fs")
local JustDodgeRules = require("../../src/ReplicatedStorage/Shared/Rules/JustDodgeRules")

local function input(overrides: { [string]: any }?): any
	local value = {
		defenseTag = "Unblockable",
		iframeSource = "DodgeRoll",
		dodgeSerial = 1,
		lastRewardedDodgeSerial = nil,
		currentGauge = 10,
		gaugeMax = 100,
	}
	if overrides ~= nil then
		for key, child in overrides do
			value[key] = child
		end
	end
	return value
end

return function(t: any)
	local assert = t.assert

	t.test("canEvadeBySource covers DodgeRoll Wakeup Cheat and None across defense tags", function()
		local tags = { "Unblockable", "Blockable", "Jump", "Gimmick" }
		for _, tag in tags do
			assert.equal(JustDodgeRules.canEvadeBySource(tag, "None"), false)
			assert.equal(JustDodgeRules.canEvadeBySource(tag, "Wakeup"), true)
			assert.equal(JustDodgeRules.canEvadeBySource(tag, "Cheat"), true)
		end
		assert.equal(JustDodgeRules.canEvadeBySource("Unblockable", "DodgeRoll"), true)
		assert.equal(JustDodgeRules.canEvadeBySource("Blockable", "DodgeRoll"), true)
		assert.equal(JustDodgeRules.canEvadeBySource("Gimmick", "DodgeRoll"), true)
		assert.equal(JustDodgeRules.canEvadeBySource("Jump", "DodgeRoll"), false)
	end)

	t.test("Jump ring blocks DodgeRoll, preserves Wakeup, and Blockable DodgeRoll awards Just Dodge", function()
		local jumpRoll = JustDodgeRules.evaluateJustDodge(input({
			defenseTag = "Jump",
			iframeSource = "DodgeRoll",
		}))
		assert.equal(jumpRoll.evaded, false)
		assert.equal(jumpRoll.triggeredJustDodge, false)
		assert.equal(jumpRoll.gaugeGain, 0)
		assert.equal(jumpRoll.triggerBlockableVuln, false)

		local jumpWake = JustDodgeRules.evaluateJustDodge(input({
			defenseTag = "Jump",
			iframeSource = "Wakeup",
		}))
		assert.equal(jumpWake.evaded, true)
		assert.equal(jumpWake.triggeredJustDodge, false)
		assert.equal(jumpWake.gaugeGain, 0)

		local blockable = JustDodgeRules.evaluateJustDodge(input({
			defenseTag = "Blockable",
			iframeSource = "DodgeRoll",
			currentGauge = 10,
		}))
		assert.equal(blockable.evaded, true)
		assert.equal(blockable.triggeredJustDodge, true)
		assert.equal(blockable.triggerBlockableVuln, true)
		assert.equal(blockable.gaugeGain, 15)
		assert.equal(blockable.nextGauge, 25)
		assert.equal(blockable.nextLastRewardedDodgeSerial, 1)
	end)

	t.test("Just Dodge gauge is granted once per dodgeSerial and clamps to gaugeMax", function()
		local first = JustDodgeRules.evaluateJustDodge(input({
			defenseTag = "Unblockable",
			dodgeSerial = 7,
			currentGauge = 90,
			gaugeMax = 100,
		}))
		assert.equal(first.gaugeGain, 10)
		assert.equal(first.nextGauge, 100)
		assert.equal(first.nextLastRewardedDodgeSerial, 7)

		local overlap = JustDodgeRules.evaluateJustDodge(input({
			defenseTag = "Unblockable",
			dodgeSerial = 7,
			lastRewardedDodgeSerial = 7,
			currentGauge = 100,
			gaugeMax = 100,
		}))
		assert.equal(overlap.triggeredJustDodge, true)
		assert.equal(overlap.gaugeGain, 0)
		assert.equal(overlap.nextGauge, 100)
		assert.equal(overlap.nextLastRewardedDodgeSerial, 7)
		assert.equal(overlap.triggerBlockableVuln, false)

		local nextRoll = JustDodgeRules.evaluateJustDodge(input({
			defenseTag = "Blockable",
			dodgeSerial = 8,
			lastRewardedDodgeSerial = 7,
			currentGauge = 40,
		}))
		assert.equal(nextRoll.gaugeGain, 15)
		assert.equal(nextRoll.nextLastRewardedDodgeSerial, 8)
		assert.equal(nextRoll.triggerBlockableVuln, true)
	end)

	t.test("four players refresh Blockable vuln without stacking and GroggyExpose caps at 1.375x", function()
		local now = 12
		local untilTime = 0
		for serial = 1, 4 do
			local result = JustDodgeRules.evaluateJustDodge(input({
				defenseTag = "Blockable",
				dodgeSerial = serial,
				currentGauge = 0,
			}))
			assert.equal(result.gaugeGain, 15)
			assert.equal(result.triggerBlockableVuln, true)
			untilTime = JustDodgeRules.refreshBossVulnWindow(untilTime, now, result.triggerBlockableVuln)
		end
		assert.equal(untilTime, now + 3.0)
		assert.near(JustDodgeRules.resolveBossDamageMult(untilTime, now, false), 1.10, 1e-9)
		assert.near(JustDodgeRules.resolveBossDamageMult(untilTime, now, true), 1.375, 1e-9)
		assert.near(JustDodgeRules.resolveBossDamageMult(untilTime, now + 3.0, false), 1.0, 1e-9)
		assert.near(JustDodgeRules.resolveBossDamageMult(untilTime, now + 3.0, true), 1.25, 1e-9)
		assert.equal(JustDodgeRules.refreshBossVulnWindow(untilTime, now + 1, false), untilTime)
		assert.equal(JustDodgeRules.JUST_DODGE_GAUGE_BONUS, 15)
		assert.equal(JustDodgeRules.BLOCKABLE_VULN_MULT, 1.10)
		assert.equal(JustDodgeRules.MAX_VULN_AND_GROGGY_MULT, 1.375)
	end)

	t.test("rules module stays pure Luau with strict mode and no Roblox globals", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Rules/JustDodgeRules.luau") :: string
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
		assert.truthy(string.find(code, 'loadModule("./BossPatternStageRules")', 1, true) ~= nil)
	end)
end
