--!strict
-- Builds weapon, armor, accessory, skill-tree, grade, hunter, and item catalogs.
-- Pure Luau: callers pass parsed rows. Malformed craft tokens and unknown slots are skipped.

local loadModule = require :: any
local rulesFolder = if script then (script.Parent.Parent :: any).Rules else nil
local CraftingRules = if rulesFolder then require(rulesFolder.CraftingRules) else loadModule("../Rules/CraftingRules")
local EquipmentStatsRules = if rulesFolder
	then require(rulesFolder.EquipmentStatsRules)
	else loadModule("../Rules/EquipmentStatsRules")
local AccessoryDropRules = if rulesFolder
	then require(rulesFolder.AccessoryDropRules)
	else loadModule("../Rules/AccessoryDropRules")
local SkillTreeRules = if rulesFolder
	then require(rulesFolder.SkillTreeRules)
	else loadModule("../Rules/SkillTreeRules")
local HunterLevelRules = if rulesFolder
	then require(rulesFolder.HunterLevelRules)
	else loadModule("../Rules/HunterLevelRules")
local WeightedRollRules = if rulesFolder
	then require(rulesFolder.WeightedRollRules)
	else loadModule("../Rules/WeightedRollRules")

local EquipmentTableLoader = {}

export type EquipmentTablesInput = {
	weapons: { { [string]: string } },
	armorParts: { { [string]: string } },
	armorSets: { { [string]: string } },
	accessories: { { [string]: string } },
	skillTree: { { [string]: string } },
	grades: { { [string]: string } },
	hunterLevels: { { [string]: string } },
	items: { { [string]: string } },
}

export type WeaponCatalogEntry = {
	id: number,
	weaponType: CraftingRules.WeaponType,
	nameKey: string,
	tier: number,
	baseDamage: number,
	baseCriRate: number,
	gaugeMax: number,
	modelAssetId: string,
	isStarter: boolean,
	canDrop: boolean,
	recipe: CraftingRules.WeaponRecipe,
}

export type ArmorCatalogEntry = {
	id: number,
	slot: CraftingRules.ArmorSlot,
	setId: number,
	nameKey: string,
	tier: number,
	bonusHP: number,
	bonusDefense: number,
	bonusDamage: number,
	bonusCriRate: number,
	recipe: CraftingRules.ArmorRecipe,
}

export type ArmorSetCatalogEntry = EquipmentStatsRules.ArmorSetConfig & {
	nameKey: string,
}

export type AccessoryCatalogEntry = AccessoryDropRules.AccessoryTemplate & {
	nameKey: string,
	baseAttackPower: number,
}

export type SkillNodeCatalogEntry = SkillTreeRules.SkillNodeConfig & {
	nameKey: string,
}

export type ItemCatalogEntry = {
	id: number,
	code: string,
	nameKey: string,
	category: string,
	gradeId: number,
}

export type LoadedEquipmentData = {
	weaponsById: { [number]: WeaponCatalogEntry },
	weaponList: { WeaponCatalogEntry },
	weaponTemplatesById: { [number]: EquipmentStatsRules.WeaponTemplateStats },
	armorsById: { [number]: ArmorCatalogEntry },
	armorList: { ArmorCatalogEntry },
	armorTemplatesById: { [number]: EquipmentStatsRules.ArmorTemplateStats },
	armorSetsById: { [number]: ArmorSetCatalogEntry },
	accessoriesById: { [number]: AccessoryCatalogEntry },
	accessoryTemplates: { AccessoryDropRules.AccessoryTemplate },
	skillNodesById: { [number]: SkillNodeCatalogEntry },
	skillNodeList: { SkillNodeCatalogEntry },
	gradeStatMultById: { [number]: number },
	defaultGradeWeights: { WeightedRollRules.WeightedEntry },
	hunterLevelsByLevel: { [number]: HunterLevelRules.HunterLevelConfig },
	itemsById: { [number]: ItemCatalogEntry },
}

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

