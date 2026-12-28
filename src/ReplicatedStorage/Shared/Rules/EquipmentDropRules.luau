--!strict
-- Diablo field and boss gear rolls. Grade, tier, and slot-identity affixes are pure.
-- `rng` is injected and returns a float in [0, 1). Caller tables are never written.

local loadModule = require :: any
local WeightedRollRules = if script
	then require((script.Parent :: any).WeightedRollRules)
	else loadModule("./WeightedRollRules")
local EquipmentAffixRules = if script
	then require((script.Parent :: any).EquipmentAffixRules)
	else loadModule("./EquipmentAffixRules")
local CraftingRules = if script then require((script.Parent :: any).CraftingRules) else loadModule("./CraftingRules")
local AccessoryDropRules = if script
	then require((script.Parent :: any).AccessoryDropRules)
	else loadModule("./AccessoryDropRules")

local EquipmentDropRules = {}

export type DropSource = "FieldMob" | "Boss"
export type DroppedGearCategory = "Weapon" | "Armor" | "Accessory"

export type WeaponDropTemplate = {
	id: number,
	weaponType: CraftingRules.WeaponType,
	tier: number,
	baseDamage: number,
	nameKey: string?,
	canDrop: boolean?,
	isStarter: boolean?,
	fixedBaseOverrides: { [EquipmentAffixRules.ContinuousStatKey]: number }?,
}

export type ArmorDropTemplate = {
	id: number,
	slot: CraftingRules.ArmorSlot,
	setId: number,
	tier: number,
	bonusHP: number,
	bonusDefense: number?,
	bonusDamage: number,
	nameKey: string?,
	fixedBaseOverrides: { [EquipmentAffixRules.ContinuousStatKey]: number }?,
}

export type AccessoryDropTemplate = {
	id: number,
	slot: AccessoryDropRules.AccessoryTemplateSlot,
	tier: number?,
	sourceBossId: number,
	dropWeight: number,
	nameKey: string?,
	baseAttackPower: number?,
	fixedBaseOverrides: { [EquipmentAffixRules.ContinuousStatKey]: number }?,
	isShopOnly: boolean?,
}

export type DropRollInput = {
	source: DropSource,
	floor: number,
	bossId: number?,
	magicFindBonus: number?,
	baseDropChance: number?,
	guaranteed: boolean?,
	weaponTemplates: { WeaponDropTemplate },
	armorTemplates: { ArmorDropTemplate },
	accessoryTemplates: { AccessoryDropTemplate },
	gradeStatMultById: { [number]: number },
	mythicDoubleActive: boolean?,
	hunterLevel: number?,
	floorMaxItemLv: number?,
	unlockedSlots: { [string]: boolean }?,
}

export type DroppedGear = {
	category: DroppedGearCategory,
	templateId: number,
	nameKey: string?,
	weapon: CraftingRules.WeaponInstance?,
	armor: CraftingRules.ArmorInstance?,
	accessory: AccessoryDropRules.AccessoryInstance?,
	gradeId: number,
}

local TIER_GROWTH = 1.5
local FIELD_CHANCE = 0.12
local CHANCE_CAP = 0.75
local FIELD_CATEGORY = { 20, 65, 15 }
local BOSS_CATEGORY = { 25, 35, 40 }
local FIELD_GRADE = { 52, 28, 13, 5.5, 1.5 }
local BOSS_GRADE = { 20, 30, 26, 16, 8 }
local CATEGORIES: { DroppedGearCategory } = { "Weapon", "Armor", "Accessory" }

local WEAPON_TYPES: { [string]: boolean } = {
	Greatsword = true,
	Hammer = true,
	DualBlades = true,
	Staff = true,
}

local ARMOR_SLOTS: { [string]: boolean } = {
	Head = true,
	Shoulder = true,
	Torso = true,
	Bracers = true,
	Hands = true,
	Belt = true,
	Legs = true,
	Feet = true,
}

