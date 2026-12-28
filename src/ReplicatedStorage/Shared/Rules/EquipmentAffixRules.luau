--!strict
-- Hybrid 12-stat affix rolls: 13-slot identity, 5-grade lines, and staged-stat clamps.
-- Pure Luau. Pass `rng: () -> number` in; this module never reads Roblox globals.

local EquipmentAffixRules = {}

-- Player baseline WalkSpeed: 130% of Roblox default (16 * 1.3 = 20.8 studs/s).
EquipmentAffixRules.BASE_WALK_SPEED = 20.8

export type ContinuousStatKey = "AttackPower" | "CritRate" | "MaxHP" | "Defense"
export type StagedStatKey =
	"Focus"
	| "MoveSpeed"
	| "EvadeDistance"
	| "EnergyGain"
	| "SkillHealBonus"
	| "EnclosureGoldRate"
	| "DummyMasteryRate"
	| "DummyExpRate"
	| "MythicDropDouble"
export type EquipmentStatKey = ContinuousStatKey | StagedStatKey

export type GearSlot14 =
	"Weapon"
	| "Head"
	| "Shoulder"
	| "Torso"
	| "Bracers"
	| "Hands"
	| "Belt"
	| "Legs"
	| "Feet"
	| "Necklace"
	| "Earring"
	| "RingL"
	| "RingR"
	| "Charm"

export type RollSlotKey =
	"Weapon"
	| "Head"
	| "Shoulder"
	| "Torso"
	| "Bracers"
	| "Hands"
	| "Belt"
	| "Legs"
	| "Feet"
	| "Necklace"
	| "Earring"
	| "Ring"
	| "Charm"

export type AffixEntry = {
	statKey: EquipmentStatKey,
	value: number,
	isFixed: boolean?,
}

export type StageSummary = {
	statKey: StagedStatKey,
	totalPoints: number,
	maxLevel: number,
	effectiveLevel: number,
	excessPoints: number,
	maxPerkActive: boolean,
	effectValue: number,
}

export type ContinuousRollRange = {
	min: number,
	max: number,
}

export type GradeAffixProfile = {
	gradeId: number,
	randomAffixCount: number,
	combatStagedPoints: number,
	productionStagedPoints: number,
	continuousGradeMult: number,
}

export type RollAffixesInput = {
	slot: RollSlotKey,
	gradeId: number,
	tier: number,
	gradeStatMultById: { [number]: number }?,
	fixedBaseOverrides: { [ContinuousStatKey]: number }?,
}

export type DefenseConfig = {
	constantK: number?,
}

export type WeightEntry = {
	id: number,
	weight: number,
}

export type AggregatedHybridStats = {
	attackPower: number,
	critRate: number,
	maxHP: number,
	defense: number,
	defenseDmgMult: number,
	stages: { [StagedStatKey]: StageSummary },
}

type SlotIdentity = {
	fixed: { EquipmentStatKey },
	random: { EquipmentStatKey },
}

type StageSpec = {
	maxLevel: number,
	effects: { number },
}

local R_MAX = 0.999999999999
local DEFAULT_DEFENSE_K = 250
local DEFAULT_BASE_CRIT = 0.05
local DEFAULT_CRIT_CAP = 0.80
local CRIT_MIN = 0.01
local CRIT_MAX = 0.25
local MAX_FLAT = 9007199254740992 -- 2^53, last exact integer step
local MAX_TIER = 200

local CONTINUOUS_SET: { [string]: boolean } = {
	AttackPower = true,
	CritRate = true,
	MaxHP = true,
	Defense = true,
}

local STAGED_SET: { [string]: boolean } = {
	Focus = true,
	MoveSpeed = true,
	EvadeDistance = true,
	EnergyGain = true,
	SkillHealBonus = true,
	EnclosureGoldRate = true,
	DummyMasteryRate = true,
	DummyExpRate = true,
	MythicDropDouble = true,
}

local COMBAT_STAGED: { [string]: boolean } = {
	Focus = true,
	MoveSpeed = true,
	EvadeDistance = true,
	EnergyGain = true,
	SkillHealBonus = true,
}

local PRODUCTION_STAGED: { [string]: boolean } = {
	EnclosureGoldRate = true,
	DummyMasteryRate = true,
	DummyExpRate = true,
}

