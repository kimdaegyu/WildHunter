--!strict
-- Pure HUD formatting for the 14-slot loadout: staged badges, continuous summary, affix order,
-- inline center-inspector diffs, Auto Best scoring, skill branches, TempShield, and gear-drop callouts.
-- No Roblox globals. Stage caps come from EquipmentAffixRules.resolveStageSummary.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")
local EquipmentAffixRules = if script
	then require((script.Parent :: any).EquipmentAffixRules)
	else loadModule("./EquipmentAffixRules")
local EquipmentStatsRules = if script
	then require((script.Parent :: any).EquipmentStatsRules)
	else loadModule("./EquipmentStatsRules")
local EquipmentSlotUnlockRules = if script
	then require((script.Parent :: any).EquipmentSlotUnlockRules)
	else loadModule("./EquipmentSlotUnlockRules")

local EquipmentUiRules = {}

export type StageBadgeStatus = "Inactive" | "Growing" | "Max" | "Excess"
export type AffixDisplayKind = "Fixed" | "RandomContinuous" | "Staged"
export type SkillBranchId = "Core" | "Skill1" | "Skill2" | "Utility"
export type GearCategory = "Weapon" | "Armor" | "Accessory"

export type ShieldHudState = {
	visible: boolean,
	amount: number,
	displayText: string,
	fillRatio: number,
}

export type GearDropDisplayEntry = {
	category: GearCategory,
	templateId: number,
	gradeId: number,
	nameKey: string?,
}

export type RingSlotChoice = "RingL" | "RingR"

export type GearSummaryItem = {
	uid: string,
	category: GearCategory,
	templateId: number,
	slot: string,
	gradeId: number,
	itemLevel: number?,
	tier: number?,
	setId: number?,
	weaponType: string?,
	affixes: { EquipmentAffixRules.AffixEntry },
}

export type SlotLockState = {
	locked: boolean,
	unlockFloor: number?,
}

export type DiffDirection = "Up" | "Down" | "Same"

export type InlineAffixDiffRow = {
	statKey: string,
	candidateValue: number,
	equippedValue: number,
	delta: number,
	direction: DiffDirection,
	isFixed: boolean,
	isStaged: boolean,
	isPercent: boolean,
	stageBeforeLv: number?,
	stageAfterLv: number?,
	stageMaxLv: number?,
	stageAfterExcess: number?,
}

export type SetTierChange = "Gain4" | "Lose4" | "Gain2" | "Lose2" | "None"

export type SetDeltaPreview = {
	setId: number,
	beforeCount: number,
	afterCount: number,
	tierChange: SetTierChange,
}

export type InlineCompareResult = {
	targetSlot: string,
	compareEquippedUid: string?,
	isSameItem: boolean,
	rows: { InlineAffixDiffRow },
	setChanges: { SetDeltaPreview },
}

export type BestLoadoutUids = {
	weaponUid: string?,
	armorBySlot: { [string]: string },
	accessoryBySlot: { [string]: string },
}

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
	"MythicDropDouble",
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
	MythicDropDouble = 12,
})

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

local ARMOR_SLOT_ORDER: { string } = {
	"Head",
	"Shoulder",
	"Torso",
	"Bracers",
	"Hands",
	"Belt",
	"Legs",
	"Feet",
}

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

local function readGearCategory(value: unknown): GearCategory?
	if value == "Weapon" or value == "Armor" or value == "Accessory" then
		return value
	end
	return nil
end

local function positiveInteger(value: unknown): number?
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge then
		return nil
	end
	local floored = math.floor(value)
	if floored ~= value then
		return nil
	end
	return floored
end

local function clampedGrade(value: unknown): number?
	if type(value) ~= "number" or value ~= value or value <= -math.huge or value >= math.huge then
		return nil
	end
	return math.clamp(math.floor(value), 1, 5)
end

local function optionalNameKey(value: unknown): string?
	if type(value) == "string" and value ~= "" then
		return value
	end
	return nil
