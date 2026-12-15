--!strict
-- Pure HUD formatting for the 14-slot loadout: staged badges, continuous summary, affix order, skill branches.
-- No Roblox globals. Stage caps come from EquipmentAffixRules.resolveStageSummary.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")
local EquipmentAffixRules = if script
	then require((script.Parent :: any).EquipmentAffixRules)
	else loadModule("./EquipmentAffixRules")
local EquipmentStatsRules = if script
	then require((script.Parent :: any).EquipmentStatsRules)
	else loadModule("./EquipmentStatsRules")

local EquipmentUiRules = {}

export type StageBadgeStatus = "Inactive" | "Growing" | "Max" | "Excess"
export type AffixDisplayKind = "Fixed" | "RandomContinuous" | "Staged"
export type SkillBranchId = "Skill1" | "Skill2" | "Utility"

export type StageDisplayRow = {
	statKey: EquipmentAffixRules.StagedStatKey,
	effectiveLevel: number,
	maxLevel: number,
	totalPoints: number,
	excessPoints: number,
	effectValue: number,
	status: StageBadgeStatus,
	maxPerkActive: boolean,
	pipsText: string,
}

export type ContinuousSummary = {
	attackText: string,
	maxHpText: string,
	critRatePctText: string,
	critCapped: boolean,
	defenseText: string,
	defenseDrPctText: string,
}

export type SortedAffixLine = {
	statKey: string,
	value: number,
	isFixed: boolean,
	kind: AffixDisplayKind,
	isPercent: boolean,
}

local DEFAULT_CRIT_CAP = 0.80

local STAGED_ORDER: { EquipmentAffixRules.StagedStatKey } = table.freeze({
	"Focus",
	"MoveSpeed",
	"EvadeDistance",
	"EnergyGain",
	"SkillHealBonus",
	"EnclosureGoldRate",
	"DummyMasteryRate",
})

local CANONICAL_ORDER: { [string]: number } = table.freeze({
	AttackPower = 1,
	CritRate = 2,
	MaxHP = 3,
	Defense = 4,
	Focus = 5,
	MoveSpeed = 6,
	EvadeDistance = 7,
	EnergyGain = 8,
	SkillHealBonus = 9,
	EnclosureGoldRate = 10,
	DummyMasteryRate = 11,
})

local UNKNOWN_ORDER = 1000

EquipmentUiRules.STAGED_ORDER = STAGED_ORDER

local function finiteNumber(value: any, fallback: number): number
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return fallback
end

local function nonNegative(value: any, fallback: number): number
	local parsed = finiteNumber(value, fallback)
	if parsed < 0 then
		return fallback
	end
	return parsed
end

local function stagedMaxLevel(statKey: EquipmentAffixRules.StagedStatKey): number
	local summary = EquipmentAffixRules.resolveStageSummary(statKey, 0)
	local maxLevel = math.floor(nonNegative(summary.maxLevel, 0))
	if maxLevel < 1 then
		return 1
	end
	return maxLevel
end

local function pipsText(effectiveLevel: number, maxLevel: number): string
	local slots = math.floor(maxLevel)
	if slots < 0 then
		slots = 0
	end
	local filled = math.floor(effectiveLevel)
	if filled < 0 then
		filled = 0
	elseif filled > slots then
		filled = slots
	end
	local parts: { string } = {}
	for index = 1, slots do
		if index <= filled then
			table.insert(parts, "■")
		else
			table.insert(parts, "□")
		end
	end
	return table.concat(parts, " ")
end

local function displayRow(
	statKey: EquipmentAffixRules.StagedStatKey,
	summary: EquipmentAffixRules.StageSummary?
): StageDisplayRow
	local maxLevel = stagedMaxLevel(statKey)
	local totalPoints = 0
	local effectiveLevel = 0
	local excessPoints = 0
	local effectValue = 0
	local maxPerkActive = false
	if type(summary) == "table" then
		local providedMax = math.floor(nonNegative(summary.maxLevel, 0))
		if providedMax > 0 then
			maxLevel = providedMax
		end
		totalPoints = nonNegative(summary.totalPoints, 0)
		effectiveLevel = nonNegative(summary.effectiveLevel, math.min(totalPoints, maxLevel))
		excessPoints = nonNegative(summary.excessPoints, math.max(0, totalPoints - maxLevel))
		effectValue = nonNegative(summary.effectValue, 0)
		if type(summary.maxPerkActive) == "boolean" then
			maxPerkActive = summary.maxPerkActive
		else
			maxPerkActive = maxLevel > 0 and effectiveLevel >= maxLevel
		end
	end

	local status: StageBadgeStatus
	if totalPoints <= 0 then
		status = "Inactive"
	elseif excessPoints > 0 then
		status = "Excess"
	elseif effectiveLevel >= maxLevel and excessPoints == 0 then
		status = "Max"
	else
		status = "Growing"
	end

	return {
		statKey = statKey,
		effectiveLevel = effectiveLevel,
		maxLevel = maxLevel,
		totalPoints = totalPoints,
		excessPoints = excessPoints,
		effectValue = effectValue,
		status = status,
		maxPerkActive = maxPerkActive,
		pipsText = pipsText(effectiveLevel, maxLevel),
	}
