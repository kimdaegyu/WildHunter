--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local PrefabContractRules = require("../../src/ReplicatedStorage/Shared/Rules/PrefabContractRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local NAN = 0 / 0
local HUGE = math.huge

local function readRows(fileName: string): { { [string]: string } }
	return CsvParser.parseRows(fs.readFile(TABLE_ROOT .. fileName) :: string)
end

local function manifestIndex(): { [string]: PrefabContractRules.ManifestEntry }
	local index: { [string]: PrefabContractRules.ManifestEntry } = {}
	for _, entry in ipairs(PrefabContractRules.defaultZone1Manifest()) do
		index[entry.prefabName] = entry
	end
	return index
end

local function attachments(names: { string }): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, name in ipairs(names) do
		set[name] = true
	end
	return set
end

local function part(name: string, overrides: { [string]: any }?): PrefabContractRules.PartSnapshot
	local result: any = {
		name = name,
		canCollide = false,
		canQuery = false,
	}
	if overrides ~= nil then
		for key, value in pairs(overrides) do
			result[key] = value
		end
	end
	return result
end

local function snapshot(
	prefabName: string,
	primary: string?,
	attachmentList: { string },
	parts: { PrefabContractRules.PartSnapshot }
): PrefabContractRules.PrefabSnapshot
	return {
		prefabName = prefabName,
		hasPrimaryPart = primary ~= nil,
		primaryPartName = primary,
		attachmentNames = attachments(attachmentList),
		parts = parts,
	}
end

local function bossSnapshot(bossParts: { PrefabContractRules.PartSnapshot }): PrefabContractRules.PrefabSnapshot
	local parts = { part("HumanoidRootPart", { canCollide = true }) }
	for _, bossPart in ipairs(bossParts) do
		table.insert(parts, bossPart)
	end
	return snapshot("Boss_AshWyvern", "HumanoidRootPart", { "VFX_Origin", "UI_Overhead" }, parts)
end

local function validBossParts(): { PrefabContractRules.PartSnapshot }
	return {
		part("Head", { hitZone = "Weak", hitZoneMult = 1.5, canQuery = true }),
		part("Wing", {
			hitZone = "Armored",
			hitZoneMult = 0.6,
			breakPartId = "Wing",
			breakThresholdRatio = 0.25,
			canQuery = true,
		}),
	}
end

return function(t: any)
	local assert = t.assert

	t.test("manifest lists 124 unique Stage1-15 + Tutorial prefabs with matching categories", function()
		local manifest = PrefabContractRules.expectedManifest()
		assert.equal(#manifest, 124)
		local seen: { [string]: boolean } = {}
		local counts: { [string]: number } = {}
		for _, entry in ipairs(manifest) do
			assert.falsy(seen[entry.prefabName], "duplicate " .. entry.prefabName)
			seen[entry.prefabName] = true
			counts[entry.category] = (counts[entry.category] or 0) + 1
			assert.equal(PrefabContractRules.inferCategory(entry.prefabName), entry.category, entry.prefabName)
			assert.equal(entry.clientVisible, PrefabContractRules.shouldMirrorToClient(entry.category))
		end
		assert.deepEqual(counts, {
			Weapon = 4,
			MobWeapon = 6,
			TrainingDummy = 30,
			PenFence = 15,
			CaptureCage = 5,
			FieldMob = 45,
			Boss = 16,
			Landmark = 3,
		})
	end)

	t.test("data sheets only reference manifest prefabs with the expected category", function()
		local index = manifestIndex()
		local function expect(prefabName: string, category: PrefabContractRules.PrefabCategory, source: string)
			local entry = index[prefabName]
			assert.truthy(entry ~= nil, source .. " references unknown prefab " .. prefabName)
			assert.equal(entry.category, category, source .. ":" .. prefabName)
		end
		for _, row in ipairs(readRows("WeaponDataSheet.txt")) do
			local weaponPath = PrefabContractRules.resolveWeaponPrefabPath(row.WeaponType, row.ModelAssetId)
			expect(weaponPath, "Weapon", "WeaponDataSheet")
			assert.equal(PrefabContractRules.resolveWeaponPrefabName(row.WeaponType, nil), row.ModelAssetId)
		end
		for _, row in ipairs(readRows("MonsterDataSheet.txt")) do
			expect(
				row.PrefabName,
				if string.upper(row.IsBoss) == "TRUE" then "Boss" else "FieldMob",
				"MonsterDataSheet"
			)
		end
		for _, row in ipairs(readRows("MobWeaponDataSheet.txt")) do
			local weaponPath = PrefabContractRules.resolveCombatPrefabPath("MobWeapon", row.PrefabName, false)
			expect(weaponPath, "MobWeapon", "MobWeaponDataSheet")
		end
		local penRows = 0
		for _, row in ipairs(readRows("FacilityUpgradeDataSheet.txt")) do
			if row.FacilityType == "Pen" then
				penRows += 1
				local level = math.floor(tonumber(row.Level) :: number)
				expect(row.PenPrefabName, "PenFence", "FacilityUpgradeDataSheet")
				local resolvedLevel = math.clamp(level, 1, 15)
				assert.equal(
					PrefabContractRules.resolvePenFencePrefabName(resolvedLevel, nil),
					"PenFence_Lv" .. tostring(resolvedLevel)
				)
				assert.equal(row.PenPrefabName, "PenFence_Lv" .. tostring(level))
			end
		end
		assert.truthy(penRows > 0)
	end)

	t.test("weapon prefab names honor explicit ids and fall back deterministically", function()
		assert.equal(PrefabContractRules.resolveWeaponPrefabName("Hammer", nil), "Weapon_Hammer_01")
		assert.equal(PrefabContractRules.resolveWeaponPrefabName("Staff", ""), "Weapon_Staff_01")
		assert.equal(PrefabContractRules.resolveWeaponPrefabName("DualBlades", "   "), "Weapon_DualBlades_01")
		assert.equal(PrefabContractRules.resolveWeaponPrefabName("Hammer", "  Weapon_Custom  "), "Weapon_Custom")
		assert.equal(PrefabContractRules.resolveWeaponPrefabName("Unknown", nil), "Weapon_Greatsword_01")
	end)

	t.test("dummy levels map 1:1 through 30 and invalid levels fall back", function()
		local manifest = PrefabContractRules.expectedManifest()
		local present: { [string]: boolean } = {}
		for _, entry in ipairs(manifest) do
			if entry.category == "TrainingDummy" then
				present[entry.prefabName] = true
			end
		end
		assert.falsy(present["TrainingDummy_Lv31"])
		for level = 1, 30 do
			local name = "TrainingDummy_Lv" .. tostring(level)
			assert.truthy(present[name], name)
			assert.equal(PrefabContractRules.resolveDummyPrefabName(level), name)
		end
		local cases: { { number | any } } = {
			{ 1, "TrainingDummy_Lv1" },
			{ 2, "TrainingDummy_Lv2" },
			{ 5, "TrainingDummy_Lv5" },
			{ 10, "TrainingDummy_Lv10" },
			{ 15, "TrainingDummy_Lv15" },
			{ 15.9, "TrainingDummy_Lv15" },
			{ 16, "TrainingDummy_Lv16" },
			{ 30, "TrainingDummy_Lv30" },
			{ 30.9, "TrainingDummy_Lv30" },
			{ 99, "TrainingDummy_Lv30" },
			{ 999, "TrainingDummy_Lv30" },
			{ HUGE, "TrainingDummy_Lv1" },
			{ -HUGE, "TrainingDummy_Lv1" },
			{ NAN, "TrainingDummy_Lv1" },
			{ 0, "TrainingDummy_Lv1" },
			{ -5, "TrainingDummy_Lv1" },
		}
		for _, case in ipairs(cases) do
			assert.equal(PrefabContractRules.resolveDummyPrefabName(case[1] :: number), case[2], tostring(case[1]))
		end
	end)

	t.test("pen fence names map 1:1 through 15 unless an explicit name is given", function()
		for level = 1, 15 do
			assert.equal(PrefabContractRules.resolvePenFencePrefabName(level, nil), "PenFence_Lv" .. tostring(level))
		end
		assert.equal(PrefabContractRules.resolvePenFencePrefabName(6, nil), "PenFence_Lv6")
		assert.equal(PrefabContractRules.resolvePenFencePrefabName(15.9, nil), "PenFence_Lv15")
		assert.equal(PrefabContractRules.resolvePenFencePrefabName(999, nil), "PenFence_Lv15")
		assert.equal(PrefabContractRules.resolvePenFencePrefabName(NAN, nil), "PenFence_Lv1")
		assert.equal(PrefabContractRules.resolvePenFencePrefabName(-5, ""), "PenFence_Lv1")
		assert.equal(PrefabContractRules.resolvePenFencePrefabName(9, "   "), "PenFence_Lv9")
		assert.equal(PrefabContractRules.resolvePenFencePrefabName(9, " PenFence_Lv2 "), "PenFence_Lv2")
	end)

	t.test("cage names clamp grade to 1..5", function()
		assert.equal(PrefabContractRules.resolveCagePrefabName(0), "CaptureCage_G1")
		assert.equal(PrefabContractRules.resolveCagePrefabName(-5), "CaptureCage_G1")
		assert.equal(PrefabContractRules.resolveCagePrefabName(NAN), "CaptureCage_G1")
		assert.equal(PrefabContractRules.resolveCagePrefabName(HUGE), "CaptureCage_G1")
		assert.equal(PrefabContractRules.resolveCagePrefabName(3), "CaptureCage_G3")
		assert.equal(PrefabContractRules.resolveCagePrefabName(3.9), "CaptureCage_G3")
		assert.equal(PrefabContractRules.resolveCagePrefabName(999), "CaptureCage_G5")
	end)

	t.test("client mirror policy and category inference", function()
		for _, category in ipairs({ "FieldMob", "CaptureCage", "Weapon", "MobWeapon", "Boss" }) do
			assert.truthy(PrefabContractRules.shouldMirrorToClient(category :: any), category)
		end
		for _, category in ipairs({ "PenFence", "TrainingDummy", "Landmark", "PlayerPlot" }) do
			assert.falsy(PrefabContractRules.shouldMirrorToClient(category :: any), category)
		end
		assert.equal(PrefabContractRules.inferCategory("PlayerPlotTemplate"), "PlayerPlot")
		assert.equal(PrefabContractRules.inferCategory("Prop_Anything"), "Landmark")
		assert.equal(PrefabContractRules.inferCategory("MobWeapon_Sword1"), "MobWeapon")
		assert.equal(PrefabContractRules.inferCategory("Mob_MossSlime"), "FieldMob")
		assert.equal(PrefabContractRules.inferCategory("SomethingElse"), nil)
		assert.equal(PrefabContractRules.inferCategory(""), nil)
		assert.equal(PrefabContractRules.inferCategory("Stage1/Boss"), "Boss")
		assert.equal(PrefabContractRules.inferCategory("Stage1/Normal1"), "FieldMob")
		assert.equal(PrefabContractRules.inferCategory("Stage15/Normal3"), "FieldMob")
		assert.equal(PrefabContractRules.inferCategory("UserWeapon/Weapon_Greatsword_01"), "Weapon")
		assert.equal(PrefabContractRules.inferCategory("MonsterWeapon/Sword1"), "MobWeapon")
	end)

	t.test("official folder path resolvers and Stage Normal fallbacks", function()
		assert.equal(
			PrefabContractRules.resolveWeaponPrefabPath("Greatsword", "Weapon_Greatsword_01"),
			"UserWeapon/Weapon_Greatsword_01"
		)
		assert.equal(
			PrefabContractRules.resolveWeaponPrefabPath("Greatsword", "UserWeapon/Weapon_Greatsword_01"),
			"UserWeapon/Weapon_Greatsword_01"
		)
		local mobPath, mobUsed = PrefabContractRules.resolveCombatPrefabPath("MobWeapon", "Sword1", false)
		assert.equal(mobPath, "MonsterWeapon/Sword1")
		assert.equal(mobUsed, false)
		local prefixed, prefixedUsed =
			PrefabContractRules.resolveCombatPrefabPath("MobWeapon", "MonsterWeapon/Sword1", false)
		assert.equal(prefixed, "MonsterWeapon/Sword1")
		assert.equal(prefixedUsed, false)
		local bossPath, bossUsed = PrefabContractRules.resolveCombatPrefabPath("Boss", "Stage1/Boss", false)
		assert.equal(bossPath, "Stage1/Boss")
		assert.equal(bossUsed, false)
		assert.equal(PrefabContractRules.resolveStageFallbackPath("Stage1/Normal2"), "Stage1/Normal1")
		assert.equal(PrefabContractRules.resolveStageFallbackPath("Stage1/Normal1"), nil)
		assert.equal(PrefabContractRules.resolveStageFallbackPath("Stage1/Boss"), nil)
		assert.equal(PrefabContractRules.resolveStageFallbackPath(""), nil)
	end)

	t.test("shouldDestroyStaleMirror never wipes Stage folders during root cleanup", function()
		local mirroredNames = { Boss_AshWyvern = true }
		local mirroredFolders = { Stage1 = true, UserWeapon = true, MonsterWeapon = true }
		assert.equal(
			PrefabContractRules.shouldDestroyStaleMirror(false, true, "Boss_AshWyvern", mirroredNames, nil),
			false
		)
		assert.equal(PrefabContractRules.shouldDestroyStaleMirror(false, true, "OldRoot", mirroredNames, nil), true)
		assert.equal(PrefabContractRules.shouldDestroyStaleMirror(false, false, "OldRoot", mirroredNames, nil), false)
		assert.equal(PrefabContractRules.shouldDestroyStaleMirror(true, true, "Stage1", mirroredNames, nil), false)
		assert.equal(
			PrefabContractRules.shouldDestroyStaleMirror(true, true, "Stage1", mirroredNames, mirroredFolders),
			false
		)
		assert.equal(
			PrefabContractRules.shouldDestroyStaleMirror(true, true, "UserWeapon", mirroredNames, mirroredFolders),
			false
		)
		assert.equal(
			PrefabContractRules.shouldDestroyStaleMirror(true, true, "MonsterWeapon", mirroredNames, mirroredFolders),
			false
		)
		assert.equal(
			PrefabContractRules.shouldDestroyStaleMirror(true, true, "Stage2", mirroredNames, mirroredFolders),
			true
		)
		assert.equal(
			PrefabContractRules.shouldDestroyStaleMirror(true, false, "Stage2", mirroredNames, mirroredFolders),
			false
		)
	end)

	t.test("resolveCombatPrefabPath maps Temp combat prefabs only when enabled", function()
		local bossPath, bossTemp = PrefabContractRules.resolveCombatPrefabPath("Boss", "Boss_AshWyvern", true)
		assert.equal(bossPath, "Temp/Boss1")
		assert.equal(bossTemp, true)
		local mobPath, mobTemp = PrefabContractRules.resolveCombatPrefabPath("FieldMob", "Mob_MossSlime", true)
		assert.equal(mobPath, "Temp/Normal1")
		assert.equal(mobTemp, true)
		local weaponPath, weaponTemp =
			PrefabContractRules.resolveCombatPrefabPath("MobWeapon", "MobWeapon_Sword1", true)
		assert.equal(weaponPath, "Temp/Sword1")
		assert.equal(weaponTemp, true)
		local kept, used = PrefabContractRules.resolveCombatPrefabPath("Boss", "  Boss_AshWyvern  ", false)
		assert.equal(kept, "Boss_AshWyvern")
		assert.equal(used, false)
		local other, otherUsed = PrefabContractRules.resolveCombatPrefabPath("Weapon", "Weapon_Hammer_01", true)
		assert.equal(other, "Weapon_Hammer_01")
		assert.equal(otherUsed, false)
		local nilFlag, nilUsed = PrefabContractRules.resolveCombatPrefabPath("Boss", "Boss_AshWyvern", nil)
		assert.equal(nilFlag, "Boss_AshWyvern")
		assert.equal(nilUsed, false)
	end)

	t.test("valid weapon, cage, mob, and boss snapshots produce no diagnostics", function()
		local snapshots: { { any } } = {
			{
				"Weapon",
				snapshot(
					"Weapon_Hammer_01",
					"Handle",
					{ "WeaponGrip", "HitboxStart", "HitboxEnd", "VFX_Origin" },
					{ part("Handle") }
				),
			},
			{
				"CaptureCage",
				snapshot("CaptureCage_G1", "Base", { "CarryGrip", "VFX_Origin", "UI_Overhead" }, { part("Base") }),
			},
			{
				"FieldMob",
				snapshot(
					"Mob_MossSlime",
					"HumanoidRootPart",
					{ "VFX_Origin", "UI_Overhead" },
					{ part("HumanoidRootPart", { canCollide = true }), part("Body") }
				),
			},
			{ "Boss", bossSnapshot(validBossParts()) },
		}
		for _, case in ipairs(snapshots) do
			local result = PrefabContractRules.validatePrefabSnapshot(case[1], case[2])
			assert.truthy(result.valid, case[1])
			assert.equal(#result.errors, 0, case[1] .. " errors: " .. table.concat(result.errors, "; "))
			assert.equal(#result.warnings, 0, case[1] .. " warnings: " .. table.concat(result.warnings, "; "))
		end
	end)

	t.test("missing PrimaryPart and wrong mob/boss root are fatal", function()
		local noPrimary = PrefabContractRules.validatePrefabSnapshot(
			"CaptureCage",
			snapshot("CaptureCage_G2", nil, { "CarryGrip", "VFX_Origin", "UI_Overhead" }, {})
		)
		assert.falsy(noPrimary.valid)
		assert.equal(noPrimary.errors[1], "Missing PrimaryPart")

		local wrongBossRoot = PrefabContractRules.validatePrefabSnapshot(
			"Boss",
			snapshot("Boss_AshWyvern", "Torso", { "VFX_Origin", "UI_Overhead" }, validBossParts())
		)
		assert.falsy(wrongBossRoot.valid)
		assert.equal(wrongBossRoot.errors[1], "PrimaryPart must be HumanoidRootPart")

		local wrongMobRoot = PrefabContractRules.validatePrefabSnapshot(
			"FieldMob",
			snapshot("Mob_FangBoar", "Torso", { "VFX_Origin", "UI_Overhead" }, {})
		)
		assert.falsy(wrongMobRoot.valid)
	end)

	t.test("boss part attribute errors name the offending part", function()
		local function validate(overrides: { [string]: any })
			local parts = validBossParts()
			parts[2] = part("Wing", {
				hitZone = "Armored",
				hitZoneMult = 0.6,
				breakPartId = "Wing",
				breakThresholdRatio = 0.25,
			})
			for key, value in pairs(overrides) do
				(parts[2] :: any)[key] = value
			end
			return PrefabContractRules.validatePrefabSnapshot("Boss", bossSnapshot(parts))
		end

		local badZone = validate({ hitZone = "SuperWeak" })
		assert.falsy(badZone.valid)
		assert.truthy(string.find(badZone.errors[1], "Wing", 1, true) ~= nil)
		for _, ratio in ipairs({ NAN, -1, 1.5, HUGE }) do
			local result = validate({ breakThresholdRatio = ratio })
			assert.falsy(result.valid, tostring(ratio))
			assert.truthy(string.find(result.errors[1], "Wing", 1, true) ~= nil)
		end
		local noRatioParts = validBossParts()
		noRatioParts[2].breakThresholdRatio = nil
		local missingRatio = PrefabContractRules.validatePrefabSnapshot("Boss", bossSnapshot(noRatioParts))
		assert.falsy(missingRatio.valid)
		for _, mult in ipairs({ 0, -1, NAN, HUGE }) do
			assert.falsy(validate({ hitZoneMult = mult }).valid, tostring(mult))
		end
		assert.truthy(validate({ breakThresholdRatio = 1 }).valid)
	end)

	t.test("non-breakable Leg hitboxes (ratio 0) pass when the boss also has a breakable part", function()
		local parts = {
			part("Head", {
				hitZone = "Weak",
				hitZoneMult = 1.5,
				breakPartId = "Head",
				breakThresholdRatio = 0.3,
				canQuery = true,
			}),
			part("Part_LegL", {
				hitZone = "Normal",
				hitZoneMult = 1,
				breakPartId = "Leg",
				breakThresholdRatio = 0,
				canQuery = true,
			}),
			part("Part_LegR", {
				hitZone = "Normal",
				hitZoneMult = 1,
				breakPartId = "Leg",
				breakThresholdRatio = 0,
				canQuery = true,
			}),
		}
		local result = PrefabContractRules.validatePrefabSnapshot("Boss", bossSnapshot(parts))
		assert.truthy(result.valid, table.concat(result.errors, "; "))
		assert.equal(#result.errors, 0)
		assert.equal(#result.warnings, 0, table.concat(result.warnings, "; "))

		for _, ratio in ipairs({ -0.1, 1.01, NAN, HUGE }) do
			local bad = PrefabContractRules.validatePrefabSnapshot(
				"Boss",
				bossSnapshot({
					parts[1],
					part("Part_LegL", { breakPartId = "Leg", breakThresholdRatio = ratio }),
				})
			)
			assert.falsy(bad.valid, tostring(ratio))
			assert.truthy(string.find(bad.errors[1], "Part_LegL", 1, true) ~= nil)
		end
	end)

	t.test("boss whose only BreakPartId parts are non-breakable fails validation", function()
		local result = PrefabContractRules.validatePrefabSnapshot(
			"Boss",
			bossSnapshot({
				part("Part_LegL", { hitZone = "Weak", breakPartId = "Leg", breakThresholdRatio = 0 }),
			})
		)
		assert.falsy(result.valid)
		assert.equal(#result.errors, 1)
		assert.truthy(string.find(result.errors[1], "BreakThresholdRatio > 0", 1, true) ~= nil)
	end)

	t.test("boss without break parts or weak zones only warns", function()
		local result = PrefabContractRules.validatePrefabSnapshot(
			"Boss",
			bossSnapshot({ part("Body", { hitZone = "Normal", hitZoneMult = 1 }) })
		)
		assert.truthy(result.valid)
		assert.equal(#result.warnings, 2)
	end)

	t.test("missing attachments and colliding visuals warn without failing", function()
		local noCarry = PrefabContractRules.validatePrefabSnapshot(
			"CaptureCage",
			snapshot("CaptureCage_G1", "Base", { "VFX_Origin", "UI_Overhead" }, { part("Base") })
		)
		assert.truthy(noCarry.valid)
		assert.equal(#noCarry.warnings, 1)
		assert.truthy(string.find(noCarry.warnings[1], "CarryGrip", 1, true) ~= nil)

		local colliding = PrefabContractRules.validatePrefabSnapshot(
			"Weapon",
			snapshot(
				"Weapon_Staff_01",
				"Handle",
				{ "WeaponGrip", "HitboxStart", "HitboxEnd", "VFX_Origin" },
				{ part("Handle", { canCollide = true }) }
			)
		)
		assert.truthy(colliding.valid)
		assert.equal(#colliding.warnings, 1)
		assert.truthy(string.find(colliding.warnings[1], "Handle", 1, true) ~= nil)

		local landmark = PrefabContractRules.validatePrefabSnapshot(
			"Landmark",
			snapshot("Prop_BossArenaBarrier", "Base", {}, { part("Base", { canCollide = true }) })
		)
		assert.truthy(landmark.valid)
		assert.equal(#landmark.warnings, 1)

		local gymProp = PrefabContractRules.validatePrefabSnapshot(
			"Landmark",
			snapshot("Prop_GymDumbbell", "Handle", {}, { part("Handle") })
		)
		assert.truthy(gymProp.valid)
		assert.equal(#gymProp.warnings, 0)

		local fence = PrefabContractRules.validatePrefabSnapshot(
			"PenFence",
			snapshot("PenFence_Lv1", "Base", {}, { part("Base", { canCollide = true }) })
		)
		assert.truthy(fence.valid)
		assert.equal(#fence.warnings, 0)
	end)

	t.test("Stage1 official combat prefabs validate without auto-handled warnings", function()
		local boss = snapshot("Stage1/Boss", "tripo_node_d4306e76", {}, {
			part("tripo_node_d4306e76", { canCollide = true, canQuery = true }),
			part("Tail", { canCollide = true, canQuery = true }),
		})
		boss.hasHumanoidRigDescription = true
		boss.hasAnimationController = true
		local bossResult = PrefabContractRules.validatePrefabSnapshot("Boss", boss)
		assert.truthy(bossResult.valid, table.concat(bossResult.errors, "; "))
		assert.equal(#bossResult.errors, 0)
		assert.equal(#bossResult.warnings, 0, table.concat(bossResult.warnings, "; "))

		local mob = snapshot("Stage1/Normal1", "HumanoidRootPart", {}, {
			part("HumanoidRootPart", { canCollide = true }),
			part("UpperTorso", { canCollide = true }),
			part("LowerTorso", { canCollide = true }),
		})
		local mobResult = PrefabContractRules.validatePrefabSnapshot("FieldMob", mob)
		assert.truthy(mobResult.valid, table.concat(mobResult.errors, "; "))
		assert.equal(#mobResult.errors, 0)
		assert.equal(#mobResult.warnings, 0, table.concat(mobResult.warnings, "; "))
	end)

	t.test("HumanoidRigDescription bosses accept a non-root PrimaryPart and skip Weak-zone warnings", function()
		local snap = snapshot("Boss1", "tripo_node_d4306e76", { "VFX_Origin", "UI_Overhead" }, {
			part("tripo_node_d4306e76", { canQuery = true }),
			part("Tail", {
				hitZone = "Normal",
				hitZoneMult = 1.1,
				breakPartId = "Tail",
				breakThresholdRatio = 0.25,
				canQuery = true,
			}),
		})
		snap.hasHumanoidRigDescription = true
		snap.hasAnimationController = true
		local result = PrefabContractRules.validatePrefabSnapshot("Boss", snap)
		assert.truthy(result.valid, table.concat(result.errors, "; "))
		assert.equal(#result.errors, 0)
		for _, warning in result.warnings do
			assert.falsy(string.find(warning, "HumanoidRootPart", 1, true) ~= nil, warning)
			assert.falsy(string.find(warning, "Weak", 1, true) ~= nil, warning)
		end

		local missingPrimary = snapshot("Boss1", nil, { "VFX_Origin", "UI_Overhead" }, {
			part("Tail", { hitZone = "Normal", breakPartId = "Tail", breakThresholdRatio = 0.25 }),
		})
		missingPrimary.hasHumanoidRigDescription = true
		local missing = PrefabContractRules.validatePrefabSnapshot("Boss", missingPrimary)
		assert.falsy(missing.valid)
		assert.equal(missing.errors[1], "Missing PrimaryPart")
	end)

	t.test("MobWeapon snapshots need no attachments and FieldMob Humanoids warn", function()
		local weapon = PrefabContractRules.validatePrefabSnapshot(
			"MobWeapon",
			snapshot("MobWeapon_Sword1", "Handle", {}, { part("Handle") })
		)
		assert.truthy(weapon.valid)
		assert.equal(#weapon.errors, 0)
		assert.equal(#weapon.warnings, 0)

		local colliding = PrefabContractRules.validatePrefabSnapshot(
			"MobWeapon",
			snapshot("MobWeapon_Sword1", "Handle", {}, { part("Handle", { canCollide = true }) })
		)
		assert.truthy(colliding.valid)
		assert.equal(#colliding.warnings, 1)

		local mob = snapshot(
			"Mob_MossSlime",
			"HumanoidRootPart",
			{ "VFX_Origin", "UI_Overhead" },
			{ part("HumanoidRootPart", { canCollide = true }), part("Body") }
		)
		mob.hasHumanoid = true
		local warned = PrefabContractRules.validatePrefabSnapshot("FieldMob", mob)
		assert.truthy(warned.valid)
		assert.equal(#warned.warnings, 1)
		assert.equal(warned.warnings[1], "FieldMob should not contain Humanoid (use AnimationController R15)")
	end)

	t.test("validatePrefabSnapshot never mutates its input", function()
		local source = snapshot(
			"Boss_AshWyvern",
			"Torso",
			{ "VFX_Origin" },
			{ part("Wing", { hitZone = "Bogus", breakPartId = "Wing", breakThresholdRatio = NAN, canCollide = true }) }
		)
		local before = {
			prefabName = source.prefabName,
			hasPrimaryPart = source.hasPrimaryPart,
			primaryPartName = source.primaryPartName,
			attachmentCount = 0,
			partCount = #source.parts,
			hitZone = source.parts[1].hitZone,
			canCollide = source.parts[1].canCollide,
		}
		for _ in pairs(source.attachmentNames) do
			before.attachmentCount += 1
		end
		PrefabContractRules.validatePrefabSnapshot("Boss", source)
		PrefabContractRules.validatePrefabSnapshot("Weapon", source)
		local afterCount = 0
		for _ in pairs(source.attachmentNames) do
			afterCount += 1
		end
		assert.equal(source.prefabName, before.prefabName)
		assert.equal(source.hasPrimaryPart, before.hasPrimaryPart)
		assert.equal(source.primaryPartName, before.primaryPartName)
		assert.equal(afterCount, before.attachmentCount)
		assert.equal(#source.parts, before.partCount)
		assert.equal(source.parts[1].hitZone, before.hitZone)
		assert.equal(source.parts[1].canCollide, before.canCollide)
	end)
end
