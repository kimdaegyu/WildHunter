--!strict

local PreloadRules = require("../../src/ReplicatedStorage/Shared/Rules/PreloadRules")
local LoadingScreenConfig = require("../../src/ReplicatedStorage/Shared/Config/LoadingScreenConfig")

return function(t: any)
	local assert = t.assert

	t.test("collectUniqueAssetIds trims, drops invalid ids, and preserves first-seen order", function()
		local input = {
			" rbxassetid://11 ",
			"rbxassetid://11",
			"",
			"0",
			" 0 ",
			"rbxassetid://22",
			"rbxassetid://11",
			"rbxassetid://33",
		}
		local snapshot = table.clone(input)
		local unique = PreloadRules.collectUniqueAssetIds(input)
		assert.deepEqual(unique, { "rbxassetid://11", "rbxassetid://22", "rbxassetid://33" })
		assert.deepEqual(input, snapshot)
		assert.deepEqual(PreloadRules.collectUniqueAssetIds({}), {})
		assert.deepEqual(PreloadRules.collectUniqueAssetIds({ "  ", "0", "" }), {})

		local mixed = PreloadRules.collectUniqueAssetIds({
			"rbxassetid://44",
			nil :: any,
			12 :: any,
			"rbxassetid://44",
			"rbxassetid://55",
		})
		assert.deepEqual(mixed, { "rbxassetid://44", "rbxassetid://55" })
	end)

	t.test("chunkIds splits contiguous batches and never mutates the source list", function()
		local ids = { "a", "b", "c", "d", "e" }
		local snapshot = table.clone(ids)
		assert.deepEqual(PreloadRules.chunkIds({}), {})
		assert.deepEqual(PreloadRules.chunkIds(ids, 2), {
			{ "a", "b" },
			{ "c", "d" },
			{ "e" },
		})
		assert.deepEqual(PreloadRules.chunkIds(ids), {
			{ "a", "b", "c", "d", "e" },
		})
		assert.deepEqual(PreloadRules.chunkIds(ids, 0), {
			{ "a" },
			{ "b" },
			{ "c" },
			{ "d" },
			{ "e" },
		})
		assert.deepEqual(PreloadRules.chunkIds(ids, -3), {
			{ "a" },
			{ "b" },
			{ "c" },
			{ "d" },
			{ "e" },
		})
		assert.deepEqual(PreloadRules.chunkIds(ids, 2.9), {
			{ "a", "b" },
			{ "c", "d" },
			{ "e" },
		})
		assert.deepEqual(PreloadRules.chunkIds(ids, 0 / 0), {
			{ "a", "b", "c", "d", "e" },
		})
		assert.deepEqual(ids, snapshot)
		assert.equal(PreloadRules.DEFAULT_BATCH_SIZE, 6)
	end)

	t.test("computeProgress weights audio 70/30, redistributes empty categories, and clamps junk", function()
		local empty = PreloadRules.computeProgress(0, 0, 0, 0)
		assert.equal(empty.ratio, 1)
		assert.equal(empty.percent, 100)
		assert.equal(empty.stage, "Ready")

		local halfAudio = PreloadRules.computeProgress(5, 10, 0, 10)
		assert.near(halfAudio.ratio, 0.35, 1e-9)
		assert.equal(halfAudio.percent, 35)
		assert.equal(halfAudio.stage, "Audio")

		local audioDone = PreloadRules.computeProgress(10, 10, 3, 10)
		assert.near(audioDone.ratio, 0.79, 1e-9)
		assert.equal(audioDone.percent, 79)
		assert.equal(audioDone.stage, "Animations")

		local ready = PreloadRules.computeProgress(10, 10, 10, 10)
		assert.equal(ready.ratio, 1)
		assert.equal(ready.percent, 100)
		assert.equal(ready.stage, "Ready")

		local audioOnly = PreloadRules.computeProgress(5, 10, 0, 0)
		assert.near(audioOnly.ratio, 0.5, 1e-9)
		assert.equal(audioOnly.percent, 50)
		assert.equal(audioOnly.stage, "Audio")

		local animOnly = PreloadRules.computeProgress(0, 0, 4, 8)
		assert.near(animOnly.ratio, 0.5, 1e-9)
		assert.equal(animOnly.percent, 50)
		assert.equal(animOnly.stage, "Animations")

		local clamped = PreloadRules.computeProgress(99, 10, -4, 10)
		assert.near(clamped.ratio, 0.7, 1e-9)
		assert.equal(clamped.stage, "Animations")

		local junk = PreloadRules.computeProgress(0 / 0, math.huge, -math.huge, 0 / 0)
		assert.equal(junk.ratio, 1)
		assert.equal(junk.percent, 100)
		assert.equal(junk.stage, "Ready")

		local negativeTotals = PreloadRules.computeProgress(2, -5, 1, -2)
		assert.equal(negativeTotals.ratio, 1)
		assert.equal(negativeTotals.stage, "Ready")

		local rounded = PreloadRules.computeProgress(1, 3, 0, 0)
		assert.equal(rounded.percent, 33)
		assert.equal(PreloadRules.AUDIO_WEIGHT, 0.70)
		assert.equal(PreloadRules.ANIMATION_WEIGHT, 0.30)
	end)

	t.test("computeProgress three-stage weights audio, ui, and animations and walks the stage order", function()
		assert.equal(PreloadRules.THREE_STAGE_AUDIO_WEIGHT, 0.45)
		assert.equal(PreloadRules.THREE_STAGE_UI_WEIGHT, 0.30)
		assert.equal(PreloadRules.THREE_STAGE_ANIM_WEIGHT, 0.25)

		local audioWeight = PreloadRules.THREE_STAGE_AUDIO_WEIGHT
		local uiWeight = PreloadRules.THREE_STAGE_UI_WEIGHT
		local animWeight = PreloadRules.THREE_STAGE_ANIM_WEIGHT
		local weightSum = audioWeight + uiWeight + animWeight

		local legacy = PreloadRules.computeProgress(5, 10, 0, 10, nil, nil)
		assert.near(legacy.ratio, 0.35, 1e-9)
		assert.equal(legacy.percent, 35)
		assert.equal(legacy.stage, "Audio")

		local empty = PreloadRules.computeProgress(0, 0, 0, 0, 0, 0)
		assert.equal(empty.ratio, 1)
		assert.equal(empty.percent, 100)
		assert.equal(empty.stage, "Ready")

		local half = PreloadRules.computeProgress(1, 2, 1, 2, 1, 2)
		assert.near(half.ratio, 0.5, 1e-9)
		assert.equal(half.percent, 50)
		assert.equal(half.stage, "Audio")

		local uiStage = PreloadRules.computeProgress(2, 2, 0, 2, 0, 2)
		assert.near(uiStage.ratio, audioWeight / weightSum, 1e-9)
		assert.equal(uiStage.stage, "Ui")

		local animStage = PreloadRules.computeProgress(2, 2, 0, 2, 2, 2)
		assert.near(animStage.ratio, (audioWeight + uiWeight) / weightSum, 1e-9)
		assert.equal(animStage.stage, "Animations")

		local ready = PreloadRules.computeProgress(2, 2, 2, 2, 2, 2)
		assert.equal(ready.ratio, 1)
		assert.equal(ready.percent, 100)
		assert.equal(ready.stage, "Ready")

		local uiOnly = PreloadRules.computeProgress(0, 0, 0, 0, 4, 10)
		assert.near(uiOnly.ratio, 0.4, 1e-9)
		assert.equal(uiOnly.percent, 40)
		assert.equal(uiOnly.stage, "Ui")

		local uiDone = PreloadRules.computeProgress(9, 0, -3, 0, 10, 10)
		assert.equal(uiDone.ratio, 1)
		assert.equal(uiDone.percent, 100)
		assert.equal(uiDone.stage, "Ready")

		local animOnly = PreloadRules.computeProgress(0, 0, 1, 4, 0, 0)
		assert.near(animOnly.ratio, 0.25, 1e-9)
		assert.equal(animOnly.percent, 25)
		assert.equal(animOnly.stage, "Animations")

		local audioOnly = PreloadRules.computeProgress(1, 4, 0, 0, 99, 0)
		assert.near(audioOnly.ratio, 0.25, 1e-9)
		assert.equal(audioOnly.percent, 25)
		assert.equal(audioOnly.stage, "Audio")

		local noUi = PreloadRules.computeProgress(4, 4, 0, 4, 0, 0)
		assert.equal(noUi.stage, "Animations")
		assert.near(noUi.ratio, audioWeight / (audioWeight + animWeight), 1e-9)

		local clamped = PreloadRules.computeProgress(100, 10, 50, 10, 80, 10)
		assert.equal(clamped.ratio, 1)
		assert.equal(clamped.percent, 100)
		assert.equal(clamped.stage, "Ready")

		local junk = PreloadRules.computeProgress(0 / 0, math.huge, -math.huge, 0 / 0, -1, math.huge)
		assert.equal(junk.ratio, 1)
		assert.equal(junk.percent, 100)
		assert.equal(junk.stage, "Ready")
	end)

	t.test("formatImageAssetIds keeps first-seen order and drops invalid numbers", function()
		local input = { 11, 11, 0, -4, 1.5, 22, 33, 22 }
		local snapshot = table.clone(input)
		assert.deepEqual(PreloadRules.formatImageAssetIds(input), {
			"rbxassetid://11",
			"rbxassetid://22",
			"rbxassetid://33",
		})
		assert.deepEqual(input, snapshot)
		assert.deepEqual(PreloadRules.formatImageAssetIds({}), {})
		assert.deepEqual(PreloadRules.formatImageAssetIds({ 0, -1, 2.2, 0 / 0, math.huge, -math.huge }), {})
		assert.deepEqual(PreloadRules.formatImageAssetIds({ 7, 0 / 0, math.huge, -math.huge, 8 }), {
			"rbxassetid://7",
			"rbxassetid://8",
		})

		local mixed = PreloadRules.formatImageAssetIds({
			44,
			"rbxassetid://99" :: any,
			false :: any,
			44.0,
			55,
		})
		assert.deepEqual(mixed, { "rbxassetid://44", "rbxassetid://55" })
	end)

	t.test("isTimedOut fails open on invalid clocks and honors the default deadline", function()
		assert.equal(PreloadRules.DEFAULT_TIMEOUT_SEC, 12)
		assert.equal(PreloadRules.isTimedOut(11.99), false)
		assert.equal(PreloadRules.isTimedOut(12), true)
		assert.equal(PreloadRules.isTimedOut(4, 4), true)
		assert.equal(PreloadRules.isTimedOut(3.9, 4), false)
		assert.equal(PreloadRules.isTimedOut(0 / 0, 12), true)
		assert.equal(PreloadRules.isTimedOut(math.huge, 12), true)
		assert.equal(PreloadRules.isTimedOut(-math.huge, 12), true)
		assert.equal(PreloadRules.isTimedOut(1, 0), true)
		assert.equal(PreloadRules.isTimedOut(1, -2), true)
		assert.equal(PreloadRules.isTimedOut(1, 0 / 0), true)
		assert.equal(PreloadRules.isTimedOut(1, math.huge), true)
	end)

	t.test("computeFadeAlpha stays opaque at start and hides after the duration", function()
		assert.equal(PreloadRules.computeFadeAlpha(0, 0.4), 1)
		assert.near(PreloadRules.computeFadeAlpha(0.2, 0.4), 0.5, 1e-9)
		assert.equal(PreloadRules.computeFadeAlpha(0.4, 0.4), 0)
		assert.equal(PreloadRules.computeFadeAlpha(1, 0.4), 0)
		assert.equal(PreloadRules.computeFadeAlpha(-0.1, 0.4), 1)
		assert.equal(PreloadRules.computeFadeAlpha(0, 0), 0)
		assert.equal(PreloadRules.computeFadeAlpha(0.1, -1), 0)
		assert.equal(PreloadRules.computeFadeAlpha(0 / 0, 0.4), 0)
		assert.equal(PreloadRules.computeFadeAlpha(0.1, 0 / 0), 0)
		assert.equal(PreloadRules.computeFadeAlpha(0.1, math.huge), 0)
	end)

	t.test("LoadingScreenConfig exposes empty art slots and the specified timing defaults", function()
		assert.equal(LoadingScreenConfig.BACKGROUND_IMAGE_ID, "")
		assert.equal(LoadingScreenConfig.LOGO_IMAGE_ID, "")
		assert.equal(LoadingScreenConfig.TIMEOUT_SEC, 20)
		assert.equal(LoadingScreenConfig.BOOT_FETCH_SEC, 17)
		assert.equal(LoadingScreenConfig.STAGE_FETCH_SEC, 15)
		assert.equal(LoadingScreenConfig.ADMISSION_TIMEOUT_SEC, 22)
		assert.truthy(LoadingScreenConfig.BOOT_FETCH_SEC < LoadingScreenConfig.TIMEOUT_SEC)
		assert.truthy(LoadingScreenConfig.ADMISSION_TIMEOUT_SEC > LoadingScreenConfig.TIMEOUT_SEC)
		assert.equal(LoadingScreenConfig.MIN_DISPLAY_SEC, 0.6)
		assert.equal(LoadingScreenConfig.FADE_OUT_SEC, 0.4)
		assert.equal(LoadingScreenConfig.MAX_IN_FLIGHT, 12)
		assert.equal(LoadingScreenConfig.MAX_ATTEMPTS, 3)
		assert.equal(LoadingScreenConfig.DISPLAY_ORDER, 1000)
	end)
end
