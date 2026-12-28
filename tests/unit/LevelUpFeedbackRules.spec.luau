--!strict

local LevelUpFeedbackRules = require("../../src/ReplicatedStorage/Shared/Rules/LevelUpFeedbackRules")

return function(t: any)
	local assert = t.assert

	t.test("plans standard non-blocking level-up without milestone popup", function()
		local action = LevelUpFeedbackRules.planFeedback({
			oldLevel = 2,
			newLevel = 3,
			skillPointsGained = 1,
			milestones = {},
			newlyUnlockedSlot = nil,
			inBossCombat = false,
		})
		assert.equal(action.bannerTitleKey, "LevelUp.Banner.Title")
		assert.equal(action.oldLevel, 2)
		assert.equal(action.newLevel, 3)
		assert.equal(action.soundCue, "LevelUp")
		assert.equal(action.showMilestonePopupNow, false)
		assert.equal(action.deferMilestonePopup, false)
		assert.equal(#action.popupHighlights, 0)
	end)

	t.test("triggers milestone celebration popup across Lv.5/10/15/30/50/75/99", function()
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
			})
			assert.equal(action.soundCue, "LevelUpMilestone")
			assert.equal(action.showMilestonePopupNow, true)
			assert.equal(action.deferMilestonePopup, false)
			assert.equal(#action.popupHighlights, 2)
			assert.equal(action.popupHighlights[1].kind, "SkillPoints")
			assert.equal(action.popupHighlights[1].value, 2)
			assert.equal(action.popupHighlights[2].kind, c.expectedKind)
			assert.equal(action.popupHighlights[2].value, c.expectedVal)
		end
	end)

	t.test("triggers milestone celebration popup when a new B2..B12 equipment slot unlocks", function()
		local action = LevelUpFeedbackRules.planFeedback({
			oldLevel = 12,
			newLevel = 12,
			skillPointsGained = 0,
			milestones = {},
			newlyUnlockedSlot = "Torso",
			inBossCombat = false,
		})
		assert.equal(action.soundCue, "LevelUpMilestone")
		assert.equal(action.showMilestonePopupNow, true)
		assert.equal(action.deferMilestonePopup, false)
		assert.equal(#action.popupHighlights, 1)
		assert.equal(action.popupHighlights[1].kind, "SlotUnlock")
		assert.equal(action.popupHighlights[1].value, "Torso")
	end)

	t.test("defers milestone popup during Boss combat and merges multiple deferred milestones cleanly", function()
		local first = LevelUpFeedbackRules.planFeedback({
			oldLevel = 4,
			newLevel = 5,
			skillPointsGained = 1,
			milestones = { 5 },
			newlyUnlockedSlot = nil,
			inBossCombat = true,
		})
		assert.equal(first.soundCue, "LevelUpMilestone")
		assert.equal(first.showMilestonePopupNow, false)
		assert.equal(first.deferMilestonePopup, true)

		local second = LevelUpFeedbackRules.planFeedback({
			oldLevel = 5,
			newLevel = 10,
			skillPointsGained = 5,
			milestones = { 10 },
			newlyUnlockedSlot = "Necklace",
			inBossCombat = true,
		})
		local merged = LevelUpFeedbackRules.mergePendingMilestone(first, second)
		assert.equal(merged.oldLevel, 4)
		assert.equal(merged.newLevel, 10)
		assert.equal(merged.soundCue, "LevelUpMilestone")
		assert.equal(merged.popupHighlights[1].kind, "SkillPoints")
		assert.equal(merged.popupHighlights[1].value, 6)
		assert.equal(merged.popupHighlights[2].kind, "SkillUnlock")
		assert.equal(merged.popupHighlights[2].value, 1)
		assert.equal(merged.popupHighlights[3].kind, "SkillUnlock")
		assert.equal(merged.popupHighlights[3].value, 2)
		assert.equal(merged.popupHighlights[4].kind, "SlotUnlock")
		assert.equal(merged.popupHighlights[4].value, "Necklace")

		-- Merging from nil returns clean copy
		local fromNil = LevelUpFeedbackRules.mergePendingMilestone(nil, first)
		assert.equal(fromNil.oldLevel, 4)
		assert.equal(fromNil.newLevel, 5)
	end)

	t.test("coalesces rapid multi-level banners within 1.8s window without stacking", function()
		local b1 = LevelUpFeedbackRules.coalesceRapidBanner(0, 10.0, 2)
		assert.near(b1.extendUntilSec, 11.8, 1e-6)
		assert.equal(b1.displayLevel, 2)

		local b2 = LevelUpFeedbackRules.coalesceRapidBanner(b1.extendUntilSec, 10.6, 4)
		assert.near(b2.extendUntilSec, 12.4, 1e-6)
		assert.equal(b2.displayLevel, 4)
	end)
end