local ACCESSORY_SLOTS: { [string]: boolean } = {
	Ring = true,
	Earring = true,
	Necklace = true,
	Charm = true,
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function magicFindOf(value: any): number
	if isFinite(value) and value > 0 then
		return value
	end
	return 0
end

local function templateTier(template: any): number
	local tier = template.tier
	if isFinite(tier) and tier >= 1 then
		return tier
	end
	return 1
end

local function targetTier(floor: any): number
	local safe = if isFinite(floor) then floor else 1
	return math.max(1, math.ceil(safe / 3))
end

local function nameKeyOf(template: any): string?
	local nameKey = template.nameKey
	if type(nameKey) == "string" and nameKey ~= "" then
		return nameKey
	end
	return nil
end

local function positiveId(value: any): number?
	if type(value) == "number" and value >= 1 and value < math.huge and value % 1 == 0 then
		return value
	end
	return nil
end

local function usable(template: any, category: DroppedGearCategory): boolean
	if type(template) ~= "table" or positiveId(template.id) == nil then
		return false
	end
	if category == "Weapon" then
		if template.canDrop == false or template.isStarter == true then
			return false
		end
		return type(template.weaponType) == "string" and WEAPON_TYPES[template.weaponType] == true
	end
	if category == "Armor" then
		return type(template.slot) == "string"
			and ARMOR_SLOTS[template.slot] == true
			and positiveId(template.setId) ~= nil
	end
	if type(template.slot) ~= "string" or ACCESSORY_SLOTS[template.slot] ~= true then
		return false
	end
	if template.slot == "Charm" or template.isShopOnly == true then
		return false
	end
	local dropWeight = template.dropWeight
	if type(dropWeight) == "number" and dropWeight <= 0 then
		return false
	end
	return true
end

local function sourceList(input: any, category: DroppedGearCategory): { any }
	if type(input) ~= "table" then
		return {}
	end
	local list = if category == "Weapon"
		then input.weaponTemplates
		elseif category == "Armor" then input.armorTemplates
		else input.accessoryTemplates
	if type(list) ~= "table" then
		return {}
	end
	return list
end

local function slotUnlocked(
	unlockedSlots: { [string]: boolean }?,
	category: DroppedGearCategory,
	template: any
): boolean
	if type(unlockedSlots) ~= "table" then
		return true
	end
	if category == "Weapon" then
		return unlockedSlots.Weapon ~= false
	end
	if category == "Armor" then
		return unlockedSlots[template.slot] == true
	end
	if template.slot == "Charm" then
		return unlockedSlots.Charm ~= false
	end
	if template.slot == "Ring" then
		return unlockedSlots.RingL == true or unlockedSlots.RingR == true
	end
	return unlockedSlots[template.slot] == true
end

local function resolveItemLevel(input: any): number
	local hunterLevel = 1
	if type(input) == "table" and isFinite(input.hunterLevel) then
		hunterLevel = input.hunterLevel
	end
	local floorMax = 99
	if type(input) == "table" and isFinite(input.floorMaxItemLv) then
		floorMax = input.floorMaxItemLv
	end
	return math.clamp(math.min(hunterLevel, floorMax), 1, 99)
end

local function scaleContinuousAffixes(affixes: { EquipmentAffixRules.AffixEntry }, itemLevel: number)
	local mult = EquipmentAffixRules.computeItemLevelMultiplier(itemLevel)
	for _, entry in affixes do
		if entry.statKey == "AttackPower" or entry.statKey == "MaxHP" or entry.statKey == "Defense" then
			if isFinite(entry.value) then
				entry.value *= mult
			end
		end
	end
end

local function eligiblePool(
	list: { any },
	category: DroppedGearCategory,
	tierCap: number,
	unlockedSlots: { [string]: boolean }?
): { any }
	local filtered: { any } = {}
	local fallback: { any } = {}
	for index = 1, #list do
		local template = list[index]
		if usable(template, category) and slotUnlocked(unlockedSlots, category, template) then
			table.insert(fallback, template)
			if templateTier(template) <= tierCap then
				table.insert(filtered, template)
			end
		end
	end
	if #filtered > 0 then
		return filtered
	end
	return fallback
end

local function categoryWeights(source: DropSource, pools: { [string]: { any } }): { WeightedRollRules.WeightedEntry }
	local base = if source == "Boss" then BOSS_CATEGORY else FIELD_CATEGORY
	local entries: { WeightedRollRules.WeightedEntry } = {}
	for index, category in CATEGORIES do
		if #pools[category] > 0 then
			table.insert(entries, {
				id = index,
				weight = base[index],
			})
		end
	end
	return entries
end

local function gradeEntries(
	source: DropSource,
	magicFind: number,
	mythicDoubleActive: boolean?
): { WeightedRollRules.WeightedEntry }
	local base = if source == "Boss" then BOSS_GRADE else FIELD_GRADE
	local entries: { WeightedRollRules.WeightedEntry } = {}
	for grade = 1, 5 do
		local weight = base[grade]
		if grade >= 2 then
			weight *= 1 + magicFind * (grade - 1) * 0.5
		end
		table.insert(entries, {
			id = grade,
			weight = weight,
		})
	end
	return EquipmentAffixRules.applyMythicDoubleWeights(entries, mythicDoubleActive)
end

local function normalizeBase(value: any, tier: number): number?
	if not isFinite(value) or value <= 0 then
		return nil
	end
	local scale = TIER_GROWTH ^ (tier - 1)
	if not isFinite(scale) or scale <= 0 then
		return nil
	end
	local base = value / scale
	if not isFinite(base) or base <= 0 then
		return nil
	end
	return base
end

local function affixOverrides(template: any, category: DroppedGearCategory, tier: number): any
	if type(template.fixedBaseOverrides) == "table" then
		return template.fixedBaseOverrides
	end
	local overrides: { [string]: number } = {}
	if category == "Weapon" then
		local attack = normalizeBase(template.baseDamage, tier)
		if attack ~= nil then
			overrides.AttackPower = attack
		end
	elseif category == "Armor" then
		local hp = normalizeBase(template.bonusHP, tier)
		local defense = normalizeBase(template.bonusDefense, tier)
		local attack = normalizeBase(template.bonusDamage, tier)
		if hp ~= nil then
			overrides.MaxHP = hp
		end
		if defense ~= nil then
			overrides.Defense = defense
		end
		if attack ~= nil then
			overrides.AttackPower = attack
		end
	end
	return overrides
end

local function templateWeight(template: any, category: DroppedGearCategory, maxTier: number, bossId: number?): number
	local weight = if templateTier(template) == maxTier then 3 else 1
	if category ~= "Accessory" then
		return weight
	end
	local dropWeight = template.dropWeight
	if not isFinite(dropWeight) or dropWeight < 1 then
		dropWeight = 1
	end
	weight *= dropWeight
	if bossId ~= nil and template.sourceBossId == bossId then
		weight *= 2
	end
	return weight
end

local function pickTemplate(pool: { any }, category: DroppedGearCategory, bossId: number?, rng: () -> number): any
	local maxTier = 1
	for _, template in pool do
		local tier = templateTier(template)
		if tier > maxTier then
			maxTier = tier
		end
	end
	local entries: { WeightedRollRules.WeightedEntry } = {}
	for index, template in pool do
		table.insert(entries, {
			id = index,
			weight = templateWeight(template, category, maxTier, bossId),
		})
	end
	return pool[WeightedRollRules.roll(entries, rng)]
end

local function mirrorTotals(affixes: { EquipmentAffixRules.AffixEntry }): (number, number, number)
	local damage = 0
	local hp = 0
	local criRate = 0
	for _, entry in affixes do
		if entry.statKey == "AttackPower" then
			damage += entry.value
		elseif entry.statKey == "MaxHP" then
			hp += entry.value
		elseif entry.statKey == "CritRate" then
			criRate += entry.value
		end
	end
	if not isFinite(criRate) or criRate < 0 then
		criRate = 0
	elseif criRate > 1 then
		criRate = 1
	end
	if not isFinite(damage) or damage < 0 then
		damage = 0
	end
	if not isFinite(hp) or hp < 0 then
		hp = 0
	end
	return damage, hp, criRate
end

local function rollOnce(input: any, uid: string, rng: () -> number): DroppedGear?
	local source: DropSource = if type(input) == "table" and input.source == "Boss" then "Boss" else "FieldMob"
	local tierCap = targetTier(if type(input) == "table" then input.floor else 1)
	local unlockedSlots = if type(input) == "table" then input.unlockedSlots else nil
	local pools: { [string]: { any } } = {
		Weapon = eligiblePool(sourceList(input, "Weapon"), "Weapon", tierCap, unlockedSlots),
		Armor = eligiblePool(sourceList(input, "Armor"), "Armor", tierCap, unlockedSlots),
		Accessory = eligiblePool(sourceList(input, "Accessory"), "Accessory", tierCap, unlockedSlots),
	}
	local categories = categoryWeights(source, pools)
	if #categories == 0 then
		return nil
	end

	local magicFind = magicFindOf(if type(input) == "table" then input.magicFindBonus else 0)
	local mythicDoubleActive = type(input) == "table" and input.mythicDoubleActive == true
	local guaranteed = type(input) == "table" and input.guaranteed == true
	if source == "FieldMob" and not guaranteed then
		local base = FIELD_CHANCE
		if type(input) == "table" and isFinite(input.baseDropChance) then
			base = input.baseDropChance
		end
		local chance = math.clamp(base * (1 + magicFind), 0, CHANCE_CAP)
		if rng() >= chance then
			return nil
		end
	end

	local category = CATEGORIES[WeightedRollRules.roll(categories, rng)]
	local gradeId = WeightedRollRules.roll(gradeEntries(source, magicFind, mythicDoubleActive), rng)
	local bossId = if type(input) == "table" then positiveId(input.bossId) else nil
	local template = pickTemplate(pools[category], category, bossId, rng)
	local tier = templateTier(template)
	local affixes = EquipmentAffixRules.rollAffixes({
		slot = if category == "Weapon" then "Weapon" else template.slot,
		gradeId = gradeId,
		tier = tier,
		gradeStatMultById = if type(input) == "table" then input.gradeStatMultById else nil,
		fixedBaseOverrides = affixOverrides(template, category, tier),
	}, rng)
	local itemLevel = resolveItemLevel(input)
	scaleContinuousAffixes(affixes, itemLevel)
	local storedAffixes = if #affixes > 0 then affixes else nil
	local nameKey = nameKeyOf(template)
	local templateId = template.id :: number

	if category == "Weapon" then
		return {
			category = "Weapon",
			templateId = templateId,
			nameKey = nameKey,
			gradeId = gradeId,
			weapon = {
				uid = uid,
				templateId = templateId,
				weaponType = template.weaponType,
				gradeId = gradeId,
				affixes = storedAffixes,
				itemLevel = itemLevel,
			} :: any,
		}
	end
	if category == "Armor" then
		return {
			category = "Armor",
			templateId = templateId,
			nameKey = nameKey,
			gradeId = gradeId,
			armor = {
				uid = uid,
				templateId = templateId,
				slot = template.slot,
				setId = template.setId,
				gradeId = gradeId,
				affixes = storedAffixes,
				itemLevel = itemLevel,
			} :: any,
		}
	end

	local damage, hp, criRate = mirrorTotals(affixes)
	return {
		category = "Accessory",
		templateId = templateId,
		nameKey = nameKey,
		gradeId = gradeId,
		accessory = {
			uid = uid,
			templateId = templateId,
			slot = template.slot,
			gradeId = gradeId,
			affixes = storedAffixes,
			damage = damage,
			hp = hp,
			criRate = criRate,
			itemLevel = itemLevel,
		} :: any,
	}
end

local function stampUid(dropped: DroppedGear, uid: string)
	if dropped.weapon ~= nil then
		dropped.weapon.uid = uid
	elseif dropped.armor ~= nil then
		dropped.armor.uid = uid
	elseif dropped.accessory ~= nil then
		dropped.accessory.uid = uid
	end
end

function EquipmentDropRules.rollDrop(input: DropRollInput, uid: string, rng: () -> number): DroppedGear?
	if type(rng) ~= "function" then
		return nil
	end
	local safeUid = if type(uid) == "string" then uid else ""
	return rollOnce(input, safeUid, rng)
end

function EquipmentDropRules.rollDrops(
	input: DropRollInput,
	count: number,
	nextUid: (category: DroppedGearCategory) -> string,
	rng: () -> number
): { DroppedGear }
	local drops: { DroppedGear } = {}
	if type(rng) ~= "function" or type(nextUid) ~= "function" or not isFinite(count) or count < 1 then
		return drops
	end
	local rolls = math.floor(count)
	for _ = 1, rolls do
		local dropped = rollOnce(input, "drop", rng)
		if dropped ~= nil then
			local uid = nextUid(dropped.category)
			if type(uid) == "string" and uid ~= "" then
				stampUid(dropped, uid)
				table.insert(drops, dropped)
			end
		end
	end
	return drops
end

return EquipmentDropRules
