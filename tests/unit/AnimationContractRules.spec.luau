--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")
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
		assert.equal(#weaponRows, 33)
		for _, row in ipairs(weaponRows) do
			assert.truthy(manifest[row.AnimClipName], "weapon clip " .. row.AnimClipName)
		end
		local patternRows = readRows("BossPatternDataSheet.txt")
		local perMonster: { [string]: number } = {}
		for _, row in ipairs(patternRows) do
			perMonster[row.MonsterId] = (perMonster[row.MonsterId] or 0) + 1
		end
		assert.equal(perMonster["100"], 3)
		assert.equal(perMonster["101"], 5)
		assert.equal(perMonster["102"], 6)
		assert.equal(perMonster["103"], 5)
		assert.equal(perMonster["104"], 5)
		assert.equal(perMonster["105"], 5)
		assert.equal(perMonster["106"], 5)
		assert.equal(perMonster["107"], 5)
		assert.equal(perMonster["108"], 6)
		assert.equal(perMonster["109"], 6)
		assert.equal(perMonster["110"], 5)
		assert.equal(perMonster["111"], 6)
		assert.equal(perMonster["112"], 6)
		assert.equal(perMonster["113"], 6)
		assert.equal(perMonster["114"], 6)
		assert.equal(perMonster["115"], 6)
		for _, row in ipairs(patternRows) do
			assert.truthy(manifest[row.AnimClipName], "boss clip " .. row.AnimClipName)
		end
		for _, row in ipairs(readRows("MonsterDataSheet.txt")) do
			local pathPrefab = string.find(row.PrefabName, "/", 1, true) ~= nil
			if string.upper(row.IsBoss) ~= "TRUE" then
				if pathPrefab then
					local clipPrefix = string.gsub(row.PrefabName, "/", "_")
					local idleClips = AnimationContractRules.resolveMobClipCandidates(clipPrefix, "Idle", false, {
						idleAnimClip = row.IdleAnimClip,
					}, nil)
					local foundIdle = false
					for _, clip in ipairs(idleClips) do
						if manifest[clip] then
							foundIdle = true
							break
						end
					end
					assert.truthy(foundIdle, row.PrefabName)
				else
					for _, suffix in ipairs({ "_Idle", "_Walk", "_Attack_01", "_Death" }) do
						assert.truthy(manifest[row.PrefabName .. suffix], row.PrefabName .. suffix)
					end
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
			elseif pathPrefab then
				assert.truthy(manifest["Boss_AshWyvern_Idle"], row.PrefabName)
			else
				assert.truthy(manifest[row.PrefabName .. "_Idle"], row.PrefabName)
			end
		end
	end)

	t.test("manifest has 96 unique clips with the documented group sizes", function()
		local clips = AnimationContractRules.defaultZone1Clips()
		assert.equal(#clips, 96)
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
			"Player_Greatsword_Run",
			"Player_Greatsword_Idle",
			"Player_Staff_DummyAuto",
			"Boss_AshWyvern_HitFlinch",
			"Boss_AshWyvern_PartBreak",
			"Boss_AshWyvern_Death",
			"Boss_Pen_Idle",
			"Boss_Pen_Walk",
			"Boss_Gym_Idle_DumbbellCurl",
			"Boss_Gym_Idle_Squat",
			"Boss_Gym_Intro_Flex",
			"Boss_Gym_Defeat_FallBack",
		}) do
			assert.truthy(seen[clip], clip)
		end
		-- Callers may mutate the returned list without poisoning the next call.
		table.insert(clips, "Extra")
		assert.equal(#AnimationContractRules.defaultZone1Clips(), 96)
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

	t.test("dodge clips prefer weapon-specific clip and fall back to Player_Common_Dodge", function()
		for _, weapon in ipairs({ "Greatsword", "Hammer", "DualBlades", "Staff" }) do
			assert.deepEqual(AnimationContractRules.resolveDodgeClips(weapon), {
				"Player_" .. weapon .. "_Dodge_Forward",
				"Player_Common_Dodge",
			}, weapon)
		end
		for _, unknown in ipairs({ "", "Bow", "greatsword", "Hammer " }) do
			assert.deepEqual(AnimationContractRules.resolveDodgeClips(unknown), { "Player_Common_Dodge" }, unknown)
		end
		assert.deepEqual(AnimationContractRules.resolveDodgeClips(nil), { "Player_Common_Dodge" })
	end)

	t.test("weapon stance clips handle charging, drawn idle/run, and sheathed states", function()
		assert.deepEqual(AnimationContractRules.resolveWeaponStanceClips("Greatsword", false, false, false), {})
		assert.deepEqual(AnimationContractRules.resolveWeaponStanceClips("Greatsword", false, true, false), {})
		assert.deepEqual(AnimationContractRules.resolveWeaponStanceClips("Greatsword", true, false, false), {
			"Player_Greatsword_Idle",
			"Player_Common_Idle",
		})
		assert.deepEqual(AnimationContractRules.resolveWeaponStanceClips("Greatsword", true, true, false), {
			"Player_Greatsword_Run",
			"Player_Common_Run",
		})
		assert.deepEqual(AnimationContractRules.resolveWeaponStanceClips("Greatsword", true, false, true), {
			"Player_Greatsword_ChargeHold",
		})
		assert.deepEqual(AnimationContractRules.resolveWeaponStanceClips("Unknown", true, false, false), {
			"Player_Common_Idle",
		})
		assert.deepEqual(AnimationContractRules.resolveWeaponStanceClips("Unknown", true, false, true), {})
	end)

	t.test("Rojo ReplicatedStorage/Animations model files cover every Zone 1 clip without duplicates", function()
		local animDir = "src/ReplicatedStorage/Animations"
		local entries = fs.readDir(animDir)
		local found: { [string]: boolean } = {}
		local count = 0
		for _, fileName in ipairs(entries) do
			if string.sub(fileName, -11) == ".model.json" then
				local raw = fs.readFile(animDir .. "/" .. fileName) :: string
				local model = serde.decode("json", raw) :: any
				assert.equal(model.ClassName, "Folder", fileName)
				assert.truthy(type(model.Children) == "table", fileName)
				for _, child in ipairs(model.Children) do
					assert.equal(child.ClassName, "Animation", fileName .. ":" .. tostring(child.Name))
					assert.truthy(type(child.Name) == "string" and child.Name ~= "", fileName)
					assert.falsy(found[child.Name], "duplicate Rojo animation clip " .. child.Name)
					assert.truthy(
						type(child.Properties) == "table" and type(child.Properties.AnimationId) == "string",
						"missing AnimationId property on " .. child.Name
					)
					found[child.Name] = true
					count += 1
				end
			end
		end
		local expected = AnimationContractRules.defaultZone1Clips()
		assert.equal(count, #expected)
		for _, clip in ipairs(expected) do
			assert.truthy(found[clip], "missing Rojo animation clip " .. clip)
		end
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
		assert.equal(resolve("PartBreak", "Boss_AshWyvern_ClawSwipe_01", false, nil), "Boss_AshWyvern_PartBreak")
		assert.equal(resolve("Flinch", "Boss_AshWyvern_ClawSwipe_01", false, nil), "Boss_AshWyvern_HitFlinch")
		assert.equal(resolve("Approach", "Boss_AshWyvern_ClawSwipe_01", false, nil), "Boss_AshWyvern_Walk")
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

	t.test("shouldLoopClip distinguishes looping stances from one-shot combat clips", function()
		for _, loopClip in ipairs({
			"Player_Common_Idle",
			"Player_Common_Run",
			"Player_Common_Knockdown",
			"Player_CarryCage_Idle",
			"Player_CarryCage_Walk",
			"Player_Greatsword_ChargeHold",
			"Boss_AshWyvern_Stun_Loop",
			"Boss_AshWyvern_Knockdown_Loop",
			"Mob_R15_Idle",
			"Mob_R15_Move",
		}) do
			assert.equal(AnimationContractRules.shouldLoopClip(loopClip), true, loopClip)
		end
		for _, oneShot in ipairs({
			"Player_Greatsword_Attack_01",
			"Player_Greatsword_Charge_03",
			"Player_Greatsword_Tackle_01",
			"Player_Common_Dodge",
			"Player_Common_Hit",
			"Player_Common_Launch",
			"Player_Common_Getup",
			"Boss_AshWyvern_Death",
			"Mob_R15_Attack_Melee",
			"Mob_R15_Attack_Ranged",
			"",
		}) do
			assert.equal(AnimationContractRules.shouldLoopClip(oneShot), false, oneShot)
		end
		assert.equal(AnimationContractRules.shouldLoopClip(nil), false)
		assert.equal(AnimationContractRules.shouldLoopClip("Mob_R15_Move"), true)
	end)

	t.test("resolveMobClipCandidates honors overrides, attack mode, and fallback order", function()
		assert.deepEqual(AnimationContractRules.resolveMobClipCandidates("Mob_MossSlime", "Idle", false, nil, nil), {
			"Mob_MossSlime_Idle",
			"Mob_R15_Idle",
		})
		assert.deepEqual(
			AnimationContractRules.resolveMobClipCandidates("Mob_MossSlime", "Chase", true, {
				moveAnimClip = "Mob_R15_Move",
			}, nil),
			{ "Mob_R15_Move", "Mob_MossSlime_Walk" }
		)
		assert.deepEqual(
			AnimationContractRules.resolveMobClipCandidates("Mob_FangBoar", "Attack", false, {
				attackAnimClip = "Custom_Swing",
			}, "Melee"),
			{ "Custom_Swing", "Mob_FangBoar_Attack_01", "Mob_R15_Attack_Melee" }
		)
		assert.deepEqual(
			AnimationContractRules.resolveMobClipCandidates("Mob_CaveStalker", "Attack", false, nil, "Projectile"),
			{
				"Mob_CaveStalker_Attack_01",
				"Mob_R15_Attack_Ranged",
			}
		)
		assert.deepEqual(
			AnimationContractRules.resolveMobClipCandidates("Mob_CaveStalker", "Attack", false, {
				attackAnimClip = "Mob_R15_Attack_Throw",
			}, "Lob"),
			{
				"Mob_R15_Attack_Throw",
				"Mob_CaveStalker_Attack_01",
				"Mob_R15_Attack_Ranged",
			}
		)
		assert.deepEqual(
			AnimationContractRules.resolveMobClipCandidates("Mob_CaveStalker", "Attack", false, nil, "Lob"),
			{
				"Mob_CaveStalker_Attack_01",
				"Mob_R15_Attack_Ranged",
			}
		)
		assert.deepEqual(
			AnimationContractRules.resolveMobClipCandidates("Mob_MossSlime", "Idle", false, {
				idleAnimClip = "Mob_R15_Idle",
			}, nil),
			{ "Mob_R15_Idle", "Mob_MossSlime_Idle" }
		)
		assert.deepEqual(AnimationContractRules.resolveMobClipCandidates("Mob_MossSlime", "Dead", false, nil, nil), {
			"Mob_MossSlime_Death",
		})
		assert.deepEqual(AnimationContractRules.resolveMobClipCandidates("Mob_MossSlime", "Hit", true, nil, nil), {
			"Mob_MossSlime_Hit",
		})
		assert.deepEqual(AnimationContractRules.resolveMobClipCandidates("", "Walk", false, nil, nil), {
			"Mob_MossSlime_Walk",
			"Mob_R15_Move",
		})
		local unique = AnimationContractRules.resolveMobClipCandidates("Mob_MossSlime", "Attack", false, {
			attackAnimClip = "Mob_MossSlime_Attack_01",
		}, "Melee")
		assert.deepEqual(unique, { "Mob_MossSlime_Attack_01", "Mob_R15_Attack_Melee" })
	end)

	t.test("authored field attack markers match sheet HitTimingSec and duration", function()
		local slam = AnimationContractRules.fieldAttackMarkers("Slam")
		assert.truthy(slam ~= nil)
		assert.equal((slam :: any).clipName, "Mob_R15_Attack_Slam")
		assert.equal((slam :: any).hitStartSec, 0.46)
		assert.equal((slam :: any).durationSec, 0.90)
		local throw = AnimationContractRules.fieldAttackMarkers("Throw")
		assert.equal((throw :: any).hitStartSec, 0.60)
		assert.equal((throw :: any).durationSec, 1.10)
		local shoot = AnimationContractRules.fieldAttackMarkers("Shoot")
		assert.equal((shoot :: any).hitStartSec, 0.40)
		assert.equal((shoot :: any).durationSec, 0.95)
		local thrust = AnimationContractRules.fieldAttackMarkers("Thrust")
		assert.equal((thrust :: any).hitStartSec, 0.43)
		assert.equal((thrust :: any).durationSec, 0.84)
		local charge = AnimationContractRules.fieldAttackMarkers("Charge")
		assert.equal((charge :: any).hitStartSec, 0.60)
		assert.equal((charge :: any).durationSec, 1.24)
		assert.equal(AnimationContractRules.fieldAttackMarkers("Missing"), nil)
		assert.equal(AnimationContractRules.fieldAttackMarkers(""), nil)
	end)

	t.test("computePlaybackSpeed scales track length to target duration and clamps bounds", function()
		assert.near(AnimationContractRules.computePlaybackSpeed(1.0, 1.2, 1.0), 1.0 / 1.2, 0.0001)
		assert.near(AnimationContractRules.computePlaybackSpeed(1.0, 0.72, 1.25), (1.0 / 0.72) * 1.25, 0.0001)
		assert.equal(AnimationContractRules.computePlaybackSpeed(0, 0.72, 1.2), 1.2)
		assert.equal(AnimationContractRules.computePlaybackSpeed(1.0, nil, 1.5), 1.5)
		assert.equal(AnimationContractRules.computePlaybackSpeed(1.0, 0.05, 2.0), 4.0)
		assert.near(AnimationContractRules.computePlaybackSpeed(1.0, 0.42, 2.0, 6.0), (1.0 / 0.42) * 2.0, 0.0001)
		assert.equal(AnimationContractRules.computePlaybackSpeed(1.0, 0.05, 2.0, 6.0), 6.0)
		assert.equal(AnimationContractRules.computePlaybackSpeed(0.1, 5.0, 0.5), 0.25)
		assert.equal(AnimationContractRules.computePlaybackSpeed(NAN, 1.0, NAN), 1.0)
		assert.equal(AnimationContractRules.computePlaybackSpeed(1.0, -2.0, 0), 1.0)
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
		assert.equal(#all.missing, 96)
	end)

	t.test("non-finite numbers never leak into marker stages", function()
		for _, text in ipairs({ tostring(NAN), tostring(HUGE), tostring(-HUGE) }) do
			local stage = (parse("ChargeFlash", text) :: any).stage
			assert.truthy(stage >= 1 and stage <= 3 and stage == math.floor(stage), text)
		end
	end)

	t.test("MHW attack speed curve slows windup, accelerates cleave, and weights recovery for heavy weapons", function()
		local gsWindup = AnimationContractRules.computeAttackSpeedCurveMult("Greatsword", 0.1, 0.34, 0.54, 1.02)
		local gsCleave = AnimationContractRules.computeAttackSpeedCurveMult("Greatsword", 0.42, 0.34, 0.54, 1.02)
		local gsRecov = AnimationContractRules.computeAttackSpeedCurveMult("Greatsword", 0.8, 0.34, 0.54, 1.02)
		assert.truthy(gsWindup < 1)
		assert.truthy(gsCleave > 1.2)
		assert.truthy(gsRecov < 1)

		local hmCleave = AnimationContractRules.computeAttackSpeedCurveMult("Hammer", 0.3, 0.22, 0.38, 0.68)
		assert.truthy(hmCleave > 1.1)

		assert.equal(AnimationContractRules.computeAttackSpeedCurveMult("DualBlades", 0.2, 0.12, 0.24, 0.42), 1)
		assert.equal(AnimationContractRules.computeAttackSpeedCurveMult("Staff", 0.2, 0.18, 0.30, 0.54), 1)
		assert.equal(AnimationContractRules.computeAttackSpeedCurveMult("Greatsword", NAN, 0.34, 0.54, 1.02), 1)
		assert.equal(AnimationContractRules.computeAttackSpeedCurveMult("Greatsword", 0.2, 0.54, 0.34, 1.02), 1)
	end)

	t.test("resolvePenCompanionClips prefers upright boss clips and keeps field order", function()
		local function contains(clips: { string }, name: string): boolean
			for _, clip in clips do
				if clip == name then
					return true
				end
			end
			return false
		end
		local walking = AnimationContractRules.resolvePenCompanionClips("Stage1/Boss", true, true)
		local standing = AnimationContractRules.resolvePenCompanionClips("Stage1/Boss", true, false)
		assert.deepEqual(walking, { "Boss_Pen_Walk", "Mob_R15_Move" })
		assert.deepEqual(standing, { "Boss_Pen_Idle", "Mob_R15_Idle" })
		assert.falsy(contains(walking, "Boss_AshWyvern_Walk"))
		assert.falsy(contains(standing, "Boss_AshWyvern_Idle"))
		assert.deepEqual(AnimationContractRules.resolvePenCompanionClips("Boss_FrostWyrm", true, true), {
			"Boss_Pen_Walk",
			"Mob_R15_Move",
		})
		assert.deepEqual(AnimationContractRules.resolvePenCompanionClips("Boss_FrostWyrm", true, false), {
			"Boss_Pen_Idle",
			"Mob_R15_Idle",
		})
		assert.deepEqual(AnimationContractRules.resolvePenCompanionClips("Mob_MossSlime", false, true), {
			"Mob_MossSlime_Walk",
			"Mob_R15_Move",
		})
		assert.deepEqual(AnimationContractRules.resolvePenCompanionClips("Mob_MossSlime", false, false), {
			"Mob_MossSlime_Idle",
			"Mob_R15_Idle",
		})
	end)
end
