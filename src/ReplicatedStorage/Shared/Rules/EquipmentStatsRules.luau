--!strict
-- Loadout validation and the unified hunter / weapon / armor / accessory stat resolver.
-- Set bonuses apply once at 2 pieces and once at 4 pieces, including 4+4 and 4+2+2 hybrids.
-- Damage multipliers go through BigNumberRules so mastery scales stay finite up to 1e250.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")
local CraftingRules = if script then require((script.Parent :: any).CraftingRules) else loadModule("./CraftingRules")
local AccessoryDropRules = if script
	then require((script.Parent :: any).AccessoryDropRules)
	else loadModule("./AccessoryDropRules")

local EquipmentStatsRules = {}

export type ArmorSlot = CraftingRules.ArmorSlot
export type AccessoryEquipSlot = "RingL" | "RingR" | "EarringL" | "EarringR" | "Necklace"

export type Loadout = {
	weapon: CraftingRules.WeaponInstance?,
	armor: { [ArmorSlot]: CraftingRules.ArmorInstance? },
	accessories: { [AccessoryEquipSlot]: AccessoryDropRules.AccessoryInstance? },
}

export type SetBonusStat =
	"DamagePct"
	| "HPPct"
	| "CriRateAdd"
	| "PartBreakPct"
	| "StunPct"
	| "DodgeCooldownReducePct"
	| "CritDamageAdd"

export type ArmorSetConfig = {
	id: number,
	set2Stat: SetBonusStat,
	set2Value: number,
	set4Stat: SetBonusStat,
	set4Value: number,
}

export type WeaponTemplateStats = {
	baseDamage: number,
	baseCriRate: number,
}

export type ArmorTemplateStats = {
	bonusDamage: number,
	bonusHP: number,
	bonusCriRate: number,
}

export type TotalStatsInput = {
	hunterBaseDamage: number,
	hunterBaseHP: number,
	loadout: Loadout,
	weaponTemplates: { [number]: WeaponTemplateStats },
	armorTemplates: { [number]: ArmorTemplateStats },
	gradeStatMultById: { [number]: number },
	armorSets: { [number]: ArmorSetConfig },
	skillDamageMult: number?,
	skillCriRateAdd: number?,
	masteryDamageMult: number?,
}

export type TotalStats = {
	damage: number,
	hp: number,
	criRate: number,
	partBreakMult: number,
	stunMult: number,
	critDamageAdd: number,
	dodgeCooldownReduceAdd: number,
	activeSets: { [number]: number },
}

local ARMOR_SLOTS: { ArmorSlot } = { "Head", "Torso", "Shoulder", "Hands", "UpperArm", "LowerArm", "Legs", "Feet" }

local ARMOR_SLOT_SET: { [string]: boolean } = {
	Head = true,
	Torso = true,
	Shoulder = true,
	Hands = true,
	UpperArm = true,
	LowerArm = true,
	Legs = true,
	Feet = true,
}

local ACCESSORY_EQUIP_SLOTS: { AccessoryEquipSlot } = { "RingL", "RingR", "EarringL", "EarringR", "Necklace" }

