--!strict
-- Deterministic Diablo drop, boss EHP, and idle-clamp simulation.
-- Seeded LCG only. Real sheet rows come from @lune/fs + CsvParser. Never math.random().

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local EquipmentTableLoader = require("../../src/ReplicatedStorage/Shared/Config/EquipmentTableLoader")
local CombatSessionDomain = require("../../src/ServerScriptService/Server/Domain/CombatSessionDomain")
local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local EquipmentSessionDomain = require("../../src/ServerScriptService/Server/Domain/EquipmentSessionDomain")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")
local EquipmentDropRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentDropRules")
local EquipmentStatsRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentStatsRules")
local MasteryRules = require("../../src/ReplicatedStorage/Shared/Rules/MasteryRules")
local PenIdleRules = require("../../src/ReplicatedStorage/Shared/Rules/PenIdleRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local LOOT_SEED = 73
local FIELD_KILLS = 500
local BOSS_KILLS = 30
local BOSS_ID = 101
local EQUIP_SLOTS = {
	"Weapon",
	"Head",
	"Shoulder",
	"Torso",
	"Bracers",
	"Hands",
	"Belt",
	"Legs",
	"Feet",
	"Necklace",
	"Earring",
	"RingL",
	"RingR",
}

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function constValue(rows: { { [string]: string } }, key: string, fallback: number): number
	for _, row in rows do
		if row.Key == key then
			local value = tonumber(row.Value)
			if value ~= nil and value == value and value > -math.huge and value < math.huge then
				return value
			end
		end
	end
	return fallback
end

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

-- Park-Miller LCG. Returns a float in (0, 1).
local function lcg(seed: number): () -> number
	local state = math.floor(seed) % 2147483647
	if state <= 0 then
		state = 1
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

local function loadEquipment()
	return EquipmentTableLoader.build({
		weapons = readRows("WeaponItemDataSheet.txt"),
		armorParts = readRows("ArmorPartDataSheet.txt"),
		armorSets = readRows("ArmorSetDataSheet.txt"),
		accessories = readRows("AccessoryDataSheet.txt"),
		skillTree = readRows("SkillTreeDataSheet.txt"),
		grades = readRows("GradeDataSheet.txt"),
		hunterLevels = readRows("HunterLevelDataSheet.txt"),
		items = readRows("ItemDataSheet.txt"),
	})
end

local function dropTemplates(data: EquipmentTableLoader.LoadedEquipmentData)
	local weapons: { EquipmentDropRules.WeaponDropTemplate } = {}
	for _, entry in data.weaponList do
		table.insert(weapons, {
			id = entry.id,
			weaponType = entry.weaponType,
			tier = entry.tier,
			baseDamage = entry.baseDamage,
			nameKey = entry.nameKey,
			canDrop = entry.canDrop,
			isStarter = entry.isStarter,
			fixedBaseOverrides = entry.recipe.fixedBaseOverrides,
		})
	end
	local armors: { EquipmentDropRules.ArmorDropTemplate } = {}
	for _, entry in data.armorList do
		table.insert(armors, {
			id = entry.id,
			slot = entry.slot,
			setId = entry.setId,
			tier = entry.tier,
			bonusHP = entry.bonusHP,
			bonusDefense = entry.bonusDefense,
			bonusDamage = entry.bonusDamage,
			nameKey = entry.nameKey,
			fixedBaseOverrides = entry.recipe.fixedBaseOverrides,
		})
	end
	return weapons, armors, data.accessoryTemplates
end

type NotedDrop = {
	drop: EquipmentDropRules.DroppedGear,
	source: "Field" | "Boss",
}

local function rollStream(
	data: EquipmentTableLoader.LoadedEquipmentData,
	magicFind: number,
	fieldChance: number,
	bossCount: number,
	seed: number
): { NotedDrop }
	local weapons, armors, accessories = dropTemplates(data)
	local rng = lcg(seed)
	local uidCounter = 0
	local function nextUid(category: EquipmentDropRules.DroppedGearCategory): string
		uidCounter += 1
		return string.lower(category) .. "-" .. tostring(uidCounter)
	end
	local noted: { NotedDrop } = {}
	local function take(source: "Field" | "Boss", batch: { EquipmentDropRules.DroppedGear })
		for _, drop in batch do
			table.insert(noted, {
				drop = drop,
				source = source,
			})
		end
	end
	for kill = 1, FIELD_KILLS do
		local floorNumber = ((kill - 1) % 15) + 1
		take(
			"Field",
			EquipmentDropRules.rollDrops({
				source = "FieldMob",
				floor = floorNumber,
				magicFindBonus = magicFind,
				baseDropChance = fieldChance,
				weaponTemplates = weapons,
				armorTemplates = armors,
				accessoryTemplates = accessories,
				gradeStatMultById = data.gradeStatMultById,
			}, 1, nextUid, rng)
		)
	end
	for _ = 1, BOSS_KILLS do
		take(
			"Boss",
			EquipmentDropRules.rollDrops({
				source = "Boss",
				floor = 1,
				bossId = BOSS_ID,
				magicFindBonus = magicFind,
				weaponTemplates = weapons,
				armorTemplates = armors,
				accessoryTemplates = accessories,
				gradeStatMultById = data.gradeStatMultById,
			}, bossCount, nextUid, rng)
		)
	end
	return noted
end

local function noteSlots(noted: { NotedDrop }): { [string]: boolean }
	local seen: { [string]: boolean } = {}
	for _, entry in noted do
		local drop = entry.drop
		seen[drop.category] = true
		if drop.weapon ~= nil then
			seen.Weapon = true
		end
		if drop.armor ~= nil then
			seen[drop.armor.slot] = true
		end
		if drop.accessory ~= nil then
			if drop.accessory.slot == "Ring" then
				seen.RingL = true
				seen.RingR = true
			else
				seen[drop.accessory.slot] = true
			end
		end
	end
	return seen
end

local function gradeShare(noted: { NotedDrop }, minGrade: number, source: ("Field" | "Boss")?): (number, number)
	local matched = 0
	local total = 0
	for _, entry in noted do
		if source == nil or entry.source == source then
			total += 1
			if entry.drop.gradeId >= minGrade then
				matched += 1
			end
		end
	end
	if total == 0 then
		return 0, 0
	end
	return matched / total, total
end

local function blankProfile(): DataConfig.PlayerProfile
	local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
	profile.gold = 0
	profile.materials = {}
	profile.weapons = {}
	profile.armors = {}
	profile.accessories = {}
	profile.equippedWeaponUid = nil
	profile.equippedArmor = {}
	profile.equippedAccessories = {}
	profile.hunterLevel = 10
	return profile
end

local function matOf(profile: DataConfig.PlayerProfile, itemId: number): number
	local amount = profile.materials[tostring(itemId)]
	if type(amount) ~= "number" or not isFinite(amount) then
		return 0
	end
	return amount
end

return function(t: any)
	local assert = t.assert
	local data = loadEquipment()
	local consts = readRows("ConstDataSheet.txt")
	local fieldChance = constValue(consts, "FieldMobEquipDropChance", 0.12)
	local bossCount = math.floor(constValue(consts, "BossEquipDropCount", 2))
	local defenseK = constValue(consts, "DefenseConstantK", 250)
	local critCap = constValue(consts, "CritRateCap", 0.80)
	local baseCrit = constValue(consts, "BaseCritRate", 0.05)
	local maxHealPct = constValue(consts, "LifestealMaxHealPctOfMaxHp", 0.3)
	local offlineHours = constValue(consts, "OfflineGoldCapHours", 12)
	local dismantleCfg = EquipmentSessionDomain.buildDismantleConfig(data, consts)

	local function specialLifesteal(): number
		for _, row in readRows("WeaponMoveDataSheet.txt") do
			if row.MoveSlot == "Special" then
				local pct = tonumber(row.LifestealPct)
				if pct ~= nil and isFinite(pct) and pct > 0 then
					return pct
				end
			end
		end
		return 0.1
	end

	t.test("field and boss drops cover 14 slots, magic find lifts legendaries, and salvage funds crafting", function()
		assert.equal(bossCount, 2)
		local plain = rollStream(data, 0, fieldChance, bossCount, LOOT_SEED)
		local boosted = rollStream(data, 0.50, fieldChance, bossCount, LOOT_SEED)
		assert.truthy(#plain > 0, "plain drops")
		assert.truthy(#boosted > 0, "boosted drops")

		local seen = noteSlots(plain)
		for slot, present in noteSlots(boosted) do
			if present then
				seen[slot] = true
			end
		end
		for _, category in { "Weapon", "Armor", "Accessory" } do
			assert.truthy(seen[category], "missing category " .. category)
		end
		local missing = {}
		for _, slot in EQUIP_SLOTS do
			if seen[slot] ~= true then
				table.insert(missing, slot)
			end
		end
		assert.equal(#missing, 0, "missing slots " .. table.concat(missing, ","))

		local plainShare, plainCount = gradeShare(plain, 4, nil)
		local boostedShare, boostedCount = gradeShare(boosted, 4, nil)
		assert.truthy(plainCount >= 40, "plain sample " .. tostring(plainCount))
		assert.truthy(boostedCount >= 40, "boosted sample " .. tostring(boostedCount))
		assert.truthy(
			boostedShare > plainShare,
			string.format("legendary share %.4f vs %.4f", boostedShare, plainShare)
		)

		local fieldMythic, fieldCount = gradeShare(boosted, 5, "Field")
		local plainFieldMythic, plainFieldCount = gradeShare(plain, 5, "Field")
		assert.truthy(fieldCount > 0, "boosted field drops")
		assert.truthy(plainFieldCount > 0, "plain field drops")
		assert.truthy(fieldMythic <= 0.15, string.format("field mythic %.4f", fieldMythic))
		assert.truthy(plainFieldMythic <= 0.15, string.format("plain field mythic %.4f", plainFieldMythic))

		for _, noted in { plain, boosted } do
			for _, entry in noted do
				assert.truthy(isFinite(entry.drop.gradeId))
				local gear = entry.drop.weapon or entry.drop.armor or entry.drop.accessory
				assert.truthy(gear ~= nil)
				if gear ~= nil and gear.affixes ~= nil then
					for _, affix in gear.affixes do
						assert.truthy(isFinite(affix.value), affix.statKey)
					end
				end
				if entry.drop.accessory ~= nil then
					assert.equal(entry.drop.accessory.slot == "Charm", false)
					assert.truthy(entry.drop.templateId < 3007 or entry.drop.templateId > 3008)
				end
			end
		end

		local profile = blankProfile()
		for _, entry in plain do
			local accepted, nextOrReason = EquipmentSessionDomain.grantDroppedEquipment(profile, entry.drop, 200)
			if accepted and type(nextOrReason) == "table" then
				profile = nextOrReason :: DataConfig.PlayerProfile
			else
				assert.equal(nextOrReason, "EquipmentInventoryFull")
				break
			end
		end
		assert.truthy(#profile.weapons + #profile.armors + #profile.accessories > 0)

		local goldGained = 0
		local matRefunds = 0
		for _, category in { "Weapon", "Armor", "Accessory" } do
			local ok, nextOrReason, result = EquipmentSessionDomain.dismantleGearByMaxGrade(
				profile,
				data,
				category :: EquipmentSessionDomain.GearCategory,
				2,
				dismantleCfg,
				{ [BOSS_ID] = 1 }
			)
			if ok and type(nextOrReason) == "table" and result ~= nil then
				profile = nextOrReason :: DataConfig.PlayerProfile
				assert.truthy(isFinite(result.goldGained))
				assert.truthy(isFinite(profile.gold))
				goldGained += result.goldGained
				matRefunds += #result.materialRefunds
				for _, refund in result.materialRefunds do
					assert.truthy(isFinite(refund.count))
					assert.truthy(refund.count > 0)
				end
			else
				assert.equal(nextOrReason, "NothingToDismantle")
			end
		end
		assert.truthy(goldGained > 0, "salvage gold")
		assert.truthy(matRefunds > 0, "salvage mats")
		assert.truthy(isFinite(profile.gold))
		assert.truthy(profile.gold > 0)
		assert.truthy(matOf(profile, 101) >= 4, "bone " .. tostring(matOf(profile, 101)))
		assert.truthy(matOf(profile, 102) >= 2, "hide " .. tostring(matOf(profile, 102)))
		assert.truthy(profile.gold >= 250, "gold " .. tostring(profile.gold))

		local goldBeforeWeapon = profile.gold
		local boneBefore = matOf(profile, 101)
		local hideBefore = matOf(profile, 102)
		local weaponOk, weaponNext, craftedWeapon = EquipmentSessionDomain.craftWeapon(
			profile,
			data,
			1001,
			"craft-wpn",
			function()
				return 0
			end
		)
		assert.truthy(weaponOk, tostring(weaponNext))
		assert.truthy(craftedWeapon ~= nil)
		profile = weaponNext :: DataConfig.PlayerProfile
		assert.truthy(isFinite(profile.gold))
		assert.truthy(profile.gold < goldBeforeWeapon)
		assert.truthy(matOf(profile, 101) < boneBefore)
		assert.equal(craftedWeapon ~= nil and craftedWeapon.uid or "", "craft-wpn")

		local goldBeforeArmor = profile.gold
		local armorOk, armorNext, craftedArmor = EquipmentSessionDomain.craftArmor(
			profile,
			data,
			2001,
			"craft-arm",
			function()
				return 0
			end
		)
		assert.truthy(armorOk, tostring(armorNext))
		assert.truthy(craftedArmor ~= nil)
		profile = armorNext :: DataConfig.PlayerProfile
		assert.truthy(isFinite(profile.gold))
		assert.truthy(profile.gold < goldBeforeArmor)
		assert.truthy(matOf(profile, 101) >= 0)
		assert.truthy(matOf(profile, 102) <= hideBefore)
		assert.equal(craftedArmor ~= nil and craftedArmor.uid or "", "craft-arm")
	end)

	t.test(
		"legendary defense stays inside the K=250 cap and skill heal extends survival without immortality",
		function()
			local hunter = data.hunterLevelsByLevel[1]
			assert.truthy(hunter ~= nil)
			local lifesteal = specialLifesteal()
			assert.truthy(lifesteal > 0)

			local function statsFor(loadout: EquipmentStatsRules.Loadout): EquipmentStatsRules.TotalStats
				return EquipmentStatsRules.computeTotalStats({
					hunterBaseDamage = hunter.baseDamage,
					hunterBaseHP = hunter.baseHP,
					loadout = loadout,
					weaponTemplates = data.weaponTemplatesById,
					armorTemplates = data.armorTemplatesById,
					gradeStatMultById = data.gradeStatMultById,
					armorSets = data.armorSetsById,
					baseCritRate = baseCrit,
					critRateCap = critCap,
					defenseConstantK = defenseK,
				})
			end

			local function bone(id: number, slot: EquipmentStatsRules.ArmorSlot)
				return {
					uid = "starter-" .. slot,
					templateId = id,
					slot = slot,
					setId = 1,
					gradeId = 1,
				}
			end

			local starter = statsFor({
				weapon = {
					uid = "starter-wpn",
					templateId = 1001,
					weaponType = "Greatsword",
					gradeId = 1,
				},
				armor = {
					Head = bone(2001, "Head"),
					Shoulder = bone(2003, "Shoulder"),
					Torso = bone(2002, "Torso"),
					Bracers = bone(2006, "Bracers"),
					Hands = bone(2004, "Hands"),
					Belt = bone(2005, "Belt"),
					Legs = bone(2007, "Legs"),
					Feet = bone(2008, "Feet"),
				},
				accessories = {},
			})

			-- 3*K defense is exactly 75% DR (dmgMult = 0.25) and still takes damage.
			local defenseBudget = defenseK * 3
			local defenseShares = { 100, 100, 100, 90, 90, 90, 90, 90 }
			local defenseSum = 0
			for _, amount in defenseShares do
				defenseSum += amount
			end
			assert.equal(defenseSum, defenseBudget)

			local function wyvern(
				id: number,
				slot: EquipmentStatsRules.ArmorSlot,
				defense: number,
				hp: number,
				healPoints: number
			)
				local affixes: { { statKey: string, value: number, isFixed: boolean } } = {
					{ statKey = "Defense", value = defense, isFixed = true },
					{ statKey = "MaxHP", value = hp, isFixed = true },
				}
				if healPoints > 0 then
					table.insert(affixes, { statKey = "SkillHealBonus", value = healPoints, isFixed = false })
				end
				return {
					uid = "legend-" .. slot,
					templateId = id,
					slot = slot,
					setId = 2,
					gradeId = 4,
					affixes = affixes,
				}
			end

			local legendary = statsFor({
				weapon = {
					uid = "legend-wpn",
					templateId = 1001,
					weaponType = "Greatsword",
					gradeId = 4,
					affixes = {
						{ statKey = "AttackPower", value = 80, isFixed = true },
					},
				},
				armor = {
					Head = wyvern(2101, "Head", defenseShares[1], 250, 0),
					Shoulder = wyvern(2103, "Shoulder", defenseShares[2], 250, 0),
					Torso = wyvern(2102, "Torso", defenseShares[3], 250, 3),
					Bracers = wyvern(2106, "Bracers", defenseShares[4], 250, 0),
					Hands = wyvern(2104, "Hands", defenseShares[5], 250, 0),
					Belt = wyvern(2105, "Belt", defenseShares[6], 250, 2),
					Legs = wyvern(2107, "Legs", defenseShares[7], 250, 0),
					Feet = wyvern(2108, "Feet", defenseShares[8], 250, 0),
				},
				accessories = {},
			})

			assert.equal(legendary.defense, defenseBudget)
			assert.truthy(legendary.defenseDmgMult >= 0.25)
			assert.truthy(legendary.defenseDmgMult > 0)
			assert.truthy(legendary.defenseDmgMult < 1)
			assert.equal(starter.defense, 0)
			assert.equal(starter.defenseDmgMult, 1)
			assert.near(legendary.defenseDmgMult, defenseK / (defenseK + legendary.defense), 1e-9)
			local starterEhp = starter.hp / starter.defenseDmgMult
			local legendaryEhp = legendary.hp / legendary.defenseDmgMult
			assert.truthy(isFinite(starterEhp) and isFinite(legendaryEhp))
			assert.truthy(legendaryEhp > starterEhp, string.format("ehp %.2f vs %.2f", legendaryEhp, starterEhp))
			assert.truthy(legendary.hp > starter.hp)

			local healStage = legendary.stages.SkillHealBonus
			assert.equal(healStage.effectiveLevel, 5)
			assert.equal(healStage.maxLevel, 5)
			assert.equal(healStage.maxPerkActive, true)
			assert.near(healStage.effectValue, 0.60, 1e-9)
			local healMult = 1 + healStage.effectValue

			local opening = CombatSessionDomain.resolvePlayerIncomingDamage(300, legendary.defense, defenseK, nil, 1)
			assert.truthy(opening.hpDamage > 0)
			assert.truthy(opening.hpDamage < 300)
			assert.truthy(opening.mitigatedDamage < 300)

			local now = 20
			local overheal = CombatSessionDomain.computeSpecialHealAndShield(
				100000,
				1,
				false,
				legendary.hp,
				legendary.hp,
				maxHealPct,
				1,
				healMult,
				true,
				nil,
				now
			)
			assert.equal(overheal.hpHealed, 0)
			assert.truthy(overheal.nextShield ~= nil)
			local shield = overheal.nextShield
			assert.truthy(shield ~= nil and shield.amount > 0)
			assert.truthy(shield ~= nil and shield.amount <= legendary.hp * 0.25 + 1e-6)
			assert.equal(shield ~= nil and shield.expiresAt or 0, now + 8)
			local stacked = CombatSessionDomain.computeSpecialHealAndShield(
				100000,
				1,
				false,
				legendary.hp,
				legendary.hp,
				maxHealPct,
				1,
				healMult,
				true,
				shield,
				now
			)
			assert.truthy(stacked.nextShield ~= nil)
			local capped = if stacked.nextShield ~= nil then stacked.nextShield.amount else 0
			assert.truthy(capped <= legendary.hp * 0.25 + 1e-6)
			assert.truthy(capped > legendary.hp * 0.24)
			assert.equal(stacked.nextShield ~= nil and stacked.nextShield.expiresAt or 0, now + 8)

			local pattern = { 150, 180, 210, 240, 270, 300 }
			local function roundsUntilDown(
				stats: EquipmentStatsRules.TotalStats,
				useHeal: boolean,
				mult: number
			): number
				local hp = stats.hp
				local activeShield: CombatSessionDomain.TempShieldState? = nil
				local clock = 0
				for round = 1, 400 do
					clock += 1
					local raw = pattern[((round - 1) % #pattern) + 1]
					local hit = CombatSessionDomain.resolvePlayerIncomingDamage(
						raw,
						stats.defense,
						defenseK,
						activeShield,
						clock
					)
					activeShield = hit.nextShield
					hp -= hit.hpDamage
					if hp <= 0 then
						return round
					end
					if useHeal and round % 3 == 0 then
						local lost = CombatSessionDomain.actualHpLost(8000, 800)
						local healed = CombatSessionDomain.computeSpecialHealAndShield(
							lost,
							lifesteal,
							false,
							hp,
							stats.hp,
							maxHealPct,
							1,
							mult,
							stats.stages.SkillHealBonus.maxPerkActive,
							activeShield,
							clock
						)
						hp = math.min(stats.hp, hp + healed.hpHealed)
						activeShield = healed.nextShield
						if healed.nextShield ~= nil then
							assert.truthy(healed.nextShield.amount <= stats.hp * 0.25 + 1e-6)
							assert.equal(healed.nextShield.expiresAt, clock + 8)
						end
					end
				end
				return 401
			end

			local starterRounds = roundsUntilDown(starter, false, 1)
			local nakedRounds = roundsUntilDown(legendary, false, 1)
			local healedRounds = roundsUntilDown(legendary, true, healMult)
			assert.truthy(starterRounds < 400, "starter survived " .. tostring(starterRounds))
			assert.truthy(nakedRounds < 400, "legendary survived " .. tostring(nakedRounds))
			assert.truthy(healedRounds < 400, "healed legendary survived " .. tostring(healedRounds))
			assert.truthy(
				nakedRounds > starterRounds,
				string.format("tank %d vs starter %d", nakedRounds, starterRounds)
			)
			assert.truthy(healedRounds > nakedRounds, string.format("heal %d vs tank %d", healedRounds, nakedRounds))
		end
	)

	t.test("excess enclosure and dummy points clamp to level 5 and a finite 1.875x offline yield", function()
		assert.equal(offlineHours, 12)
		local hunter = data.hunterLevelsByLevel[1]
		local function token(statKey: string, value: number)
			return { statKey = statKey, value = value, isFixed = false }
		end
		local function armor(slot: EquipmentStatsRules.ArmorSlot, templateId: number, affixes)
			return {
				uid = "slot-" .. slot,
				templateId = templateId,
				slot = slot,
				setId = 1,
				gradeId = 4,
				affixes = affixes,
			}
		end
		local function accessory(equipSlot: string, templateSlot: string, templateId: number, affixes)
			return {
				uid = "slot-" .. equipSlot,
				templateId = templateId,
				slot = templateSlot,
				gradeId = 4,
				affixes = affixes,
				damage = 0,
				hp = 0,
				criRate = 0,
			}
		end

		local stats = EquipmentStatsRules.computeTotalStats({
			hunterBaseDamage = hunter.baseDamage,
			hunterBaseHP = hunter.baseHP,
			loadout = {
				weapon = {
					uid = "slot-weapon",
					templateId = 1001,
					weaponType = "Greatsword",
					gradeId = 4,
					affixes = { token("AttackPower", 20) },
				},
				armor = {
					Head = armor("Head", 2001, { token("Defense", 10) }),
					Shoulder = armor("Shoulder", 2003, { token("MaxHP", 20) }),
					Torso = armor("Torso", 2002, { token("MaxHP", 40) }),
					Bracers = armor("Bracers", 2006, { token("DummyMasteryRate", 2) }),
					Hands = armor("Hands", 2004, { token("AttackPower", 10) }),
					Belt = armor("Belt", 2005, { token("Defense", 10) }),
					Legs = armor("Legs", 2007, { token("MaxHP", 30) }),
					Feet = armor("Feet", 2008, { token("MoveSpeed", 1) }),
				},
				accessories = {
					Necklace = accessory("Necklace", "Necklace", 3005, { token("EnclosureGoldRate", 4) }),
					Earring = accessory("Earring", "Earring", 3003, { token("DummyMasteryRate", 4) }),
					RingL = accessory("RingL", "Ring", 3001, { token("EnclosureGoldRate", 4) }),
					RingR = accessory("RingR", "Ring", 3002, { token("DummyMasteryRate", 4) }),
					Charm = accessory("Charm", "Charm", 3007, {
						token("EnclosureGoldRate", 4),
						token("DummyMasteryRate", 4),
					}),
				},
			},
			weaponTemplates = data.weaponTemplatesById,
			armorTemplates = data.armorTemplatesById,
			gradeStatMultById = data.gradeStatMultById,
			armorSets = data.armorSetsById,
			baseCritRate = baseCrit,
			critRateCap = critCap,
			defenseConstantK = defenseK,
		})

		local goldStage = stats.stages.EnclosureGoldRate
		local masteryStage = stats.stages.DummyMasteryRate
		assert.equal(goldStage.effectiveLevel, 5)
		assert.truthy(goldStage.totalPoints > 5)
		assert.truthy(goldStage.excessPoints > 0)
		assert.equal(goldStage.effectValue, 0.50)
		assert.equal(goldStage.maxPerkActive, true)
		assert.equal(masteryStage.effectiveLevel, 5)
		assert.truthy(masteryStage.totalPoints > 5)
		assert.truthy(masteryStage.excessPoints > 0)
		assert.equal(masteryStage.effectValue, 0.50)
		assert.equal(masteryStage.maxPerkActive, true)
		assert.truthy(isFinite(stats.damage) and isFinite(stats.hp) and isFinite(stats.defense))

		local monsterGps = 0
		local gradeMult = 0
		for _, row in readRows("MonsterDataSheet.txt") do
			if row.Id == "1" then
				monsterGps = tonumber(row.PenGoldPerSec) or 0
			end
		end
		for _, row in readRows("GradeDataSheet.txt") do
			if row.Id == "1" then
				gradeMult = tonumber(row.PenGoldMult) or 0
			end
		end
		local penMult = 0
		local masteryPerHit = 0
		for _, row in readRows("FacilityUpgradeDataSheet.txt") do
			if row.FacilityType == "Pen" and row.Level == "1" then
				penMult = tonumber(row.PenGoldMult) or 0
			elseif row.FacilityType == "Dummy" and row.Level == "1" then
				masteryPerHit = tonumber(row.DummyMasteryPerHit) or 0
			end
		end
		assert.truthy(monsterGps > 0 and gradeMult > 0 and penMult > 0 and masteryPerHit > 0)

		local penConfig: PenIdleRules.PenConfig = {
			maxEggQueue = 4,
			offlineCapSeconds = offlineHours * 3600,
			grades = {
				[1] = { penGoldMult = gradeMult, defaultRollWeight = 1 },
			},
			monsters = {
				[1] = { penGoldPerSec = monsterGps },
			},
			eggs = {},
			penLevels = {
				[1] = {
					upgradeGoldCost = 0,
					penSlots = 4,
					penGoldMult = penMult,
					penHatchSpeedMult = 1,
				},
			},
		}
		local penState: PenIdleRules.PenState = {
			penLevel = 1,
			gold = 0,
			eggs = {},
			deployedMonsters = {
				{ uid = "moss", monsterId = 1, gradeId = 1 },
			},
			inventoryMonsters = {},
			lastGoldTickAt = 0,
		}
		local goldMult = 1 + goldStage.effectValue
		local offlineCapMult = if goldStage.maxPerkActive then 1.25 else 1
		assert.equal(goldMult, 1.5)
		assert.equal(offlineCapMult, 1.25)

		local baseRate = PenIdleRules.calculateGoldPerSec(penState, penConfig)
		local boostedRate = PenIdleRules.calculateGoldPerSec(penState, penConfig, goldMult)
		assert.near(boostedRate, baseRate * 1.5, 1e-6)
		local _, baseline = PenIdleRules.accrueGold(penState, penConfig, 12 * 3600, true, 1, 1)
		local _, offline = PenIdleRules.accrueGold(penState, penConfig, 24 * 3600, true, goldMult, offlineCapMult)
		local _, online = PenIdleRules.accrueGold(penState, penConfig, 24 * 3600, false, goldMult, offlineCapMult)
		assert.truthy(isFinite(baseline) and isFinite(offline) and isFinite(online))
		assert.near(offline, baseline * 1.5 * 1.25, math.max(1e-4, baseline * 1e-8))
		assert.truthy(offline <= baseline * 1.875 + 1e-4)
		assert.truthy(offline < online)
		assert.near(offline, boostedRate * offlineHours * 3600 * 1.25, 1e-4)
		assert.equal(penState.gold, 0)

		local masteryConfig: MasteryRules.MasteryConfig = {
			damagePctPerPoint = 1,
			dummyLevels = {
				[1] = { upgradeGoldCost = 0, masteryPerHit = masteryPerHit },
			},
		}
		local masteryState: MasteryRules.MasteryState = {
			dummyLevel = 1,
			gold = 0,
			masteryByWeapon = {
				Greatsword = 0,
				Hammer = 0,
				DualBlades = 0,
				Staff = 0,
			},
		}
		local plainOk, _, plainTotal = MasteryRules.applyDummyHit(masteryState, masteryConfig, "Greatsword", 4, 1)
		local boostedOk, _, boostedTotal =
			MasteryRules.applyDummyHit(masteryState, masteryConfig, "Greatsword", 4, 1 + masteryStage.effectValue)
		assert.equal(plainOk, true)
		assert.equal(boostedOk, true)
		assert.truthy(plainTotal ~= nil and boostedTotal ~= nil)
		local plainGain = plainTotal :: number
		local boostedGain = boostedTotal :: number
		assert.truthy(isFinite(plainGain) and isFinite(boostedGain))
		assert.near(boostedGain, plainGain * 1.5, 1e-6)
		assert.near(boostedGain, masteryPerHit * 4 * 1.5, 1e-6)
		assert.truthy(boostedGain < plainGain * (1 + masteryStage.totalPoints))
		assert.equal(masteryState.masteryByWeapon.Greatsword, 0)
	end)
end