-- Mirrors EquipmentAffixRules tier scaling (1.5^(tier-1)). Sheet base stats are final per-tier values, so they are
-- normalized back to Tier-1 bases before being handed to rollAffixes as fixed-stat overrides.
local TIER_GROWTH = 1.5

local SET_BONUS_STATS: { [string]: boolean } = {
	DamagePct = true,
	HPPct = true,
	CriRateAdd = true,
	PartBreakPct = true,
	StunPct = true,
	DodgeCooldownReducePct = true,
	CritDamageAdd = true,
}

local SKILL_SCOPES: { [string]: boolean } = {
	All = true,
	Greatsword = true,
	Hammer = true,
	DualBlades = true,
	Staff = true,
}

local SKILL_STATS: { [string]: boolean } = {
	BaseDamagePct = true,
	BaseHPPct = true,
	Skill1MoveDistPct = true,
	Skill1CooldownReducePct = true,
	Skill1DamagePct = true,
	Skill2RangePct = true,
	Skill2CooldownReducePct = true,
	Skill2DamagePct = true,
	DodgeCooldownReducePct = true,
	PartBreakPct = true,
	StunPct = true,
	SpecialDamagePct = true,
	KnockdownPct = true,
	OverdriveDurationPct = true,
	BossDamagePct = true,
	CritDamageAdd = true,
}

local NODE_SHAPES: { [string]: boolean } = {
	Circle = true,
	Square = true,
	Diamond = true,
}

local COST_TYPES: { [string]: boolean } = {
	Gold = true,
	SkillPoint = true,
}

local function readFinite(row: { [string]: string }, key: string): number?
	local value = tonumber(row[key])
	if value == nil or value ~= value or value >= math.huge or value <= -math.huge then
		return nil
	end
	return value
end

local function readPositiveInt(row: { [string]: string }, key: string): number?
	local value = readFinite(row, key)
	if value == nil or value < 1 or value % 1 ~= 0 then
		return nil
	end
	return value
end

local function readNonNegativeInt(row: { [string]: string }, key: string): number?
	local value = readFinite(row, key)
	if value == nil or value < 0 or value % 1 ~= 0 then
		return nil
	end
	return value
end

local function readNonNegative(row: { [string]: string }, key: string): number?
	local value = readFinite(row, key)
	if value == nil or value < 0 then
		return nil
	end
	return value
end

local function readOptionalPositiveInt(row: { [string]: string }, key: string, default: number): number?
	local raw = row[key]
	if raw == nil or raw == "" then
		return default
	end
	return readPositiveInt(row, key)
end

local function readOptionalNonNegative(row: { [string]: string }, key: string, default: number): number?
	local raw = row[key]
	if raw == nil or raw == "" then
		return default
	end
	return readNonNegative(row, key)
end

local function normalizedBase(value: number, tier: number): number
	return value / (TIER_GROWTH ^ (tier - 1))
end

local function readShopOnly(row: { [string]: string }, slot: string): boolean
	local raw = row.IsShopOnly
	if type(raw) ~= "string" or string.match(raw, "%S") == nil then
		return slot == "Charm"
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$") or raw
	return string.upper(trimmed) == "TRUE"
end

local function readVfxEffectId(row: { [string]: string }): string
	local raw = row.VfxEffectId
	if type(raw) ~= "string" then
		return ""
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$")
	return trimmed or ""
end

local function readExplicitTrue(row: { [string]: string }, key: string): boolean
	local raw = row[key]
	if type(raw) ~= "string" or string.match(raw, "%S") == nil then
		return false
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$") or raw
	return string.upper(trimmed) == "TRUE"
end

-- Missing column defaults to eligible. An explicit FALSE, or a starter row, opts out.
local function readEligibleFlag(row: { [string]: string }, key: string, isStarter: boolean): boolean
	if isStarter then
		return false
	end
	local raw = row[key]
	if type(raw) ~= "string" or string.match(raw, "%S") == nil then
		return true
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$") or raw
	return string.upper(trimmed) ~= "FALSE"