local ACCESSORY_TEMPLATE_BY_EQUIP: { [string]: string } = {
	RingL = "Ring",
	RingR = "Ring",
	EarringL = "Earring",
	EarringR = "Earring",
	Necklace = "Necklace",
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function EquipmentStatsRules.isValidArmorSlot(slot: string): boolean
	return type(slot) == "string" and ARMOR_SLOT_SET[slot] == true
end

function EquipmentStatsRules.canEquipAccessoryInSlot(
	equipSlot: AccessoryEquipSlot,
	item: AccessoryDropRules.AccessoryInstance
): boolean
	return ACCESSORY_TEMPLATE_BY_EQUIP[equipSlot] == item.slot
end

function EquipmentStatsRules.validateLoadout(loadout: Loadout): (boolean, string?)
	for slot, piece in loadout.armor do
		if piece ~= nil and (not EquipmentStatsRules.isValidArmorSlot(slot) or piece.slot ~= slot) then
			return false, "ArmorSlotMismatch"
		end
	end

	for slot, item in loadout.accessories do
		if item ~= nil then
			local templateSlot = ACCESSORY_TEMPLATE_BY_EQUIP[slot]
			local compatible = templateSlot ~= nil and EquipmentStatsRules.canEquipAccessoryInSlot(slot, item)
			if not compatible then
				return false, "AccessorySlotMismatch"
			end
		end
	end

	local seenUid: { [string]: boolean } = {}
	for _, slot in ACCESSORY_EQUIP_SLOTS do
		local item = loadout.accessories[slot]
		if item ~= nil then
			if seenUid[item.uid] then
				return false, "DuplicateAccessoryUid"
			end
			seenUid[item.uid] = true
		end
	end

	return true, nil
end

function EquipmentStatsRules.resolveSetCounts(
	armor: { [ArmorSlot]: CraftingRules.ArmorInstance? }
): { [number]: number }
	local counts: { [number]: number } = {}
	for _, slot in ARMOR_SLOTS do
		local piece = armor[slot]
		if piece ~= nil then
			counts[piece.setId] = (counts[piece.setId] or 0) + 1
		end
	end
	return counts
end

local function gradeMultiplier(gradeStatMultById: { [number]: number }, gradeId: number): number
	local mult = gradeStatMultById[gradeId]
	if not isFiniteNumber(mult) then
		return 1
	end
	return mult
end

local function optionalMultiplier(value: number?): number
	if value == nil then
		return 1
	end
	return value
end

type BonusBucket = {
	damagePct: number,
	hpPct: number,
	criRate: number,
	partBreakPct: number,
	stunPct: number,
	critDamage: number,
	dodgeCooldownReduce: number,
}

local function addSetStat(bucket: BonusBucket, statName: string, value: number)
	if not isFiniteNumber(value) then
		return
	end
	if statName == "DamagePct" then
		bucket.damagePct += value
	elseif statName == "HPPct" then
		bucket.hpPct += value
	elseif statName == "CriRateAdd" then
		bucket.criRate += value
	elseif statName == "PartBreakPct" then
		bucket.partBreakPct += value
	elseif statName == "StunPct" then
		bucket.stunPct += value
	elseif statName == "DodgeCooldownReducePct" then
		bucket.dodgeCooldownReduce += value
	elseif statName == "CritDamageAdd" then
		bucket.critDamage += value
	end
end

local function collectSetBonuses(activeSets: { [number]: number }, armorSets: { [number]: ArmorSetConfig }): BonusBucket
	local bucket: BonusBucket = {
		damagePct = 0,
		hpPct = 0,
		criRate = 0,
		partBreakPct = 0,
		stunPct = 0,
		critDamage = 0,
		dodgeCooldownReduce = 0,
	}
	for setId, count in activeSets do
		local config = armorSets[setId]
		if config ~= nil and count >= 2 then
			addSetStat(bucket, config.set2Stat, config.set2Value)
		end
		if config ~= nil and count >= 4 then
			addSetStat(bucket, config.set4Stat, config.set4Value)
		end
	end
	return bucket
end

function EquipmentStatsRules.computeTotalStats(input: TotalStatsInput): TotalStats
	local loadout = input.loadout
	local activeSets = EquipmentStatsRules.resolveSetCounts(loadout.armor)
	local bonuses = collectSetBonuses(activeSets, input.armorSets)

	local flatDamage = if isFiniteNumber(input.hunterBaseDamage) then input.hunterBaseDamage else 0
	local flatHp = if isFiniteNumber(input.hunterBaseHP) then input.hunterBaseHP else 0
	local criRate = 0

	local weapon = loadout.weapon
	if weapon ~= nil then
		local template = input.weaponTemplates[weapon.templateId]
		local mult = gradeMultiplier(input.gradeStatMultById, weapon.gradeId)
		if template ~= nil then
			flatDamage += template.baseDamage * mult
			criRate += template.baseCriRate
		end
	end

	for _, slot in ARMOR_SLOTS do
		local piece = loadout.armor[slot]
		if piece ~= nil then
			local template = input.armorTemplates[piece.templateId]
			local mult = gradeMultiplier(input.gradeStatMultById, piece.gradeId)
			if template ~= nil then
				flatDamage += template.bonusDamage * mult
				flatHp += template.bonusHP * mult
				criRate += template.bonusCriRate * mult
			end
		end
	end

	for _, slot in ACCESSORY_EQUIP_SLOTS do
		local item = loadout.accessories[slot]
		if item ~= nil then
			flatDamage += item.damage
			flatHp += item.hp
			criRate += item.criRate
		end
	end

	criRate += bonuses.criRate + (input.skillCriRateAdd or 0)
	if not isFiniteNumber(criRate) or criRate < 0 then
		criRate = 0
	elseif criRate > 1 then
		criRate = 1
	end

	local skillMult = optionalMultiplier(input.skillDamageMult)
	local masteryMult = optionalMultiplier(input.masteryDamageMult)
	local damage = BigNumberRules.mul(flatDamage, 1 + bonuses.damagePct)
	damage = BigNumberRules.mul(damage, skillMult)
	damage = BigNumberRules.mul(damage, masteryMult)
	local hpScale = flatHp * (1 + bonuses.hpPct)
	local hp = math.floor(hpScale + 0.5)
	if not isFiniteNumber(hp) or hp < 0 then
		hp = 0
	end

	return {
		damage = damage,
		hp = hp,
		criRate = criRate,
		partBreakMult = 1 + bonuses.partBreakPct,
		stunMult = 1 + bonuses.stunPct,
		critDamageAdd = bonuses.critDamage,
		dodgeCooldownReduceAdd = bonuses.dodgeCooldownReduce,
		activeSets = activeSets,
	}
end

return EquipmentStatsRules
