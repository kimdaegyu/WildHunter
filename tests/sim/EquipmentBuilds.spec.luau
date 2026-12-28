--!strict
-- Repo-root relative sheet paths. scripts/run-tests.luau is launched from the repository root.

local fs = require("@lune/fs")
local AccessoryDropRules = require("../../src/ReplicatedStorage/Shared/Rules/AccessoryDropRules")
local CraftingRules = require("../../src/ReplicatedStorage/Shared/Rules/CraftingRules")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local EquipmentAffixRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentAffixRules")
local EquipmentStatsRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentStatsRules")
local HunterLevelRules = require("../../src/ReplicatedStorage/Shared/Rules/HunterLevelRules")
local WeightedRollRules = require("../../src/ReplicatedStorage/Shared/Rules/WeightedRollRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local ARMOR_SLOTS = { "Head", "Shoulder", "Torso", "Bracers", "Hands", "Belt", "Legs", "Feet" }
local BONE_PARTS = { 2001, 2002, 2003, 2004 }
local ASH_PARTS = { 2105, 2106, 2107, 2108 }
-- Boss 101 drop template -> equip slot. Charm 3007 is BM shop-only and is equipped from createCharmAffixes.
local ACCESSORY_PLAN = {
	{ templateId = 3001, equipSlot = "RingL" },
	{ templateId = 3002, equipSlot = "RingR" },
	{ templateId = 3003, equipSlot = "Earring" },
	{ templateId = 3005, equipSlot = "Necklace" },
}
local TIER_GROWTH = 1.5

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function numberField(row: { [string]: string }, key: string): number
	local value = tonumber(row[key])
	if value == nil then
		error("missing number " .. key .. "=" .. tostring(row[key]), 2)
	end
	return value
end

local function sampleForId(entries: { WeightedRollRules.WeightedEntry }, id: number): number
	local total = 0
	for _, entry in entries do
		total += entry.weight
	end
	local before = 0
	for _, entry in entries do
		if entry.id == id then
			return (before + entry.weight / 2) / total
		end
		before += entry.weight
	end
	error("missing weight id " .. tostring(id), 2)
end

local function queueRng(samples: { number })
	local index = 0
	return function()
		index += 1
		local sample = samples[index]
		if sample == nil then
			error("rng exhausted at call " .. tostring(index), 2)
		end
		return sample
	end
end

-- Serves `leading` samples first, then 0 forever (deterministic minimum affix rolls after the grade/template draw).
local function leadThenZero(leading: { number })
	local index = 0
	return function()
		index += 1
		return leading[index] or 0
	end
end

local function affixTotal(instance: any, statKey: string): number
	local total = 0
	for _, entry in instance.affixes do
		if entry.statKey == statKey then
			total += entry.value
		end
	end
	return total
end

local function loadM3()
	local grades = {}
	local gradeIds = {}
	local defaultGradeWeights = {}
	for _, row in readRows("GradeDataSheet.txt") do
		local id = numberField(row, "Id")
		grades[id] = { equipStatMult = numberField(row, "EquipStatMult") }
		gradeIds[id] = true
		table.insert(defaultGradeWeights, {
			id = id,
			weight = numberField(row, "DefaultRollWeight"),
		})
	end

	local items = {}
	for _, row in readRows("ItemDataSheet.txt") do
		items[numberField(row, "Id")] = true
	end

	local hunterLevels = {}
	for _, row in readRows("HunterLevelDataSheet.txt") do
		local level = numberField(row, "Level")
		hunterLevels[level] = {
			level = level,
			requiredExp = numberField(row, "RequiredExp"),
			baseHP = numberField(row, "BaseHP"),
			baseDamage = numberField(row, "BaseDamage"),
			skillPointsReward = numberField(row, "SkillPointsReward"),
		}
	end

	local function optionalNumber(row: { [string]: string }, key: string, default: number): number
		local raw = row[key]
		if raw == nil or raw == "" then
			return default
		end
		return numberField(row, key)
	end

	local weapons = {}
	for _, row in readRows("WeaponItemDataSheet.txt") do
		local id = numberField(row, "Id")
		local tier = numberField(row, "Tier")
		local attack = numberField(row, "BaseAttackPower")
		local scale = TIER_GROWTH ^ (tier - 1)
		local isStarter = string.upper(row.IsStarter or "") == "TRUE"
		weapons[id] = {
			id = id,
			weaponType = row.WeaponType,
			tier = tier,
			fixedBaseOverrides = if attack > 0 then { AttackPower = attack / scale } else nil,
			baseDamage = attack,
			baseCriRate = optionalNumber(row, "BaseCriRate", 0),
			isStarter = isStarter,
			canCraft = not isStarter and string.upper(row.CanCraft or "TRUE") ~= "FALSE",
			craftHunterLv = numberField(row, "CraftHunterLv"),
			craftGold = numberField(row, "CraftGold"),
			craftMats = CraftingRules.parseMaterialList(row.CraftMats),
			craftGradeWeights = WeightedRollRules.parseWeightList(row.CraftGradeWeights),
		}
	end

	local armorSets = {}
	for _, row in readRows("ArmorSetDataSheet.txt") do
		local id = numberField(row, "Id")
		armorSets[id] = {
			id = id,
			set2Stat = row.Set2Stat,
			set2Value = numberField(row, "Set2Value"),
			set4Stat = row.Set4Stat,
			set4Value = numberField(row, "Set4Value"),
		}
	end

	local armorParts = {}
	for _, row in readRows("ArmorPartDataSheet.txt") do
		local id = numberField(row, "Id")
		local tier = numberField(row, "Tier")
		local scale = TIER_GROWTH ^ (tier - 1)
		local baseMaxHP = numberField(row, "BaseMaxHP")
		armorParts[id] = {
			id = id,
			slot = row.Slot,
			setId = numberField(row, "SetId"),
			tier = tier,
			fixedBaseOverrides = if baseMaxHP > 0 then { MaxHP = baseMaxHP / scale } else nil,
			unlockHunterLv = numberField(row, "UnlockHunterLv"),
			bonusHP = baseMaxHP,
			bonusDefense = 0,
			bonusDamage = 0,
			bonusCriRate = 0,
			craftGold = numberField(row, "CraftGold"),
			craftMats = CraftingRules.parseMaterialList(row.CraftMats),
			craftGradeWeights = WeightedRollRules.parseWeightList(row.CraftGradeWeights),
		}
	end

	local accessories = {}
	for _, row in readRows("AccessoryDataSheet.txt") do
		local tier = numberField(row, "Tier")
		local scale = TIER_GROWTH ^ (tier - 1)
		local baseAttackPower = optionalNumber(row, "BaseAttackPower", 0)
		local slot = row.Slot
		table.insert(accessories, {
			id = numberField(row, "Id"),
			slot = slot,
			tier = tier,
			sourceBossId = numberField(row, "SourceBossId"),
			dropWeight = numberField(row, "DropWeight"),
			gradeWeights = WeightedRollRules.parseWeightList(row.GradeWeights),
			baseAttackPower = baseAttackPower,
			fixedBaseOverrides = if slot ~= "Charm" and baseAttackPower > 0
				then { AttackPower = baseAttackPower / scale }
				else nil,
			damageMin = 0,
			damageMax = 0,
			hpMin = 0,
			hpMax = 0,
			criRateMin = 0,
			criRateMax = 0,
		})
	end

	local bosses = {}
	for _, row in readRows("MonsterDataSheet.txt") do
		if row.IsBoss == "TRUE" then
			bosses[numberField(row, "Id")] = true
		end
	end

	return {
		grades = grades,
		gradeIds = gradeIds,
		defaultGradeWeights = defaultGradeWeights,
		items = items,
		hunterLevels = hunterLevels,
		weapons = weapons,
		armorSets = armorSets,
		armorParts = armorParts,
		accessories = accessories,
		bosses = bosses,
	}
end

local function assertHigher(assertObj: any, previous, current, label: string)
	assertObj.truthy(current.damage > previous.damage, label .. " damage")
	assertObj.truthy(current.hp > previous.hp, label .. " hp")
	assertObj.truthy(current.criRate > previous.criRate, label .. " criRate")
end

return function(t: any)
	local assert = t.assert

	t.test("keeps M3 equipment references intact", function()
		local data = loadM3()
		for gradeId = 1, 5 do
			assert.truthy(data.gradeIds[gradeId], "grade " .. tostring(gradeId))
			assert.truthy(data.grades[gradeId].equipStatMult > 0)
		end
		assert.equal(data.grades[1].equipStatMult, 1)
		assert.equal(data.grades[5].equipStatMult, 4.5)
		for _, itemId in { 1, 2, 101, 102, 105 } do
			assert.truthy(data.items[itemId], "item " .. tostring(itemId))
		end
		assert.truthy(data.hunterLevels[1] ~= nil)
		assert.truthy(data.hunterLevels[15] ~= nil)

		local function assertMaterials(costs, label: string)
			for _, cost in costs do
				assert.truthy(data.items[cost.itemId], label .. " mat " .. tostring(cost.itemId))
				assert.truthy(cost.count > 0)
			end
		end

		for weaponId = 1001, 1004 do
			local weapon = data.weapons[weaponId]
			assert.truthy(weapon ~= nil, "weapon " .. tostring(weaponId))
			assertMaterials(weapon.craftMats, "weapon " .. tostring(weaponId))
			assert.truthy(#weapon.craftGradeWeights > 0)
			for _, entry in weapon.craftGradeWeights do
				assert.truthy(data.gradeIds[entry.id], "weapon grade " .. tostring(entry.id))
			end
		end

		local slotsBySet = {}
		local countBySet = {}
		for _, part in data.armorParts do
			assert.truthy(data.armorSets[part.setId] ~= nil, "set " .. tostring(part.setId))
			assert.truthy(EquipmentStatsRules.isValidArmorSlot(part.slot), part.slot)
			assertMaterials(part.craftMats, "armor " .. tostring(part.id))
			for _, entry in part.craftGradeWeights do
				assert.truthy(data.gradeIds[entry.id], "armor grade " .. tostring(entry.id))
			end
			if slotsBySet[part.setId] == nil then
				slotsBySet[part.setId] = {}
				countBySet[part.setId] = 0
			end
			slotsBySet[part.setId][part.slot] = true
			countBySet[part.setId] += 1
		end
		for setId in data.armorSets do
			assert.equal(countBySet[setId], 8, "set size " .. tostring(setId))
			for _, slot in ARMOR_SLOTS do
				assert.truthy(slotsBySet[setId][slot], "set " .. tostring(setId) .. " " .. slot)
			end
		end

		assert.truthy(#data.accessories >= 5)
		local charmCount = 0
		for _, accessory in data.accessories do
			if accessory.slot == "Charm" then
				charmCount += 1
			end
		end
		assert.truthy(charmCount >= 2, "Charm templates")
		for _, accessory in data.accessories do
			local shopCharm = accessory.slot == "Charm" or accessory.dropWeight <= 0 or accessory.sourceBossId == 0
			if shopCharm then
				assert.equal(accessory.slot, "Charm")
				assert.equal(accessory.sourceBossId, 0)
				assert.equal(accessory.dropWeight, 0)
				assert.equal(accessory.gradeWeights[1].id, 4)
				assert.equal(accessory.gradeWeights[1].weight, 100)
			else
				assert.truthy(data.bosses[accessory.sourceBossId], "boss " .. tostring(accessory.sourceBossId))
				assert.truthy(accessory.dropWeight > 0)
			end
			for _, entry in accessory.gradeWeights do
				assert.truthy(data.gradeIds[entry.id], "accessory grade " .. tostring(entry.id))
			end
		end
		assert.truthy(data.bosses[101])
	end)

	t.test("scales a seeded boss accessory by grade 5 equip stat multiplier", function()
		local data = loadM3()
		local template = data.accessories[1]
		assert.equal(template.id, 3001)
		local dropWeights = {}
		local gradeMults = {}
		for gradeId, grade in data.grades do
			gradeMults[gradeId] = grade.equipStatMult
		end
		for _, accessory in data.accessories do
			table.insert(dropWeights, { id = accessory.id, weight = accessory.dropWeight })
		end
		local rng = queueRng({
			sampleForId(dropWeights, 3001),
			sampleForId(template.gradeWeights, 5),
			-- Mythic Ring: fixed AttackPower, then CritRate / EnclosureGoldRate / DummyMasteryRate.
			0,
			0,
			0,
			0,
			0,
			0,
		})
		local ok, drop = AccessoryDropRules.rollBossDrop(101, data.accessories, gradeMults, "ash-fang", rng)
		assert.equal(ok, true)
		assert.equal(drop.templateId, 3001)
		assert.equal(drop.gradeId, 5)
		assert.equal(drop.slot, "Ring")
		local mult = data.grades[5].equipStatMult
		assert.equal(#drop.affixes, 4)
		assert.equal(drop.damage, math.floor(template.baseAttackPower * 0.9 * mult + 0.5))
		assert.equal(drop.hp, 0)
		assert.near(drop.criRate, 0.02 * (1 + 0.25 * 4), 1e-6)
		assert.equal(affixTotal(drop, "EnclosureGoldRate"), 1)
		assert.equal(affixTotal(drop, "DummyMasteryRate"), 1)
	end)

	t.test("grows from a starter common build into a mythic hybrid with boss accessories", function()
		local data = loadM3()
		local gradeMults = {}
		for gradeId, grade in data.grades do
			gradeMults[gradeId] = grade.equipStatMult
		end
		local weaponTemplates = {}
		for id, weapon in data.weapons do
			weaponTemplates[id] = { baseDamage = weapon.baseDamage, baseCriRate = weapon.baseCriRate }
		end
		local armorTemplates = {}
		for id, part in data.armorParts do
			armorTemplates[id] = {
				bonusDamage = part.bonusDamage,
				bonusHP = part.bonusHP,
				bonusDefense = part.bonusDefense,
				bonusCriRate = part.bonusCriRate,
			}
		end

		local function statsFor(level: number, loadout)
			local baseHp, baseDamage = HunterLevelRules.getBaseStats(level, data.hunterLevels)
			return EquipmentStatsRules.computeTotalStats({
				hunterBaseDamage = baseDamage,
				hunterBaseHP = baseHp,
				loadout = loadout,
				weaponTemplates = weaponTemplates,
				armorTemplates = armorTemplates,
				gradeStatMultById = gradeMults,
				armorSets = data.armorSets,
				enableSetBonuses = true,
			})
		end

		local wallet = {
			hunterLevel = 1,
			gold = 100000,
			materials = { [101] = 500, [102] = 500, [105] = 500 },
		}
		local spentGold = 0
		local spentMats = { [101] = 0, [102] = 0, [105] = 0 }
		local function remember(recipe)
			spentGold += recipe.craftGold
			for _, cost in recipe.craftMats do
				spentMats[cost.itemId] = (spentMats[cost.itemId] or 0) + cost.count
			end
		end

		local feet = data.armorParts[2108]
		local locked, lockedReason = CraftingRules.canCraft(wallet, feet.unlockHunterLv, feet.craftGold, feet.craftMats)
		assert.equal(locked, false)
		assert.equal(lockedReason, "HunterLevelTooLow")
		assert.falsy(HunterLevelRules.isUnlocked(wallet.hunterLevel, feet.unlockHunterLv))

		local function craftWeapon(id: number, gradeId: number, uid: string)
			local recipe = data.weapons[id]
			local rng = leadThenZero({ sampleForId(recipe.craftGradeWeights, gradeId) })
			local ok, nextWallet, instance =
				CraftingRules.craftWeapon(wallet, recipe, data.defaultGradeWeights, uid, rng, gradeMults)
			assert.equal(ok, true, tostring(nextWallet))
			assert.equal(instance.gradeId, gradeId)
			assert.equal(instance.templateId, id)
			remember(recipe)
			wallet = nextWallet
			return instance
		end

		local function craftArmor(id: number, gradeId: number, uid: string)
			local recipe = data.armorParts[id]
			assert.truthy(HunterLevelRules.isUnlocked(wallet.hunterLevel, recipe.unlockHunterLv))
			local rng = leadThenZero({ sampleForId(recipe.craftGradeWeights, gradeId) })
			local ok, nextWallet, instance =
				CraftingRules.craftArmor(wallet, recipe, data.defaultGradeWeights, uid, rng, gradeMults)
			assert.equal(ok, true, tostring(nextWallet))
			assert.equal(instance.gradeId, gradeId)
			assert.equal(instance.slot, recipe.slot)
			assert.equal(instance.setId, recipe.setId)
			remember(recipe)
			wallet = nextWallet
			return instance
		end

		local commonWeapon = craftWeapon(1001, 1, "starter-greatsword")
		local starter = statsFor(1, { weapon = commonWeapon, armor = {}, accessories = {} })
		local starterHp, starterDamage = HunterLevelRules.getBaseStats(1, data.hunterLevels)
		-- Common weapon at zero RNG: fixed AttackPower = sheet BaseAttackPower * 0.9, and no random line.
		assert.deepEqual(
			commonWeapon.affixes[1],
			{ statKey = "AttackPower", value = math.floor(data.weapons[1001].baseDamage * 0.9 + 0.5), isFixed = true }
		)
		assert.equal(starter.damage, starterDamage + commonWeapon.affixes[1].value)
		assert.equal(starter.hp, starterHp)
		assert.near(starter.criRate, 0.05 + affixTotal(commonWeapon, "CritRate"), 1e-9)

		local expToLevel5 = 0
		local expectedPoints = 0
		for level = 1, 4 do
			expToLevel5 += data.hunterLevels[level].requiredExp
		end
		for level = 2, 5 do
			expectedPoints += data.hunterLevels[level].skillPointsReward
		end
		local progress = HunterLevelRules.addExp({
			hunterLevel = 1,
			hunterExp = 0,
			skillPoints = 0,
		}, data.hunterLevels, expToLevel5)
		assert.equal(progress.state.hunterLevel, 5)
		assert.near(progress.state.hunterExp, 0, 1e-9)
		assert.equal(progress.levelsGained, 4)
		assert.equal(progress.skillPointsGained, expectedPoints)
		assert.equal(progress.state.skillPoints, expectedPoints)
		wallet.hunterLevel = progress.state.hunterLevel
		assert.truthy(HunterLevelRules.isUnlocked(wallet.hunterLevel, feet.unlockHunterLv))

		local mythicWeapon = craftWeapon(1001, 5, "mythic-greatsword")
		local hybridArmor = {}
		for _, partId in BONE_PARTS do
			local piece = craftArmor(partId, 3, "bone-" .. tostring(partId))
			hybridArmor[piece.slot] = piece
		end
		for _, partId in ASH_PARTS do
			local piece = craftArmor(partId, 3, "ash-" .. tostring(partId))
			hybridArmor[piece.slot] = piece
		end
		assert.equal(wallet.gold, 100000 - spentGold)
		assert.equal(wallet.materials[101], 500 - spentMats[101])
		assert.equal(wallet.materials[102], 500 - spentMats[102])
		assert.equal(wallet.materials[105], 500 - spentMats[105])
		assert.equal(wallet.hunterLevel, 5)

		local hybrid = statsFor(5, { weapon = mythicWeapon, armor = hybridArmor, accessories = {} })
		local validHybrid, hybridReason = EquipmentStatsRules.validateLoadout({
			weapon = mythicWeapon,
			armor = hybridArmor,
			accessories = {},
		})
		assert.equal(validHybrid, true)
		assert.equal(hybridReason, nil)
		assert.deepEqual(hybrid.activeSets, { [1] = 4, [2] = 4 })
		assert.equal(hybrid.partBreakMult, 1 + data.armorSets[1].set4Value)
		assert.equal(hybrid.stunMult, 1)
		assertHigher(assert, starter, hybrid, "hybrid")

		local dropWeights = {}
		for _, accessory in data.accessories do
			if accessory.sourceBossId == 101 then
				table.insert(dropWeights, { id = accessory.id, weight = accessory.dropWeight })
			end
		end
		local samples = {}
		for _, plan in ACCESSORY_PLAN do
			local gradeWeights = nil
			for _, accessory in data.accessories do
				if accessory.id == plan.templateId then
					gradeWeights = accessory.gradeWeights
				end
			end
			table.insert(samples, sampleForId(dropWeights, plan.templateId))
			table.insert(samples, sampleForId(gradeWeights, 1))
		end
		-- Template/grade samples are interleaved with zero-RNG affix rolls, so serve them per drop.
		local sampleIndex = 0
		local equipped = {}
		for _, plan in ACCESSORY_PLAN do
			local rng = leadThenZero({ samples[sampleIndex + 1], samples[sampleIndex + 2] })
			sampleIndex += 2
			local ok, drop = AccessoryDropRules.rollBossDrop(
				101,
				data.accessories,
				gradeMults,
				"acc-" .. tostring(plan.templateId),
				rng
			)
			assert.equal(ok, true)
			assert.equal(drop.templateId, plan.templateId)
			assert.equal(drop.gradeId, 1)
			assert.equal(#drop.affixes, 1)
			assert.equal(drop.affixes[1].isFixed, true)
			equipped[plan.equipSlot] = drop
		end
		equipped.Charm = {
			uid = "acc-3007",
			templateId = 3007,
			slot = "Charm",
			gradeId = 4,
			affixes = EquipmentAffixRules.createCharmAffixes(),
			damage = 0,
			hp = 0,
			criRate = 0,
		}

		local loadout = { weapon = mythicWeapon, armor = hybridArmor, accessories = equipped }
		local valid, reason = EquipmentStatsRules.validateLoadout(loadout)
		assert.equal(valid, true)
		assert.equal(reason, nil)
		local crowned = statsFor(5, loadout)
		-- Grade 1 rings, earring, and necklace each add BaseAttackPower * 0.9. Charm adds Enclosure +1.
		assert.truthy(crowned.damage >= hybrid.damage + 32)
		assert.equal(crowned.stages.EnclosureGoldRate.totalPoints, 1)
		assert.equal(crowned.stages.MythicDropDouble.effectiveLevel, 1)
		assert.truthy(crowned.hp >= hybrid.hp)
		assert.truthy(crowned.criRate >= hybrid.criRate)
		assert.truthy(crowned.damage == crowned.damage and crowned.damage < math.huge)
		assert.truthy(crowned.criRate <= 0.8)
	end)
end
