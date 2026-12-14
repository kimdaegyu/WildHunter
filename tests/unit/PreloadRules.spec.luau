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
		assert.equal(LoadingScreenConfig.PRELOAD_ANIMATIONS, true)
		assert.equal(LoadingScreenConfig.TIMEOUT_SEC, 12)
		assert.equal(LoadingScreenConfig.MIN_DISPLAY_SEC, 0.6)
		assert.equal(LoadingScreenConfig.FADE_OUT_SEC, 0.4)
		assert.equal(LoadingScreenConfig.BATCH_SIZE, 6)
		assert.equal(LoadingScreenConfig.DISPLAY_ORDER, 1000)
	end)
end