local FLAT_CONTINUOUS: { [string]: boolean } = {
	AttackPower = true,
	MaxHP = true,
	Defense = true,
}

local STAGE_SPECS: { [string]: StageSpec } = {
	Focus = { maxLevel = 5, effects = { 0.06, 0.12, 0.18, 0.24, 0.30 } },
	MoveSpeed = { maxLevel = 5, effects = { 0.036, 0.072, 0.108, 0.144, 0.18 } },
	EvadeDistance = { maxLevel = 5, effects = { 0.09, 0.18, 0.27, 0.36, 0.45 } },
	EnergyGain = { maxLevel = 5, effects = { 0.09, 0.18, 0.27, 0.36, 0.45 } },
	SkillHealBonus = { maxLevel = 5, effects = { 0.12, 0.24, 0.36, 0.48, 0.60 } },
	EnclosureGoldRate = { maxLevel = 5, effects = { 0.10, 0.20, 0.30, 0.40, 0.50 } },
	DummyMasteryRate = { maxLevel = 5, effects = { 0.10, 0.20, 0.30, 0.40, 0.50 } },
	DummyExpRate = { maxLevel = 5, effects = { 0.10, 0.20, 0.30, 0.40, 0.50 } },
	MythicDropDouble = { maxLevel = 1, effects = { 2.0 } },
}

local FOCUS_DUAL_BLADES_GAUGE = { 0.09, 0.18, 0.27, 0.36, 0.45 }

local GRADE_PROFILES: { GradeAffixProfile } = {
	{
		gradeId = 1,
		randomAffixCount = 0,
		combatStagedPoints = 0,
		productionStagedPoints = 0,
		continuousGradeMult = 1.0,
	},
	{
		gradeId = 2,
		randomAffixCount = 0,
		combatStagedPoints = 0,
		productionStagedPoints = 0,
		continuousGradeMult = 1.35,
	},
	{
		gradeId = 3,
		randomAffixCount = 1,
		combatStagedPoints = 1,
		productionStagedPoints = 1,
		continuousGradeMult = 1.85,
	},
	{
		gradeId = 4,
		randomAffixCount = 2,
		combatStagedPoints = 1,
		productionStagedPoints = 1,
		continuousGradeMult = 2.75,
	},
	{
		gradeId = 5,
		randomAffixCount = 3,
		combatStagedPoints = 1,
		productionStagedPoints = 1,
		continuousGradeMult = 4.5,
	},
}