end

local function copyGearEntry(row: { [string]: any }, category: GearCategory): GearDropDisplayEntry?
	local templateId = positiveInteger(row.templateId)
	local gradeId = clampedGrade(row.gradeId)
	if templateId == nil or gradeId == nil then
		return nil
	end
	local entry: GearDropDisplayEntry = {
		category = category,
		templateId = templateId,
		gradeId = gradeId,
	}
	local nameKey = optionalNameKey(row.nameKey)
	if nameKey ~= nil then
		entry.nameKey = nameKey
	end
	return entry
end

local function hiddenShield(): ShieldHudState
	return {
		visible = false,
		amount = 0,
		displayText = "0",
		fillRatio = 0,
	}
end

function EquipmentUiRules.computeShieldHudState(
	tempShield: unknown,
	maxHp: unknown,
	maxShieldRatio: number?
): ShieldHudState
	if type(tempShield) ~= "number" or tempShield ~= tempShield or tempShield <= 0 or tempShield >= math.huge then
		return hiddenShield()
	end

	local ratioCap = 0.25
	if
		type(maxShieldRatio) == "number"
		and maxShieldRatio == maxShieldRatio
		and maxShieldRatio > 0
		and maxShieldRatio < math.huge
	then
		ratioCap = maxShieldRatio
	end

	local safeMaxHp = 100
	if type(maxHp) == "number" and maxHp == maxHp and maxHp > 0 and maxHp < math.huge then
		safeMaxHp = maxHp
	end

	local shieldCap = math.max(1, safeMaxHp * ratioCap)
	local rounded = math.max(1, math.floor(tempShield + 0.5))
	return {
		visible = true,
		amount = tempShield,
		displayText = BigNumberRules.format(rounded),
		fillRatio = math.clamp(tempShield / shieldCap, 0, 1),
	}
end

type GearSortItem = {
	entry: GearDropDisplayEntry,
	index: number,
}

function EquipmentUiRules.extractGearDropEntries(
	droppedGear: unknown,
	legacyAccessory: unknown
): { GearDropDisplayEntry }
	local collected: { GearSortItem } = {}
	if type(droppedGear) == "table" then
		for index, raw in ipairs(droppedGear :: { any }) do
			if type(raw) == "table" then
				local row = raw :: { [string]: any }
				local category = readGearCategory(row.category)
				if category ~= nil then
					local entry = copyGearEntry(row, category)
					if entry ~= nil then
						table.insert(collected, {
							entry = entry,
							index = index,
						})
					end
				end
			end
		end
	end

	if #collected > 0 then
		table.sort(collected, function(a: GearSortItem, b: GearSortItem): boolean
			if a.entry.gradeId ~= b.entry.gradeId then
				return a.entry.gradeId > b.entry.gradeId
			end
			return a.index < b.index
		end)
		local entries: { GearDropDisplayEntry } = {}
		for _, item in collected do
			table.insert(entries, item.entry)
		end
		return entries
	end

	if type(legacyAccessory) == "table" then
		local legacy = copyGearEntry(legacyAccessory :: { [string]: any }, "Accessory")
		if legacy ~= nil then
			return { legacy }
		end
	end
	return {}
end

function EquipmentUiRules.shouldHighlightFieldLoot(
	entries: { GearDropDisplayEntry },
	equipInventoryFull: unknown,
	minHighlightGrade: number?
): (boolean, number)
	local highestGrade = 0
	if type(entries) == "table" then
		for _, entry in ipairs(entries) do
			if type(entry) == "table" then
				local gradeId = entry.gradeId
				if
					type(gradeId) == "number"
					and gradeId == gradeId
					and gradeId > highestGrade
					and gradeId < math.huge
				then
					highestGrade = gradeId
				end
			end
		end
	end

	local threshold = 3
	if
		type(minHighlightGrade) == "number"
		and minHighlightGrade == minHighlightGrade
		and minHighlightGrade > -math.huge
		and minHighlightGrade < math.huge
		and minHighlightGrade == math.floor(minHighlightGrade)
	then
		threshold = math.clamp(minHighlightGrade, 1, 5)
	end

	return equipInventoryFull == true or highestGrade >= threshold, highestGrade
