--!strict
local BossReviveRules = require("../../src/ReplicatedStorage/Shared/Rules/BossReviveRules")

return function(t: any)
	local assert = t.assert

	t.test("normalizeConfig falls back cleanly on missing or invalid inputs", function()
		local def = BossReviveRules.normalizeConfig(nil)
		assert.equal(def.cooldownSec, 10)
		assert.equal(def.freeMaxCount, 2)
		assert.equal(def.invulnSec, 3)
		assert.equal(def.decisionTimeoutSec, 30)
		assert.equal(def.timeLimitSec, 180)
		assert.equal(def.timeWarnThresholdSec, 10)

		local bad = BossReviveRules.normalizeConfig({
			cooldownSec = -5,
			freeMaxCount = 0 / 0,
			invulnSec = math.huge,
			decisionTimeoutSec = -1,
			timeLimitSec = 0,
			timeWarnThresholdSec = -10,
		})
		assert.equal(bad.cooldownSec, 10)
		assert.equal(bad.freeMaxCount, 2)
		assert.equal(bad.invulnSec, 3)
		assert.equal(bad.decisionTimeoutSec, 30)
		assert.equal(bad.timeLimitSec, 180)
		assert.equal(bad.timeWarnThresholdSec, 10)
	end)

	t.test("evaluateRevive enforces 10s cooldown, 2 free limit, and Monthly Boost unlimited override", function()
		local cfg = BossReviveRules.normalizeConfig(nil)
		local downed = BossReviveRules.createDownedState(100, cfg)
		assert.equal(downed.reviveReadyAt, 110)
		assert.equal(downed.autoOutsideAt, 140)

		-- During 10s cooldown
		local cd = BossReviveRules.evaluateRevive(downed, 0, false, 104, cfg)
		assert.falsy(cd.canReviveInDungeon)
		assert.equal(cd.reason, "Cooldown")
		assert.equal(cd.cooldownRemainingSec, 6)
		assert.equal(cd.remainingFreeCount, 2)

		-- Ready after 10s
		local ready = BossReviveRules.evaluateRevive(downed, 1, false, 110, cfg)
		assert.truthy(ready.canReviveInDungeon)
		assert.equal(ready.reason, "Ready")
		assert.equal(ready.remainingFreeCount, 1)

		-- Exhausted free revives without Monthly Boost
		local exhausted = BossReviveRules.evaluateRevive(downed, 2, false, 115, cfg)
		assert.falsy(exhausted.canReviveInDungeon)
		assert.equal(exhausted.reason, "NoRevivesLeft")
		assert.equal(exhausted.remainingFreeCount, 0)

		-- Monthly Boost purchased mid-down immediately unlocks once cooldown is over
		local monthly = BossReviveRules.evaluateRevive(downed, 2, true, 115, cfg)
		assert.truthy(monthly.canReviveInDungeon)
		assert.equal(monthly.reason, "Ready")
		assert.truthy(monthly.isUnlimited)

		-- Monthly Boost still respects 10s cooldown
		local monthlyCd = BossReviveRules.evaluateRevive(downed, 5, true, 105, cfg)
		assert.falsy(monthlyCd.canReviveInDungeon)
		assert.equal(monthlyCd.reason, "Cooldown")
		assert.truthy(monthlyCd.isUnlimited)

		-- Auto-outside timeout check
		assert.falsy(BossReviveRules.isAutoOutsideExpired(downed, 139.9))
		assert.truthy(BossReviveRules.isAutoOutsideExpired(downed, 140))
	end)

	t.test("computeSafeRevivePosition places hunter opposite the boss inside arena bounds", function()
		local center = { x = 0, z = -60 }
		local entrance = { x = 0, z = 15 }
		local radius = 75

		-- Boss is north of center -> safe revive is south of center
		local pos1 = BossReviveRules.computeSafeRevivePosition({ x = 0, z = -100 }, center, radius, entrance)
		assert.truthy(pos1.z > center.z)
		local dist1 = math.sqrt((pos1.x - center.x) ^ 2 + (pos1.z - center.z) ^ 2)
		assert.truthy(dist1 <= radius - 6 + 1e-4)

		-- Boss is right on center -> fallback toward entrance side
		local pos2 = BossReviveRules.computeSafeRevivePosition({ x = 0, z = -60 }, center, radius, entrance)
		assert.truthy(pos2.z > center.z)
		local dist2 = math.sqrt((pos2.x - center.x) ^ 2 + (pos2.z - center.z) ^ 2)
		assert.truthy(dist2 <= radius - 6 + 1e-4)
	end)

	t.test("computeTimerRemaining and formatTimerMMSS handle warning <= 10s and expiration", function()
		local rem1, warn1, exp1 = BossReviveRules.computeTimerRemaining(280, 100, 10)
		assert.equal(rem1, 180)
		assert.falsy(warn1)
		assert.falsy(exp1)
		assert.equal(BossReviveRules.formatTimerMMSS(rem1), "03:00")

		local rem2, warn2, exp2 = BossReviveRules.computeTimerRemaining(280, 270, 10)
		assert.equal(rem2, 10)
		assert.truthy(warn2)
		assert.falsy(exp2)
		assert.equal(BossReviveRules.formatTimerMMSS(rem2), "00:10")

		local rem3, warn3, exp3 = BossReviveRules.computeTimerRemaining(280, 280, 10)
		assert.equal(rem3, 0)
		assert.falsy(warn3)
		assert.truthy(exp3)
		assert.equal(BossReviveRules.formatTimerMMSS(rem3), "00:00")
	end)
end