local SLOT_IDENTITY: { [string]: SlotIdentity } = {
	Weapon = {
		fixed = { "AttackPower" },
		random = { "CritRate", "Focus", "EnergyGain" },
	},
	Head = {
		fixed = { "MaxHP" },
		random = { "Defense", "EnergyGain", "SkillHealBonus" },
	},
	Shoulder = {
		fixed = { "MaxHP" },
		random = { "Defense", "EvadeDistance", "EnergyGain" },
	},
	Torso = {
		fixed = { "MaxHP" },
		random = { "Defense", "EvadeDistance", "SkillHealBonus" },
	},
	Bracers = {
		fixed = { "MaxHP" },
		random = { "Defense", "Focus", "EnergyGain" },
	},
	Hands = {
		fixed = { "MaxHP" },
		random = { "Defense", "Focus", "SkillHealBonus" },
	},
	Belt = {
		fixed = { "MaxHP" },
		random = { "Defense", "MoveSpeed", "SkillHealBonus" },
	},
	Legs = {
		fixed = { "MaxHP" },
		random = { "Defense", "MoveSpeed", "EvadeDistance" },
	},
	Feet = {
		fixed = { "MaxHP" },
		random = { "Defense", "MoveSpeed", "EvadeDistance" },
	},
	Necklace = {
		fixed = { "AttackPower" },
		random = { "CritRate", "EnclosureGoldRate", "DummyMasteryRate" },
	},
	Earring = {
		fixed = { "AttackPower" },
		random = { "CritRate", "EnclosureGoldRate", "DummyMasteryRate" },
	},
	Ring = {
		fixed = { "AttackPower" },
		random = { "CritRate", "EnclosureGoldRate", "DummyMasteryRate" },
	},
	Charm = {
		fixed = { "EnclosureGoldRate", "DummyMasteryRate", "MythicDropDouble" },
		random = {},
	},
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function copyStats(source: { EquipmentStatKey }): { EquipmentStatKey }
	local copy: { EquipmentStatKey } = {}
	for index = 1, #source do
		copy[index] = source[index]
	end
	return copy
end

local function copyProfile(profile: GradeAffixProfile): GradeAffixProfile
	return {
		gradeId = profile.gradeId,
		randomAffixCount = profile.randomAffixCount,
		combatStagedPoints = profile.combatStagedPoints,
		productionStagedPoints = profile.productionStagedPoints,
		continuousGradeMult = profile.continuousGradeMult,
	}
end

local function clampGradeId(gradeId: any): number
	if not isFiniteNumber(gradeId) then
		return 1
	end
	local floored = math.floor(gradeId)
	if not isFiniteNumber(floored) or floored < 1 then
		return 1
	end
	if floored > 5 then
		return 5
	end
	return floored
end

local function clampTier(tier: any): number
	if not isFiniteNumber(tier) then
		return 1
	end
	local floored = math.floor(tier)
	if not isFiniteNumber(floored) or floored < 1 then
		return 1
	end
	if floored > MAX_TIER then
		return MAX_TIER
	end
	return floored
end

local function tierScale(tier: number): number
	local scale = 1.5 ^ (tier - 1)
	if not isFiniteNumber(scale) or scale <= 0 then
		return math.huge
	end
	return scale
end

local function toFlatInt(value: number): number
	if not isFiniteNumber(value) or value <= 0 then
		if value == math.huge then
			return MAX_FLAT
		end
		return 1
	end
	if value >= MAX_FLAT then
		return MAX_FLAT
	end
	local rounded = math.floor(value + 0.5)
	if not isFiniteNumber(rounded) or rounded < 1 then
		return 1
	end
	if rounded > MAX_FLAT then
		return MAX_FLAT
	end
	return rounded
end

local function addFlat(total: number, amount: number): number
	if not isFiniteNumber(amount) or amount <= 0 then
		return total
	end
	local sum = total + amount
	if not isFiniteNumber(sum) or sum >= MAX_FLAT then
		return MAX_FLAT
	end
	return sum
end

-- +30% of the pre-overflow line, rounded half-up in integer space (30/100).
local function overflowBonus(amount: number): number
	if not isFiniteNumber(amount) or amount <= 0 then
		return 1
	end
	if amount >= MAX_FLAT then
		return MAX_FLAT
	end
	local bonus = math.floor((amount * 30 + 50) / 100)
	if not isFiniteNumber(bonus) or bonus < 1 then
		return 1
	end
	if bonus > MAX_FLAT then
		return MAX_FLAT
	end
	return bonus
end

local function sample01(rng: () -> number): number
	local value = rng()
	if not isFiniteNumber(value) or value <= 0 then
		return 0
	end
	if value > R_MAX then
		return R_MAX
	end
	return value
end

local function roundCrit(value: number): number
	if not isFiniteNumber(value) then
		return CRIT_MIN
	end
	local clamped = math.clamp(value, CRIT_MIN, CRIT_MAX)
	local ticks = math.floor(clamped * 10000 + 0.5)
	if ticks < 100 then
		ticks = 100
	elseif ticks > 2500 then
		ticks = 2500
	end
	return ticks / 10000
end

local function sanitizePoints(raw: any): number
	if not isFiniteNumber(raw) or raw <= 0 then
		return 0
	end
	local points = math.floor(raw)
	if not isFiniteNumber(points) or points <= 0 then
		return 0
	end
	if points > MAX_FLAT then
		return MAX_FLAT
	end
	return points
end

local function normalizeSlot(slot: any): string?
	if type(slot) ~= "string" then
		return nil
	end
	if slot == "RingL" or slot == "RingR" then
		return "Ring"
	end
	if SLOT_IDENTITY[slot] == nil then
		return nil
	end
	return slot
end

local function flatRange(statKey: string, slot: string, isFixed: boolean): (number, number)
	if statKey == "AttackPower" then
		if slot == "Weapon" and isFixed then
			return 25, 32
		end
		return 8, 16
	end
	if statKey == "MaxHP" then
		if isFixed then
			return 75, 120
		end
		return 45, 80
	end
	if statKey == "Defense" then
		if isFixed then
			return 20, 35
		end
		return 12, 24
	end
	return 1, 1
end

local function readOverrides(source: any): { [string]: number }
	local overrides: { [string]: number } = {}
	if type(source) ~= "table" then
		return overrides
	end
	local attack = source.AttackPower
	local maxHP = source.MaxHP
	local defense = source.Defense
	if isFiniteNumber(attack) and attack > 0 then
		overrides.AttackPower = attack
	end
	if isFiniteNumber(maxHP) and maxHP > 0 then
		overrides.MaxHP = maxHP
	end
	if isFiniteNumber(defense) and defense > 0 then
		overrides.Defense = defense
	end
	return overrides
end

local function resolveGradeMult(profile: GradeAffixProfile, mults: any): number
	if type(mults) == "table" then
		local custom = mults[profile.gradeId]
		if isFiniteNumber(custom) and custom > 0 then
			return custom
		end
	end
	return profile.continuousGradeMult
end

local function rollFlat(
	statKey: string,
	slot: string,
	isFixed: boolean,
	scale: number,
	gradeMult: number,
	overrides: { [string]: number },
	rng: () -> number
): number
	local unit = sample01(rng)
	local override = if isFixed then overrides[statKey] else nil
	local base: number
	if override ~= nil then
		base = override * (0.9 + 0.2 * unit)
	else
		local minValue, maxValue = flatRange(statKey, slot, isFixed)
		base = minValue + (maxValue - minValue) * unit
	end
	return toFlatInt(base * scale * gradeMult)
end

local function rollCrit(gradeId: number, rng: () -> number): number
	local unit = sample01(rng)
	local base = 0.02 + (0.05 - 0.02) * unit
	local gradeFactor = 1 + 0.25 * (gradeId - 1)
	return roundCrit(base * gradeFactor)
end

local function stagedPointValue(statKey: string, profile: GradeAffixProfile, isFixed: boolean): number
	if isFixed or PRODUCTION_STAGED[statKey] then
		if profile.productionStagedPoints > 0 then
			return profile.productionStagedPoints
		end
		return 1
	end
	if profile.combatStagedPoints > 0 then
		return profile.combatStagedPoints
	end
	return 1
end

local function eligibleRandom(identity: SlotIdentity, gradeId: number): { EquipmentStatKey }
	if gradeId ~= 1 then
		return copyStats(identity.random)
	end

	local others: { EquipmentStatKey } = {}
	local combatOnly: { EquipmentStatKey } = {}
	for index = 1, #identity.random do
		local statKey = identity.random[index]
		if COMBAT_STAGED[statKey] then
			table.insert(combatOnly, statKey)
		else
			table.insert(others, statKey)
		end
	end
	if #others > 0 then
		return others
	end
	return combatOnly
end

local function drawDistinct(pool: { EquipmentStatKey }, count: number, rng: () -> number): { EquipmentStatKey }
	local working = copyStats(pool)
	local drawn: { EquipmentStatKey } = {}
	local target = math.min(count, #working)
	for _ = 1, target do
		local span = #working
		local index = math.floor(sample01(rng) * span) + 1
		if index < 1 then
			index = 1
		elseif index > span then
			index = span
		end
		table.insert(drawn, working[index])
		table.remove(working, index)
	end
	return drawn
end

local function applyOverflow(result: { AffixEntry }, remaining: number)
	if remaining <= 0 then
		return
	end

	local targets: { AffixEntry } = {}
	local originals: { number } = {}
	for index = 1, #result do
		local entry = result[index]
		if entry.isFixed == true and FLAT_CONTINUOUS[entry.statKey] == true then
			table.insert(targets, entry)
			table.insert(originals, entry.value)
		end
	end
	if #targets == 0 then
		return
	end

	for step = 1, remaining do
		local index = ((step - 1) % #targets) + 1
		local bonus = overflowBonus(originals[index])
		targets[index].value = addFlat(targets[index].value, bonus)
	end
end

local function zeroSummary(statKey: string): StageSummary
	return {
		statKey = statKey :: StagedStatKey,
		totalPoints = 0,
		maxLevel = 0,
		effectiveLevel = 0,
		excessPoints = 0,
		maxPerkActive = false,
		effectValue = 0,
	}
end

for _, identity in SLOT_IDENTITY do
	table.freeze(identity.fixed)
	table.freeze(identity.random)
	table.freeze(identity)
end
table.freeze(SLOT_IDENTITY)

for _, profile in GRADE_PROFILES do
	table.freeze(profile)
end
table.freeze(GRADE_PROFILES)

for _, spec in STAGE_SPECS do
	table.freeze(spec.effects)
	table.freeze(spec)
end
table.freeze(STAGE_SPECS)
table.freeze(FOCUS_DUAL_BLADES_GAUGE)

function EquipmentAffixRules.computeItemLevelMultiplier(itemLevel: number?, slope: number?): number
	local level = 1
	if type(itemLevel) == "number" and itemLevel == itemLevel and itemLevel < math.huge and itemLevel > -math.huge then
		level = math.max(1, math.floor(itemLevel))
	end
	local resolvedSlope = 0.075
	if type(slope) == "number" and slope == slope and slope < math.huge and slope > -math.huge then
		resolvedSlope = slope
	end
	return 1 + (level - 1) * resolvedSlope
end

function EquipmentAffixRules.isValidStatKey(statKey: string): boolean
	return type(statKey) == "string" and (CONTINUOUS_SET[statKey] == true or STAGED_SET[statKey] == true)
end

function EquipmentAffixRules.isStagedStat(statKey: string): boolean
	return type(statKey) == "string" and STAGED_SET[statKey] == true
end

function EquipmentAffixRules.isContinuousStat(statKey: string): boolean
	return type(statKey) == "string" and CONTINUOUS_SET[statKey] == true
end

function EquipmentAffixRules.getSlotIdentity(slot: string): SlotIdentity?
	local normalized = normalizeSlot(slot)
	if normalized == nil then
		return nil
	end
	local identity = SLOT_IDENTITY[normalized]
	return {
		fixed = copyStats(identity.fixed),
		random = copyStats(identity.random),
	}
end

function EquipmentAffixRules.getGradeProfile(gradeId: number): GradeAffixProfile
	return copyProfile(GRADE_PROFILES[clampGradeId(gradeId)])
end

function EquipmentAffixRules.createCharmAffixes(): { AffixEntry }
	return {
		{ statKey = "EnclosureGoldRate", value = 1, isFixed = true },
		{ statKey = "DummyMasteryRate", value = 1, isFixed = true },
		{ statKey = "MythicDropDouble", value = 1, isFixed = true },
	}
end

function EquipmentAffixRules.rollAffixes(input: RollAffixesInput, rng: () -> number): { AffixEntry }
	if type(input) ~= "table" then
		return {}
	end
	local slot = normalizeSlot((input :: any).slot)
	if slot == nil then
		return {}
	end
	if slot == "Charm" then
		return EquipmentAffixRules.createCharmAffixes()
	end

	local identity = SLOT_IDENTITY[slot]
	local profile = EquipmentAffixRules.getGradeProfile((input :: any).gradeId)
	local tier = clampTier((input :: any).tier)
	local scale = tierScale(tier)
	local gradeMult = resolveGradeMult(profile, (input :: any).gradeStatMultById)
	local overrides = readOverrides((input :: any).fixedBaseOverrides)
	local rollRng = rng
	if type(rollRng) ~= "function" then
		rollRng = function(): number
			return 0
		end
	end

	local result: { AffixEntry } = {}
	for index = 1, #identity.fixed do
		local statKey = identity.fixed[index]
		local value: number
		if STAGED_SET[statKey] then
			value = stagedPointValue(statKey, profile, true)
		else
			value = rollFlat(statKey, slot, true, scale, gradeMult, overrides, rollRng)
		end
		table.insert(result, {
			statKey = statKey,
			value = value,
			isFixed = true,
		})
	end

	local eligible = eligibleRandom(identity, profile.gradeId)
	local drawn = drawDistinct(eligible, profile.randomAffixCount, rollRng)
	for index = 1, #drawn do
		local statKey = drawn[index]
		local value: number
		if statKey == "CritRate" then
			value = rollCrit(profile.gradeId, rollRng)
		elseif STAGED_SET[statKey] then
			value = stagedPointValue(statKey, profile, false)
		else
			value = rollFlat(statKey, slot, false, scale, gradeMult, overrides, rollRng)
		end
		table.insert(result, {
			statKey = statKey,
			value = value,
			isFixed = false,
		})
	end

	applyOverflow(result, profile.randomAffixCount - #drawn)
	return result
end

local function cloneWeight(entry: WeightEntry, weight: number): WeightEntry
	return {
		id = entry.id,
		weight = weight,
	}
end

function EquipmentAffixRules.applyMythicDoubleWeights(
	entries: { WeightEntry },
	mythicDoubleActive: boolean?
): { WeightEntry }
	local copy: { WeightEntry } = {}
	if type(entries) ~= "table" then
		return copy
	end
	for index = 1, #entries do
		copy[index] = entries[index]
	end
	if mythicDoubleActive ~= true then
		return copy
	end

	local mythicIndex: number? = nil
	local commonIndex: number? = nil
	local mythicWeight: number? = nil
	local commonWeight: number? = nil
	for index = 1, #copy do
		local entry = copy[index]
		if type(entry) == "table" then
			if entry.id == 5 and mythicIndex == nil then
				mythicIndex = index
				mythicWeight = entry.weight
			elseif entry.id == 1 and commonIndex == nil then
				commonIndex = index
				commonWeight = entry.weight
			end
		end
	end
	if mythicIndex == nil or not isFiniteNumber(mythicWeight) or (mythicWeight :: number) <= 0 then
		return copy
	end

	local delta = 0
	if commonIndex ~= nil and isFiniteNumber(commonWeight) and (commonWeight :: number) > 0 then
		delta = math.min(mythicWeight :: number, commonWeight :: number)
	end
	if delta <= 0 then
		return copy
	end

	local mythicEntry = copy[mythicIndex]
	copy[mythicIndex] = cloneWeight(mythicEntry, (mythicWeight :: number) + delta)
	if commonIndex ~= nil then
		copy[commonIndex] = cloneWeight(copy[commonIndex], (commonWeight :: number) - delta)
	end
	return copy
end

function EquipmentAffixRules.computeDefenseMultiplier(defense: number, constantK: number?): number
	local safeDefense = 0
	if isFiniteNumber(defense) and defense > 0 then
		safeDefense = defense
	end
	local constant = DEFAULT_DEFENSE_K
	if isFiniteNumber(constantK) and (constantK :: number) > 0 then
		constant = constantK :: number
	end
	local denom = constant + safeDefense
	if not isFiniteNumber(denom) or denom <= 0 then
		return 0
	end
	local multiplier = constant / denom
	if not isFiniteNumber(multiplier) or multiplier < 0 then
		return 1
	end
	if multiplier > 1 then
		return 1
	end
	return multiplier
end

function EquipmentAffixRules.resolveStageSummary(statKey: StagedStatKey, rawPoints: number): StageSummary
	local spec = if type(statKey) == "string" then STAGE_SPECS[statKey] else nil
	if spec == nil then
		return zeroSummary(if type(statKey) == "string" then statKey else "Focus")
	end

	local totalPoints = sanitizePoints(rawPoints)
	local effectiveLevel = math.min(totalPoints, spec.maxLevel)
	local effectValue = 0
	if effectiveLevel >= 1 then
		effectValue = spec.effects[effectiveLevel] or 0
	end
	return {
		statKey = statKey,
		totalPoints = totalPoints,
		maxLevel = spec.maxLevel,
		effectiveLevel = effectiveLevel,
		excessPoints = math.max(0, totalPoints - spec.maxLevel),
		maxPerkActive = effectiveLevel >= spec.maxLevel,
		effectValue = effectValue,
	}
end

function EquipmentAffixRules.getFocusDualBladesGaugeBonus(effectiveLevel: number): number
	local level = sanitizePoints(effectiveLevel)
	if level <= 0 then
		return 0
	end
	if level > #FOCUS_DUAL_BLADES_GAUGE then
		level = #FOCUS_DUAL_BLADES_GAUGE
	end
	return FOCUS_DUAL_BLADES_GAUGE[level]
end

local function readBase(value: any): number
	if not isFiniteNumber(value) or value <= 0 then
		return 0
	end
	if value >= MAX_FLAT then
		return MAX_FLAT
	end
	return value
end

local function readBaseCrit(value: any): number
	if not isFiniteNumber(value) then
		return DEFAULT_BASE_CRIT
	end
	if value <= 0 then
		return 0
	end
	return value
end

local function readCritCap(value: any): number
	if not isFiniteNumber(value) or value <= 0 then
		return DEFAULT_CRIT_CAP
	end
	if value > 1 then
		return 1
	end
	return value
end

local function addPoints(total: number, amount: any): number
	local points = sanitizePoints(amount)
	if points <= 0 then
		return total
	end
	local sum = total + points
	if not isFiniteNumber(sum) or sum >= MAX_FLAT then
		return MAX_FLAT
	end
	return sum
end

function EquipmentAffixRules.aggregateAffixes(
	affixLists: { { AffixEntry } },
	baseAttack: number,
	baseHP: number,
	options: {
		baseCritRate: number?,
		critRateCap: number?,
		defenseConstantK: number?,
	}?
): AggregatedHybridStats
	local attackPower = readBase(baseAttack)
	local maxHP = readBase(baseHP)
	local defense = 0
	local critSum = 0
	local points: { [string]: number } = {}

	if type(affixLists) == "table" then
		for listIndex = 1, #affixLists do
			local list = affixLists[listIndex]
			if type(list) == "table" then
				for entryIndex = 1, #list do
					local entry = list[entryIndex]
					if type(entry) == "table" then
						local statKey = (entry :: any).statKey
						local value = (entry :: any).value
						if type(statKey) == "string" then
							if statKey == "AttackPower" then
								attackPower = addFlat(attackPower, value)
							elseif statKey == "MaxHP" then
								maxHP = addFlat(maxHP, value)
							elseif statKey == "Defense" then
								defense = addFlat(defense, value)
							elseif statKey == "CritRate" then
								if isFiniteNumber(value) and value > 0 then
									local nextCrit = critSum + value
									critSum = if isFiniteNumber(nextCrit) then nextCrit else 1
								end
							elseif STAGED_SET[statKey] then
								local stagedKey = if statKey == "DummyExpRate" then "DummyMasteryRate" else statKey
								points[stagedKey] = addPoints(points[stagedKey] or 0, value)
							end
						end
					end
				end
			end
		end
	end

	local baseCrit = DEFAULT_BASE_CRIT
	local critCap = DEFAULT_CRIT_CAP
	local defenseK: number? = nil
	if type(options) == "table" then
		baseCrit = readBaseCrit(options.baseCritRate)
		critCap = readCritCap(options.critRateCap)
		defenseK = options.defenseConstantK
	end

	local critRate = baseCrit + critSum
	if not isFiniteNumber(critRate) or critRate < 0 then
		critRate = 0
	elseif critRate > critCap then
		critRate = critCap
	end

	return {
		attackPower = attackPower,
		critRate = critRate,
		maxHP = maxHP,
		defense = defense,
		defenseDmgMult = EquipmentAffixRules.computeDefenseMultiplier(defense, defenseK),
		stages = {
			Focus = EquipmentAffixRules.resolveStageSummary("Focus", points.Focus or 0),
			MoveSpeed = EquipmentAffixRules.resolveStageSummary("MoveSpeed", points.MoveSpeed or 0),
			EvadeDistance = EquipmentAffixRules.resolveStageSummary("EvadeDistance", points.EvadeDistance or 0),
			EnergyGain = EquipmentAffixRules.resolveStageSummary("EnergyGain", points.EnergyGain or 0),
			SkillHealBonus = EquipmentAffixRules.resolveStageSummary("SkillHealBonus", points.SkillHealBonus or 0),
			EnclosureGoldRate = EquipmentAffixRules.resolveStageSummary(
				"EnclosureGoldRate",
				points.EnclosureGoldRate or 0
			),
			DummyMasteryRate = EquipmentAffixRules.resolveStageSummary(
				"DummyMasteryRate",
				points.DummyMasteryRate or 0
			),
			MythicDropDouble = EquipmentAffixRules.resolveStageSummary(
				"MythicDropDouble",
				points.MythicDropDouble or 0
			),
		},
	}
end

return EquipmentAffixRules