end

local function readEquippedMap(equippedBySlot: { [string]: GearSummaryItem? }?): { [string]: GearSummaryItem? }
	if type(equippedBySlot) == "table" then
		return equippedBySlot
	end
	return {}
end

local function sumAffix(affixes: { EquipmentAffixRules.AffixEntry }?, statKey: string?): number
	if type(affixes) ~= "table" or type(statKey) ~= "string" then
		return 0
	end
	local total = 0
	for _, entry in affixes do
		if type(entry) == "table" and entry.statKey == statKey then
			total += finiteNumber(entry.value, 0)
		end
	end
	return total
end

local function itemGrade(item: GearSummaryItem?): number
	if item == nil then
		return 0
	end
	return finiteNumber(item.gradeId, 0)
end

local function positiveSetId(value: unknown): number?
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge then
		return nil
	end
	local floored = math.floor(value)
	if floored ~= value then
		return nil
	end
	return floored
end

local function setCount(activeSets: { [number]: number }?, setId: number): number
	if type(activeSets) ~= "table" then
		return 0
	end
	local count = activeSets[setId]
	if type(count) ~= "number" or count ~= count or count <= 0 or count >= math.huge then
		return 0
	end
	return math.floor(count)
end

local function classifySetTier(beforeCount: number, afterCount: number): SetTierChange
	local had4 = beforeCount >= 4
	local has4 = afterCount >= 4
	if has4 and not had4 then
		return "Gain4"
	end
	if had4 and not has4 then
		return "Lose4"
	end
	local had2 = beforeCount >= 2
	local has2 = afterCount >= 2
	if has2 and not had2 then
		return "Gain2"
	end
	if had2 and not has2 then
		return "Lose2"
	end
	return "None"
end

local function diffDirection(delta: number): (number, DiffDirection)
	if delta > 1e-9 then
		return delta, "Up"
	end
	if delta < -1e-9 then
		return delta, "Down"
	end
	return 0, "Same"
end

function EquipmentUiRules.resolveCompareTargetSlot(
	candidate: GearSummaryItem,
	equippedBySlot: { [string]: GearSummaryItem? },
	preferredRingSlot: RingSlotChoice?
): string
	if type(candidate) ~= "table" then
		return ""
	end
	if candidate.category == "Weapon" then
		return "Weapon"
	end
	if candidate.slot ~= "Ring" then
		if type(candidate.slot) == "string" then
			return candidate.slot
		end
		return ""
	end
	if preferredRingSlot == "RingL" or preferredRingSlot == "RingR" then
		return preferredRingSlot
	end

	local equipped = readEquippedMap(equippedBySlot)
	local leftRing = equipped.RingL
	local rightRing = equipped.RingR
	if leftRing == nil then
		return "RingL"
	end
	if rightRing == nil then
		return "RingR"
	end

	local leftGrade = itemGrade(leftRing)
	local rightGrade = itemGrade(rightRing)
	if leftGrade ~= rightGrade then
		if leftGrade < rightGrade then
			return "RingL"
		end
		return "RingR"
	end

	local leftAttack = sumAffix(leftRing.affixes, "AttackPower")
	local rightAttack = sumAffix(rightRing.affixes, "AttackPower")
	if leftAttack ~= rightAttack then
		if leftAttack < rightAttack then
			return "RingL"
		end
		return "RingR"
	end
	return "RingR"
end

type AffixBucket = {
	value: number,
	isFixed: boolean,
	index: number,
}