end

local function readPreferredNonNegative(row: { [string]: string }, primary: string, fallback: string?): number?
	local primaryRaw = row[primary]
	if primaryRaw ~= nil and primaryRaw ~= "" then
		return readNonNegative(row, primary)
	end
	if fallback ~= nil then
		local fallbackRaw = row[fallback]
		if fallbackRaw ~= nil and fallbackRaw ~= "" then
			return readNonNegative(row, fallback)
		end
	end
	return nil
end

local function readOptionalFinite(row: { [string]: string }, key: string, default: number): number?
	local raw = row[key]
	if raw == nil or raw == "" then
		return default
	end
	return readFinite(row, key)
end

local function readNodeShape(row: { [string]: string }): string?
	local raw = row.NodeShape
	if type(raw) ~= "string" or raw == "" then
		return "Circle"
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$") or raw
	if trimmed == "" then
		return "Circle"
	end
	if NODE_SHAPES[trimmed] == true then
		return trimmed
	end
	return nil
end

local function nonEmpty(value: any): string?
	if type(value) == "string" and value ~= "" then
		return value
	end
	return nil
end

local function weightParser(): (string) -> { WeightedRollRules.WeightedEntry }
	local aliased = (WeightedRollRules :: any).parseWeightedList
	if type(aliased) == "function" then
		return aliased
	end
	return WeightedRollRules.parseWeightList
end

local function tryParseMaterials(raw: any): { CraftingRules.MaterialCost }?
	if type(raw) ~= "string" then
		return nil
	end
	local ok, parsed = pcall(CraftingRules.parseMaterialList, raw)
	if not ok or type(parsed) ~= "table" then
		return nil
	end
	return parsed
end

local function tryParseWeights(raw: any): { WeightedRollRules.WeightedEntry }?
	if type(raw) ~= "string" then
		return nil
	end
	local ok, parsed = pcall(weightParser(), raw)
	if not ok or type(parsed) ~= "table" then
		return nil
	end
	return parsed
end

local function sortedById(map: { [number]: any }): { any }
	local list = {}
	for _, entry in pairs(map) do
		table.insert(list, entry)
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

local function parseWeapon(row: { [string]: string }): WeaponCatalogEntry?
	local weaponType = row.WeaponType
	local nameKey = nonEmpty(row.NameKey)
	local modelAssetId = row.ModelAssetId
	if type(weaponType) ~= "string" or WEAPON_TYPES[weaponType] ~= true or nameKey == nil then
		return nil
	end
	if type(modelAssetId) ~= "string" then
		return nil
	end
	local id = readPositiveInt(row, "Id")
	local tier = readPositiveInt(row, "Tier")
	local baseDamage = readPreferredNonNegative(row, "BaseAttackPower", "BaseDamage")
	local baseCriRate = readOptionalNonNegative(row, "BaseCriRate", 0)
	local gaugeMax = readOptionalNonNegative(row, "GaugeMax", 100)
	local craftHunterLv = readPositiveInt(row, "CraftHunterLv")
	local craftGold = readNonNegative(row, "CraftGold")
	local isStarter = readExplicitTrue(row, "IsStarter")
	local canDrop = readEligibleFlag(row, "CanDrop", isStarter)
	local canCraft = readEligibleFlag(row, "CanCraft", isStarter)
	if
		id == nil
		or tier == nil
		or baseDamage == nil
		or baseCriRate == nil
		or gaugeMax == nil
		or craftHunterLv == nil
		or craftGold == nil
	then
		return nil
	end
	local craftMats = tryParseMaterials(row.CraftMats)
	local craftGradeWeights = tryParseWeights(row.CraftGradeWeights)
	if craftMats == nil or craftGradeWeights == nil then
		return nil
	end
	local typedWeapon = weaponType :: CraftingRules.WeaponType
	return {
		id = id,
		weaponType = typedWeapon,
		nameKey = nameKey,
		tier = tier,
		baseDamage = baseDamage,
		baseCriRate = baseCriRate,
		gaugeMax = gaugeMax,
		modelAssetId = modelAssetId,
		isStarter = isStarter,
		canDrop = canDrop,
		recipe = {
			id = id,
			weaponType = typedWeapon,
			tier = tier,
			isStarter = isStarter,
			canCraft = canCraft,
			fixedBaseOverrides = if baseDamage > 0 then { AttackPower = normalizedBase(baseDamage, tier) } else nil,
			craftHunterLv = craftHunterLv,
			craftGold = craftGold,
			craftMats = craftMats,
			craftGradeWeights = craftGradeWeights,
		},
	}
