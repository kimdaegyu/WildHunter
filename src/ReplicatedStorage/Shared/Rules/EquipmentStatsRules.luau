--!strict
-- Loadout validation and the unified hunter / weapon / armor / accessory hybrid stat resolver (14 slots).
-- Gear with rolled `affixes` is aggregated through EquipmentAffixRules; legacy gear (no affixes) falls back to
-- its fixed catalog template stats so migrated saves never drop to 0.
-- Set bonuses apply once at 2 pieces and once at 4 pieces, including 4+4 and 4+2+2 hybrids,
-- only when `enableSetBonuses == true`. V1 leaves them off so BH/AW bonuses stay deferred.
-- Damage multipliers go through BigNumberRules so mastery scales stay finite up to 1e250.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")
local CraftingRules = if script then require((script.Parent :: any).CraftingRules) else loadModule("./CraftingRules")
local AccessoryDropRules = if script
	then require((script.Parent :: any).AccessoryDropRules)
	else loadModule("./AccessoryDropRules")
local EquipmentAffixRules = if script
	then require((script.Parent :: any).EquipmentAffixRules)
	else loadModule("./EquipmentAffixRules")

local EquipmentStatsRules = {}

export type ArmorSlot = CraftingRules.ArmorSlot
export type AccessoryEquipSlot = "RingL" | "RingR" | "Earring" | "Charm" | "Necklace"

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
	bonusDefense: number?,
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
	skillHpMult: number?,
	skillDamagePctAdd: number?,
	skillHpPctAdd: number?,
	skillCriRateAdd: number?,
	masteryDamageMult: number?,
	dummyExpRate: number?,
	dummyMasteryRate: number?,
	skillCritDamageAdd: number?,
	baseCritRate: number?,
	critRateCap: number?,
	defenseConstantK: number?,
	enableSetBonuses: boolean?,
}

export type StageMap = { [EquipmentAffixRules.StagedStatKey]: EquipmentAffixRules.StageSummary }

export type TotalStats = {
	damage: number,
	hp: number,
	criRate: number,
	partBreakMult: number,
	stunMult: number,
	critDamageAdd: number,
	dodgeCooldownReduceAdd: number,
	activeSets: { [number]: number },
	defense: number,
	defenseDmgMult: number,
	stages: StageMap,
}

local ARMOR_SLOTS: { ArmorSlot } = { "Head", "Shoulder", "Torso", "Bracers", "Hands", "Belt", "Legs", "Feet" }

local ARMOR_SLOT_SET: { [string]: boolean } = {
	Head = true,
	Shoulder = true,
	Torso = true,
	Bracers = true,
	Hands = true,
	Belt = true,
	Legs = true,
	Feet = true,
}

local ACCESSORY_EQUIP_SLOTS: { AccessoryEquipSlot } = { "RingL", "RingR", "Earring", "Charm", "Necklace" }

local ACCESSORY_TEMPLATE_BY_EQUIP: { [string]: string } = {
	RingL = "Ring",
	RingR = "Ring",
	Earring = "Earring",
	Charm = "Charm",
	Necklace = "Necklace",
}

local DEFAULT_BASE_CRIT = 0.05
local DEFAULT_CRIT_CAP = 0.80
local DEFAULT_DEFENSE_K = 250

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function EquipmentStatsRules.isValidArmorSlot(slot: string): boolean
	return type(slot) == "string" and ARMOR_SLOT_SET[slot] == true
end

function EquipmentStatsRules.isValidAccessoryEquipSlot(slot: string): boolean
	return type(slot) == "string" and ACCESSORY_TEMPLATE_BY_EQUIP[slot] ~= nil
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

local function finiteOrZero(value: any): number
	if isFiniteNumber(value) then
		return value
	end
	return 0
end

local function hasAffixes(item: { affixes: { EquipmentAffixRules.AffixEntry }? }): boolean
	local affixes = item.affixes
	return type(affixes) == "table" and #affixes > 0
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

local function resolveBaseCrit(value: number?): number
	if not isFiniteNumber(value) then
		return DEFAULT_BASE_CRIT
	end
	return math.max(0, value :: number)
end

local function resolveCritCap(value: number?): number
	if not isFiniteNumber(value) or (value :: number) <= 0 then
		return DEFAULT_CRIT_CAP
	end
	return math.min(1, value :: number)
end

