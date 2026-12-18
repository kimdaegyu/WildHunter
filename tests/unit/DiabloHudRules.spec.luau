--!strict

local DiabloHudRules = require("../../src/ReplicatedStorage/Shared/Rules/DiabloHudRules")

return function(t: any)
	local assert = t.assert

	t.test("clamps orb fill ratios and rejects non-finite or empty maxima", function()
		assert.equal(DiabloHudRules.computeOrbFillRatio(0, 100), 0)
		assert.near(DiabloHudRules.computeOrbFillRatio(40, 100), 0.4, 1e-6)
		assert.equal(DiabloHudRules.computeOrbFillRatio(100, 100), 1)
		assert.equal(DiabloHudRules.computeOrbFillRatio(150, 100), 1)
		assert.equal(DiabloHudRules.computeOrbFillRatio(-5, 100), 0)
		assert.equal(DiabloHudRules.computeOrbFillRatio(10, 0), 0)
		assert.equal(DiabloHudRules.computeOrbFillRatio(10, -4), 0)
		assert.equal(DiabloHudRules.computeOrbFillRatio(0 / 0, 100), 0)
		assert.equal(DiabloHudRules.computeOrbFillRatio(10, 0 / 0), 0)
		assert.equal(DiabloHudRules.computeOrbFillRatio(math.huge, 100), 0)
		assert.equal(DiabloHudRules.computeOrbFillRatio(10, math.huge), 0)
		assert.equal(DiabloHudRules.computeOrbFillRatio(-math.huge, 100), 0)
	end)

	t.test("normalizes the four weapon orbs and falls back to Greatsword", function()
		assert.equal(DiabloHudRules.normalizeWeaponType("Greatsword"), "Greatsword")
		assert.equal(DiabloHudRules.normalizeWeaponType("Hammer"), "Hammer")
		assert.equal(DiabloHudRules.normalizeWeaponType("DualBlades"), "DualBlades")
		assert.equal(DiabloHudRules.normalizeWeaponType("Staff"), "Staff")
		assert.equal(DiabloHudRules.normalizeWeaponType(nil), "Greatsword")
		assert.equal(DiabloHudRules.normalizeWeaponType(""), "Greatsword")
		assert.equal(DiabloHudRules.normalizeWeaponType("Bow"), "Greatsword")
		assert.equal(DiabloHudRules.normalizeWeaponType("Health"), "Greatsword")
		assert.equal(DiabloHudRules.normalizeWeaponType("greatsword"), "Greatsword")
	end)

	t.test("splits hunter exp across 10 segments and fills the bar at max level", function()
		local empty = DiabloHudRules.computeExpBar(1, 0, 100)
		assert.equal(empty.hunterLevel, 1)
		assert.equal(empty.segmentCount, 10)
		assert.equal(empty.expRatio, 0)
		assert.equal(empty.filledSegments, 0)
		assert.equal(empty.partialSegmentFill, 0)

		local partial = DiabloHudRules.computeExpBar(4.9, 25, 100)
		assert.equal(partial.hunterLevel, 4)
		assert.near(partial.expRatio, 0.25, 1e-6)
		assert.equal(partial.filledSegments, 2)
		assert.near(partial.partialSegmentFill, 0.5, 1e-6)

		local fullBar = DiabloHudRules.computeExpBar(12, 250, 100)
		assert.equal(fullBar.hunterLevel, 12)
		assert.equal(fullBar.expRatio, 1)
		assert.equal(fullBar.filledSegments, 10)
		assert.equal(fullBar.partialSegmentFill, 0)

		local maxLevel = DiabloHudRules.computeExpBar(0, 0, 0)
		assert.equal(maxLevel.hunterLevel, 1)
		assert.equal(maxLevel.expRatio, 1)
		assert.equal(maxLevel.segmentCount, 10)
		assert.equal(maxLevel.filledSegments, 10)
		assert.equal(maxLevel.partialSegmentFill, 0)

		local negativeRequired = DiabloHudRules.computeExpBar(-8, 10, -1)
		assert.equal(negativeRequired.hunterLevel, 1)
		assert.equal(negativeRequired.filledSegments, 10)
		assert.equal(negativeRequired.expRatio, 1)

		local invalid = DiabloHudRules.computeExpBar(0 / 0, 0 / 0, 0 / 0)
		assert.equal(invalid.hunterLevel, 1)
		assert.equal(invalid.expRatio, 0)
		assert.equal(invalid.filledSegments, 0)
		assert.equal(invalid.partialSegmentFill, 0)
	end)

	t.test("formats cooldown text without showing a zero for tiny positive values", function()
		assert.equal(DiabloHudRules.formatCooldownText(0), "")
		assert.equal(DiabloHudRules.formatCooldownText(-1), "")
		assert.equal(DiabloHudRules.formatCooldownText(0 / 0), "")
		assert.equal(DiabloHudRules.formatCooldownText(math.huge), "")
		assert.equal(DiabloHudRules.formatCooldownText(0.04), "0.1s")
		assert.equal(DiabloHudRules.formatCooldownText(0.001), "0.1s")
		assert.equal(DiabloHudRules.formatCooldownText(2.4), "2.4s")
		assert.equal(DiabloHudRules.formatCooldownText(9.9), "9.9s")
		assert.equal(DiabloHudRules.formatCooldownText(10), "10s")
		assert.equal(DiabloHudRules.formatCooldownText(12.1), "13s")
		assert.equal(DiabloHudRules.formatCooldownText(12), "12s")
	end)

	t.test("marks Special ready only when unlocked, full, and off cooldown", function()
		local ready = DiabloHudRules.computeSkillSlot({
			slotId = "Special",
			cooldownRemainingSec = 0,
			cooldownTotalSec = 8,
			isUnlocked = true,
			gaugeCurrent = 100,
			gaugeMax = 100,
		})
		assert.equal(ready.keycap, "Q")
		assert.equal(ready.cooldownText, "")
		assert.equal(ready.cooldownRatio, 0)
		assert.equal(ready.isSpecialFull, true)
		assert.equal(ready.isReady, true)

		local charging = DiabloHudRules.computeSkillSlot({
			slotId = "Special",
			cooldownRemainingSec = 0,
			cooldownTotalSec = 8,
			isUnlocked = true,
			gaugeCurrent = 40,
			gaugeMax = 100,
		})
		assert.equal(charging.isSpecialFull, false)
		assert.equal(charging.isReady, false)

		local cooling = DiabloHudRules.computeSkillSlot({
			slotId = "Special",
			cooldownRemainingSec = 2.4,
			cooldownTotalSec = 8,
			isUnlocked = true,
			gaugeCurrent = 100,
			gaugeMax = 100,
		})
		assert.equal(cooling.cooldownText, "2.4s")
		assert.near(cooling.cooldownRatio, 0.3, 1e-6)
		assert.equal(cooling.isSpecialFull, true)
		assert.equal(cooling.isReady, false)

		local locked = DiabloHudRules.computeSkillSlot({
			slotId = "Special",
			isUnlocked = false,
			unlockLevel = 6,
			gaugeCurrent = 100,
			gaugeMax = 100,
		})
		assert.equal(locked.isUnlocked, false)
		assert.equal(locked.unlockLevel, 6)
		assert.equal(locked.isSpecialFull, true)
		assert.equal(locked.isReady, false)

		local almost = DiabloHudRules.computeSkillSlot({
			slotId = "Special",
			isUnlocked = true,
			gaugeCurrent = 99.99995,
			gaugeMax = 100,
		})
		assert.equal(almost.isSpecialFull, true)
		assert.equal(almost.isReady, true)

		local skill = DiabloHudRules.computeSkillSlot({
			slotId = "Skill1",
			cooldownRemainingSec = 12.1,
			cooldownTotalSec = 16,
			isUnlocked = true,
			gaugeCurrent = 100,
			gaugeMax = 100,
		})
		assert.equal(skill.keycap, "E")
		assert.equal(skill.cooldownText, "13s")
		assert.near(skill.cooldownRatio, 12.1 / 16, 1e-6)
		assert.equal(skill.isSpecialFull, false)
		assert.equal(skill.isReady, false)

		local skillReady = DiabloHudRules.computeSkillSlot({
			slotId = "Skill2",
			cooldownRemainingSec = 0,
			cooldownTotalSec = 12,
			isUnlocked = true,
		})
		assert.equal(skillReady.keycap, "R")
		assert.equal(skillReady.isReady, true)
		assert.equal(skillReady.isSpecialFull, false)

		local dodge = DiabloHudRules.computeSkillSlot({
			slotId = "Dodge",
			cooldownRemainingSec = 0,
			isUnlocked = false,
			unlockLevel = 1,
		})
		assert.equal(dodge.keycap, "Shift")
		assert.equal(dodge.isReady, false)
		assert.equal(dodge.isSpecialFull, false)

		local dodgeReady = DiabloHudRules.computeSkillSlot({
			slotId = "Dodge",
			cooldownRemainingSec = 0,
			cooldownTotalSec = 4,
			isUnlocked = true,
		})
		assert.equal(dodgeReady.isReady, true)
		assert.equal(dodgeReady.cooldownRatio, 0)
	end)

	t.test("shows the lobby pvp toggle only on the lobby floor and locks it while blocked", function()
		local lobbyOn = DiabloHudRules.computeLobbyPvpButton(nil, true, false, nil)
		assert.equal(lobbyOn.visible, true)
		assert.equal(lobbyOn.enabled, true)
		assert.equal(lobbyOn.locked, false)

		local floorZero = DiabloHudRules.computeLobbyPvpButton(0, true, false, "")
		assert.equal(floorZero.visible, true)
		assert.equal(floorZero.enabled, true)
		assert.equal(floorZero.locked, false)

		local dungeon = DiabloHudRules.computeLobbyPvpButton(3, true, false, nil)
		assert.equal(dungeon.visible, false)
		assert.equal(dungeon.enabled, false)
		assert.equal(dungeon.locked, false)

		local carrying = DiabloHudRules.computeLobbyPvpButton(nil, true, true, nil)
		assert.equal(carrying.visible, true)
		assert.equal(carrying.locked, true)
		assert.equal(carrying.enabled, false)

		local blocked = DiabloHudRules.computeLobbyPvpButton(nil, true, false, "CageBagFull")
		assert.equal(blocked.locked, true)
		assert.equal(blocked.enabled, false)

		local off = DiabloHudRules.computeLobbyPvpButton(-1, false, false, nil)
		assert.equal(off.visible, true)
		assert.equal(off.locked, false)
		assert.equal(off.enabled, false)

		local dungeonCarry = DiabloHudRules.computeLobbyPvpButton(1, true, true, "Busy")
		assert.equal(dungeonCarry.visible, false)
		assert.equal(dungeonCarry.locked, true)
		assert.equal(dungeonCarry.enabled, false)
	end)

	t.test("caps friend bonus at 30 percent and hides a non-positive count", function()
		local function expectHidden(count: number?)
			local display = DiabloHudRules.computeFriendBonus(count)
			assert.equal(display.visible, false)
			assert.equal(display.friendCount, 0)
			assert.equal(display.bonusPct, 0)
			assert.equal(display.text, "")
		end

		expectHidden(nil)
		expectHidden(0)
		expectHidden(-1)
		expectHidden(0 / 0)
		expectHidden(math.huge)

		local one = DiabloHudRules.computeFriendBonus(1)
		assert.equal(one.visible, true)
		assert.equal(one.friendCount, 1)
		assert.equal(one.bonusPct, 10)
		assert.equal(one.text, "+10%")

		local two = DiabloHudRules.computeFriendBonus(2)
		assert.equal(two.bonusPct, 20)
		assert.equal(two.text, "+20%")
		assert.equal(two.friendCount, 2)

		local three = DiabloHudRules.computeFriendBonus(3)
		assert.equal(three.bonusPct, 30)
		assert.equal(three.text, "+30%")

		local five = DiabloHudRules.computeFriendBonus(5)
		assert.equal(five.visible, true)
		assert.equal(five.friendCount, 5)
		assert.equal(five.bonusPct, 30)
		assert.equal(five.text, "+30%")
	end)

	t.test("maps the four weapon orbs to HudIcons and falls back to the greatsword", function()
		assert.equal(DiabloHudRules.getWeaponOrbIconId("Greatsword"), 9017)
		assert.equal(DiabloHudRules.getWeaponOrbIconId("Hammer"), 9018)
		assert.equal(DiabloHudRules.getWeaponOrbIconId("DualBlades"), 9019)
		assert.equal(DiabloHudRules.getWeaponOrbIconId("Staff"), 9020)
		assert.equal(DiabloHudRules.getWeaponOrbIconId(nil), 9017)
		assert.equal(DiabloHudRules.getWeaponOrbIconId(""), 9017)
		assert.equal(DiabloHudRules.getWeaponOrbIconId("Bow"), 9017)
		assert.equal(DiabloHudRules.getWeaponOrbIconId("greatsword"), 9017)
	end)

	t.test("keeps circular orb mask keypoints strictly ascending", function()
		local function expectEmpty(ratio: number)
			local mask = DiabloHudRules.computeOrbMaskTransition(ratio)
			assert.equal(mask.fullyEmpty, true)
			assert.equal(mask.fullyFull, false)
			assert.equal(mask.solidEnd, 0)
			assert.equal(mask.clearStart, 0)
		end

		local function expectFull(ratio: number)
			local mask = DiabloHudRules.computeOrbMaskTransition(ratio)
			assert.equal(mask.fullyEmpty, false)
			assert.equal(mask.fullyFull, true)
			assert.equal(mask.solidEnd, 1)
			assert.equal(mask.clearStart, 1)
		end

		local function expectPartial(ratio: number)
			local mask = DiabloHudRules.computeOrbMaskTransition(ratio)
			assert.equal(mask.fullyEmpty, false)
			assert.equal(mask.fullyFull, false)
			assert.truthy(mask.solidEnd > 0)
			assert.truthy(mask.solidEnd < mask.clearStart)
			assert.truthy(mask.clearStart < 1)
		end

		expectEmpty(0)
		expectEmpty(0.0001)
		expectEmpty(-1)
		expectEmpty(0 / 0)
		expectPartial(0.01)
		expectPartial(0.5)
		expectPartial(0.99)
		expectFull(0.9999)
		expectFull(1)
		expectFull(2)

		local half = DiabloHudRules.computeOrbMaskTransition(0.5)
		assert.near(half.solidEnd, 0.49, 1e-6)
		assert.near(half.clearStart, 0.51, 1e-6)
	end)

	t.test("eases gauge values and snaps when the step is tiny or time is frozen", function()
		assert.near(DiabloHudRules.stepExpSmooth(0, 1, 0, 12), 0, 1e-6)
		assert.near(DiabloHudRules.stepExpSmooth(0.2, 0.2004, 0.016, 12), 0.2004, 1e-6)
		assert.near(DiabloHudRules.stepExpSmooth(0, 1, 0 / 0, 12), 0, 1e-6)
		assert.near(DiabloHudRules.stepExpSmooth(0 / 0, 1, 0.016, 12), 0.2, 0.05)
		local stepped = DiabloHudRules.stepExpSmooth(0, 1, 0.1, 12)
		local alpha = 1 - math.exp(-0.1 * 12)
		assert.near(stepped, alpha, 1e-6)
		assert.near(DiabloHudRules.stepExpSmooth(0.4, 0.9, 0.05, 0), 0.4, 1e-6)
	end)

	t.test("sizes the liquid meniscus chord and keeps steady orbs from drifting", function()
		assert.equal(DiabloHudRules.computeLiquidChordWidthRatio(0), 0)
		assert.equal(DiabloHudRules.computeLiquidChordWidthRatio(0.02), 0)
		assert.equal(DiabloHudRules.computeLiquidChordWidthRatio(0.98), 0)
		assert.equal(DiabloHudRules.computeLiquidChordWidthRatio(1), 0)
		assert.equal(DiabloHudRules.computeLiquidChordWidthRatio(0 / 0), 0)
		assert.near(DiabloHudRules.computeLiquidChordWidthRatio(0.5), 1, 1e-6)
		local quarter = DiabloHudRules.computeLiquidChordWidthRatio(0.25)
		assert.near(quarter, 2 * math.sqrt(0.25 * 0.75), 1e-6)
		assert.truthy(quarter < 1)

		assert.equal(DiabloHudRules.computeLiquidWaveOffset(0, 1), 0)
		assert.equal(DiabloHudRules.computeLiquidWaveOffset(0.04, 1), 0)
		assert.equal(DiabloHudRules.computeLiquidWaveOffset(0.5, math.pi / 2 / 3.2), 0)
		assert.equal(DiabloHudRules.computeLiquidWaveOffset(0.5, math.pi / 3.2 * 1.5), 0)
		assert.equal(DiabloHudRules.computeLiquidWaveOffset(0.96, 1), 0)
		assert.equal(DiabloHudRules.computeLiquidWaveOffset(0.5, 0 / 0), 0)
		assert.equal(DiabloHudRules.computeLiquidWaveOffset(0.03, 10), 0)
		assert.equal(DiabloHudRules.computeLiquidWaveOffset(0.95, 10), 0)
	end)

	t.test("converts the Roblox top bar into virtual design pixels on phone and PC", function()
		assert.equal(DiabloHudRules.computeSafeTopbarDesignY(58, 0.361, 78, 10), 189)
		assert.equal(DiabloHudRules.computeSafeTopbarDesignY(58, 1, 78, 10), 78)
		assert.equal(DiabloHudRules.computeSafeTopbarDesignY(58, 1, 78), 78)
		assert.equal(DiabloHudRules.computeSafeTopbarDesignY(-20, 0.02, 78, 10), 78)
		assert.equal(DiabloHudRules.computeSafeTopbarDesignY(0 / 0, 1, 40, 10), 40)
		assert.truthy(DiabloHudRules.computeSafeTopbarDesignY(80, 0.5, 78, 10) >= 78)
	end)

	t.test("hides center skill slots only for the Touch Option B layout", function()
		assert.equal(DiabloHudRules.shouldShowCenterSkillSlots("Touch"), false)
		assert.equal(DiabloHudRules.shouldShowCenterSkillSlots("Keyboard"), true)
		assert.equal(DiabloHudRules.shouldShowCenterSkillSlots("Gamepad"), true)
		assert.equal(DiabloHudRules.shouldShowCenterSkillSlots(""), true)
		assert.equal(DiabloHudRules.shouldShowCenterSkillSlots("touch"), true)
	end)

	t.test("detectSkillUnlockTransitions fires only on false-to-true after a previous state", function()
		assert.deepEqual(DiabloHudRules.detectSkillUnlockTransitions(nil, { Skill1 = true, Skill2 = true }), {})
		assert.deepEqual(
			DiabloHudRules.detectSkillUnlockTransitions(
				{ Skill1 = false, Skill2 = false },
				{ Skill1 = true, Skill2 = false }
			),
			{ "Skill1" }
		)
		assert.deepEqual(
			DiabloHudRules.detectSkillUnlockTransitions(
				{ Skill1 = true, Skill2 = false },
				{ Skill1 = true, Skill2 = true }
			),
			{ "Skill2" }
		)
		assert.deepEqual(
			DiabloHudRules.detectSkillUnlockTransitions(
				{ Skill1 = false, Skill2 = false },
				{ Skill1 = true, Skill2 = true }
			),
			{ "Skill1", "Skill2" }
		)
		assert.deepEqual(
			DiabloHudRules.detectSkillUnlockTransitions(
				{ Skill1 = true, Skill2 = true },
				{ Skill1 = false, Skill2 = true }
			),
			{}
		)
		assert.deepEqual(
			DiabloHudRules.detectSkillUnlockTransitions(
				{ Skill1 = nil, Skill2 = false },
				{ Skill1 = true, Skill2 = false }
			),
			{}
		)
		assert.deepEqual(
			DiabloHudRules.detectSkillUnlockTransitions(
				{ Skill1 = true, Skill2 = true },
				{ Skill1 = true, Skill2 = true }
			),
			{}
		)
		assert.deepEqual(
			DiabloHudRules.detectSkillUnlockTransitions(
				{ Skill1 = false, Skill2 = false },
				{ Skill1 = false, Skill2 = false }
			),
			{}
		)
		assert.deepEqual(
			DiabloHudRules.detectSkillUnlockTransitions(
				{ Skill1 = true, Skill2 = false },
				{ Skill1 = false, Skill2 = false }
			),
			{}
		)

		local prev = { Skill1 = false, Skill2 = false }
		local nextState = { Skill1 = true, Skill2 = false }
		assert.deepEqual(DiabloHudRules.detectSkillUnlockTransitions(prev, nextState), { "Skill1" })
		assert.equal(prev.Skill1, false)
		assert.equal(prev.Skill2, false)
		assert.equal(nextState.Skill1, true)
		assert.equal(nextState.Skill2, false)
		assert.deepEqual(DiabloHudRules.detectSkillUnlockTransitions("bad" :: any, nextState), {})
		assert.deepEqual(DiabloHudRules.detectSkillUnlockTransitions(prev, "bad" :: any), {})
	end)
end