end

function EquipmentUiRules.buildStageRows(stages: EquipmentStatsRules.StageMap?): { StageDisplayRow }
	local rows: { StageDisplayRow } = {}
	for _, statKey in STAGED_ORDER do
		local summary: EquipmentAffixRules.StageSummary? = nil
		if type(stages) == "table" then
			summary = stages[statKey]
		end
		table.insert(rows, displayRow(statKey, summary))
	end
	return rows
end

function EquipmentUiRules.formatContinuousSummary(
	totalStats: EquipmentStatsRules.TotalStats?,
	critRateCap: number?
): ContinuousSummary
	local damage = 0
	local hp = 0
	local criRate = 0
	local defense = 0
	local defenseDmgMult = 1
	if type(totalStats) == "table" then
		damage = nonNegative(totalStats.damage, 0)
		hp = nonNegative(totalStats.hp, 0)
		criRate = finiteNumber(totalStats.criRate, 0)
		defense = nonNegative(totalStats.defense, 0)
		defenseDmgMult = finiteNumber(totalStats.defenseDmgMult, 1)
	end
	local cap = DEFAULT_CRIT_CAP
	if critRateCap ~= nil then
		cap = finiteNumber(critRateCap, DEFAULT_CRIT_CAP)
	end
	local drPct = math.clamp((1 - defenseDmgMult) * 100, 0, 100)
	local critPct = math.clamp(criRate * 100, 0, 100)
	return {
		attackText = BigNumberRules.format(damage),
		maxHpText = BigNumberRules.format(hp),
		critRatePctText = string.format("%.1f%%", critPct),
		critCapped = criRate >= cap - 1e-6,
		defenseText = BigNumberRules.format(defense),
		defenseDrPctText = string.format("%.1f%%", drPct),
	}
end

local function affixGroup(statKey: string, isFixed: boolean): (AffixDisplayKind, number)
	if isFixed then
		return "Fixed", 1
	end
	if EquipmentAffixRules.isStagedStat(statKey) then
		return "Staged", 3
	end
	if EquipmentAffixRules.isContinuousStat(statKey) then
		return "RandomContinuous", 2
	end
	return "RandomContinuous", 4
end

type SortItem = {
	statKey: string,
	value: number,
	isFixed: boolean,
	kind: AffixDisplayKind,
	isPercent: boolean,
	group: number,
	order: number,
	index: number,
}

function EquipmentUiRules.sortAffixesForTooltip(affixes: { EquipmentAffixRules.AffixEntry }?): { SortedAffixLine }
	local items: { SortItem } = {}
	if type(affixes) == "table" then
		for index, entry in affixes do
			if type(entry) == "table" then
				local statKey = entry.statKey
				local value = entry.value
				if type(statKey) == "string" and statKey ~= "" and type(value) == "number" and value == value then
					local isFixed = entry.isFixed == true
					local kind, group = affixGroup(statKey, isFixed)
					table.insert(items, {
						statKey = statKey,
						value = value,
						isFixed = isFixed,
						kind = kind,
						isPercent = statKey == "CritRate",
						group = group,
						order = CANONICAL_ORDER[statKey] or UNKNOWN_ORDER,
						index = index,
					})
				end
			end
		end
	end
	table.sort(items, function(a: SortItem, b: SortItem): boolean
		if a.group ~= b.group then
			return a.group < b.group
		end
		if a.order ~= b.order then
			return a.order < b.order
		end
		if a.statKey ~= b.statKey then
			return a.statKey < b.statKey
		end
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.index < b.index
	end)
	local lines: { SortedAffixLine } = {}
	for _, item in items do
		table.insert(lines, {
			statKey = item.statKey,
			value = item.value,
			isFixed = item.isFixed,
			kind = item.kind,
			isPercent = item.isPercent,
		})
	end
	return lines
end

function EquipmentUiRules.classifySkillBranch(statType: string): SkillBranchId
	if
		statType == "Skill1Unlock"
		or statType == "Skill1MoveDistPct"
		or statType == "Skill1CooldownReducePct"
		or statType == "Skill1DamagePct"
	then
		return "Skill1"
	end
	if
		statType == "Skill2Unlock"
		or statType == "Skill2RangePct"
		or statType == "Skill2CooldownReducePct"
		or statType == "Skill2DamagePct"
	then
		return "Skill2"
	end
	return "Utility"
end

return EquipmentUiRules