end

local function parseArmor(row: { [string]: string }): ArmorCatalogEntry?
	local slot = row.Slot
	local nameKey = nonEmpty(row.NameKey)
	if type(slot) ~= "string" or ARMOR_SLOTS[slot] ~= true or nameKey == nil then
		return nil
	end
	local id = readPositiveInt(row, "Id")
	local setId = readPositiveInt(row, "SetId")
	local tier = readOptionalPositiveInt(row, "Tier", 1)
	local unlockHunterLv = readPositiveInt(row, "UnlockHunterLv")
	local bonusHP = readPreferredNonNegative(row, "BaseMaxHP", "BonusHP")
	local bonusDefense = readOptionalNonNegative(row, "BonusDefense", 0)
	local bonusDamage = readOptionalNonNegative(row, "BonusDamage", 0)
	local bonusCriRate = readOptionalNonNegative(row, "BonusCriRate", 0)
	local craftGold = readNonNegative(row, "CraftGold")
	if
		id == nil
		or setId == nil
		or tier == nil
		or unlockHunterLv == nil
		or bonusHP == nil
		or bonusDefense == nil
		or bonusDamage == nil
		or bonusCriRate == nil
		or craftGold == nil
	then
		return nil
	end
	local craftMats = tryParseMaterials(row.CraftMats)
	local craftGradeWeights = tryParseWeights(row.CraftGradeWeights)
	if craftMats == nil or craftGradeWeights == nil then
		return nil
	end
	local typedSlot = slot :: CraftingRules.ArmorSlot
	-- Every armor slot's only fixed stat is MaxHP. Legacy defense/damage columns stay optional and are not overrides.
	return {
		id = id,
		slot = typedSlot,
		setId = setId,
		nameKey = nameKey,
		tier = tier,
		bonusHP = bonusHP,
		bonusDefense = bonusDefense,
		bonusDamage = bonusDamage,
		bonusCriRate = bonusCriRate,
		recipe = {
			id = id,
			slot = typedSlot,
			setId = setId,
			tier = tier,
			fixedBaseOverrides = if bonusHP > 0 then { MaxHP = normalizedBase(bonusHP, tier) } else nil,
			unlockHunterLv = unlockHunterLv,
			craftGold = craftGold,
			craftMats = craftMats,
			craftGradeWeights = craftGradeWeights,
		},
	}
end

local function parseArmorSet(row: { [string]: string }): ArmorSetCatalogEntry?
	local nameKey = nonEmpty(row.NameKey)
	local set2Stat = row.Set2Stat
	local set4Stat = row.Set4Stat
	if nameKey == nil or type(set2Stat) ~= "string" or type(set4Stat) ~= "string" then
		return nil
	end
	if SET_BONUS_STATS[set2Stat] ~= true or SET_BONUS_STATS[set4Stat] ~= true then
		return nil
	end
	local id = readPositiveInt(row, "Id")
	local set2Value = readFinite(row, "Set2Value")
	local set4Value = readFinite(row, "Set4Value")
	if id == nil or set2Value == nil or set4Value == nil then
		return nil
	end
	return {
		id = id,
		nameKey = nameKey,
		set2Stat = set2Stat :: EquipmentStatsRules.SetBonusStat,
		set2Value = set2Value,
		set4Stat = set4Stat :: EquipmentStatsRules.SetBonusStat,
		set4Value = set4Value,
	}