local function absorbAffixes(
	affixes: { EquipmentAffixRules.AffixEntry }?,
	into: { [string]: AffixBucket },
	nextIndex: number
): number
	if type(affixes) ~= "table" then
		return nextIndex
	end
	for _, entry in affixes do
		if type(entry) == "table" then
			local statKey = entry.statKey
			local value = entry.value
			if
				type(statKey) == "string"
				and statKey ~= ""
				and type(value) == "number"
				and value == value
				and value > -math.huge
				and value < math.huge
			then
				local bucket = into[statKey]
				if bucket == nil then
					bucket = {
						value = 0,
						isFixed = false,
						index = nextIndex,
					}
					into[statKey] = bucket
					nextIndex += 1
				end
				bucket.value += value
				if entry.isFixed == true then
					bucket.isFixed = true
				end
			end
		end
	end
	return nextIndex
end

local function stageTotal(stages: EquipmentStatsRules.StageMap?, statKey: string): number
	if type(stages) ~= "table" then
		return 0
	end
	local summary = stages[statKey :: EquipmentAffixRules.StagedStatKey]
	if type(summary) ~= "table" then
		return 0
	end
	return nonNegative(summary.totalPoints, 0)
end

local function stageLevel(
	stages: EquipmentStatsRules.StageMap?,
	statKey: string,
	totalPoints: number,
	maxLevel: number
): number
	if type(stages) == "table" then
		local summary = stages[statKey :: EquipmentAffixRules.StagedStatKey]
		if type(summary) == "table" then
			return nonNegative(summary.effectiveLevel, math.min(totalPoints, maxLevel))
		end
	end
	return math.min(totalPoints, maxLevel)
end

