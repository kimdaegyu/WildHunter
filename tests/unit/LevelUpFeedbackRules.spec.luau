--!strict

local LevelUpFeedbackRules = require("../../src/ReplicatedStorage/Shared/Rules/LevelUpFeedbackRules")

return function(t: any)
	local assert = t.assert

	t.test("plans standard non-blocking level-up with base stat deltas and no Confirm popup", function()
		local action = LevelUpFeedbackRules.planFeedback({
			oldLevel = 2,
			newLevel = 3,
			skillPointsGained = 1,
			milestones = {},
			newlyUnlockedSlot = nil,
			inBossCombat = false,
			baseHpDelta = 45,
			baseDamageDelta = 6,
		})
		assert.equal(action.bannerTitleKey, "LevelUp.Banner.Title")
		assert.equal(action.oldLevel, 2)
		assert.equal(action.newLevel, 3)
		assert.equal(action.baseHpDelta, 45)
		assert.equal(action.baseDamageDelta, 6)
		assert.equal(action.skillPointsGained, 1)
		assert.equal(action.soundCue, "LevelUp")
		assert.equal(action.bannerDurationSec, LevelUpFeedbackRules.BANNER_DURATION_SEC)
		assert.equal(action.requiresConfirm, false)
		assert.equal(action.showMilestonePopupNow, false)
		assert.equal(action.deferMilestonePopup, false)
		assert.equal(#action.popupHighlights, 0)
	end)

	t.test("plans non-blocking milestone icon highlights across Lv.5/10/15/30/50/75/99 without Confirm", function()
		local cases = {
			{ lv = 5, expectedKind = "SkillUnlock", expectedVal = 1 },
			{ lv = 10, expectedKind = "SkillUnlock", expectedVal = 2 },
			{ lv = 15, expectedKind = "HubUnlock", expectedVal = 15 },
			{ lv = 30, expectedKind = "HubUnlock", expectedVal = 30 },
			{ lv = 50, expectedKind = "HubUnlock", expectedVal = 50 },
			{ lv = 75, expectedKind = "HubUnlock", expectedVal = 75 },
			{ lv = 99, expectedKind = "MaxLevel", expectedVal = 99 },
		}
		for _, c in ipairs(cases) do
			local action = LevelUpFeedbackRules.planFeedback({
				oldLevel = c.lv - 1,
				newLevel = c.lv,
				skillPointsGained = 2,
				milestones = { c.lv },
				newlyUnlockedSlot = nil,
				inBossCombat = false,
				baseHpDelta = 45,
				baseDamageDelta = 6,
			})
			assert.equal(action.bannerTitleKey, "LevelUp.Milestone.Title")
			assert.equal(action.soundCue, "LevelUpMilestone")
			assert.equal(action.bannerDurationSec, LevelUpFeedbackRules.MILESTONE_BANNER_DURATION_SEC)
			assert.equal(action.requiresConfirm, false)
			assert.equal(action.showMilestonePopupNow, false)
			assert.equal(action.deferMilestonePopup, false)
			assert.equal(action.skillPointsGained, 2)
			assert.equal(#action.popupHighlights, 1)
			assert.equal(action.popupHighlights[1].kind, c.expectedKind)
			assert.equal(action.popupHighlights[1].value, c.expectedVal)
		end
	end)

	t.test("plans non-blocking icon highlight when a new B2..B12 equipment slot unlocks", function()
		local action = LevelUpFeedbackRules.planFeedback({
			oldLevel = 12,
			newLevel = 12,
			skillPointsGained = 0,
			milestones = {},
			newlyUnlockedSlot = "Torso",
			inBossCombat = false,
		})
		assert.equal(action.soundCue, "LevelUpMilestone")
		assert.equal(action.requiresConfirm, false)
		assert.equal(action.showMilestonePopupNow, false)
		assert.equal(action.deferMilestonePopup, false)
		assert.equal(#action.popupHighlights, 1)
		assert.equal(action.popupHighlights[1].kind, "SlotUnlock")
		assert.equal(action.popupHighlights[1].value, "Torso")
	end)

	t.test("merges rapid consecutive level-ups with stat deltas, SP, and milestone highlights cleanly", function()
		local first = LevelUpFeedbackRules.planFeedback({
			oldLevel = 4,
			newLevel = 5,
			skillPointsGained = 1,
			milestones = { 5 },
			newlyUnlockedSlot = nil,
			inBossCombat = true,
			baseHpDelta = 45,
			baseDamageDelta = 6,
		})
		assert.equal(first.soundCue, "LevelUpMilestone")
		assert.equal(first.requiresConfirm, false)
		assert.equal(first.showMilestonePopupNow, false)
		assert.equal(first.deferMilestonePopup, false)

		local second = LevelUpFeedbackRules.planFeedback({
			oldLevel = 5,
			newLevel = 10,
			skillPointsGained = 5,
			milestones = { 10 },
			newlyUnlockedSlot = "Necklace",
			inBossCombat = true,
			baseHpDelta = 225,
			baseDamageDelta = 30,
		})
		local merged = LevelUpFeedbackRules.mergePendingMilestone(first, second)
		assert.equal(merged.oldLevel, 4)
		assert.equal(merged.newLevel, 10)
		assert.equal(merged.baseHpDelta, 270)
		assert.equal(merged.baseDamageDelta, 36)
		assert.equal(merged.skillPointsGained, 6)
		assert.equal(merged.soundCue, "LevelUpMilestone")
		assert.equal(merged.requiresConfirm, false)
		assert.equal(#merged.popupHighlights, 3)
		assert.equal(merged.popupHighlights[1].kind, "SkillUnlock")
		assert.equal(merged.popupHighlights[1].value, 1)
		assert.equal(merged.popupHighlights[2].kind, "SkillUnlock")
		assert.equal(merged.popupHighlights[2].value, 2)
		assert.equal(merged.popupHighlights[3].kind, "SlotUnlock")
		assert.equal(merged.popupHighlights[3].value, "Necklace")

		-- Merging from nil returns clean copy
		local fromNil = LevelUpFeedbackRules.mergePendingMilestone(nil, first)
		assert.equal(fromNil.oldLevel, 4)
		assert.equal(fromNil.newLevel, 5)
		assert.equal(fromNil.baseHpDelta, 45)
		assert.equal(fromNil.baseDamageDelta, 6)
	end)

	t.test("coalesces rapid multi-level banners within duration window without stacking", function()
		local b1 = LevelUpFeedbackRules.coalesceRapidBanner(0, 10.0, 2)
		assert.near(b1.extendUntilSec, 10.0 + LevelUpFeedbackRules.BANNER_DURATION_SEC, 1e-6)
		assert.equal(b1.displayLevel, 2)

		local b2 = LevelUpFeedbackRules.coalesceRapidBanner(
			b1.extendUntilSec,
			10.6,
			5,
			LevelUpFeedbackRules.MILESTONE_BANNER_DURATION_SEC
		)
		assert.near(b2.extendUntilSec, 10.6 + LevelUpFeedbackRules.MILESTONE_BANNER_DURATION_SEC, 1e-6)
		assert.equal(b2.displayLevel, 5)
	end)

	t.test("defers the banner for the first 2.2s of a Boss KO cutscene", function()
		local defer = LevelUpFeedbackRules.shouldDeferLevelUpBanner
		for _, elapsed in { 0, 0.5, 1.5, 2.19 } do
			assert.truthy(defer(true, elapsed))
			assert.falsy(defer(false, elapsed))
			assert.falsy(defer(nil, elapsed))
		end
		for _, elapsed in { 2.2, 2.6, 3.0, 100 } do
			assert.falsy(defer(true, elapsed))
		end
		assert.truthy(LevelUpFeedbackRules.KO_DEFER_SEC <= LevelUpFeedbackRules.KO_MAX_DEFER_SEC)
	end)

	t.test("never stalls the banner on invalid KO timing", function()
		local defer = LevelUpFeedbackRules.shouldDeferLevelUpBanner
		assert.falsy(defer(true, nil))
		assert.falsy(defer(true, 0 / 0))
		assert.falsy(defer(true, math.huge))
		assert.falsy(defer(true, -math.huge))
	end)
end
