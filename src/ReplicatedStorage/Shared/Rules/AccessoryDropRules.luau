--!strict
-- Boss-kill accessory rolls: weighted template, 5-grade, then slot-identity hybrid affixes.
-- `rng` is injected and returns a float in [0, 1). Affixes come from `EquipmentAffixRules`.
-- Continuous totals (`damage`, `hp`, `criRate`) are mirrored from the rolled affixes for legacy UI/dismantle callers.

local loadModule = require :: any
local WeightedRollRules = if script
	then require((script.Parent :: any).WeightedRollRules)
	else loadModule("./WeightedRollRules")
local EquipmentAffixRules = if script
	then require((script.Parent :: any).EquipmentAffixRules)
	else loadModule("./EquipmentAffixRules")

local AccessoryDropRules = {}

export type AccessoryTemplateSlot = "Ring" | "Earring" | "Necklace" | "Charm"

export type AccessoryTemplate = {
	id: number,
	slot: AccessoryTemplateSlot,
	tier: number?,
	sourceBossId: number,
	dropWeight: number,
	gradeWeights: { WeightedRollRules.WeightedEntry },
	damageMin: number,
	damageMax: number,
	hpMin: number,
	hpMax: number,
	criRateMin: number,
	criRateMax: number,
	baseAttackPower: number?,
	fixedBaseOverrides: { [EquipmentAffixRules.ContinuousStatKey]: number }?,
	isShopOnly: boolean?,
	vfxEffectId: string?,
}

export type AccessoryInstance = {
	uid: string,
	templateId: number,
	slot: AccessoryTemplateSlot,
	gradeId: number,
	affixes: { EquipmentAffixRules.AffixEntry }?,
	damage: number?,
	hp: number?,
	criRate: number?,
}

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
	if criRate ~= criRate then
		criRate = 0
	elseif criRate > 1 then
		criRate = 1
	end
	return damage, hp, criRate
end

local function isExcludedFromDrops(template: AccessoryTemplate): boolean
	return template.slot == "Charm" or template.isShopOnly == true or template.dropWeight <= 0
end

function AccessoryDropRules.rollBossDrop(
	bossId: number,
	templates: { AccessoryTemplate },
	gradeStatMultById: { [number]: number },
	uid: string,
	rng: () -> number,
	mythicDoubleActive: boolean?
): (boolean, AccessoryInstance | string)
	local entries: { WeightedRollRules.WeightedEntry } = {}
	local templateById: { [number]: AccessoryTemplate } = {}
	for index = 1, #templates do
		local template = templates[index]
		if template.sourceBossId == bossId and not isExcludedFromDrops(template) then
			table.insert(entries, {
				id = template.id,
				weight = template.dropWeight,
			})
			templateById[template.id] = template
		end
	end
	if #entries == 0 then
		return false, "NoBossDropPool"
	end

	local templateId = WeightedRollRules.roll(entries, rng)
	local template = templateById[templateId]
	if template == nil then
		return false, "NoBossDropPool"
	end
	local gradeWeights = EquipmentAffixRules.applyMythicDoubleWeights(template.gradeWeights, mythicDoubleActive)
	local gradeId = WeightedRollRules.roll(gradeWeights, rng)
	local affixes = EquipmentAffixRules.rollAffixes({
		slot = template.slot,
		gradeId = gradeId,
		tier = template.tier or 1,
		gradeStatMultById = gradeStatMultById,
		fixedBaseOverrides = template.fixedBaseOverrides,
	}, rng)
	local damage, hp, criRate = mirrorTotals(affixes)

	return true,
		{
			uid = uid,
			templateId = template.id,
			slot = template.slot,
			gradeId = gradeId,
			affixes = affixes,
			damage = damage,
			hp = hp,
			criRate = criRate,
		}
end

return AccessoryDropRules