end

local function parseAccessory(row: { [string]: string }): AccessoryCatalogEntry?
	local slot = row.Slot
	local nameKey = nonEmpty(row.NameKey)
	if type(slot) ~= "string" or ACCESSORY_SLOTS[slot] ~= true or nameKey == nil then
		return nil
	end
	local id = readPositiveInt(row, "Id")
	local tier = readOptionalPositiveInt(row, "Tier", 1)
	local isShopOnly = readShopOnly(row, slot)
	local sourceBossId = if isShopOnly
		then readNonNegativeInt(row, "SourceBossId")
		else readPositiveInt(row, "SourceBossId")
	local dropWeight = readFinite(row, "DropWeight")
	local baseAttackPower = readPreferredNonNegative(row, "BaseAttackPower", "DamageMin")
	if baseAttackPower == nil and (row.BaseAttackPower == nil or row.BaseAttackPower == "") then
		local legacy = row.DamageMin
		if legacy == nil or legacy == "" then
			baseAttackPower = 0
		end
	end
	local damageMin = readOptionalFinite(row, "DamageMin", 0)
	local damageMax = readOptionalFinite(row, "DamageMax", 0)
	local hpMin = readOptionalFinite(row, "HPMin", 0)
	local hpMax = readOptionalFinite(row, "HPMax", 0)
	local criRateMin = readOptionalFinite(row, "CriRateMin", 0)
	local criRateMax = readOptionalFinite(row, "CriRateMax", 0)
	local weightRejected = dropWeight == nil or (if isShopOnly then dropWeight < 0 else dropWeight <= 0)
	if
		id == nil
		or tier == nil
		or sourceBossId == nil
		or weightRejected
		or baseAttackPower == nil
		or damageMin == nil
		or damageMax == nil
		or hpMin == nil
		or hpMax == nil
		or criRateMin == nil
		or criRateMax == nil
	then
		return nil
	end
	local gradeWeights = tryParseWeights(row.GradeWeights)
	if gradeWeights == nil then
		return nil
	end
	local typedSlot = slot :: AccessoryDropRules.AccessoryTemplateSlot
	local attackOverride = if typedSlot ~= "Charm" and baseAttackPower > 0
		then normalizedBase(baseAttackPower, tier)
		else nil
	return {
		id = id,
		slot = typedSlot,
		nameKey = nameKey,
		tier = tier,
		sourceBossId = sourceBossId,
		dropWeight = dropWeight :: number,
		gradeWeights = gradeWeights,
		damageMin = damageMin,
		damageMax = damageMax,
		hpMin = hpMin,
		hpMax = hpMax,
		criRateMin = criRateMin,
		criRateMax = criRateMax,
		baseAttackPower = baseAttackPower,
		fixedBaseOverrides = if attackOverride ~= nil then { AttackPower = attackOverride } else nil,
		isShopOnly = isShopOnly,
		vfxEffectId = readVfxEffectId(row),
	}
end