function EquipmentUiRules.computeInlineDiff(
	candidate: GearSummaryItem,
	equippedBySlot: { [string]: GearSummaryItem? },
	currentStages: EquipmentStatsRules.StageMap?,
	currentActiveSets: { [number]: number }?,
	preferredRingSlot: RingSlotChoice?,
	enableSetBonuses: boolean?
): InlineCompareResult
	local targetSlot = EquipmentUiRules.resolveCompareTargetSlot(candidate, equippedBySlot, preferredRingSlot)
	local equippedMap = readEquippedMap(equippedBySlot)
	local equipped = equippedMap[targetSlot]
	local compareEquippedUid: string? = nil
	if equipped ~= nil and type(equipped.uid) == "string" and equipped.uid ~= "" then
		compareEquippedUid = equipped.uid
	end
	local isSameItem = compareEquippedUid ~= nil and type(candidate) == "table" and candidate.uid == compareEquippedUid

	local candidateBuckets: { [string]: AffixBucket } = {}
	local equippedBuckets: { [string]: AffixBucket } = {}
	local candidateAffixes = if type(candidate) == "table" then candidate.affixes else nil
	local equippedAffixes = if equipped ~= nil then equipped.affixes else nil
	absorbAffixes(candidateAffixes, candidateBuckets, 1)
	absorbAffixes(equippedAffixes, equippedBuckets, 1)

	local keys: { [string]: boolean } = {}
	for statKey in candidateBuckets do
		keys[statKey] = true
	end
	for statKey in equippedBuckets do
		keys[statKey] = true
	end

	type DiffSortRow = {
		row: InlineAffixDiffRow,
		group: number,
		order: number,
		index: number,
	}
	local sortable: { DiffSortRow } = {}
	for statKey in keys do
		local candidateBucket = candidateBuckets[statKey]
		local equippedBucket = equippedBuckets[statKey]
		local candidateValue = if candidateBucket ~= nil then candidateBucket.value else 0
		local equippedValue = if equippedBucket ~= nil then equippedBucket.value else 0
		local isFixed = false
		local seenIndex = 1000000
		if candidateBucket ~= nil then
			isFixed = candidateBucket.isFixed
			seenIndex = candidateBucket.index
		elseif equippedBucket ~= nil then
			isFixed = equippedBucket.isFixed
			seenIndex = equippedBucket.index
		end
		local delta, direction = diffDirection(candidateValue - equippedValue)
		local isStaged = EquipmentAffixRules.isStagedStat(statKey)
		local _, group = affixGroup(statKey, isFixed)
		local row: InlineAffixDiffRow = {
			statKey = statKey,
			candidateValue = candidateValue,
			equippedValue = equippedValue,
			delta = delta,
			direction = direction,
			isFixed = isFixed,
			isStaged = isStaged,
			isPercent = statKey == "CritRate",
		}
		if isStaged then
			local maxLevel =
				EquipmentAffixRules.resolveStageSummary(statKey :: EquipmentAffixRules.StagedStatKey, 0).maxLevel
			local beforePoints = stageTotal(currentStages, statKey)
			local afterPoints = math.max(0, beforePoints - equippedValue + candidateValue)
			row.stageBeforeLv = stageLevel(currentStages, statKey, beforePoints, maxLevel)
			row.stageAfterLv = math.min(afterPoints, maxLevel)
			row.stageMaxLv = maxLevel
			row.stageAfterExcess = math.max(0, afterPoints - maxLevel)
		end
		table.insert(sortable, {
			row = row,
			group = group,
			order = CANONICAL_ORDER[statKey] or UNKNOWN_ORDER,
			index = seenIndex,
		})
	end
	table.sort(sortable, function(a: DiffSortRow, b: DiffSortRow): boolean
		if a.group ~= b.group then
			return a.group < b.group
		end
		if a.order ~= b.order then
			return a.order < b.order
		end
		if a.row.statKey ~= b.row.statKey then
			return a.row.statKey < b.row.statKey
		end
		return a.index < b.index
	end)
	local rows: { InlineAffixDiffRow } = {}
	for _, item in sortable do
		table.insert(rows, item.row)
	end

	local setChanges: { SetDeltaPreview } = {}
	if enableSetBonuses == true and type(candidate) == "table" and candidate.category == "Armor" then
		local candidateSet = positiveSetId(candidate.setId)
		local equippedSet = if equipped ~= nil then positiveSetId(equipped.setId) else nil
		local function pushSet(setId: number, removing: boolean, adding: boolean)
			local beforeCount = setCount(currentActiveSets, setId)
			local afterCount = beforeCount
			if removing then
				afterCount -= 1
			end
			if adding then
				afterCount += 1
			end
			if afterCount < 0 then
				afterCount = 0
			end
			table.insert(setChanges, {
				setId = setId,
				beforeCount = beforeCount,
				afterCount = afterCount,
				tierChange = classifySetTier(beforeCount, afterCount),
			})
		end
		if candidateSet ~= nil then
			pushSet(candidateSet, equippedSet == candidateSet, true)
		end
		if equippedSet ~= nil and equippedSet ~= candidateSet then
			pushSet(equippedSet, true, false)
		end
	end

	return {
		targetSlot = targetSlot,
		compareEquippedUid = compareEquippedUid,
		isSameItem = isSameItem,
		rows = rows,
		setChanges = setChanges,
	}
end

type ScoredGear = {
	uid: string,
	gradeId: number,
	tier: number,
	primary: number,
	index: number,
}

local function primaryContinuousKey(item: GearSummaryItem): string?
	if item.category == "Weapon" or item.slot == "Weapon" then
		return "AttackPower"
	end
	if item.slot == "Necklace" or item.slot == "Earring" or item.slot == "Ring" then
		return "AttackPower"
	end
	if item.category == "Armor" or ARMOR_SLOTS[item.slot] == true then
		return "MaxHP"
	end
	return nil
end

local function scoreGear(item: any, index: number): ScoredGear?
	if type(item) ~= "table" then
		return nil
	end
	local uid = item.uid
	if type(uid) ~= "string" or uid == "" then
		return nil
	end
	local gear = item :: GearSummaryItem
	return {
		uid = uid,
		gradeId = nonNegative(gear.gradeId, 0),
		tier = nonNegative(gear.tier, 0),
		primary = sumAffix(gear.affixes, primaryContinuousKey(gear)),
		index = index,
	}
