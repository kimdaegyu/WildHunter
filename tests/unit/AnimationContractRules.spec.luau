--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local AnimationContractRules = require("../../src/ReplicatedStorage/Shared/Rules/AnimationContractRules")
local BossPoseRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPoseRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local NAN = 0 / 0
local HUGE = math.huge

local function readRows(fileName: string): { { [string]: string } }
	return CsvParser.parseRows(fs.readFile(TABLE_ROOT .. fileName) :: string)
end

local function parse(name: any, param: any): any
	return AnimationContractRules.parseMarkerEvent(name, param)
end

local function clipSet(): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, clip in ipairs(AnimationContractRules.defaultZone1Clips()) do
		set[clip] = true
	end
	return set
end

return function(t: any)
	local assert = t.assert

	t.test("manifest covers every weapon move, boss pattern, and monster prefab clip", function()
		local manifest = clipSet()
		local weaponRows = readRows("WeaponMoveDataSheet.txt")
		assert.equal(#weaponRows, 34)
		for _, row in ipairs(weaponRows) do
			assert.truthy(manifest[row.AnimClipName], "weapon clip " .. row.AnimClipName)
		end
		local patternRows = readRows("BossPatternDataSheet.txt")
		assert.equal(#patternRows, 4)
		for _, row in ipairs(patternRows) do
			assert.truthy(manifest[row.AnimClipName], "boss clip " .. row.AnimClipName)
		end
		for _, row in ipairs(readRows("MonsterDataSheet.txt")) do
			if string.upper(row.IsBoss) ~= "TRUE" then
				for _, suffix in ipairs({ "_Idle", "_Walk", "_Attack_01", "_Death" }) do
					assert.truthy(manifest[row.PrefabName .. suffix], row.PrefabName .. suffix)
				end
				assert.equal(
					AnimationContractRules.resolveMobClip(row.PrefabName, "Idle", false),
					row.PrefabName .. "_Idle"
				)
				assert.equal(
					AnimationContractRules.resolveMobClip(row.PrefabName, "Chase", true),
					row.PrefabName .. "_Walk"
				)
				assert.equal(
					AnimationContractRules.resolveMobClip(row.PrefabName, "Attack", false),
					row.PrefabName .. "_Attack_01"
				)
				assert.equal(
					AnimationContractRules.resolveMobClip(row.PrefabName, "Dead", false),
					row.PrefabName .. "_Death"
				)
			else
				assert.truthy(manifest[row.PrefabName .. "_Idle"], row.PrefabName)
			end
		end
	end)

	t.test("manifest has 72 unique clips with the documented group sizes", function()
		local clips = AnimationContractRules.defaultZone1Clips()
		assert.equal(#clips, 72)
		local seen: { [string]: boolean } = {}
		for _, clip in ipairs(clips) do
			assert.falsy(seen[clip], "duplicate " .. clip)
			seen[clip] = true
		end
		for _, clip in ipairs({
			"Player_Common_Idle",
			"Player_Common_Getup",
			"Player_CarryCage_Idle",
			"Player_CarryCage_Walk",
			"Player_Staff_DummyAuto",
			"Boss_AshWyvern_PartBreak",
			"Boss_AshWyvern_Death",
		}) do
			assert.truthy(seen[clip], clip)
		end
		-- Callers may mutate the returned list without poisoning the next call.
		table.insert(clips, "Extra")
		assert.equal(#AnimationContractRules.defaultZone1Clips(), 72)
	end)

	t.test("all 14 standard markers parse to their own kind", function()
		assert.equal(#AnimationContractRules.STANDARD_MARKERS, 14)
		for _, name in ipairs(AnimationContractRules.STANDARD_MARKERS) do
			assert.truthy(AnimationContractRules.isStandardMarker(name), name)
			local event = parse(name, "")
			assert.truthy(event ~= nil, name)
			assert.equal((event :: any).kind, name)
		end
		local telegraph = parse("Telegraph", "  Red ")
		assert.equal((telegraph :: any).param, "Red")
		local unblockable = parse("Telegraph", "Unblockable")
		assert.equal((unblockable :: any).param, "Unblockable")
		local sfx = parse("SFX", " HitHeavy ")
		assert.equal((sfx :: any).soundCue, "HitHeavy")
		assert.equal(parse("SFX", "   ").soundCue, nil)
		assert.equal(parse("SFX", nil).soundCue, nil)
		assert.equal(parse("Footstep", "").soundCue, "Footstep")
		assert.equal(parse("Footstep", "StepStone").soundCue, "StepStone")
		assert.equal(parse("HitStart", nil).stage, nil)
	end)

	t.test("unknown or malformed marker names return nil", function()
		for _, name in ipairs({ "", "hitstart", "HitStart ", "Unknown", "Marker" }) do
			assert.equal(parse(name, "1"), nil, name)
			assert.falsy(AnimationContractRules.isStandardMarker(name), name)
		end
		assert.equal(parse(nil :: any, nil), nil)
		assert.equal(parse(42 :: any, nil), nil)
		-- Non-string params are treated as empty instead of erroring.
		assert.equal(parse("SFX", 5 :: any).soundCue, nil)
	end)

	t.test("ChargeFlash stage clamps into 1..3 and survives garbage", function()
		local cases: { { any } } = {
			{ "1", 1 },
			{ "2", 2 },
			{ "3", 3 },
			{ "0", 1 },
			{ "9", 3 },
			{ "-4", 1 },
			{ "2.9", 2 },
			{ "abc", 1 },
			{ "", 1 },
			{ "nan", 1 },
			{ "inf", 1 },
			{ "-inf", 1 },
		}
		for _, case in ipairs(cases) do
			local event = parse("ChargeFlash", case[1])
			assert.equal((event :: any).stage, case[2], tostring(case[1]))
		end
		assert.equal(parse("ChargeFlash", nil).stage, 1)
	end)

	t.test("animation ids accept positive rbxassetid and numeric strings only", function()
		for _, valid in ipairs({ "rbxassetid://12345", "12345", " 77 ", "rbxassetid://1" }) do
			assert.truthy(AnimationContractRules.isValidAnimationId(valid), valid)
		end
		for _, invalid in ipairs({
			"",
			"   ",
			"rbxassetid://",
			"rbxassetid://0",
			"0",
			"-5",
			"rbxassetid://-5",
			"rbxassetid://abc",
			"abc",
			"12.5",
			"nan",
			"rbxassetid://00",
		}) do
			assert.falsy(AnimationContractRules.isValidAnimationId(invalid), invalid)
		end
		assert.falsy(AnimationContractRules.isValidAnimationId(nil))
		assert.falsy(AnimationContractRules.isValidAnimationId(12345 :: any))
	end)

	t.test("carry clip follows carrying and moving flags", function()
		assert.equal(AnimationContractRules.resolveCarryClip(false, false), nil)
		assert.equal(AnimationContractRules.resolveCarryClip(false, true), nil)
		assert.equal(AnimationContractRules.resolveCarryClip(true, true), "Player_CarryCage_Walk")
		assert.equal(AnimationContractRules.resolveCarryClip(true, false), "Player_CarryCage_Idle")
	end)

	t.test("dummy auto clip falls back to Greatsword for unknown weapons", function()
		for _, weapon in ipairs({ "Greatsword", "Hammer", "DualBlades", "Staff" }) do
			assert.equal(AnimationContractRules.resolveDummyAutoClip(weapon), "Player_" .. weapon .. "_DummyAuto")
		end
		for _, weapon in ipairs({ "", "Bow", "greatsword", "Hammer " }) do
			assert.equal(AnimationContractRules.resolveDummyAutoClip(weapon), "Player_Greatsword_DummyAuto", weapon)
		end
		assert.equal(AnimationContractRules.resolveDummyAutoClip(nil :: any), "Player_Greatsword_DummyAuto")
	end)

	t.test("mob clips resolve every state with a safe fallback prefix", function()
		local prefab = "Mob_FangBoar"
		local cases: { { any } } = {
			{ "Dead", false, "_Death" },
			{ "Death", true, "_Death" },
			{ "Attack", true, "_Attack_01" },
			{ "Attacking", false, "_Attack_01" },
			{ "Hit", true, "_Hit" },
			{ "Hitstun", false, "_Hit" },
			{ "Chase", false, "_Walk" },
			{ "Return", false, "_Walk" },
			{ "Walk", false, "_Walk" },
			{ "Idle", true, "_Walk" },
			{ "Idle", false, "_Idle" },
			{ "Unknown", false, "_Idle" },
		}
		for _, case in ipairs(cases) do
			assert.equal(
				AnimationContractRules.resolveMobClip(prefab, case[1], case[2]),
				prefab .. case[3],
				case[1] .. tostring(case[2])
			)
		end
		assert.equal(AnimationContractRules.resolveMobClip("", "Idle", false), "Mob_MossSlime_Idle")
		assert.equal(AnimationContractRules.resolveMobClip("   ", "Dead", false), "Mob_MossSlime_Death")
		assert.equal(AnimationContractRules.resolveMobClip(nil :: any, "Attack", false), "Mob_MossSlime_Attack_01")
	end)

	t.test("boss clips honor phase, pattern clip, and prefix fallback", function()
		local resolve = AnimationContractRules.resolveBossClip
		assert.equal(resolve("Dead", "Boss_AshWyvern_ClawSwipe_01", false, nil), "Boss_AshWyvern_Death")
		assert.equal(resolve("KnockedDown", nil, false, nil), "Boss_AshWyvern_Knockdown_Loop")
		assert.equal(resolve("Stunned", "Boss_AshWyvern_ClawSwipe_01", true, nil), "Boss_AshWyvern_Stun_Loop")
		for _, phase in ipairs({ "Telegraph", "Active", "Recovery" }) do
			assert.equal(resolve(phase, "Boss_AshWyvern_TailSweep_01", false, nil), "Boss_AshWyvern_TailSweep_01")
			assert.equal(resolve(phase, "  Boss_AshWyvern_TailSweep_01  ", false, nil), "Boss_AshWyvern_TailSweep_01")
			assert.equal(resolve(phase, nil, false, nil), "Boss_AshWyvern_Idle")
			assert.equal(resolve(phase, "   ", false, nil), "Boss_AshWyvern_Idle")
		end
		assert.equal(resolve("Idle", "Boss_AshWyvern_ClawSwipe_01", false, nil), "Boss_AshWyvern_Idle")
		assert.equal(resolve("Weird", nil, nil, "Boss_Other"), "Boss_Other_Idle")
		assert.equal(resolve("Dead", nil, nil, "  "), "Boss_AshWyvern_Death")
	end)

	t.test("whitebox tilt is only used when no animation track is active", function()
		assert.equal(AnimationContractRules.shouldUseWhiteboxTilt(true), false)
		assert.equal(AnimationContractRules.shouldUseWhiteboxTilt(false), true)
		assert.equal(AnimationContractRules.shouldUseWhiteboxTilt(nil :: any), true)
	end)

	t.test("BossPoseRules keeps 3-arg behavior and honors the active pattern clip", function()
		for _, phase in ipairs({ "Telegraph", "Active", "Recovery", "Idle", "Dead", "Stunned", "KnockedDown" }) do
			local legacy = BossPoseRules.resolveBossPose(phase, false, "Boss_AshWyvern")
			local withNil = BossPoseRules.resolveBossPose(phase, false, "Boss_AshWyvern", nil)
			assert.deepEqual(withNil, legacy, phase)
		end
		assert.equal(
			BossPoseRules.resolveBossPose("Telegraph", false, "Boss_AshWyvern").animClipName,
			"Boss_AshWyvern_Idle"
		)
		assert.equal(BossPoseRules.resolveBossPose("Active", true, nil).animClipName, "Boss_AshWyvern_Idle")

		local clip = "Boss_AshWyvern_ClawSwipe_01"
		for _, phase in ipairs({ "Telegraph", "Active", "Recovery" }) do
			local pose = BossPoseRules.resolveBossPose(phase, false, "Boss_AshWyvern", clip)
			assert.equal(pose.animClipName, clip, phase)
			-- Whitebox pose numbers are unchanged by the clip override.
			local legacy = BossPoseRules.resolveBossPose(phase, false, "Boss_AshWyvern")
			assert.equal(pose.pitchDeg, legacy.pitchDeg)
			assert.equal(pose.rootOffsetY, legacy.rootOffsetY)
			assert.equal(pose.poseId, legacy.poseId)
		end
		assert.equal(
			BossPoseRules.resolveBossPose("Active", false, "Boss_AshWyvern", "   ").animClipName,
			"Boss_AshWyvern_Idle"
		)
		assert.equal(
			BossPoseRules.resolveBossPose("Recovery", false, "Boss_AshWyvern", "").animClipName,
			"Boss_AshWyvern_Idle"
		)
		-- Incapacitated phases ignore a stale pattern clip.
		assert.equal(
			BossPoseRules.resolveBossPose("Stunned", false, "Boss_AshWyvern", clip).animClipName,
			"Boss_AshWyvern_Stun_Loop"
		)
		assert.equal(
			BossPoseRules.resolveBossPose("Dead", false, "Boss_AshWyvern", clip).animClipName,
			"Boss_AshWyvern_Death"
		)
		assert.equal(
			BossPoseRules.resolveBossPose("Neutral", false, "Boss_AshWyvern", clip).animClipName,
			"Boss_AshWyvern_Idle"
		)
		assert.equal(
			BossPoseRules.resolveBossPose("Telegraph", false, "Boss_AshWyvern", "Boss_AshWyvern_Idle").animClipName,
			"Boss_AshWyvern_Idle"
		)
	end)

	t.test("validateClipRegistry reports missing and invalid ids without mutating inputs", function()
		local registry: { [string]: string } = {
			Clip_A = "rbxassetid://111",
			Clip_B = "rbxassetid://0",
			Clip_C = "",
			Clip_D = "42",
			Extra = "rbxassetid://7",
		}
		local required = { "Clip_A", "Clip_B", "Clip_C", "Clip_D", "Clip_E", "Clip_E", "Clip_A" }
		local result = AnimationContractRules.validateClipRegistry(registry, required)
		assert.falsy(result.valid)
		assert.deepEqual(result.missing, { "Clip_E" })
		assert.deepEqual(result.invalidIds, { "Clip_B", "Clip_C" })
		assert.deepEqual(registry, {
			Clip_A = "rbxassetid://111",
			Clip_B = "rbxassetid://0",
			Clip_C = "",
			Clip_D = "42",
			Extra = "rbxassetid://7",
		})
		assert.deepEqual(required, { "Clip_A", "Clip_B", "Clip_C", "Clip_D", "Clip_E", "Clip_E", "Clip_A" })

		local ok = AnimationContractRules.validateClipRegistry(registry, { "Clip_A", "Clip_D" })
		assert.truthy(ok.valid)
		assert.equal(#ok.missing, 0)
		assert.equal(#ok.invalidIds, 0)

		local empty = AnimationContractRules.validateClipRegistry({}, {})
		assert.truthy(empty.valid)

		local all = AnimationContractRules.validateClipRegistry({}, AnimationContractRules.defaultZone1Clips())
		assert.falsy(all.valid)
		assert.equal(#all.missing, 72)
	end)

	t.test("non-finite numbers never leak into marker stages", function()
		for _, text in ipairs({ tostring(NAN), tostring(HUGE), tostring(-HUGE) }) do
			local stage = (parse("ChargeFlash", text) :: any).stage
			assert.truthy(stage >= 1 and stage <= 3 and stage == math.floor(stage), text)
		end
	end)
end
