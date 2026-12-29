--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local SoundTableLoader = require("../../src/ReplicatedStorage/Shared/Config/SoundTableLoader")

local TABLE_PATH = "src/ReplicatedStorage/Shared/Table/SoundDataSheet.txt"
local REQUIRED_KEYS = {
	"BgmLobby",
	"BgmDungeon",
	"BgmBoss",
	"HitLight",
	"HitHeavy",
	"HitCrit",
	"Dodge",
	"Evade",
	"BossTelegraph",
	"BossTelegraphPeak",
	"BossJumpWave",
	"BossChargeHum",
	"BossStepHeavy",
	"BossAggroSwitch",
	"BossEyeLock",
	"BossLaserBeam",
	"BossGroggyBreak",
	"BossPartBreak",
	"BossStun",
	"BossKnockdown",
	"PlayerDamaged",
	"CageOpen",
	"UiClick",
	"UiOpen",
	"UiClose",
	"UiError",
	"UiHover",
	"Reward",
	"Upgrade",
	"SwingLight",
	"SwingHeavy",
	"ChargeTick",
	"BossSwing",
	"BossSlam",
	"BossRoar",
	"Footstep",
	"DummyHit",
	"LevelUp",
	"LevelUpMilestone",
	"Common",
}

local function cloneRow(overrides: { [string]: string }?): { [string]: string }
	local row: { [string]: string } = {
		Id = "10",
		SoundKey = "HitLight",
		Category = "Combat",
		SpatialMode = "World3D",
		AssetId = "87929763070236",
		Volume = "0.65",
		PlaybackSpeedMin = "0.94",
		PlaybackSpeedMax = "1.06",
		Looped = "0",
		Cooldown = "0.05",
		MaxConcurrent = "3",
		Priority = "24",
		RollOffMinDistance = "10",
		RollOffMaxDistance = "90",
		FadeIn = "0",
		FadeOut = "0.08",
		MaxDuration = "1.5",
		Enabled = "1",
		Notes = "designer memo",
	}
	if overrides ~= nil then
		for key, value in overrides do
			row[key] = value
		end
	end
	return row
end

local function globalRow(overrides: { [string]: string }?): { [string]: string }
	local merged: { [string]: string } = {
		Category = "UI",
		SpatialMode = "Global2D",
		RollOffMinDistance = "0",
		RollOffMaxDistance = "0",
		MaxDuration = "1",
	}
	if overrides ~= nil then
		for key, value in overrides do
			merged[key] = value
		end
	end
	return cloneRow(merged)
end

local function expectThrow(assert: any, rows: { { [string]: string } }, needle: string)
	assert.throws(function()
		SoundTableLoader.build(rows)
	end, needle)
end