local function parseSkillNode(row: { [string]: string }): SkillNodeCatalogEntry?
	local weaponType = row.WeaponType
	local statType = row.StatType
	local costType = row.CostType
	local nameKey = nonEmpty(row.NameKey)
	if nameKey == nil or type(weaponType) ~= "string" or type(statType) ~= "string" or type(costType) ~= "string" then
		return nil
	end
	if SKILL_SCOPES[weaponType] ~= true or SKILL_STATS[statType] ~= true or COST_TYPES[costType] ~= true then
		return nil
	end
	local id = readPositiveInt(row, "Id")
	local valuePerRank = readFinite(row, "ValuePerRank")
	local maxRank = readPositiveInt(row, "MaxRank")
	local prereqNodeId = readNonNegativeInt(row, "PrereqNodeId")
	local unlockHunterLv = readOptionalPositiveInt(row, "UnlockHunterLv", 1)
	local baseCost = readNonNegative(row, "BaseCost")
	local costGrowth = readFinite(row, "CostGrowth")
	local tier = readOptionalPositiveInt(row, "Tier", 1)
	local nodeShape = readNodeShape(row)
	local posX = readOptionalFinite(row, "PosX", 0.5)
	local posY = readOptionalFinite(row, "PosY", 0.5)
	local iconId = readOptionalPositiveInt(row, "IconId", 9004)
	if
		id == nil
		or valuePerRank == nil
		or maxRank == nil
		or prereqNodeId == nil
		or unlockHunterLv == nil
		or baseCost == nil
		or costGrowth == nil
		or tier == nil
		or nodeShape == nil
		or posX == nil
		or posY == nil
		or iconId == nil
	then
		return nil
	end
	return {
		id = id,
		weaponType = weaponType :: SkillTreeRules.ScopeType,
		nameKey = nameKey,
		statType = statType :: SkillTreeRules.StatType,
		valuePerRank = valuePerRank,
		maxRank = maxRank,
		prereqNodeId = prereqNodeId,
		unlockHunterLv = unlockHunterLv,
		costType = costType :: "Gold" | "SkillPoint",
		baseCost = baseCost,
		costGrowth = costGrowth,
		tier = tier,
		nodeShape = nodeShape :: SkillTreeRules.NodeShape,
		posX = math.clamp(posX, 0, 1),
		posY = math.clamp(posY, 0, 1),
		iconId = iconId,
	}
end

local function parseGrade(row: { [string]: string }): (number?, number?, number?)
	local id = readPositiveInt(row, "Id")
	local equipStatMult = readFinite(row, "EquipStatMult")
	local defaultRollWeight = readFinite(row, "DefaultRollWeight")
	if id == nil or equipStatMult == nil or defaultRollWeight == nil or defaultRollWeight <= 0 then
		return nil, nil, nil
	end
	return id, equipStatMult, defaultRollWeight
end

local function parseHunterLevel(row: { [string]: string }): HunterLevelRules.HunterLevelConfig?
	local level = readPositiveInt(row, "Level")
	local requiredExp = readNonNegative(row, "RequiredExp")
	local baseHP = readNonNegative(row, "BaseHP")
	local baseDamage = readNonNegative(row, "BaseDamage")
	local skillPointsReward = readNonNegativeInt(row, "SkillPointsReward")
	if level == nil or requiredExp == nil or baseHP == nil or baseDamage == nil or skillPointsReward == nil then
		return nil
	end
	return {
		level = level,
		requiredExp = requiredExp,
		baseHP = baseHP,
		baseDamage = baseDamage,
		skillPointsReward = skillPointsReward,
	}
end

local function parseItem(row: { [string]: string }): ItemCatalogEntry?
	local code = nonEmpty(row.Code)
	local nameKey = nonEmpty(row.NameKey)
	local category = nonEmpty(row.Category)
	local id = readPositiveInt(row, "Id")
	local gradeId = readPositiveInt(row, "GradeId")
	if id == nil or code == nil or nameKey == nil or category == nil or gradeId == nil then
		return nil
	end
	return {
		id = id,
		code = code,
		nameKey = nameKey,
		category = category,
		gradeId = gradeId,
	}
end