end

local function betterGear(a: ScoredGear, b: ScoredGear): boolean
	if a.gradeId ~= b.gradeId then
		return a.gradeId > b.gradeId
	end
	if a.tier ~= b.tier then
		return a.tier > b.tier
	end
	if a.primary ~= b.primary then
		return a.primary > b.primary
	end
	if a.uid ~= b.uid then
		return a.uid < b.uid
	end
	return a.index < b.index
end

local function collectScores(list: { GearSummaryItem }?, accept: (GearSummaryItem) -> boolean): { ScoredGear }
	local scored: { ScoredGear } = {}
	if type(list) ~= "table" then
		return scored
	end
	for index, item in ipairs(list) do
		if type(item) == "table" and accept(item) then
			local row = scoreGear(item, index)
			if row ~= nil then
				table.insert(scored, row)
			end
		end
	end
	return scored
end

local function bestUid(scored: { ScoredGear }): string?
	if #scored == 0 then
		return nil
	end
	table.sort(scored, betterGear)
	return scored[1].uid
end

local function topDistinctUids(scored: { ScoredGear }, limit: number): { string }
	table.sort(scored, betterGear)
	local picked: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, row in scored do
		if seen[row.uid] ~= true then
			seen[row.uid] = true
			table.insert(picked, row.uid)
			if #picked >= limit then
				break
			end
		end
	end
	return picked
end

function EquipmentUiRules.pickBestLoadoutUids(
	weapons: { GearSummaryItem },
	armors: { GearSummaryItem },
	accessories: { GearSummaryItem },
	preferredWeaponType: string?
): BestLoadoutUids
	local restrictWeaponType: string? = nil
	if type(preferredWeaponType) == "string" and type(weapons) == "table" then
		for _, item in ipairs(weapons) do
			if type(item) == "table" and item.weaponType == preferredWeaponType then
				restrictWeaponType = preferredWeaponType
				break
			end
		end
	end

	local armorBySlot: { [string]: string } = {}
	for _, slot in ARMOR_SLOT_ORDER do
		local scored = collectScores(armors, function(item: GearSummaryItem): boolean
			return item.category == "Armor" and item.slot == slot
		end)
		local uid = bestUid(scored)
		if uid ~= nil then
			armorBySlot[slot] = uid
		end
	end

	local accessoryBySlot: { [string]: string } = {}
	for _, slot in { "Necklace", "Earring", "Charm" } do
		local scored = collectScores(accessories, function(item: GearSummaryItem): boolean
			return item.category == "Accessory" and item.slot == slot
		end)
		local uid = bestUid(scored)
		if uid ~= nil then
			accessoryBySlot[slot] = uid
		end
	end
	local rings = collectScores(accessories, function(item: GearSummaryItem): boolean
		return item.category == "Accessory" and item.slot == "Ring"
	end)
	local topRings = topDistinctUids(rings, 2)
	if topRings[1] ~= nil then
		accessoryBySlot.RingL = topRings[1]
	end
	if topRings[2] ~= nil then
		accessoryBySlot.RingR = topRings[2]
	end

	return {
		weaponUid = bestUid(collectScores(weapons, function(item: GearSummaryItem): boolean
			local isWeapon = item.category == "Weapon" or item.slot == "Weapon"
			if not isWeapon then
				return false
			end
			if restrictWeaponType ~= nil and item.weaponType ~= restrictWeaponType then
				return false
			end
			return true
		end)),
		armorBySlot = armorBySlot,
		accessoryBySlot = accessoryBySlot,
	}
end

