--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local BossNeutralComboRules = require("../../src/ReplicatedStorage/Shared/Rules/BossNeutralComboRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local NAN = 0 / 0
local INF = math.huge

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadTables()
	return {
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
		mobWeapons = readRows("MobWeaponDataSheet.txt"),
	}
end

local function alwaysContinue(): number
	return 0
end

local function neverContinue(): number
	return 0.999
end

local function comboCtx(overrides: { [string]: any }?): any
	local ctx = {
		monsterId = 102,
		distance = 12,
		minComboCount = 2,
		maxComboCount = 2,
		comboContinueChance = 0,
		arenaHasSpace = true,
		bossCanAct = true,
		targetPresent = true,
		atSafeExchangeBoundary = true,
	}
	if overrides ~= nil then
		for key, value in overrides do
			ctx[key] = value
		end
	end
	return ctx
end

return function(t: any)
	local assert = t.assert

	t.test("registers the four pilot combo definitions with explicit neutral steps", function()
		local n17 = BossNeutralComboRules.getDefinition("N17")
		local n18 = BossNeutralComboRules.getDefinition("N18")
		local n16 = BossNeutralComboRules.getDefinition("N16")
		local n20 = BossNeutralComboRules.getDefinition("N20")
		assert.truthy(n17 ~= nil and n18 ~= nil and n16 ~= nil and n20 ~= nil)

		assert.equal((n17 :: any).code, "N17")
		assert.deepEqual((n17 :: any).steps, { "N01", "N08" })
		assert.equal((n17 :: any).allowedMonsterIds[102], true)
		assert.equal(#(n17 :: any).steps, 2, "N01 internal punches are not combo steps")

		assert.equal((n18 :: any).code, "N18")
		assert.deepEqual((n18 :: any).steps, { "N06", "N06" })
		assert.equal((n18 :: any).allowedMonsterIds[107], true)

		assert.equal((n16 :: any).code, "N16")
		assert.deepEqual((n16 :: any).steps, { "N10", "N06" })
		assert.equal((n16 :: any).allowedMonsterIds[110], true)

		assert.equal((n20 :: any).code, "N20")
		assert.deepEqual((n20 :: any).steps, { "N01", "N08", "N06" })
		assert.equal((n20 :: any).allowedMonsterIds[115], true)
		assert.equal((n20 :: any).forbidAfterPatternCodes.P044_Hyper, true)

		assert.equal(BossNeutralComboRules.getDefinition("N01"), nil)
		assert.equal(BossNeutralComboRules.getDefinition("P044_Hyper"), nil)
		assert.deepEqual((BossNeutralComboRules.getDefinition("N11") :: any).steps, { "N02", "N03" })

		for _, definition in { n16, n17, n18, n20 } do
			for _, step in (definition :: any).steps do
				assert.truthy(BossNeutralComboRules.getDefinition(step) == nil, "combo steps never nest " .. step)
				assert.truthy(step ~= "P044_Hyper", "P044_Hyper dashes are not combo steps")
			end
		end
	end)

	t.test("MonsterDataSheet combo columns default safely and loader clamps min/max/chance", function()
		local tables = loadTables()
		assert.truthy(#tables.monsters > 0)
		local pilotSheet: { [string]: { min: string, max: string, chance: string, rec: string } } = {
			["101"] = { min = "1", max = "2", chance = "0.4", rec = "" },
			["102"] = { min = "1", max = "2", chance = "0.45", rec = "" },
			["104"] = { min = "1", max = "2", chance = "0.4", rec = "" },
			["106"] = { min = "1", max = "2", chance = "0.4", rec = "" },
			["107"] = { min = "1", max = "2", chance = "0.4", rec = "" },
			["109"] = { min = "1", max = "2", chance = "0.45", rec = "" },
			["110"] = { min = "1", max = "2", chance = "0.45", rec = "" },
			["111"] = { min = "1", max = "2", chance = "0.4", rec = "" },
			["113"] = { min = "1", max = "2", chance = "0.4", rec = "" },
			["114"] = { min = "1", max = "2", chance = "0.4", rec = "" },
			["115"] = { min = "1", max = "3", chance = "0.5", rec = "2.4" },
		}
		for _, row in tables.monsters do
			local want = pilotSheet[row.Id]
			if want ~= nil then
				assert.equal(row.MinComboCount, want.min, "MinComboCount pilot " .. tostring(row.Id))
				assert.equal(row.MaxComboCount, want.max, "MaxComboCount pilot " .. tostring(row.Id))
				assert.equal(row.ComboContinueChance, want.chance, "ComboContinueChance pilot " .. tostring(row.Id))
				assert.equal(row.ComboRecoverySec, want.rec, "ComboRecoverySec pilot " .. tostring(row.Id))
			else
				assert.equal(row.MinComboCount, "1", "MinComboCount default " .. tostring(row.Id))
				assert.equal(row.MaxComboCount, "1", "MaxComboCount default " .. tostring(row.Id))
				assert.equal(row.ComboContinueChance, "0", "ComboContinueChance default " .. tostring(row.Id))
				assert.equal(row.ComboRecoverySec, "", "ComboRecoverySec blank " .. tostring(row.Id))
			end
		end

		local loaded = DungeonTableLoader.build(tables)
		local pilotLoaded: { [number]: { min: number, max: number, chance: number, rec: number? } } = {
			[101] = { min = 1, max = 2, chance = 0.4, rec = nil },
			[102] = { min = 1, max = 2, chance = 0.45, rec = nil },
			[104] = { min = 1, max = 2, chance = 0.4, rec = nil },
			[106] = { min = 1, max = 2, chance = 0.4, rec = nil },
			[107] = { min = 1, max = 2, chance = 0.4, rec = nil },
			[109] = { min = 1, max = 2, chance = 0.45, rec = nil },
			[110] = { min = 1, max = 2, chance = 0.45, rec = nil },
			[111] = { min = 1, max = 2, chance = 0.4, rec = nil },
			[113] = { min = 1, max = 2, chance = 0.4, rec = nil },
			[114] = { min = 1, max = 2, chance = 0.4, rec = nil },
			[115] = { min = 1, max = 3, chance = 0.5, rec = 2.4 },
		}
		for id, monster in loaded.monstersById do
			local want = pilotLoaded[id]
			if want ~= nil then
				assert.equal(monster.minComboCount, want.min, "loaded pilot min " .. tostring(id))
				assert.equal(monster.maxComboCount, want.max, "loaded pilot max " .. tostring(id))
				assert.near(monster.comboContinueChance, want.chance, 1e-9, "loaded pilot chance " .. tostring(id))
				if want.rec ~= nil then
					assert.near(monster.comboRecoverySec :: number, want.rec, 1e-9, "loaded pilot rec " .. tostring(id))
				else
					assert.equal(monster.comboRecoverySec, nil, "loaded pilot rec blank " .. tostring(id))
				end
			else
				assert.equal(monster.minComboCount, 1, "loaded min " .. tostring(id))
				assert.equal(monster.maxComboCount, 1, "loaded max " .. tostring(id))
				assert.equal(monster.comboContinueChance, 0, "loaded chance " .. tostring(id))
				assert.equal(monster.comboRecoverySec, nil, "loaded recovery blank " .. tostring(id))
			end
		end

		local function parseMutated(fields: { [string]: string })
			local mutated = table.clone(tables.monsters[1])
			for key, value in fields do
				mutated[key] = value
			end
			local parsed = DungeonTableLoader.build({
				consts = tables.consts,
				dungeons = tables.dungeons,
				monsters = { mutated },
				bossParts = tables.bossParts,
				bossPatterns = tables.bossPatterns,
				mobWeapons = tables.mobWeapons,
			})
			return parsed.monstersById[tonumber(mutated.Id) :: number]
		end

		local zero = parseMutated({
			MinComboCount = "0",
			MaxComboCount = "0",
			ComboContinueChance = "0",
			ComboRecoverySec = "0",
		})
		assert.equal(zero.minComboCount, 1)
		assert.equal(zero.maxComboCount, 1)
		assert.equal(zero.comboContinueChance, 0)
		assert.equal(zero.comboRecoverySec, nil)

		local half = parseMutated({
			MinComboCount = "2",
			MaxComboCount = "3",
			ComboContinueChance = "0.5",
			ComboRecoverySec = "1.8",
		})
		assert.equal(half.minComboCount, 2)
		assert.equal(half.maxComboCount, 3)
		assert.near(half.comboContinueChance, 0.5, 1e-9)
		assert.near(half.comboRecoverySec :: number, 1.8, 1e-9)

		local one = parseMutated({
			MinComboCount = "1",
			MaxComboCount = "1",
			ComboContinueChance = "1",
			ComboRecoverySec = "2.5",
		})
		assert.equal(one.minComboCount, 1)
		assert.equal(one.maxComboCount, 1)
		assert.equal(one.comboContinueChance, 1)
		assert.near(one.comboRecoverySec :: number, 2.5, 1e-9)

		local invalid = parseMutated({
			MinComboCount = "NaN",
			MaxComboCount = "Inf",
			ComboContinueChance = "NaN",
			ComboRecoverySec = "Inf",
		})
		assert.equal(invalid.minComboCount, 1)
		assert.equal(invalid.maxComboCount, 1)
		assert.equal(invalid.comboContinueChance, 0)
		assert.equal(invalid.comboRecoverySec, nil)

		local clamped = parseMutated({
			MinComboCount = "3",
			MaxComboCount = "1",
			ComboContinueChance = "1.7",
			ComboRecoverySec = "-4",
		})
		assert.equal(clamped.minComboCount, 3)
		assert.equal(clamped.maxComboCount, 3)
		assert.equal(clamped.comboContinueChance, 1)
		assert.equal(clamped.comboRecoverySec, nil)

		local lowChance = parseMutated({
			ComboContinueChance = "-0.4",
		})
		assert.equal(lowChance.comboContinueChance, 0)

		local infChance = parseMutated({
			ComboContinueChance = "Inf",
		})
		assert.equal(infChance.comboContinueChance, 0)
	end)

	t.test("selects pilot combos and honors min/max/chance boundaries", function()
		local n17 = BossNeutralComboRules.selectPilotCombo(comboCtx(), alwaysContinue)
		assert.truthy(n17 ~= nil)
		assert.equal((n17 :: any).comboCode, "N17")
		assert.deepEqual((n17 :: any).steps, { "N01", "N08" })

		local n18 = BossNeutralComboRules.selectPilotCombo(comboCtx({ monsterId = 107 }), alwaysContinue)
		assert.equal((n18 :: any).comboCode, "N18")
		assert.deepEqual((n18 :: any).steps, { "N06", "N06" })

		local n16 = BossNeutralComboRules.selectPilotCombo(comboCtx({ monsterId = 110, distance = 16 }), alwaysContinue)
		assert.equal((n16 :: any).comboCode, "N16")
		assert.deepEqual((n16 :: any).steps, { "N10", "N06" })

		local n20 = BossNeutralComboRules.selectPilotCombo(
			comboCtx({ monsterId = 115, minComboCount = 3, maxComboCount = 3 }),
			alwaysContinue
		)
		assert.equal((n20 :: any).comboCode, "N20")
		assert.deepEqual((n20 :: any).steps, { "N01", "N08", "N06" })

		assert.equal(
			BossNeutralComboRules.selectPilotCombo(comboCtx({ minComboCount = 1, maxComboCount = 1 }), alwaysContinue),
			nil
		)
		assert.equal(
			BossNeutralComboRules.selectPilotCombo(comboCtx({ minComboCount = 0, maxComboCount = 0 }), alwaysContinue),
			nil
		)
		assert.equal(
			BossNeutralComboRules.selectPilotCombo(
				comboCtx({ minComboCount = NAN, maxComboCount = INF, comboContinueChance = NAN }),
				alwaysContinue
			),
			nil
		)

		local chanceZero = BossNeutralComboRules.selectPilotCombo(
			comboCtx({ minComboCount = 1, maxComboCount = 2, comboContinueChance = 0 }),
			alwaysContinue
		)
		assert.equal(chanceZero, nil, "chance 0 stops at minComboCount 1")

		local chanceOne = BossNeutralComboRules.selectPilotCombo(
			comboCtx({ minComboCount = 1, maxComboCount = 2, comboContinueChance = 1 }),
			neverContinue
		)
		assert.truthy(chanceOne ~= nil)
		assert.deepEqual((chanceOne :: any).steps, { "N01", "N08" })

		local chanceHalfStop = BossNeutralComboRules.selectPilotCombo(
			comboCtx({ minComboCount = 1, maxComboCount = 2, comboContinueChance = 0.5 }),
			function()
				return 0.5
			end
		)
		assert.equal(chanceHalfStop, nil)

		local chanceHalfGo = BossNeutralComboRules.selectPilotCombo(
			comboCtx({ minComboCount = 1, maxComboCount = 2, comboContinueChance = 0.5 }),
			function()
				return 0.49
			end
		)
		assert.truthy(chanceHalfGo ~= nil)

		local n20Partial = BossNeutralComboRules.selectPilotCombo(
			comboCtx({ monsterId = 115, minComboCount = 2, maxComboCount = 2, comboContinueChance = 1 }),
			alwaysContinue
		)
		assert.deepEqual((n20Partial :: any).steps, { "N01", "N08" })
	end)

	t.test("filters by distance, cooldown, tail, arena, boss state, and N20 P044_Hyper exclusion", function()
		assert.equal(BossNeutralComboRules.selectPilotCombo(comboCtx({ distance = 40 }), alwaysContinue), nil)
		assert.equal(
			BossNeutralComboRules.selectPilotCombo(
				comboCtx({ cooldownReadyByCode = { N01 = false, N08 = true } }),
				alwaysContinue
			),
			nil
		)
		assert.equal(BossNeutralComboRules.selectPilotCombo(comboCtx({ arenaHasSpace = false }), alwaysContinue), nil)
		assert.equal(BossNeutralComboRules.selectPilotCombo(comboCtx({ bossCanAct = false }), alwaysContinue), nil)
		assert.equal(BossNeutralComboRules.selectPilotCombo(comboCtx({ targetPresent = false }), alwaysContinue), nil)
		assert.equal(
			BossNeutralComboRules.selectPilotCombo(comboCtx({ inExhaustedOrRecovery = true }), alwaysContinue),
			nil
		)
		assert.equal(
			BossNeutralComboRules.selectPilotCombo(
				comboCtx({ monsterId = 115, minComboCount = 3, maxComboCount = 3, lastPatternCode = "P044_Hyper" }),
				alwaysContinue
			),
			nil
		)
		assert.truthy(
			BossNeutralComboRules.selectPilotCombo(
				comboCtx({ monsterId = 115, minComboCount = 3, maxComboCount = 3, lastPatternCode = "N06" }),
				alwaysContinue
			) ~= nil
		)
		local n13 = BossNeutralComboRules.selectPilotCombo(comboCtx({ monsterId = 101 }), alwaysContinue)
		assert.equal((n13 :: any).comboCode, "N13")
	end)

	t.test("does not start a combo over pending signatures or comedy gimmicks at a safe boundary", function()
		assert.equal(BossNeutralComboRules.selectPilotCombo(comboCtx({ pendingSignature = true }), alwaysContinue), nil)
		assert.equal(
			BossNeutralComboRules.selectPilotCombo(comboCtx({ pendingComedyGimmick = true }), alwaysContinue),
			nil
		)
		local selected = BossNeutralComboRules.selectPilotCombo(
			comboCtx({ pendingSignature = false, pendingComedyGimmick = false }),
			alwaysContinue
		)
		assert.truthy(selected ~= nil)
	end)

	t.test("cancels remaining steps for every ComboCancelReason and never continues after exhaustion", function()
		local reasons = {
			"WallCrash",
			"TailBrokenMissingStep",
			"BossCC",
			"TargetLost",
			"EncounterEnded",
			"SignatureOrGimmickPriority",
		}
		for _, reason in reasons do
			assert.truthy(
				BossNeutralComboRules.shouldCancelRemainingSteps(reason :: any, false),
				reason .. " cancels remaining steps"
			)
			assert.truthy(
				BossNeutralComboRules.shouldCancelRemainingSteps(reason :: any, true),
				reason .. " cannot continue after exhaustion"
			)
		end
		assert.equal(
			BossNeutralComboRules.selectPilotCombo(comboCtx({ inExhaustedOrRecovery = true }), alwaysContinue),
			nil,
			"exhausted/groggy/punish pose is never cancelled into a follow-up"
		)
	end)

	t.test("computeComboRecoverySec never shrinks guaranteed recovery", function()
		assert.equal(BossNeutralComboRules.computeComboRecoverySec(1.4, 1.1, nil), 1.4)
		assert.equal(BossNeutralComboRules.computeComboRecoverySec(1.4, 1.8, nil), 1.8)
		assert.equal(BossNeutralComboRules.computeComboRecoverySec(1.4, 1.1, 2.5), 2.5)
		assert.equal(BossNeutralComboRules.computeComboRecoverySec(2.5, 1.2, 1.4), 2.5)
		assert.equal(BossNeutralComboRules.computeComboRecoverySec(1.4, 1.1, 0), 1.4)
		assert.equal(BossNeutralComboRules.computeComboRecoverySec(1.4, 1.1, NAN), 1.4)
		assert.equal(BossNeutralComboRules.computeComboRecoverySec(1.4, 1.1, INF), 1.4)

		local planned = BossNeutralComboRules.selectPilotCombo(
			comboCtx({
				lastStepGuaranteedSec = 1.4,
				lastStepScaledSec = 1.1,
				comboRecoverySec = 0.8,
			}),
			alwaysContinue
		)
		assert.equal((planned :: any).exhaustionRecoverySec, 1.4)
	end)
end