function EquipmentTableLoader.build(tables: EquipmentTablesInput): LoadedEquipmentData
	local weaponsById: { [number]: WeaponCatalogEntry } = {}
	for _, row in tables.weapons do
		local entry = parseWeapon(row)
		if entry ~= nil then
			weaponsById[entry.id] = entry
		end
	end

	local armorsById: { [number]: ArmorCatalogEntry } = {}
	for _, row in tables.armorParts do
		local entry = parseArmor(row)
		if entry ~= nil then
			armorsById[entry.id] = entry
		end
	end

	local armorSetsById: { [number]: ArmorSetCatalogEntry } = {}
	for _, row in tables.armorSets do
		local entry = parseArmorSet(row)
		if entry ~= nil then
			armorSetsById[entry.id] = entry
		end
	end

	local accessoriesById: { [number]: AccessoryCatalogEntry } = {}
	for _, row in tables.accessories do
		local entry = parseAccessory(row)
		if entry ~= nil then
			accessoriesById[entry.id] = entry
		end
	end

	local skillNodesById: { [number]: SkillNodeCatalogEntry } = {}
	for _, row in tables.skillTree do
		local entry = parseSkillNode(row)
		if entry ~= nil then
			skillNodesById[entry.id] = entry
		end
	end

	local gradeStatMultById: { [number]: number } = {}
	local gradeWeightById: { [number]: number } = {}
	for _, row in tables.grades do
		local id, equipStatMult, defaultRollWeight = parseGrade(row)
		if id ~= nil and equipStatMult ~= nil and defaultRollWeight ~= nil then
			gradeStatMultById[id] = equipStatMult
			gradeWeightById[id] = defaultRollWeight
		end
	end

	local hunterLevelsByLevel: { [number]: HunterLevelRules.HunterLevelConfig } = {}
	for _, row in tables.hunterLevels do
		local entry = parseHunterLevel(row)
		if entry ~= nil then
			hunterLevelsByLevel[entry.level] = entry
		end
	end

	local itemsById: { [number]: ItemCatalogEntry } = {}
	for _, row in tables.items do
		local entry = parseItem(row)
		if entry ~= nil then
			itemsById[entry.id] = entry
		end
	end

	local weaponTemplatesById: { [number]: EquipmentStatsRules.WeaponTemplateStats } = {}
	for id, entry in weaponsById do
		weaponTemplatesById[id] = {
			baseDamage = entry.baseDamage,
			baseCriRate = entry.baseCriRate,
		}
	end

	local armorTemplatesById: { [number]: EquipmentStatsRules.ArmorTemplateStats } = {}
	for id, entry in armorsById do
		armorTemplatesById[id] = {
			bonusDamage = entry.bonusDamage,
			bonusHP = entry.bonusHP,
			bonusDefense = entry.bonusDefense,
			bonusCriRate = entry.bonusCriRate,
		}
	end

	local gradeIds = {}
	for id in gradeStatMultById do
		table.insert(gradeIds, id)
	end
	table.sort(gradeIds)
	local defaultGradeWeights: { WeightedRollRules.WeightedEntry } = {}
	for _, id in gradeIds do
		local weight = gradeWeightById[id]
		if weight ~= nil then
			table.insert(defaultGradeWeights, {
				id = id,
				weight = weight,
			})
		end
	end

	return {
		weaponsById = weaponsById,
		weaponList = sortedById(weaponsById) :: { WeaponCatalogEntry },
		weaponTemplatesById = weaponTemplatesById,
		armorsById = armorsById,
		armorList = sortedById(armorsById) :: { ArmorCatalogEntry },
		armorTemplatesById = armorTemplatesById,
		armorSetsById = armorSetsById,
		accessoriesById = accessoriesById,
		accessoryTemplates = sortedById(accessoriesById) :: { AccessoryDropRules.AccessoryTemplate },
		skillNodesById = skillNodesById,
		skillNodeList = sortedById(skillNodesById) :: { SkillNodeCatalogEntry },
		gradeStatMultById = gradeStatMultById,
		defaultGradeWeights = defaultGradeWeights,
		hunterLevelsByLevel = hunterLevelsByLevel,
		itemsById = itemsById,
	}
end

return EquipmentTableLoader