function EquipmentUiRules.getSlotUnlockFloor(
	slot: string,
	floorConfigs: { [number]: EquipmentSlotUnlockRules.FloorUnlockConfig }?
): number?
	if type(slot) ~= "string" or slot == "" or slot == "Weapon" or slot == "Charm" then
		return nil
	end
	local configs = if type(floorConfigs) == "table" and next(floorConfigs) ~= nil
		then floorConfigs
		else EquipmentSlotUnlockRules.defaultFloorConfigs()
	local bestFloor: number? = nil
	for floor, cfg in configs do
		if type(floor) == "number" and type(cfg) == "table" and cfg.unlockEquipSlot == slot then
			if bestFloor == nil or floor < bestFloor then
				bestFloor = math.floor(floor)
			end
		end
	end
	return bestFloor
end

function EquipmentUiRules.getSlotLockState(
	slot: string,
	highestClearedFloor: number,
	floorConfigs: { [number]: EquipmentSlotUnlockRules.FloorUnlockConfig }?
): SlotLockState
	local configs = if type(floorConfigs) == "table" and next(floorConfigs) ~= nil
		then floorConfigs
		else EquipmentSlotUnlockRules.defaultFloorConfigs()
	local unlocked = EquipmentSlotUnlockRules.isSlotUnlocked(slot, highestClearedFloor, configs)
	if unlocked then
		return { locked = false, unlockFloor = nil }
	end
	return {
		locked = true,
		unlockFloor = EquipmentUiRules.getSlotUnlockFloor(slot, configs),
	}
end

function EquipmentUiRules.formatItemLevelTag(itemLevel: number?): string
	local lv = 1
	if type(itemLevel) == "number" and itemLevel == itemLevel and itemLevel >= 1 and itemLevel < math.huge then
		lv = math.clamp(math.floor(itemLevel), 1, 99)
	end
	return "Lv." .. tostring(lv)
end

function EquipmentUiRules.formatDummyExpRate(expPerSec: number): string
	if type(expPerSec) ~= "number" or expPerSec ~= expPerSec or expPerSec <= 0 or expPerSec >= math.huge then
		return ""
	end
	return "+" .. BigNumberRules.format(expPerSec) .. "/s"
end

function EquipmentUiRules.hasBetterGearUpgrade(
	weapons: { GearSummaryItem },
	armors: { GearSummaryItem },
	accessories: { GearSummaryItem },
	equippedWeaponUid: string?,
	equippedArmor: { [string]: string }?,
	equippedAccessories: { [string]: string }?,
	highestClearedFloor: number?,
	preferredWeaponType: string?,
	floorConfigs: { [number]: EquipmentSlotUnlockRules.FloorUnlockConfig }?
): boolean
	local best = EquipmentUiRules.pickBestLoadoutUids(weapons, armors, accessories, preferredWeaponType)
	if type(best.weaponUid) == "string" and best.weaponUid ~= equippedWeaponUid then
		return true
	end
	local cleared = if type(highestClearedFloor) == "number" then highestClearedFloor else 15
	local configs = if type(floorConfigs) == "table" and next(floorConfigs) ~= nil
		then floorConfigs
		else EquipmentSlotUnlockRules.defaultFloorConfigs()
	local armorMap = if type(equippedArmor) == "table" then equippedArmor else {}
	for slot, uid in best.armorBySlot do
		if EquipmentSlotUnlockRules.isSlotUnlocked(slot, cleared, configs) and armorMap[slot] ~= uid then
			return true
		end
	end
	local accMap = if type(equippedAccessories) == "table" then equippedAccessories else {}
	for slot, uid in best.accessoryBySlot do
		if EquipmentSlotUnlockRules.isSlotUnlocked(slot, cleared, configs) and accMap[slot] ~= uid then
			return true
		end
	end
	return false
end

function EquipmentUiRules.shouldShowQuickEquipToast(
	hasBetterUpgrade: boolean,
	modalOpen: boolean,
	inBossZone: boolean?
): boolean
	if modalOpen == true or inBossZone == true then
		return false
	end
	return hasBetterUpgrade == true
end

function EquipmentUiRules.classifySkillBranch(statType: string): SkillBranchId
	if statType == "BaseDamagePct" or statType == "BaseHPPct" then
		return "Core"
	end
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
