--!strict
-- Boss-kill accessory rolls: template, 5-grade, then Damage / HP / CriRate.
-- `rng` is injected and returns a float in [0, 1). Stat flats are scaled by Grade.EquipStatMult.

local loadModule = require :: any
local WeightedRollRules = if script
	then require((script.Parent :: any).WeightedRollRules)
	else loadModule("./WeightedRollRules")

local AccessoryDropRules = {}

export type AccessoryTemplateSlot = "Ring" | "Earring" | "Necklace"

export type AccessoryTemplate = {
	id: number,
	slot: AccessoryTemplateSlot,
	sourceBossId: number,
	dropWeight: number,
	gradeWeights: { WeightedRollRules.WeightedEntry },
	damageMin: number,
	damageMax: number,
	hpMin: number,
	hpMax: number,
	criRateMin: number,
	criRateMax: number,
}

export type AccessoryInstance = {
	uid: string,
	templateId: number,
	slot: AccessoryTemplateSlot,
	gradeId: number,
	damage: number,
	hp: number,
	criRate: number,
}

local function unitSample(rng: () -> number): number
	local sample = rng()
	if type(sample) ~= "number" or sample ~= sample or sample == math.huge or sample == -math.huge then
		return 0
	end
	if sample < 0 then
		return 0
	end
	if sample > 1 then
		return 1
	end
	return sample
end

local function lerp(minValue: number, maxValue: number, rng: () -> number): number
	return minValue + (maxValue - minValue) * unitSample(rng)
end

local function gradeMultiplier(gradeStatMultById: { [number]: number }, gradeId: number): number
	local mult = gradeStatMultById[gradeId]
	if type(mult) ~= "number" or mult ~= mult or mult == math.huge or mult == -math.huge then
		return 1
	end
	return mult
end

local function scaleFlat(base: number, mult: number): number
	return math.floor(base * mult + 0.5)
end

function AccessoryDropRules.rollBossDrop(
	bossId: number,
	templates: { AccessoryTemplate },
	gradeStatMultById: { [number]: number },
	uid: string,
	rng: () -> number
): (boolean, AccessoryInstance | string)
	local entries: { WeightedRollRules.WeightedEntry } = {}
	local templateById: { [number]: AccessoryTemplate } = {}
	for index = 1, #templates do
		local template = templates[index]
		if template.sourceBossId == bossId and template.dropWeight > 0 then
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
	local gradeId = WeightedRollRules.roll(template.gradeWeights, rng)
	local mult = gradeMultiplier(gradeStatMultById, gradeId)
	local baseDamage = lerp(template.damageMin, template.damageMax, rng)
	local baseHp = lerp(template.hpMin, template.hpMax, rng)
	local baseCri = lerp(template.criRateMin, template.criRateMax, rng)

	local criRate = baseCri * mult
	if criRate ~= criRate then
		criRate = 0
	elseif criRate > 1 then
		criRate = 1
	end

	return true,
		{
			uid = uid,
			templateId = template.id,
			slot = template.slot,
			gradeId = gradeId,
			damage = scaleFlat(baseDamage, mult),
			hp = scaleFlat(baseHp, mult),
			criRate = criRate,
		}
end

return AccessoryDropRules