return function(t: any)
	local assert = t.assert

	t.test("parses valid rows, ignores Notes, and sorts by Id", function()
		local catalog = SoundTableLoader.build({
			cloneRow({
				Id = "12",
				SoundKey = " HitCrit ",
				Priority = "70",
				AssetId = " rbxassetid://87929763070236 ",
				Looped = "true",
				Enabled = "TRUE",
			}),
			globalRow({
				Id = "99",
				SoundKey = "Common",
				Category = "System",
				Priority = "10",
				AssetId = "0",
			}),
			globalRow({
				Id = "1",
				SoundKey = "BgmLobby",
				Category = "BGM",
				Looped = "1",
				MaxDuration = "0",
				Volume = "0.45",
				FadeIn = "1.2",
				AssetId = "",
			}),
		})

		assert.equal(#catalog.orderedRows, 3)
		assert.equal(catalog.orderedRows[1].SoundKey, "BgmLobby")
		assert.equal(catalog.orderedRows[1].Category, "BGM")
		assert.equal(catalog.orderedRows[1].Looped, true)
		assert.equal(catalog.orderedRows[1].MaxDuration, 0)
		assert.equal(catalog.orderedRows[1].AssetId, "")
		assert.equal(catalog.orderedRows[1].Volume, 0.45)
		assert.equal(catalog.orderedRows[2].SoundKey, "HitCrit")
		assert.equal(catalog.orderedRows[2].AssetId, "rbxassetid://87929763070236")
		assert.equal(catalog.orderedRows[2].Looped, true)
		assert.equal(catalog.orderedRows[2].Enabled, true)
		assert.equal(catalog.orderedRows[3].SoundKey, "Common")
		assert.equal(catalog.orderedRows[3].AssetId, "")
		assert.equal(catalog.rowsById[12], catalog.rowsByKey.HitCrit)
		assert.equal(catalog.commonRow, catalog.rowsByKey.Common)
		assert.equal(SoundTableLoader.resolve(catalog, "HitCrit"), catalog.rowsByKey.HitCrit)
	end)

	t.test("normalizes asset ids and rejects scientific notation", function()
		local okDigits, digits, digitsReason = SoundTableLoader.parseAssetId("87929763070236")
		assert.equal(okDigits, true)
		assert.equal(digits, "rbxassetid://87929763070236")
		assert.equal(digitsReason, nil)

		local okPrefix, prefixed, prefixReason = SoundTableLoader.parseAssetId("rbxassetid://87929763070236")
		assert.equal(okPrefix, true)
		assert.equal(prefixed, "rbxassetid://87929763070236")
		assert.equal(prefixReason, nil)

		local okCase, cased = SoundTableLoader.parseAssetId("  RBXASSETID://87929763070236  ")
		assert.equal(okCase, true)
		assert.equal(cased, "rbxassetid://87929763070236")

		local okEmpty, empty = SoundTableLoader.parseAssetId("")
		assert.equal(okEmpty, true)
		assert.equal(empty, "")
		local okZero, zero = SoundTableLoader.parseAssetId(" 0 ")
		assert.equal(okZero, true)
		assert.equal(zero, "")
		local okNil, missing = SoundTableLoader.parseAssetId(nil)
		assert.equal(okNil, true)
		assert.equal(missing, "")

		local okScience, scienceAsset, scienceReason = SoundTableLoader.parseAssetId("1.18776e+14")
		assert.equal(okScience, false)
		assert.equal(scienceAsset, "")
		assert.equal(scienceReason, "scientific_notation")
		local okUpper, _, upperReason = SoundTableLoader.parseAssetId("+12.5E-02")
		assert.equal(okUpper, false)
		assert.equal(upperReason, "scientific_notation")

		local okText, textAsset, textReason = SoundTableLoader.parseAssetId("abc")
		assert.equal(okText, false)
		assert.equal(textAsset, "")
		assert.equal(textReason, "invalid_asset_id")
		local okPrefixedZero, _, prefixedZeroReason = SoundTableLoader.parseAssetId("rbxassetid://0")
		assert.equal(okPrefixedZero, false)
		assert.equal(prefixedZeroReason, "invalid_asset_id")
	end)

	t.test("rejects duplicate ids, duplicate keys, and invalid enums", function()
		expectThrow(assert, {
			cloneRow({ Id = "1", SoundKey = "A" }),
			cloneRow({ Id = "1", SoundKey = "B" }),
		}, "Duplicate Id")
		expectThrow(assert, {
			cloneRow({ Id = "1", SoundKey = "HitLight" }),
			cloneRow({ Id = "2", SoundKey = " HitLight " }),
		}, "Duplicate SoundKey")
		expectThrow(assert, { cloneRow({ SoundKey = "   " }) }, "SoundKey")
		expectThrow(assert, { cloneRow({ Id = "0" }) }, "Id")
		expectThrow(assert, { cloneRow({ Id = "1.5" }) }, "Id")
		expectThrow(assert, { cloneRow({ Id = "" }) }, "Id")
		expectThrow(assert, { cloneRow({ Category = "Music" }) }, "Category")
		expectThrow(assert, { cloneRow({ SpatialMode = "Local" }) }, "SpatialMode")
		expectThrow(assert, { cloneRow({ AssetId = "abc" }) }, "invalid_asset_id")
		expectThrow(assert, { cloneRow({ AssetId = "1.18776e+14" }) }, "scientific_notation")
		expectThrow(assert, { cloneRow({ Looped = "yes" }) }, "Looped")
		expectThrow(assert, { cloneRow({ Enabled = "2" }) }, "Enabled")
	end)

	t.test("rejects out-of-range volume, pitch, cooldown, concurrency, and priority", function()
		expectThrow(assert, { cloneRow({ Volume = "1.01" }) }, "Volume")
		expectThrow(assert, { cloneRow({ Volume = "-0.01" }) }, "Volume")
		expectThrow(assert, { cloneRow({ Volume = "abc" }) }, "Volume")
		expectThrow(assert, { cloneRow({ Volume = "1e999" }) }, "Volume")
		expectThrow(assert, { cloneRow({ PlaybackSpeedMin = "0" }) }, "PlaybackSpeed")
		expectThrow(assert, { cloneRow({ PlaybackSpeedMin = "1.2", PlaybackSpeedMax = "1" }) }, "PlaybackSpeed")
		expectThrow(assert, { cloneRow({ Cooldown = "-0.01" }) }, "Cooldown")
		expectThrow(assert, { cloneRow({ MaxConcurrent = "0" }) }, "MaxConcurrent")
		expectThrow(assert, { cloneRow({ MaxConcurrent = "1.5" }) }, "MaxConcurrent")
		expectThrow(assert, { cloneRow({ Priority = "101" }) }, "Priority")
		expectThrow(assert, { cloneRow({ Priority = "-1" }) }, "Priority")
		expectThrow(assert, { cloneRow({ Priority = "1.5" }) }, "Priority")
		expectThrow(assert, { cloneRow({ FadeIn = "-0.1" }) }, "FadeIn")
		expectThrow(assert, { cloneRow({ FadeOut = "-1" }) }, "FadeOut")
	end)

	t.test("rejects illegal rolloff pairs and non-positive SFX duration", function()
		expectThrow(assert, {
			globalRow({
				RollOffMinDistance = "10",
				RollOffMaxDistance = "90",
			}),
		}, "Global2D")
		expectThrow(assert, {
			globalRow({
				RollOffMinDistance = "0",
				RollOffMaxDistance = "1",
			}),
		}, "Global2D")
		expectThrow(assert, {
			cloneRow({
				RollOffMinDistance = "90",
				RollOffMaxDistance = "90",
			}),
		}, "RollOffMinDistance")
		expectThrow(assert, {
			cloneRow({
				RollOffMinDistance = "80",
				RollOffMaxDistance = "10",
			}),
		}, "RollOffMinDistance")
		expectThrow(assert, {
			cloneRow({
				RollOffMinDistance = "0",
				RollOffMaxDistance = "40",
			}),
		}, "RollOffMinDistance")
		expectThrow(assert, { cloneRow({ MaxDuration = "0" }) }, "MaxDuration")
		expectThrow(assert, { cloneRow({ MaxDuration = "-1" }) }, "MaxDuration")
		expectThrow(assert, {
			globalRow({
				Category = "BGM",
				MaxDuration = "-0.1",
			}),
		}, "MaxDuration")
	end)

	t.test("resolve skips disabled rows and unknown keys", function()
		local catalog = SoundTableLoader.build({
			cloneRow({ Enabled = "false" }),
			globalRow({
				Id = "99",
				SoundKey = "Common",
				Category = "System",
				Enabled = "0",
			}),
		})

		assert.truthy(catalog.rowsByKey.HitLight ~= nil)
		assert.equal(catalog.rowsByKey.HitLight.Enabled, false)
		assert.equal(SoundTableLoader.resolve(catalog, "HitLight"), nil)
		assert.equal(SoundTableLoader.resolve(catalog, "Common"), nil)
		assert.equal(SoundTableLoader.resolve(catalog, "Missing"), nil)
		assert.equal(catalog.commonRow, nil)
	end)

	t.test("pickPlaybackSpeed is deterministic and ignores non-finite samples", function()
		local row = SoundTableLoader.build({ cloneRow() }).orderedRows[1]
		local called = false
		local flatRow = SoundTableLoader.build({
			cloneRow({
				PlaybackSpeedMin = "1.05",
				PlaybackSpeedMax = "1.05",
			}),
		}).orderedRows[1]
		local flat = SoundTableLoader.pickPlaybackSpeed(flatRow, function()
			called = true
			return 0
		end)
		assert.equal(flat, 1.05)
		assert.equal(called, false)

		assert.near(
			SoundTableLoader.pickPlaybackSpeed(row, function()
				return 0.25
			end),
			0.97
		)
		assert.near(
			SoundTableLoader.pickPlaybackSpeed(row, function()
				return 0
			end),
			0.94
		)
		assert.near(
			SoundTableLoader.pickPlaybackSpeed(row, function()
				return 1
			end),
			1.06
		)
		assert.near(
			SoundTableLoader.pickPlaybackSpeed(row, function()
				return -0.4
			end),
			0.94
		)
		assert.near(
			SoundTableLoader.pickPlaybackSpeed(row, function()
				return 4
			end),
			1.06
		)
		assert.near(SoundTableLoader.pickPlaybackSpeed(row), 1)
		assert.near(
			SoundTableLoader.pickPlaybackSpeed(row, function()
				return 0 / 0
			end),
			1
		)
		assert.near(
			SoundTableLoader.pickPlaybackSpeed(row, function()
				return math.huge
			end),
			1
		)
		assert.near(
			SoundTableLoader.pickPlaybackSpeed(row, function()
				return -math.huge
			end),
			1
		)
	end)

	t.test("resolveEffectiveVolume drops mute and non-finite input and clamps the multiplier", function()
		local row = SoundTableLoader.build({
			cloneRow({ Volume = "0.5" }),
		}).orderedRows[1]
		local silent = SoundTableLoader.build({
			cloneRow({ Volume = "0" }),
		}).orderedRows[1]

		assert.equal(SoundTableLoader.resolveEffectiveVolume(row, 0, 1), 0)
		assert.equal(SoundTableLoader.resolveEffectiveVolume(row, -0.2, 1), 0)
		assert.equal(SoundTableLoader.resolveEffectiveVolume(row, 0 / 0, 1), 0)
		assert.equal(SoundTableLoader.resolveEffectiveVolume(row, math.huge, 1), 0)
		assert.equal(SoundTableLoader.resolveEffectiveVolume(row, -math.huge, 1), 0)
		assert.equal(SoundTableLoader.resolveEffectiveVolume(silent, 1, 1), 0)
		assert.near(SoundTableLoader.resolveEffectiveVolume(row, 1, 5), 1)
		assert.equal(SoundTableLoader.resolveEffectiveVolume(row, 1, -3), 0)
		assert.near(SoundTableLoader.resolveEffectiveVolume(row, 1, 0 / 0), 0.5)
		assert.near(SoundTableLoader.resolveEffectiveVolume(row, 2, nil), 0.5)
		assert.near(SoundTableLoader.resolveEffectiveVolume(row, 0.25, 0.5), 0.0625)
		assert.near(SoundTableLoader.resolveEffectiveVolume(row, 0.5, nil), 0.25)
	end)

	t.test("parses the synced SoundDataSheet and resolves every required cue", function()
		local content = fs.readFile(TABLE_PATH) :: string
		local catalog = SoundTableLoader.build(CsvParser.parseRows(content))

		assert.truthy(#catalog.orderedRows >= #REQUIRED_KEYS)
		assert.equal(catalog.commonRow, catalog.rowsByKey.Common)
		assert.equal(catalog.rowsByKey.Common.Category, "System")
		assert.equal(catalog.rowsByKey.BgmLobby.Category, "BGM")
		assert.equal(catalog.rowsByKey.BgmLobby.SpatialMode, "Global2D")
		assert.equal(catalog.rowsByKey.BgmDungeon.Category, "BGM")
		assert.equal(catalog.rowsByKey.BgmBoss.Category, "BGM")
		assert.equal(catalog.rowsByKey.HitLight.SpatialMode, "World3D")
		assert.equal(catalog.rowsByKey.HitHeavy.SpatialMode, "World3D")
		assert.equal(catalog.rowsByKey.HitCrit.SpatialMode, "World3D")
		assert.equal(catalog.rowsByKey.UiClick.Category, "UI")
		assert.equal(catalog.rowsByKey.UiOpen.Category, "UI")
		assert.equal(catalog.rowsByKey.UiClose.Category, "UI")
		assert.equal(catalog.rowsByKey.PlayerDamaged.Category, "Combat")

		local previousId = 0
		for index, row in catalog.orderedRows do
			assert.equal(row.Id > previousId, true, row.SoundKey)
			previousId = row.Id
			assert.equal(catalog.orderedRows[index], row)
			assert.truthy(row.PlaybackSpeedMin > 0, row.SoundKey)
			assert.truthy(row.PlaybackSpeedMin <= row.PlaybackSpeedMax, row.SoundKey)
			assert.truthy(row.Volume >= 0 and row.Volume <= 1, row.SoundKey)
			assert.truthy(row.Priority >= 0 and row.Priority <= 100, row.SoundKey)
			assert.truthy(row.MaxConcurrent >= 1, row.SoundKey)
			if row.SpatialMode == "Global2D" then
				assert.equal(row.RollOffMinDistance, 0, row.SoundKey)
				assert.equal(row.RollOffMaxDistance, 0, row.SoundKey)
			else
				assert.truthy(row.RollOffMinDistance > 0, row.SoundKey)
				assert.truthy(row.RollOffMinDistance < row.RollOffMaxDistance, row.SoundKey)
			end
			if row.Category == "BGM" then
				assert.truthy(row.MaxDuration >= 0, row.SoundKey)
			else
				assert.truthy(row.MaxDuration > 0, row.SoundKey)
			end
			local assetOk = row.AssetId == "" or string.match(row.AssetId, "^rbxassetid://%d+$") ~= nil
			assert.equal(assetOk, true, row.SoundKey)
		end

		for _, soundKey in REQUIRED_KEYS do
			local row = SoundTableLoader.resolve(catalog, soundKey)
			if row == nil then
				error("missing sound key " .. soundKey)
			end
			assert.equal(row.SoundKey, soundKey)
			assert.equal(row.Enabled, true)
		end

		for _, soundKey in { "BossSwing", "BossSlam", "BossRoar", "Footstep", "DummyHit" } do
			local row = SoundTableLoader.resolve(catalog, soundKey)
			if row == nil then
				error("missing sound key " .. soundKey)
			end
			assert.equal(row.SpatialMode, "World3D", soundKey)
			assert.equal(row.Category, "Combat", soundKey)
			assert.equal(row.Enabled, true, soundKey)
		end
		for _, soundKey in { "LevelUp", "LevelUpMilestone" } do
			local row = SoundTableLoader.resolve(catalog, soundKey)
			if row == nil then
				error("missing sound key " .. soundKey)
			end
			assert.equal(row.SpatialMode, "Global2D", soundKey)
			assert.equal(row.Category, "System", soundKey)
			assert.equal(row.Enabled, true, soundKey)
			assert.truthy(row.AssetId ~= "", soundKey .. " must have a non-empty AssetId")
		end
	end)

	t.test("UI hover and core cues stay Global2D with valid volume and cooldown", function()
		local content = fs.readFile(TABLE_PATH) :: string
		local catalog = SoundTableLoader.build(CsvParser.parseRows(content))
		local uiKeys = { "UiHover", "UiClick", "UiOpen", "UiClose", "UiError", "Reward", "Upgrade" }

		for _, soundKey in uiKeys do
			local row = SoundTableLoader.resolve(catalog, soundKey)
			if row == nil then
				error("missing sound key " .. soundKey)
			end
			assert.equal(row.Category, "UI", soundKey)
			assert.equal(row.SpatialMode, "Global2D", soundKey)
			assert.equal(row.Enabled, true, soundKey)
			assert.truthy(row.Volume >= 0 and row.Volume <= 1, soundKey .. " Volume")
			assert.truthy(row.Cooldown >= 0, soundKey .. " Cooldown")
			assert.truthy(row.PlaybackSpeedMin > 0 and row.PlaybackSpeedMin <= row.PlaybackSpeedMax, soundKey)
			assert.truthy(row.AssetId ~= "", soundKey .. " must have a non-empty AssetId")
		end

		local hover = catalog.rowsByKey.UiHover
		assert.equal(hover.Id, 53)
		assert.equal(hover.AssetId, "rbxassetid://9113651789")
		assert.equal(hover.Volume, 0.22)
		assert.equal(hover.PlaybackSpeedMin, 1.48)
		assert.equal(hover.PlaybackSpeedMax, 1.56)
		assert.equal(hover.Cooldown, 0.06)
		assert.equal(hover.MaxConcurrent, 2)
		assert.equal(hover.Priority, 12)
		assert.equal(hover.FadeOut, 0.03)
		assert.equal(hover.MaxDuration, 0.14)

		local click = catalog.rowsByKey.UiClick
		assert.equal(click.Volume, 0.48)
		assert.equal(click.PlaybackSpeedMin, 1.06)
		assert.equal(click.PlaybackSpeedMax, 1.14)
		assert.equal(click.Cooldown, 0.05)
		assert.equal(click.MaxDuration, 0.22)

		local open = catalog.rowsByKey.UiOpen
		assert.equal(open.Volume, 0.36)
		assert.equal(open.PlaybackSpeedMin, 1.24)
		assert.equal(open.PlaybackSpeedMax, 1.30)
		assert.equal(open.Cooldown, 0.10)
		assert.equal(open.MaxDuration, 0.35)
		assert.equal(open.FadeOut, 0.08)

		local close = catalog.rowsByKey.UiClose
		assert.equal(close.Volume, 0.30)
		assert.equal(close.PlaybackSpeedMin, 0.86)
		assert.equal(close.PlaybackSpeedMax, 0.90)
		assert.equal(close.Cooldown, 0.10)
		assert.equal(close.MaxDuration, 0.30)
		assert.equal(close.FadeOut, 0.08)

		local err = catalog.rowsByKey.UiError
		assert.equal(err.Volume, 0.45)
		assert.equal(err.PlaybackSpeedMin, 0.62)
		assert.equal(err.PlaybackSpeedMax, 0.68)
		assert.equal(err.Cooldown, 0.22)
		assert.equal(err.MaxDuration, 0.40)

		local reward = catalog.rowsByKey.Reward
		local telegraph = catalog.rowsByKey.BossTelegraph
		assert.equal(reward.AssetId, "rbxassetid://9125641003")
		assert.equal(reward.Volume, 0.65)
		assert.equal(reward.PlaybackSpeedMin, 1.22)
		assert.equal(reward.PlaybackSpeedMax, 1.30)
		assert.equal(reward.Cooldown, 0.18)
		assert.equal(reward.MaxDuration, 1.2)
		assert.equal(reward.AssetId ~= telegraph.AssetId, true, "Reward must not share BossTelegraph AssetId")

		local upgrade = catalog.rowsByKey.Upgrade
		assert.equal(upgrade.AssetId, "rbxassetid://9125641003")
		assert.equal(upgrade.Volume, 0.72)
		assert.equal(upgrade.PlaybackSpeedMin, 1.04)
		assert.equal(upgrade.PlaybackSpeedMax, 1.10)
	end)
end
