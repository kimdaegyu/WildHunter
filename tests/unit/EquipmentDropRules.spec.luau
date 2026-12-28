--!strict

local EquipmentAffixRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentAffixRules")
local EquipmentDropRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentDropRules")

local GRADES = { [1] = 1, [2] = 1, [3] = 1, [4] = 1, [5] = 1 }

local function always(sample: number): () -> number
	return function()
		return sample
	end
end

local function queue(samples: { number }): () -> number
	local index = 0
	return function()
		index += 1
		local sample = samples[index]
		if sample == nil then
			return 0
		end
		return sample
	end
end

local function fixedValue(affixes: { any }?, statKey: string): number?
	if affixes == nil then
		return nil
	end
	for _, entry in affixes do
		if entry.statKey == statKey and entry.isFixed == true then
			return entry.value
		end
	end
	return nil
end

local function assertIdentity(assert: any, affixes: { any }?, slot: string)
	local identity = EquipmentAffixRules.getSlotIdentity(slot)
	assert.truthy(identity)
	assert.truthy(affixes ~= nil and #affixes >= 1)
	local allowed: { [string]: boolean } = {}
	for _, statKey in identity.fixed do
		allowed[statKey] = true
	end
	for _, statKey in identity.random do
		allowed[statKey] = true
	end
	for _, entry in affixes :: { any } do
		assert.truthy(allowed[entry.statKey] == true, entry.statKey)
	end
end

local function mirrored(affixes: { any }?): (number, number, number)
	local damage = 0
	local hp = 0
	local criRate = 0
	for _, entry in affixes or {} do
		if entry.statKey == "AttackPower" then
			damage += entry.value
		elseif entry.statKey == "MaxHP" then
			hp += entry.value
		elseif entry.statKey == "CritRate" then
			criRate += entry.value
		end
	end
	if criRate > 1 then
		criRate = 1
	end
	return damage, hp, criRate
end

local function weaponTemplate(id: number, tier: number, baseDamage: number, overrides: any?): any
	return {
		id = id,
		weaponType = "Greatsword",
		tier = tier,
		baseDamage = baseDamage,
		nameKey = "Weapon.Test",
		fixedBaseOverrides = overrides,
	}
end

local function highGradeShare(magicFind: number): number
	local input = {
		source = "Boss" :: "Boss",
		floor = 1,
		magicFindBonus = magicFind,
		weaponTemplates = { weaponTemplate(1, 1, 40, { AttackPower = 40 }) },
		armorTemplates = {},
		accessoryTemplates = {},
		gradeStatMultById = GRADES,
	}
	local samples = 400
	local high = 0
	for step = 0, samples - 1 do
		local sample = step / samples
		local dropped = EquipmentDropRules.rollDrop(input, "sweep", always(sample))
		if dropped ~= nil and dropped.gradeId >= 4 then
			high += 1
		end
	end
	return high / samples
end

return function(t: any)
	local assert = t.assert

	t.test("field misses, hits, and caps magic find chance at 0.75", function()
		local input = {
			source = "FieldMob" :: "FieldMob",
			floor = 1,
			baseDropChance = 0.12,
			magicFindBonus = 0,
			weaponTemplates = { weaponTemplate(11, 1, 30, { AttackPower = 30 }) },
			armorTemplates = {},
			accessoryTemplates = {},
			gradeStatMultById = GRADES,
		}
		assert.equal(EquipmentDropRules.rollDrop(input, "miss", always(0.12)), nil)
		local hit = EquipmentDropRules.rollDrop(input, "hit", always(0.119))
		assert.truthy(hit)
		assert.equal(hit.category, "Weapon")

		input.magicFindBonus = 0.5
		assert.equal(EquipmentDropRules.rollDrop(input, "still-miss", always(0.18)), nil)
		assert.truthy(EquipmentDropRules.rollDrop(input, "mf-hit", always(0.179)))

		input.magicFindBonus = -2
		assert.equal(EquipmentDropRules.rollDrop(input, "neg", always(0.12)), nil)
		assert.truthy(EquipmentDropRules.rollDrop(input, "neg-hit", always(0.119)))

		input.baseDropChance = 0.5
		input.magicFindBonus = 1
		assert.equal(EquipmentDropRules.rollDrop(input, "cap-miss", always(0.75)), nil)
		assert.truthy(EquipmentDropRules.rollDrop(input, "cap-hit", always(0.749)))
	end)

	t.test("boss drops every category with slot affixes and mirrored accessory totals", function()
		local ring = {
			id = 301,
			slot = "Ring",
			tier = 1,
			sourceBossId = 101,
			dropWeight = 10,
			nameKey = "Acc.Ring",
		}
		local charm = {
			id = 308,
			slot = "Charm",
			tier = 1,
			sourceBossId = 101,
			dropWeight = 10,
			nameKey = "Acc.Charm",
		}
		local input = {
			source = "Boss" :: "Boss",
			floor = 3,
			bossId = 101,
			weaponTemplates = { weaponTemplate(1001, 1, 40, { AttackPower = 40 }) },
			armorTemplates = {
				{
					id = 2001,
					slot = "Head",
					setId = 1,
					tier = 1,
					bonusHP = 0,
					bonusDefense = 20,
					bonusDamage = 0,
					nameKey = "Armor.Head",
					fixedBaseOverrides = { Defense = 20 },
				},
			},
			accessoryTemplates = { ring, charm },
			gradeStatMultById = GRADES,
		}

		local weapon = EquipmentDropRules.rollDrop(input, "w", queue({ 0 }))
		assert.truthy(weapon and weapon.weapon)
		assert.equal(weapon.category, "Weapon")
		assert.equal(weapon.weapon.uid, "w")
		assertIdentity(assert, weapon.weapon.affixes, "Weapon")
		assert.truthy(fixedValue(weapon.weapon.affixes, "AttackPower") ~= nil)

		local armor = EquipmentDropRules.rollDrop(input, "a", queue({ 0.4, 0, 0 }))
		assert.truthy(armor and armor.armor)
		assert.equal(armor.category, "Armor")
		assert.equal(armor.armor.slot, "Head")
		assertIdentity(assert, armor.armor.affixes, "Head")

		local charmDrop = EquipmentDropRules.rollDrop(input, "c", queue({ 0.9, 0, 0.75 }))
		assert.truthy(charmDrop and charmDrop.accessory)
		assert.equal(charmDrop.accessory.slot, "Ring")
		assert.equal(charmDrop.templateId, 301)
		assertIdentity(assert, charmDrop.accessory.affixes, "Ring")
		local shopOnly = {
			id = 309,
			slot = "Earring",
			tier = 1,
			sourceBossId = 101,
			dropWeight = 80,
			isShopOnly = true,
			nameKey = "Acc.Shop",
		}
		local zeroWeight = {
			id = 310,
			slot = "Necklace",
			tier = 1,
			sourceBossId = 101,
			dropWeight = 0,
			nameKey = "Acc.Zero",
		}
		local filtered = {
			source = "Boss" :: "Boss",
			floor = 3,
			bossId = 101,
			weaponTemplates = {},
			armorTemplates = {},
			accessoryTemplates = { ring, charm, shopOnly, zeroWeight },
			gradeStatMultById = GRADES,
		}
		for step = 0, 10 do
			local dropped = EquipmentDropRules.rollDrop(filtered, "filter", always(step / 10))
			assert.truthy(dropped and dropped.accessory)
			assert.equal(dropped.accessory.slot, "Ring")
			assert.equal(dropped.templateId, 301)
		end
		local onlyCharm = {
			source = "Boss" :: "Boss",
			floor = 1,
			weaponTemplates = {},
			armorTemplates = {},
			accessoryTemplates = { charm },
			gradeStatMultById = GRADES,
		}
		assert.equal(EquipmentDropRules.rollDrop(onlyCharm, "none", always(0)), nil)

		local ringDrop = EquipmentDropRules.rollDrop(input, "r", queue({ 0.9, 0, 0.1 }))
		assert.equal(ringDrop.accessory.slot, "Ring")
		local damage, hp, criRate = mirrored(ringDrop.accessory.affixes)
		assert.equal(ringDrop.accessory.damage, damage)
		assert.equal(ringDrop.accessory.hp, hp)
		assert.equal(ringDrop.accessory.criRate, criRate)
		assert.truthy(criRate <= 1)

		local batch = EquipmentDropRules.rollDrops(input, 2, function(category)
			return "batch-" .. category
		end, always(0))
		assert.equal(#batch, 2)
		assert.equal(batch[1].weapon.uid, "batch-Weapon")
	end)

	t.test("higher magic find monotonically raises legendary and mythic share", function()
		local low = highGradeShare(0)
		local mid = highGradeShare(0.5)
		local high = highGradeShare(1)
		assert.truthy(low < mid)
		assert.truthy(mid < high)
	end)

	t.test("tier 2+ weapon and armor bases are not double-scaled", function()
		local tier = 3
		local scale = 1.5 ^ (tier - 1)
		local raw = 200
		local expected = math.floor((raw / scale) * 0.9 * scale + 0.5)
		local doubled = math.floor(raw * 0.9 * scale + 0.5)
		assert.truthy(expected < doubled)

		local function weaponInput(overrides: any, baseDamage: number)
			return {
				source = "Boss" :: "Boss",
				floor = 15,
				weaponTemplates = { weaponTemplate(7, tier, baseDamage, overrides) },
				armorTemplates = {},
				accessoryTemplates = {},
				gradeStatMultById = GRADES,
			}
		end

		local fromRaw = EquipmentDropRules.rollDrop(weaponInput(nil, raw), "raw", always(0))
		local fromNormalized =
			EquipmentDropRules.rollDrop(weaponInput({ AttackPower = raw / scale }, 9999), "norm", always(0))
		assert.equal(fixedValue(fromRaw.weapon.affixes, "AttackPower"), expected)
		assert.equal(fixedValue(fromNormalized.weapon.affixes, "AttackPower"), expected)

		local armorRaw = {
			source = "Boss" :: "Boss",
			floor = 15,
			weaponTemplates = {},
			armorTemplates = {
				{
					id = 8,
					slot = "Torso",
					setId = 2,
					tier = tier,
					bonusHP = raw,
					bonusDefense = 40,
					bonusDamage = 10,
					nameKey = "Armor.Torso",
				},
			},
			accessoryTemplates = {},
			gradeStatMultById = GRADES,
		}
		local armorNorm = {
			source = "Boss" :: "Boss",
			floor = 15,
			weaponTemplates = {},
			armorTemplates = {
				{
					id = 9,
					slot = "Torso",
					setId = 2,
					tier = tier,
					bonusHP = 1,
					bonusDefense = 1,
					bonusDamage = 1,
					nameKey = "Armor.Torso",
					fixedBaseOverrides = {
						MaxHP = raw / scale,
						Defense = 40 / scale,
					},
				},
			},
			accessoryTemplates = {},
			gradeStatMultById = GRADES,
		}
		local rawArmor = EquipmentDropRules.rollDrop(armorRaw, "arm-raw", always(0))
		local normArmor = EquipmentDropRules.rollDrop(armorNorm, "arm-norm", always(0))
		local expectedHp = math.floor((raw / scale) * 0.9 * scale + 0.5)
		local expectedDefense = math.floor((40 / scale) * 0.9 * scale + 0.5)
		assert.equal(fixedValue(rawArmor.armor.affixes, "MaxHP"), expectedHp)
		assert.equal(fixedValue(normArmor.armor.affixes, "MaxHP"), expectedHp)
		assert.equal(fixedValue(rawArmor.armor.affixes, "Defense"), nil)
		assert.equal(fixedValue(normArmor.armor.affixes, "Defense"), nil)
		assert.truthy(expectedDefense > 0)
		assert.truthy(expectedHp < math.floor(raw * 0.9 * scale + 0.5))
	end)

	t.test("empty pools return nil and rolls do not mutate inputs", function()
		local calls = 0
		local function boom(): number
			calls += 1
			error("rng should not run")
		end
		local empty = table.freeze({
			source = "FieldMob" :: "FieldMob",
			floor = 1,
			weaponTemplates = table.freeze({}),
			armorTemplates = table.freeze({}),
			accessoryTemplates = table.freeze({}),
			gradeStatMultById = table.freeze({}),
		})
		assert.equal(EquipmentDropRules.rollDrop(empty, "none", boom), nil)
		assert.equal(#EquipmentDropRules.rollDrops(empty, 3, function()
			return "uid"
		end, boom), 0)
		assert.equal(calls, 0)

		local overrides = table.freeze({ AttackPower = 40 })
		local template = table.freeze({
			id = 1,
			weaponType = "Greatsword",
			tier = 5,
			baseDamage = 80,
			nameKey = "Weapon.Keep",
			fixedBaseOverrides = overrides,
			sentinel = "keep",
		})
		local lowTier = table.freeze(weaponTemplate(2, 1, 10, table.freeze({ AttackPower = 10 })))
		local input = table.freeze({
			source = "FieldMob" :: "FieldMob",
			floor = 1,
			baseDropChance = 1,
			magicFindBonus = 0,
			bossId = 101,
			weaponTemplates = table.freeze({ template, lowTier }),
			armorTemplates = table.freeze({}),
			accessoryTemplates = table.freeze({}),
			gradeStatMultById = table.freeze(GRADES),
			sentinel = "input",
		})
		local dropped = EquipmentDropRules.rollDrop(input, "kept", always(0))
		assert.equal(dropped.templateId, 2)
		assert.equal(template.sentinel, "keep")
		assert.equal(template.baseDamage, 80)
		assert.equal(overrides.AttackPower, 40)
		assert.equal(input.sentinel, "input")
		assert.equal(#input.weaponTemplates, 2)

		local onlyHigh = table.freeze({
			source = "Boss" :: "Boss",
			floor = 1,
			weaponTemplates = table.freeze({ template }),
			armorTemplates = table.freeze({}),
			accessoryTemplates = table.freeze({}),
			gradeStatMultById = GRADES,
		})
		local fallback = EquipmentDropRules.rollDrop(onlyHigh, "fallback", always(0))
		assert.equal(fallback.templateId, 1)
		assert.equal(template.tier, 5)
	end)

	t.test("mythic drop double shifts boss grade weight from common to mythic", function()
		local input = {
			source = "Boss" :: "Boss",
			floor = 1,
			weaponTemplates = { weaponTemplate(1, 1, 40, { AttackPower = 40 }) },
			armorTemplates = {},
			accessoryTemplates = {},
			gradeStatMultById = GRADES,
		}
		local plain = EquipmentDropRules.rollDrop(input, "plain", always(0.90))
		input.mythicDoubleActive = true
		local doubled = EquipmentDropRules.rollDrop(input, "doubled", always(0.90))
		assert.equal(plain.gradeId, 4)
		assert.equal(doubled.gradeId, 5)
	end)

	t.test("skips starter weapons and scales accessory AttackPower from BaseAttackPower", function()
		local starter = weaponTemplate(1000, 1, 18, { AttackPower = 18 })
		starter.canDrop = false
		starter.isStarter = true
		local onlyStarter = {
			source = "Boss" :: "Boss",
			floor = 1,
			weaponTemplates = { starter },
			armorTemplates = {},
			accessoryTemplates = {},
			gradeStatMultById = { [1] = 1, [5] = 4.5 },
		}
		assert.equal(EquipmentDropRules.rollDrop(onlyStarter, "none", always(0)), nil)

		local iron = weaponTemplate(1001, 1, 48, { AttackPower = 48 })
		iron.canDrop = true
		local mixed = {
			source = "FieldMob" :: "FieldMob",
			floor = 1,
			guaranteed = true,
			weaponTemplates = { starter, iron },
			armorTemplates = {},
			accessoryTemplates = {},
			gradeStatMultById = { [1] = 1 },
		}
		for step = 0, 19 do
			local dropped = EquipmentDropRules.rollDrop(mixed, "iron", always(step / 20))
			assert.truthy(dropped ~= nil)
			assert.equal(dropped.templateId, 1001)
			assert.equal(dropped.weapon.templateId, 1001)
		end

		local ring = {
			id = 3001,
			slot = "Ring",
			tier = 1,
			sourceBossId = 101,
			dropWeight = 24,
			nameKey = "Acc.AshFangRing.Name",
			baseAttackPower = 20,
			fixedBaseOverrides = { AttackPower = 20 },
		}
		local accessoryDrop = EquipmentDropRules.rollDrop({
			source = "Boss",
			floor = 1,
			bossId = 101,
			weaponTemplates = {},
			armorTemplates = {},
			accessoryTemplates = { ring },
			gradeStatMultById = { [1] = 1, [2] = 1.35, [3] = 1.85, [4] = 2.75, [5] = 4.5 },
		}, "ring-1", always(0))
		assert.equal(accessoryDrop.category, "Accessory")
		assert.equal(accessoryDrop.gradeId, 1)
		assert.equal(fixedValue(accessoryDrop.accessory.affixes, "AttackPower"), 18)

		local mythic = EquipmentDropRules.rollDrop({
			source = "Boss",
			floor = 1,
			bossId = 101,
			weaponTemplates = {},
			armorTemplates = {},
			accessoryTemplates = { ring },
			gradeStatMultById = { [1] = 1, [2] = 1.35, [3] = 1.85, [4] = 2.75, [5] = 4.5 },
		}, "ring-5", queue({ 0, 0.95, 0, 0 }))
		assert.equal(mythic.gradeId, 5)
		assert.equal(fixedValue(mythic.accessory.affixes, "AttackPower"), 81)
	end)

	t.test("caps ItemStatLevel to FloorMaxItemLv and scales continuous affixes", function()
		assert.near(EquipmentAffixRules.computeItemLevelMultiplier(10), 1.675, 1e-9)
		local iron = weaponTemplate(1001, 1, 48, { AttackPower = 48 })
		iron.canDrop = true
		local dropped = EquipmentDropRules.rollDrop({
			source = "Boss" :: "Boss",
			floor = 1,
			hunterLevel = 50,
			floorMaxItemLv = 10,
			weaponTemplates = { iron },
			armorTemplates = {},
			accessoryTemplates = {},
			gradeStatMultById = { [1] = 1 },
		}, "capped", always(0))
		assert.truthy(dropped ~= nil)
		assert.equal((dropped.weapon :: any).itemLevel, 10)
		local unscaled = EquipmentDropRules.rollDrop({
			source = "Boss" :: "Boss",
			floor = 1,
			hunterLevel = 1,
			floorMaxItemLv = 10,
			weaponTemplates = { iron },
			armorTemplates = {},
			accessoryTemplates = {},
			gradeStatMultById = { [1] = 1 },
		}, "unscaled", always(0))
		assert.truthy(unscaled ~= nil)
		assert.equal((unscaled.weapon :: any).itemLevel, 1)
		local baseAttack = fixedValue(unscaled.weapon.affixes, "AttackPower") :: number
		assert.near(fixedValue(dropped.weapon.affixes, "AttackPower") :: number, baseAttack * 1.675, 1e-6)
	end)

	t.test("filters locked armor and accessory slots and treats Ring as RingL or RingR", function()
		local head = {
			id = 2101,
			slot = "Head",
			setId = 1,
			tier = 1,
			nameKey = "Armor.Head",
			fixedBaseOverrides = { MaxHP = 20 },
		}
		local torso = {
			id = 2102,
			slot = "Torso",
			setId = 1,
			tier = 1,
			nameKey = "Armor.Torso",
			fixedBaseOverrides = { MaxHP = 20 },
		}
		local ring = {
			id = 3001,
			slot = "Ring",
			tier = 1,
			sourceBossId = 101,
			dropWeight = 24,
			nameKey = "Acc.Ring",
			baseAttackPower = 20,
			fixedBaseOverrides = { AttackPower = 20 },
		}
		local lockedTorso = EquipmentDropRules.rollDrop({
			source = "Boss" :: "Boss",
			floor = 1,
			unlockedSlots = { Weapon = true, Charm = true, Head = true },
			weaponTemplates = {},
			armorTemplates = { torso },
			accessoryTemplates = {},
			gradeStatMultById = GRADES,
		}, "locked-torso", always(0))
		assert.equal(lockedTorso, nil)

		local openHead = EquipmentDropRules.rollDrop({
			source = "Boss" :: "Boss",
			floor = 1,
			unlockedSlots = { Weapon = true, Charm = true, Head = true },
			weaponTemplates = {},
			armorTemplates = { head, torso },
			accessoryTemplates = {},
			gradeStatMultById = GRADES,
		}, "open-head", always(0))
		assert.truthy(openHead ~= nil)
		assert.equal(openHead.armor.slot, "Head")

		local lockedRing = EquipmentDropRules.rollDrop({
			source = "Boss" :: "Boss",
			floor = 1,
			bossId = 101,
			unlockedSlots = { Weapon = true, Charm = true, Head = true },
			weaponTemplates = {},
			armorTemplates = {},
			accessoryTemplates = { ring },
			gradeStatMultById = GRADES,
		}, "locked-ring", always(0))
		assert.equal(lockedRing, nil)

		local openRing = EquipmentDropRules.rollDrop({
			source = "Boss" :: "Boss",
			floor = 1,
			bossId = 101,
			unlockedSlots = { Weapon = true, Charm = true, RingL = true },
			weaponTemplates = {},
			armorTemplates = {},
			accessoryTemplates = { ring },
			gradeStatMultById = GRADES,
		}, "open-ring", always(0))
		assert.truthy(openRing ~= nil)
		assert.equal(openRing.accessory.slot, "Ring")
	end)
end
