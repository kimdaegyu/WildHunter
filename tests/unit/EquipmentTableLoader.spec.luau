--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local EquipmentTableLoader = require("../../src/ReplicatedStorage/Shared/Config/EquipmentTableLoader")
local HunterLevelRules = require("../../src/ReplicatedStorage/Shared/Rules/HunterLevelRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadTables()
	return {
		weapons = readRows("WeaponItemDataSheet.txt"),
		armorParts = readRows("ArmorPartDataSheet.txt"),
		armorSets = readRows("ArmorSetDataSheet.txt"),
		accessories = readRows("AccessoryDataSheet.txt"),
		skillTree = readRows("SkillTreeDataSheet.txt"),
		grades = readRows("GradeDataSheet.txt"),
		hunterLevels = readRows("HunterLevelDataSheet.txt"),
		items = readRows("ItemDataSheet.txt"),
	}
end

local function countMap(map): number
	local count = 0
	for _ in map do
		count += 1
	end
	return count
end

return function(t: any)
	local assert = t.assert

	t.test(
		"loads weapons, armor, accessories, skills, grades, hunter levels, and items from the real sheets",
		function()
			local data = EquipmentTableLoader.build(loadTables())

			assert.equal(#data.weaponList, 9)
			assert.equal(data.weaponList[1].id, 1000)
			assert.equal(data.weaponList[2].id, 1001)
			assert.equal(data.weaponList[3].id, 1002)
			assert.equal(data.weaponList[4].id, 1003)
			assert.equal(data.weaponList[5].id, 1004)
			assert.equal(data.weaponList[6].id, 1101)
			assert.equal(data.weaponList[7].id, 1102)
			assert.equal(data.weaponList[8].id, 1103)
			assert.equal(data.weaponList[9].id, 1104)
			assert.equal(data.weaponsById[1000].weaponType, "Greatsword")
			assert.equal(data.weaponsById[1000].nameKey, "WeaponItem.StarterGreatsword.Name")
			assert.equal(data.weaponsById[1000].isStarter, true)
			assert.equal(data.weaponsById[1000].canDrop, false)
			assert.equal(data.weaponsById[1000].recipe.canCraft, false)
			assert.equal(data.weaponsById[1000].recipe.isStarter, true)
			assert.equal(data.weaponsById[1000].recipe.craftGold, 0)
			assert.equal(#data.weaponsById[1000].recipe.craftMats, 0)
			assert.equal(data.weaponsById[1000].baseCriRate, 0)
			assert.equal(data.weaponsById[1000].gaugeMax, 100)
			assert.near(data.weaponsById[1000].recipe.fixedBaseOverrides.AttackPower, 18, 1e-9)
			assert.equal(data.weaponsById[1001].isStarter, false)
			assert.equal(data.weaponsById[1001].canDrop, true)
			assert.equal(data.weaponsById[1001].recipe.canCraft, true)
			assert.equal(data.weaponsById[1001].weaponType, "Greatsword")
			assert.equal(data.weaponsById[1001].nameKey, "Weapon.IronGreatsword.Name")
			assert.equal(data.weaponsById[1001].tier, 1)
			assert.equal(data.weaponsById[1001].modelAssetId, "Weapon_Greatsword_01")
			assert.equal(data.weaponsById[1001].recipe.craftHunterLv, 1)
			assert.equal(data.weaponsById[1001].recipe.craftGold, 250)
			assert.deepEqual(data.weaponsById[1001].recipe.craftMats, {
				{ itemId = 101, count = 4 },
				{ itemId = 102, count = 2 },
			})
			assert.equal(#data.weaponsById[1001].recipe.craftGradeWeights, 5)
			assert.equal(data.weaponsById[1002].weaponType, "Hammer")
			assert.equal(data.weaponsById[1003].weaponType, "DualBlades")
			assert.equal(data.weaponsById[1004].weaponType, "Staff")
			assert.equal(data.weaponsById[1004].baseCriRate, 0)
			assert.equal(data.weaponsById[1101].tier, 2)
			assert.near(data.weaponsById[1101].recipe.fixedBaseOverrides.AttackPower, 82 / 1.5, 1e-9)
			assert.equal(data.weaponTemplatesById[1001].baseDamage, 48)
			assert.equal(data.weaponTemplatesById[1001].baseCriRate, 0)
			assert.equal(countMap(data.weaponsById), 9)

			assert.equal(#data.armorList, 16)
			assert.equal(data.armorList[1].id, 2001)
			assert.equal(data.armorList[8].id, 2008)
			assert.equal(data.armorList[9].id, 2101)
			assert.equal(data.armorList[16].id, 2108)
			assert.equal(data.armorsById[2001].slot, "Head")
			assert.equal(data.armorsById[2001].setId, 1)
			assert.equal(data.armorsById[2001].nameKey, "Armor.BoneHead.Name")
			assert.equal(data.armorsById[2008].slot, "Feet")
			assert.equal(data.armorsById[2101].setId, 2)
			assert.equal(data.armorsById[2108].slot, "Feet")
			assert.equal(data.armorsById[2108].recipe.unlockHunterLv, 5)
			assert.equal(data.armorsById[2101].recipe.craftMats[3].itemId, 105)
			assert.equal(data.armorsById[2101].recipe.craftMats[3].count, 1)
			assert.equal(data.armorTemplatesById[2001].bonusHP, 90)
			assert.equal(data.armorTemplatesById[2001].bonusDamage, 0)
			assert.equal(data.armorTemplatesById[2001].bonusCriRate, 0)
			assert.equal(data.armorTemplatesById[2001].bonusDefense, 0)
			assert.equal(data.armorsById[2001].tier, 1)
			assert.equal(data.armorsById[2101].tier, 2)
			assert.equal(data.armorsById[2005].slot, "Belt")
			assert.equal(data.armorsById[2006].slot, "Bracers")
			assert.equal(data.armorsById[2105].slot, "Belt")
			assert.equal(data.armorsById[2106].slot, "Bracers")
			assert.equal(data.armorsById[2005].nameKey, "Armor.BoneBelt.Name")
			assert.equal(data.armorsById[2106].nameKey, "Armor.AshWyvernBracers.Name")
			-- Fixed-stat overrides are normalized back to Tier-1 bases (sheet value / 1.5^(tier-1)).
			assert.equal(data.armorsById[2101].recipe.tier, 2)
			assert.equal(data.armorsById[2101].recipe.fixedBaseOverrides.Defense, nil)
			assert.equal(data.armorsById[2101].recipe.fixedBaseOverrides.AttackPower, nil)
			assert.near(data.armorsById[2101].recipe.fixedBaseOverrides.MaxHP, 144 / 1.5, 1e-9)
			assert.near(data.weaponsById[1001].recipe.fixedBaseOverrides.AttackPower, 48, 1e-9)
			assert.equal(data.weaponsById[1001].recipe.tier, 1)
			assert.equal(countMap(data.armorsById), 16)

			assert.equal(countMap(data.armorSetsById), 2)
			assert.equal(data.armorSetsById[1].nameKey, "ArmorSet.BoneHunter.Name")
			assert.equal(data.armorSetsById[1].set2Stat, "DamagePct")
			assert.equal(data.armorSetsById[1].set2Value, 0.12)
			assert.equal(data.armorSetsById[1].set4Stat, "PartBreakPct")
			assert.equal(data.armorSetsById[1].set4Value, 0.25)
			assert.equal(data.armorSetsById[2].nameKey, "ArmorSet.AshWyvern.Name")
			assert.equal(data.armorSetsById[2].set2Stat, "CriRateAdd")
			assert.equal(data.armorSetsById[2].set2Value, 0.05)
			assert.equal(data.armorSetsById[2].set4Stat, "DamagePct")
			assert.equal(data.armorSetsById[2].set4Value, 0.25)

			assert.equal(#data.accessoryTemplates, 50)
			assert.equal(data.accessoryTemplates[1].id, 3001)
			assert.equal(data.accessoryTemplates[6].id, 3006)
			assert.equal(data.accessoryTemplates[7].id, 3007)
			assert.equal(data.accessoryTemplates[8].id, 3008)
			assert.equal(data.accessoriesById[3007].slot, "Charm")
			assert.equal(data.accessoriesById[3008].slot, "Charm")
			assert.equal(data.accessoriesById[3007].isShopOnly, true)
			assert.equal(data.accessoriesById[3008].isShopOnly, true)
			assert.equal(data.accessoriesById[3007].sourceBossId, 0)
			assert.equal(data.accessoriesById[3008].sourceBossId, 0)
			assert.equal(data.accessoriesById[3007].dropWeight, 0)
			assert.equal(data.accessoriesById[3008].dropWeight, 0)
			assert.equal(data.accessoriesById[3007].vfxEffectId, "VFX_Charm_AshAura")
			assert.equal(data.accessoriesById[3008].vfxEffectId, "VFX_Charm_SovereignAura")
			assert.equal(data.accessoriesById[3007].gradeWeights[1].id, 4)
			assert.equal(data.accessoriesById[3007].gradeWeights[1].weight, 100)
			assert.equal(data.accessoriesById[3001].isShopOnly, false)
			assert.equal(data.accessoriesById[3001].vfxEffectId, "")
			assert.equal(data.accessoriesById[3001].tier, 1)
			assert.equal(data.accessoriesById[3001].slot, "Ring")
			assert.equal(data.accessoriesById[3001].sourceBossId, 101)
			assert.equal(data.accessoriesById[3001].nameKey, "Acc.AshFangRing.Name")
			assert.equal(data.accessoriesById[3001].baseAttackPower, 20)
			assert.near(data.accessoriesById[3001].fixedBaseOverrides.AttackPower, 20, 1e-9)
			assert.equal(data.accessoriesById[3001].damageMin, 0)
			assert.equal(data.accessoriesById[3001].hpMin, 0)
			assert.equal(data.accessoriesById[3001].criRateMin, 0)
			assert.equal(data.accessoriesById[3006].slot, "Necklace")
			assert.equal(data.accessoriesById[3006].nameKey, "Acc.SovereignWyvernAmulet.Name")
			assert.equal(data.accessoriesById[3006].baseAttackPower, 44)
			assert.near(data.accessoriesById[3006].fixedBaseOverrides.AttackPower, 44 / 1.5, 1e-9)
			assert.equal(data.accessoriesById[3007].baseAttackPower, 0)
			assert.equal(data.accessoriesById[3007].fixedBaseOverrides, nil)
			assert.equal(countMap(data.accessoriesById), 50)
			for bossId = 102, 115 do
				local matched = 0
				for _, acc in data.accessoryTemplates do
					if acc.sourceBossId == bossId and not acc.isShopOnly and acc.dropWeight > 0 then
						matched += 1
					end
				end
				assert.equal(matched, 3, "boss " .. tostring(bossId) .. " accessories")
			end

			assert.equal(#data.skillNodeList, 18)
			assert.equal(data.skillNodeList[1].id, 2)
			assert.equal(data.skillNodeList[18].id, 21)
			assert.equal(data.skillNodesById[13].nameKey, "SkillTree.BaseDamage1.Name")
			assert.equal(data.skillNodesById[13].statType, "BaseDamagePct")
			assert.equal(data.skillNodesById[13].valuePerRank, 0.01)
			assert.equal(data.skillNodesById[13].maxRank, 10)
			assert.equal(data.skillNodesById[13].prereqNodeId, 0)
			assert.equal(data.skillNodesById[13].unlockHunterLv, 1)
			assert.equal(data.skillNodesById[13].tier, 1)
			assert.equal(data.skillNodesById[13].nodeShape, "Circle")
			assert.equal(data.skillNodesById[13].posX, 0.06)
			assert.equal(data.skillNodesById[13].posY, 0.22)
			assert.equal(data.skillNodesById[13].iconId, 9035)
			assert.equal(data.skillNodesById[13].weaponType, "All")
			assert.equal(data.skillNodesById[2].prereqNodeId, 0)
			assert.equal(data.skillNodesById[2].statType, "Skill1MoveDistPct")
			assert.equal(data.skillNodesById[4].nodeShape, "Square")
			assert.equal(data.skillNodesById[4].tier, 2)
			assert.equal(data.skillNodesById[9].nodeShape, "Diamond")
			assert.equal(data.skillNodesById[15].statType, "BaseDamagePct")
			assert.equal(data.skillNodesById[15].valuePerRank, 0.025)
			assert.equal(data.skillNodesById[16].statType, "BaseHPPct")
			assert.equal(data.skillNodesById[1], nil)
			assert.equal(data.skillNodesById[5], nil)
			assert.equal(data.skillNodesById[12], nil)
			local totalRanks = 0
			for _, node in data.skillNodesById do
				assert.equal(node.prereqNodeId, 0)
				assert.equal(node.maxRank, 10)
				totalRanks += node.maxRank
			end
			assert.equal(totalRanks, 180)
			assert.equal(countMap(data.skillNodesById), 18)
			assert.equal(data.skillNodesById[17].statType, "SpecialDamagePct")
			assert.equal(data.skillNodesById[21].statType, "CritDamageAdd")

			assert.equal(data.gradeStatMultById[1], 1)
			assert.equal(data.gradeStatMultById[2], 1.35)
			assert.equal(data.gradeStatMultById[3], 1.85)
			assert.equal(data.gradeStatMultById[4], 2.75)
			assert.equal(data.gradeStatMultById[5], 4.5)
			assert.equal(#data.defaultGradeWeights, 5)
			assert.equal(data.defaultGradeWeights[1].id, 1)
			assert.equal(data.defaultGradeWeights[1].weight, 50)
			assert.equal(data.defaultGradeWeights[5].id, 5)
			assert.equal(data.defaultGradeWeights[5].weight, 1)
			assert.equal(countMap(data.gradeStatMultById), 5)

			assert.equal(data.hunterLevelsByLevel[1].requiredExp, 606)
			assert.equal(data.hunterLevelsByLevel[1].baseHP, 200)
			assert.equal(data.hunterLevelsByLevel[1].baseDamage, 15)
			assert.equal(data.hunterLevelsByLevel[1].skillPointsReward, 1)
			assert.equal(data.hunterLevelsByLevel[2].skillPointsReward, 1)
			assert.equal(data.hunterLevelsByLevel[15].baseHP, 830)
			assert.equal(data.hunterLevelsByLevel[15].baseDamage, 99)
			assert.equal(data.hunterLevelsByLevel[15].skillPointsReward, 1)
			assert.equal(data.hunterLevelsByLevel[99].baseHP, 4610)
			assert.equal(data.hunterLevelsByLevel[99].baseDamage, 603)
			assert.equal(data.hunterLevelsByLevel[99].skillPointsReward, 1)
			assert.equal(HunterLevelRules.getTotalEarnedSkillPoints(1, data.hunterLevelsByLevel), 1)
			assert.equal(HunterLevelRules.getTotalEarnedSkillPoints(5, data.hunterLevelsByLevel), 5)
			assert.equal(HunterLevelRules.getTotalEarnedSkillPoints(99, data.hunterLevelsByLevel), 99)
			assert.equal(countMap(data.hunterLevelsByLevel), 99)

			assert.equal(countMap(data.itemsById), 61)
			assert.equal(data.itemsById[1].code, "GOLD")
			assert.equal(data.itemsById[1].category, "Currency")
			assert.equal(data.itemsById[1].nameKey, "Item.Gold.Name")
			assert.equal(data.itemsById[101].code, "MAT_MONSTER_BONE")
			assert.equal(data.itemsById[101].category, "Material")
			assert.equal(data.itemsById[102].code, "MAT_FANG_HIDE")
			assert.equal(data.itemsById[105].code, "MAT_ASH_HORN")
			assert.equal(data.itemsById[105].gradeId, 4)
			assert.equal(data.itemsById[2].code, "GEM")
			assert.equal(data.itemsById[9001].code, "HUD_ICON_SETTINGS")
			assert.equal(data.itemsById[9001].category, "HudIcon")
			assert.equal(data.itemsById[9021].code, "HUD_ORB_GLASS_OVERLAY")
			assert.equal(data.itemsById[9021].category, "HudIcon")
			assert.equal(data.itemsById[9050].code, "HUD_UI_CLOSE_X")
			assert.equal(data.itemsById[9050].category, "HudIcon")
			assert.equal(data.itemsById[9051].code, "HUD_CAGE_G1")
			assert.equal(data.itemsById[9051].category, "HudIcon")
			assert.equal(data.itemsById[9056].code, "HUD_UI_CAGE_TAB")
			assert.equal(data.itemsById[9056].category, "HudIcon")
		end
	)

	t.test("skips malformed craft tokens, grade weights, and unknown slots without throwing", function()
		local tables = loadTables()
		table.insert(tables.weapons, {
			Id = "9001",
			WeaponType = "Greatsword",
			NameKey = "Weapon.BadMats.Name",
			Tier = "1",
			CraftGradeWeights = "1:1",
			BaseDamage = "10",
			BaseCriRate = "0.1",
			GaugeMax = "100",
			CraftHunterLv = "1",
			CraftGold = "10",
			CraftMats = "nope",
			ModelAssetId = "Weapon_Bad",
		})
		table.insert(tables.weapons, {
			Id = "9002",
			WeaponType = "Hammer",
			NameKey = "Weapon.BadWeights.Name",
			Tier = "1",
			CraftGradeWeights = "bad",
			BaseDamage = "10",
			BaseCriRate = "0.1",
			GaugeMax = "100",
			CraftHunterLv = "1",
			CraftGold = "10",
			CraftMats = "101:1",
			ModelAssetId = "Weapon_BadWeights",
		})
		table.insert(tables.weapons, {
			Id = "9003",
			WeaponType = "Polearm",
			NameKey = "Weapon.Polearm.Name",
			Tier = "1",
			CraftGradeWeights = "1:1",
			BaseDamage = "10",
			BaseCriRate = "0.1",
			GaugeMax = "100",
			CraftHunterLv = "1",
			CraftGold = "10",
			CraftMats = "101:1",
			ModelAssetId = "Weapon_Polearm",
		})
		table.insert(tables.weapons, {
			Id = "900",
			WeaponType = "Staff",
			NameKey = "Weapon.SortProbe.Name",
			Tier = "1",
			CraftGradeWeights = "1:1",
			BaseDamage = "10",
			BaseCriRate = "0.1",
			GaugeMax = "100",
			CraftHunterLv = "1",
			CraftGold = "10",
			CraftMats = "101:1",
			ModelAssetId = "Weapon_SortProbe",
		})
		table.insert(tables.armorParts, {
			Id = "9004",
			Slot = "Cape",
			SetId = "1",
			NameKey = "Armor.Cape.Name",
			UnlockHunterLv = "1",
			CraftGradeWeights = "1:1",
			BonusHP = "1",
			BonusDamage = "1",
			BonusCriRate = "0",
			CraftGold = "1",
			CraftMats = "101:1",
		})
		table.insert(tables.armorParts, {
			Id = "9005",
			Slot = "Head",
			SetId = "1",
			NameKey = "Armor.BadMats.Name",
			UnlockHunterLv = "1",
			CraftGradeWeights = "1:1",
			BonusHP = "1",
			BonusDamage = "1",
			BonusCriRate = "0",
			CraftGold = "1",
			CraftMats = "101:0",
		})
		table.insert(tables.armorSets, {
			Id = "9",
			NameKey = "ArmorSet.Luck.Name",
			Set2Stat = "Luck",
			Set2Value = "0.1",
			Set4Stat = "DamagePct",
			Set4Value = "0.1",
		})
		table.insert(tables.accessories, {
			Id = "9006",
			Slot = "Bracelet",
			NameKey = "Acc.Bracelet.Name",
			GradeWeights = "1:1",
			SourceBossId = "101",
			DropWeight = "1",
			DamageMin = "1",
			DamageMax = "2",
			HPMin = "1",
			HPMax = "2",
			CriRateMin = "0",
			CriRateMax = "0.01",
		})
		table.insert(tables.accessories, {
			Id = "9007",
			Slot = "Ring",
			NameKey = "Acc.BadWeights.Name",
			GradeWeights = "nope",
			SourceBossId = "101",
			DropWeight = "1",
			DamageMin = "1",
			DamageMax = "2",
			HPMin = "1",
			HPMax = "2",
			CriRateMin = "0",
			CriRateMax = "0.01",
		})
		table.insert(tables.skillTree, {
			Id = "90",
			WeaponType = "All",
			NameKey = "SkillTree.Luck.Name",
			StatType = "Luck",
			ValuePerRank = "0.1",
			MaxRank = "1",
			PrereqNodeId = "0",
			CostType = "SkillPoint",
			BaseCost = "1",
			CostGrowth = "1",
		})
		table.insert(tables.skillTree, {
			Id = "91",
			WeaponType = "Bow",
			NameKey = "SkillTree.Bow.Name",
			StatType = "DamagePct",
			ValuePerRank = "0.1",
			MaxRank = "1",
			PrereqNodeId = "0",
			CostType = "Gem",
			BaseCost = "1",
			CostGrowth = "1",
		})
		table.insert(tables.skillTree, {
			Id = "20",
			WeaponType = "All",
			NameKey = "SkillTree.BaseDamage1.Name",
			StatType = "BaseDamagePct",
			ValuePerRank = "0.01",
			MaxRank = "10",
			PrereqNodeId = "0",
			UnlockHunterLv = "1",
			CostType = "SkillPoint",
			BaseCost = "1",
			CostGrowth = "1",
			PosX = "1.4",
			PosY = "-0.2",
		})
		table.insert(tables.skillTree, {
			Id = "21",
			WeaponType = "All",
			NameKey = "SkillTree.BaseDamage1.Name",
			StatType = "BaseDamagePct",
			ValuePerRank = "0.01",
			MaxRank = "10",
			PrereqNodeId = "0",
			CostType = "SkillPoint",
			BaseCost = "1",
			CostGrowth = "1",
			NodeShape = "Triangle",
		})
		table.insert(tables.skillTree, {
			Id = "22",
			WeaponType = "All",
			NameKey = "SkillTree.Skill1Unlock.Name",
			StatType = "Skill1Unlock",
			ValuePerRank = "1",
			MaxRank = "1",
			PrereqNodeId = "0",
			CostType = "SkillPoint",
			BaseCost = "1",
			CostGrowth = "1",
		})
		table.insert(tables.grades, {
			Id = "nope",
			EquipStatMult = "1",
			DefaultRollWeight = "1",
		})

		local data = EquipmentTableLoader.build(tables)
		assert.equal(data.weaponsById[9001], nil)
		assert.equal(data.weaponsById[9002], nil)
		assert.equal(data.weaponsById[9003], nil)
		assert.equal(data.weaponList[1].id, 900)
		assert.equal(data.weaponList[2].id, 1000)
		assert.equal(#data.weaponList, 10)
		assert.equal(data.armorsById[9004], nil)
		assert.equal(data.armorsById[9005], nil)
		assert.equal(#data.armorList, 16)
		assert.equal(data.armorSetsById[9], nil)
		assert.equal(countMap(data.armorSetsById), 2)
		assert.equal(data.accessoriesById[9006], nil)
		assert.equal(data.accessoriesById[9007], nil)
		assert.equal(#data.accessoryTemplates, 50)
		assert.equal(data.skillNodesById[90], nil)
		assert.equal(data.skillNodesById[91], nil)
		assert.equal(data.skillNodesById[21].statType, "CritDamageAdd")
		assert.equal(data.skillNodesById[22], nil)
		assert.equal(data.skillNodesById[20].tier, 1)
		assert.equal(data.skillNodesById[20].nodeShape, "Circle")
		assert.equal(data.skillNodesById[20].posX, 1)
		assert.equal(data.skillNodesById[20].posY, 0)
		assert.equal(data.skillNodesById[20].iconId, 9004)
		assert.equal(#data.skillNodeList, 18)
		assert.equal(countMap(data.gradeStatMultById), 5)
	end)
end