function EquipmentStatsRules.computeTotalStats(input: TotalStatsInput): TotalStats
	local loadout = input.loadout
	local activeSets: { [number]: number } = {}
	if input.enableSetBonuses == true then
		activeSets = EquipmentStatsRules.resolveSetCounts(loadout.armor)
	end
	local bonuses = collectSetBonuses(activeSets, input.armorSets)

	local flatDamage = finiteOrZero(input.hunterBaseDamage)
	local flatHp = finiteOrZero(input.hunterBaseHP)
	local legacyDefense = 0
	local legacyCrit = 0
	local affixLists: { { EquipmentAffixRules.AffixEntry } } = {}

	local weapon = loadout.weapon
	if weapon ~= nil then
		if hasAffixes(weapon) then
			table.insert(affixLists, weapon.affixes :: { EquipmentAffixRules.AffixEntry })
		else
			local template = input.weaponTemplates[weapon.templateId]
			local mult = gradeMultiplier(input.gradeStatMultById, weapon.gradeId)
			if template ~= nil then
				flatDamage += template.baseDamage * mult
				legacyCrit += template.baseCriRate
			end
		end
	end

	for _, slot in ARMOR_SLOTS do
		local piece = loadout.armor[slot]
		if piece ~= nil then
			if hasAffixes(piece) then
				table.insert(affixLists, piece.affixes :: { EquipmentAffixRules.AffixEntry })
			else
				local template = input.armorTemplates[piece.templateId]
				local mult = gradeMultiplier(input.gradeStatMultById, piece.gradeId)
				if template ~= nil then
					flatDamage += template.bonusDamage * mult
					flatHp += template.bonusHP * mult
					legacyDefense += finiteOrZero(template.bonusDefense) * mult
					legacyCrit += template.bonusCriRate * mult
				end
			end
		end
	end

	for _, slot in ACCESSORY_EQUIP_SLOTS do
		local item = loadout.accessories[slot]
		if item ~= nil then
			if hasAffixes(item) then
				table.insert(affixLists, item.affixes :: { EquipmentAffixRules.AffixEntry })
			else
				flatDamage += finiteOrZero(item.damage)
				flatHp += finiteOrZero(item.hp)
				legacyCrit += finiteOrZero(item.criRate)
			end
		end
	end

	-- Affix crit is summed uncapped here (base 0, cap 1); the real base/cap apply after skill + set bonuses.
	local aggregated = EquipmentAffixRules.aggregateAffixes(affixLists, flatDamage, flatHp, {
		baseCritRate = 0,
		critRateCap = 1,
		defenseConstantK = input.defenseConstantK,
	})
	local defense = aggregated.defense + legacyDefense
	if not isFiniteNumber(defense) or defense < 0 then
		defense = 0
	end

	local baseCrit = resolveBaseCrit(input.baseCritRate)
	local critCap = resolveCritCap(input.critRateCap)
	local criRate = baseCrit + aggregated.critRate + legacyCrit + bonuses.criRate + (input.skillCriRateAdd or 0)
	if not isFiniteNumber(criRate) or criRate < 0 then
		criRate = 0
	elseif criRate > critCap then
		criRate = critCap
	end

	local masteryMult = 1
	local damage: number
	if isFiniteNumber(input.skillDamagePctAdd) then
		local damageScale = math.max(0, 1 + bonuses.damagePct + (input.skillDamagePctAdd :: number))
		damage = BigNumberRules.mul(aggregated.attackPower, damageScale)
	else
		local skillMult = optionalMultiplier(input.skillDamageMult)
		damage = BigNumberRules.mul(aggregated.attackPower, 1 + bonuses.damagePct)
		damage = BigNumberRules.mul(damage, skillMult)
	end
	damage = BigNumberRules.mul(damage, masteryMult)
	local hpScale: number
	if isFiniteNumber(input.skillHpPctAdd) then
		hpScale = aggregated.maxHP * math.max(0, 1 + bonuses.hpPct + (input.skillHpPctAdd :: number))
	else
		hpScale = aggregated.maxHP * (1 + bonuses.hpPct) * optionalMultiplier(input.skillHpMult)
	end
	local hp = math.floor(hpScale + 0.5)
	if not isFiniteNumber(hp) or hp < 0 then
		hp = 0
	end

	local defenseK = input.defenseConstantK
	if not isFiniteNumber(defenseK) or (defenseK :: number) <= 0 then
		defenseK = DEFAULT_DEFENSE_K
	end

	return {
		damage = damage,
		hp = hp,
		criRate = criRate,
		partBreakMult = 1 + bonuses.partBreakPct,
		stunMult = 1 + bonuses.stunPct,
		critDamageAdd = bonuses.critDamage
			+ (if isFiniteNumber(input.skillCritDamageAdd) then input.skillCritDamageAdd :: number else 0),
		dodgeCooldownReduceAdd = bonuses.dodgeCooldownReduce,
		activeSets = activeSets,
		defense = defense,
		defenseDmgMult = EquipmentAffixRules.computeDefenseMultiplier(defense, defenseK),
		stages = aggregated.stages,
	}
end

function EquipmentStatsRules.hasMythicDropDouble(totalStats: TotalStats?): boolean
	if type(totalStats) ~= "table" then
		return false
	end
	local stages = (totalStats :: any).stages
	if type(stages) ~= "table" then
		return false
	end
	local stage = stages.MythicDropDouble
	if type(stage) ~= "table" then
		return false
	end
	local level = stage.effectiveLevel
	return type(level) == "number" and level == level and level >= 1 and level < math.huge
end

return EquipmentStatsRules
