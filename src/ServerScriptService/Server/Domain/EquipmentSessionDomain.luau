--!strict
-- Pure equipment, crafting, accessory, and skill-tree session transitions.
-- Every function returns a new profile and does not mutate the caller's tables.

local loadModule = require :: any
local sharedRoot = if script then (script.Parent.Parent.Parent.Parent :: any).ReplicatedStorage.Shared else nil
local coreRoot = if script then (script.Parent.Parent :: any).Core else nil

local DataConfig = if coreRoot then require(coreRoot.DataConfig) else loadModule("../Core/DataConfig")
local IdleSessionDomain = if script then require(script.Parent.IdleSessionDomain) else loadModule("./IdleSessionDomain")
local EquipmentTableLoader = if sharedRoot
	then require(sharedRoot.Config.EquipmentTableLoader)
	else loadModule("../../../ReplicatedStorage/Shared/Config/EquipmentTableLoader")
local CraftingRules = if sharedRoot
	then require(sharedRoot.Rules.CraftingRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/CraftingRules")
local EquipmentStatsRules = if sharedRoot
	then require(sharedRoot.Rules.EquipmentStatsRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/EquipmentStatsRules")
local EquipmentUiRules = if sharedRoot
	then require(sharedRoot.Rules.EquipmentUiRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/EquipmentUiRules")
local AccessoryDropRules = if sharedRoot
	then require(sharedRoot.Rules.AccessoryDropRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/AccessoryDropRules")
local EquipmentDropRules = if sharedRoot
	then require(sharedRoot.Rules.EquipmentDropRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/EquipmentDropRules")
local SkillTreeRules = if sharedRoot
	then require(sharedRoot.Rules.SkillTreeRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/SkillTreeRules")
local HunterLevelRules = if sharedRoot
	then require(sharedRoot.Rules.HunterLevelRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/HunterLevelRules")
local EquipmentSlotUnlockRules = if sharedRoot
	then require(sharedRoot.Rules.EquipmentSlotUnlockRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/EquipmentSlotUnlockRules")
local DismantleRules = if sharedRoot
	then require(sharedRoot.Rules.DismantleRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/DismantleRules")
local BigNumberRules = if sharedRoot
	then require(sharedRoot.Rules.BigNumberRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BigNumberRules")

local EquipmentSessionDomain = {}

export type GearCategory = "Weapon" | "Armor" | "Accessory"

export type GearDismantleResult = {
	category: GearCategory,
	dismantledUids: { string },
	goldGained: number,
	materialRefunds: { DismantleRules.MaterialRefund },
	skippedCount: number,
}

type GearList = { DataConfig.ProfileWeapon } | { DataConfig.ProfileArmor } | { DataConfig.ProfileAccessory }

export type MaterialDelta = {
	itemId: number,
	count: number,
}

export type ResolvedCombatProfile = {
	loadout: EquipmentStatsRules.Loadout,
	skillModifiers: SkillTreeRules.CombatModifiers,
	totalStats: EquipmentStatsRules.TotalStats,
}

export type EquipmentSnapshot = {
	hunterLevel: number,
	hunterExp: number,
	highestClearedFloor: number,
	skillPoints: number,
	gold: number,
	materials: { [string]: number },
	skillRanks: { [string]: number },
	weapons: { DataConfig.ProfileWeapon },
	armors: { DataConfig.ProfileArmor },
	accessories: { DataConfig.ProfileAccessory },
	equippedWeaponUid: string?,
	equippedArmor: { [string]: string },
	equippedAccessories: { [string]: string },
	totalStats: EquipmentStatsRules.TotalStats,
	skillModifiers: SkillTreeRules.CombatModifiers,
}

local MATERIAL_CAP = 1e9

local ACCESSORY_EQUIP_SLOTS: { [string]: boolean } = {
	Necklace = true,
	Earring = true,
	RingL = true,
	RingR = true,
	Charm = true,
}

-- Optional hybrid-stat context (from ConstDataSheet) forwarded to EquipmentStatsRules.
export type StatOptions = {
	baseCritRate: number?,
	critRateCap: number?,
	defenseConstantK: number?,
	enableSetBonuses: boolean?,
}

local function isPositiveInt(value: any): boolean
	return type(value) == "number" and value == value and value >= 1 and value % 1 == 0 and value < math.huge
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function cloneProfile(profile: DataConfig.PlayerProfile): DataConfig.PlayerProfile
	return IdleSessionDomain.cloneProfile(profile)
end

local function numericMaterials(materials: { [string]: number }): { [number]: number }
	local numeric: { [number]: number } = {}
	for key, count in materials do
		if type(key) == "string" then
			local itemId = tonumber(key)
			if isPositiveInt(itemId) and isPositiveInt(count) then
				numeric[itemId :: number] = count
			end
		end
	end
	return numeric
end

local function stringMaterials(materials: { [number]: number }): { [string]: number }
	local mapped: { [string]: number } = {}
	for itemId, count in materials do
		if isPositiveInt(itemId) and isPositiveInt(count) then
			mapped[tostring(itemId)] = count
		end
	end
	return mapped
end

local function numericRanks(ranks: { [string]: number }): { [number]: number }
	local numeric: { [number]: number } = {}
	for key, rank in ranks do
		if type(key) == "string" then
			local nodeId = tonumber(key)
			if isPositiveInt(nodeId) and isPositiveInt(rank) then
				numeric[nodeId :: number] = rank
			end
		end
	end
	return numeric
end

local function stringRanks(ranks: { [number]: number }): { [string]: number }
	local mapped: { [string]: number } = {}
	for nodeId, rank in ranks do
		if isPositiveInt(nodeId) and isPositiveInt(rank) then
			mapped[tostring(nodeId)] = rank
		end
	end
	return mapped
end

local function findWeapon(profile: DataConfig.PlayerProfile, uid: string): DataConfig.ProfileWeapon?
	for _, weapon in profile.weapons do
		if weapon.uid == uid then
			return weapon
		end
	end
	return nil
end

local function findArmor(profile: DataConfig.PlayerProfile, uid: string): DataConfig.ProfileArmor?
	for _, armor in profile.armors do
		if armor.uid == uid then
			return armor
		end
	end
	return nil
end

local function findAccessory(profile: DataConfig.PlayerProfile, uid: string): DataConfig.ProfileAccessory?
	for _, accessory in profile.accessories do
		if accessory.uid == uid then
			return accessory
		end
	end
	return nil
end

local function copyAffixes(list: any): { DataConfig.ProfileAffix }?
	if type(list) ~= "table" then
		return nil
	end
	local copy: { DataConfig.ProfileAffix } = {}
	for _, affix in ipairs(list) do
		table.insert(copy, {
			statKey = affix.statKey,
			value = affix.value,
			isFixed = if type(affix.isFixed) == "boolean" then affix.isFixed else nil,
		})
	end
	return copy
end

local function copyWeapon(weapon: any): DataConfig.ProfileWeapon
	return {
		uid = weapon.uid,
		templateId = weapon.templateId,
		weaponType = weapon.weaponType,
		gradeId = weapon.gradeId,
		affixes = copyAffixes(weapon.affixes),
		locked = if type(weapon.locked) == "boolean" then weapon.locked else nil,
		itemLevel = if type(weapon.itemLevel) == "number" then weapon.itemLevel else nil,
	} :: any
end

local function copyArmor(armor: any): DataConfig.ProfileArmor
	return {
		uid = armor.uid,
		templateId = armor.templateId,
		slot = armor.slot,
		setId = armor.setId,
		gradeId = armor.gradeId,
		affixes = copyAffixes(armor.affixes),
		locked = if type(armor.locked) == "boolean" then armor.locked else nil,
		itemLevel = if type(armor.itemLevel) == "number" then armor.itemLevel else nil,
	} :: any
end

local function copyAccessory(accessory: any): DataConfig.ProfileAccessory
	return {
		uid = accessory.uid,
		templateId = accessory.templateId,
		slot = accessory.slot,
		gradeId = accessory.gradeId,
		damage = accessory.damage,
		hp = accessory.hp,
		criRate = accessory.criRate,
		affixes = copyAffixes(accessory.affixes),
		locked = if type(accessory.locked) == "boolean" then accessory.locked else nil,
		itemLevel = if type(accessory.itemLevel) == "number" then accessory.itemLevel else nil,
	} :: any
end

local function copyTotalStats(stats: EquipmentStatsRules.TotalStats): EquipmentStatsRules.TotalStats
	local activeSets: { [number]: number } = {}
	for setId, count in stats.activeSets do
		activeSets[setId] = count
	end
	local stages: EquipmentStatsRules.StageMap = {}
	for statKey, summary in stats.stages do
		stages[statKey] = table.clone(summary)
	end
	return {
		defense = stats.defense,
		defenseDmgMult = stats.defenseDmgMult,
		stages = stages,
		damage = stats.damage,
		hp = stats.hp,
		criRate = stats.criRate,
		partBreakMult = stats.partBreakMult,
		stunMult = stats.stunMult,
		critDamageAdd = stats.critDamageAdd,
		dodgeCooldownReduceAdd = stats.dodgeCooldownReduceAdd,
		activeSets = activeSets,
	}
end

local function copyModifiers(modifiers: SkillTreeRules.CombatModifiers): SkillTreeRules.CombatModifiers
	return {
		attackSpeedMult = modifiers.attackSpeedMult,
		chargeTimeMult = modifiers.chargeTimeMult,
		damageMult = modifiers.damageMult,
		dodgeCooldownMult = modifiers.dodgeCooldownMult,
		criRateAdd = modifiers.criRateAdd,
		gaugeGainMult = modifiers.gaugeGainMult,
		skill1Unlocked = modifiers.skill1Unlocked,
		skill1MoveDistMult = modifiers.skill1MoveDistMult,
		skill1CooldownMult = modifiers.skill1CooldownMult,
		skill1DamageMult = modifiers.skill1DamageMult,
		skill2Unlocked = modifiers.skill2Unlocked,
		skill2RangeMult = modifiers.skill2RangeMult,
		skill2CooldownMult = modifiers.skill2CooldownMult,
		skill2DamageMult = modifiers.skill2DamageMult,
		partBreakMult = modifiers.partBreakMult,
		stunMult = modifiers.stunMult,
		magicFindBonus = modifiers.magicFindBonus,
		hpMult = modifiers.hpMult,
		baseDamagePct = modifiers.baseDamagePct,
		baseHpPct = modifiers.baseHpPct,
		specialDamagePct = modifiers.specialDamagePct,
		knockdownPct = modifiers.knockdownPct,
		overdriveDurationPct = modifiers.overdriveDurationPct,
		bossDamagePct = modifiers.bossDamagePct,
		critDamageAdd = modifiers.critDamageAdd,
	}
end

local function failureReason(value: any, fallback: string): string
	if type(value) == "string" then
		return value
	end
	return fallback
end

function EquipmentSessionDomain.addMaterials(
	profile: DataConfig.PlayerProfile,
	drops: { MaterialDelta }
): DataConfig.PlayerProfile
	local nextProfile = cloneProfile(profile)
	local materials = nextProfile.materials
	for _, drop in drops do
		if isPositiveInt(drop.itemId) and isPositiveInt(drop.count) then
			local key = tostring(drop.itemId)
			local have = materials[key]
			if not isPositiveInt(have) then
				have = 0
			end
			local sum = (have :: number) + drop.count
			if sum > MATERIAL_CAP then
				sum = MATERIAL_CAP
			end
			if sum >= 1 then
				materials[key] = sum
			end
		end
	end
	return nextProfile
end

function EquipmentSessionDomain.buildDismantleConfig(
	data: EquipmentTableLoader.LoadedEquipmentData,
	consts: { { [string]: string } }?
): DismantleRules.EquipDismantleConfig
	local values: { [string]: number } = {}
	for _, row in consts or {} do
		local value = tonumber(row.Value)
		if type(row.Key) == "string" and value ~= nil and isFiniteNumber(value) and value >= 0 then
			values[row.Key] = value
		end
	end
	local grades: { [number]: { equipStatMult: number } } = {}
	for gradeId, mult in data.gradeStatMultById do
		grades[gradeId] = { equipStatMult = mult }
	end
	return {
		goldRatio = values.EquipDismantleGoldRatio or 0.35,
		matRatio = values.EquipDismantleMatRatio or 0.50,
		accessoryBaseGold = values.AccessoryDismantleBaseGold or 250,
		grades = grades,
	}
end

local function gearList(profile: DataConfig.PlayerProfile, category: GearCategory): GearList?
	if category == "Weapon" then
		return profile.weapons
	elseif category == "Armor" then
		return profile.armors
	elseif category == "Accessory" then
		return profile.accessories
	end
	return nil
end

function EquipmentSessionDomain.setGearLocked(
	profile: DataConfig.PlayerProfile,
	category: GearCategory,
	uid: string,
	locked: boolean
): (boolean, DataConfig.PlayerProfile | string)
	local list = gearList(profile, category)
	if list == nil then
		return false, "InvalidCategory"
	elseif type(uid) ~= "string" or uid == "" then
		return false, "InvalidUid"
	elseif type(locked) ~= "boolean" then
		return false, "InvalidLocked"
	end

	for index, item in list do
		if item.uid == uid then
			local nextProfile = cloneProfile(profile)
			local nextList = assert(gearList(nextProfile, category))
			nextList[index].locked = locked
			return true, nextProfile
		end
	end
	return false, "ItemNotOwned"
end

local function equippedGearUids(profile: DataConfig.PlayerProfile, category: GearCategory): { [string]: boolean }
	local equipped: { [string]: boolean } = {}
	if category == "Weapon" then
		if type(profile.equippedWeaponUid) == "string" then
			equipped[profile.equippedWeaponUid] = true
		end
	else
		local slots = if category == "Armor" then profile.equippedArmor else profile.equippedAccessories
		for _, uid in slots do
			if type(uid) == "string" then
				equipped[uid] = true
			end
		end
	end
	return equipped
end

local function gearRefund(
	data: EquipmentTableLoader.LoadedEquipmentData,
	category: GearCategory,
	templateId: number,
	gradeId: number,
	config: DismantleRules.EquipDismantleConfig,
	floorByBossId: { [number]: number }?
): (number, { DismantleRules.MaterialRefund })
	if category == "Accessory" then
		local entry = data.accessoriesById[templateId]
		local floor = if entry ~= nil and floorByBossId ~= nil then floorByBossId[entry.sourceBossId] or 1 else 1
		return DismantleRules.computeAccessoryRefundGold(gradeId, floor, config), {}
	end
	local entry = if category == "Weapon" then data.weaponsById[templateId] else data.armorsById[templateId]
	if entry ~= nil then
		return DismantleRules.computeCraftedEquipRefund(entry.recipe.craftGold, entry.recipe.craftMats, config)
	end
	return 0, {}
end

local function keepGear<T>(list: { T }, removed: { [number]: boolean }): { T }
	local remaining: { T } = {}
	for index, item in list do
		if not removed[index] then
			table.insert(remaining, item)
		end
	end
	return remaining
end

function EquipmentSessionDomain.dismantleGear(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	category: GearCategory,
	targetUids: { string },
	dismantleCfg: DismantleRules.EquipDismantleConfig,
	floorByBossId: { [number]: number }?
): (boolean, DataConfig.PlayerProfile | string, GearDismantleResult?)
	local list = gearList(profile, category)
	if list == nil then
		return false, "InvalidCategory", nil
	end
	local result: GearDismantleResult = {
		category = category,
		dismantledUids = {},
		goldGained = 0,
		materialRefunds = {},
		skippedCount = 0,
	}
	local equipped = equippedGearUids(profile, category)
	local indices: { [string]: number } = {}
	for index, item in list do
		-- An ambiguous UID in a saved profile is not safe to dismantle.
		indices[item.uid] = if indices[item.uid] == nil then index else 0
	end

	local seen: { [string]: boolean } = {}
	local removed: { [number]: boolean } = {}
	local materials: { [number]: number } = {}
	if type(targetUids) == "table" then
		for _, uid in targetUids do
			if type(uid) ~= "string" or uid == "" then
				result.skippedCount += 1
			elseif not seen[uid] then
				seen[uid] = true
				local index = indices[uid]
				local item = if index ~= nil and index > 0 then list[index] else nil
				if item == nil or index == nil or item.locked == true or equipped[uid] then
					result.skippedCount += 1
				else
					local gold, refunds =
						gearRefund(data, category, item.templateId, item.gradeId, dismantleCfg, floorByBossId)
					result.goldGained = BigNumberRules.add(result.goldGained, gold)
					for _, refund in refunds do
						materials[refund.itemId] = (materials[refund.itemId] or 0) + refund.count
					end
					table.insert(result.dismantledUids, uid)
					removed[index] = true
				end
			end
		end
	end
	if #result.dismantledUids == 0 then
		return false, "NothingToDismantle", result
	end

	for itemId, count in materials do
		table.insert(result.materialRefunds, { itemId = itemId, count = count })
	end
	table.sort(result.materialRefunds, function(a, b)
		return a.itemId < b.itemId
	end)

	local nextProfile = if #result.materialRefunds > 0
		then EquipmentSessionDomain.addMaterials(profile, result.materialRefunds)
		else cloneProfile(profile)
	nextProfile.gold = BigNumberRules.add(nextProfile.gold, result.goldGained)
	if category == "Weapon" then
		nextProfile.weapons = keepGear(nextProfile.weapons, removed)
	elseif category == "Armor" then
		nextProfile.armors = keepGear(nextProfile.armors, removed)
	else
		nextProfile.accessories = keepGear(nextProfile.accessories, removed)
	end
	return true, nextProfile, result
end

function EquipmentSessionDomain.dismantleGearByMaxGrade(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	category: GearCategory,
	maxGradeId: number,
	dismantleCfg: DismantleRules.EquipDismantleConfig,
	floorByBossId: { [number]: number }?
): (
	boolean,
	DataConfig.PlayerProfile | string,
	GearDismantleResult?
)
	local list = gearList(profile, category)
	if list == nil then
		return false, "InvalidCategory", nil
	elseif not isPositiveInt(maxGradeId) or maxGradeId > 5 then
		return false, "InvalidMaxGrade", nil
	end
	local targets: { string } = {}
	for _, item in list do
		if item.gradeId <= maxGradeId then
			table.insert(targets, item.uid)
		end
	end
	return EquipmentSessionDomain.dismantleGear(profile, data, category, targets, dismantleCfg, floorByBossId)
end

function EquipmentSessionDomain.grantHunterExp(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	expAmount: number
): (DataConfig.PlayerProfile, number, number)
	local progress = HunterLevelRules.addExp({
		hunterLevel = profile.hunterLevel,
		hunterExp = profile.hunterExp,
		skillPoints = profile.skillPoints,
	}, data.hunterLevelsByLevel, expAmount)
	local nextProfile = cloneProfile(profile)
	nextProfile.hunterLevel = progress.state.hunterLevel
	nextProfile.hunterExp = progress.state.hunterExp
	nextProfile.skillPoints = progress.state.skillPoints
	return nextProfile, progress.levelsGained, progress.skillPointsGained
end

function EquipmentSessionDomain.setHunterLevel(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	level: number
): (boolean, DataConfig.PlayerProfile | string)
	if
		type(level) ~= "number"
		or level ~= level
		or level <= -math.huge
		or level >= math.huge
		or level ~= math.floor(level)
		or level < 1
	then
		return false, "InvalidParam"
	end
	if data.hunterLevelsByLevel[level] == nil then
		return false, "UnknownLevel"
	end
	local nextProfile = cloneProfile(profile)
	nextProfile.hunterLevel = level
	nextProfile.hunterExp = 0
	local reconciled = EquipmentSessionDomain.reconcileSkillState(nextProfile, data)
	return true, reconciled
end

local function equippedWeaponType(profile: DataConfig.PlayerProfile): CraftingRules.WeaponType
	if type(profile.equippedWeaponUid) == "string" then
		local equipped = findWeapon(profile, profile.equippedWeaponUid)
		if equipped ~= nil then
			return equipped.weaponType
		end
	end
	return "Greatsword"
end

local function mythicDoubleActive(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData
): boolean
	local resolved = EquipmentSessionDomain.resolveCombatStats(profile, data, equippedWeaponType(profile), 0, nil)
	return EquipmentStatsRules.hasMythicDropDouble(resolved.totalStats)
end

function EquipmentSessionDomain.craftWeapon(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	weaponTemplateId: number,
	uid: string,
	rng: () -> number
): (boolean, DataConfig.PlayerProfile | string, DataConfig.ProfileWeapon?)
	if type(uid) ~= "string" or uid == "" then
		return false, "InvalidUid", nil
	end
	local entry = data.weaponsById[weaponTemplateId]
	if entry == nil then
		return false, "UnknownRecipe", nil
	end
	local ok, walletOrReason, created = CraftingRules.craftWeapon({
		hunterLevel = profile.hunterLevel,
		gold = profile.gold,
		materials = numericMaterials(profile.materials),
	}, entry.recipe, data.defaultGradeWeights, uid, rng, data.gradeStatMultById, mythicDoubleActive(profile, data))
	if not ok or created == nil or type(walletOrReason) ~= "table" then
		return false, failureReason(walletOrReason, "InsufficientMaterials"), nil
	end
	local nextWallet = walletOrReason :: CraftingRules.CraftWalletState
	local nextProfile = cloneProfile(profile)
	nextProfile.gold = nextWallet.gold
	nextProfile.materials = stringMaterials(nextWallet.materials)
	local weapon = copyWeapon(created)
	table.insert(nextProfile.weapons, weapon)
	return true, nextProfile, weapon
end

function EquipmentSessionDomain.craftArmor(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	armorTemplateId: number,
	uid: string,
	rng: () -> number
): (boolean, DataConfig.PlayerProfile | string, DataConfig.ProfileArmor?)
	if type(uid) ~= "string" or uid == "" then
		return false, "InvalidUid", nil
	end
	local entry = data.armorsById[armorTemplateId]
	if entry == nil then
		return false, "UnknownRecipe", nil
	end
	local ok, walletOrReason, created = CraftingRules.craftArmor({
		hunterLevel = profile.hunterLevel,
		gold = profile.gold,
		materials = numericMaterials(profile.materials),
	}, entry.recipe, data.defaultGradeWeights, uid, rng, data.gradeStatMultById, mythicDoubleActive(profile, data))
	if not ok or created == nil or type(walletOrReason) ~= "table" then
		return false, failureReason(walletOrReason, "InsufficientMaterials"), nil
	end
	local nextWallet = walletOrReason :: CraftingRules.CraftWalletState
	local nextProfile = cloneProfile(profile)
	nextProfile.gold = nextWallet.gold
	nextProfile.materials = stringMaterials(nextWallet.materials)
	local armor = copyArmor(created)
	table.insert(nextProfile.armors, armor)
	return true, nextProfile, armor
end

function EquipmentSessionDomain.grantBossAccessoryDrop(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	bossMonsterId: number,
	uid: string,
	rng: () -> number
): (
	boolean,
	DataConfig.PlayerProfile | string,
	DataConfig.ProfileAccessory?
)
	if type(uid) ~= "string" or uid == "" then
		return false, "InvalidUid", nil
	end
	local ok, droppedOrReason = AccessoryDropRules.rollBossDrop(
		bossMonsterId,
		data.accessoryTemplates,
		data.gradeStatMultById,
		uid,
		rng,
		mythicDoubleActive(profile, data)
	)
	if not ok or type(droppedOrReason) ~= "table" then
		return false, failureReason(droppedOrReason, "NoBossDropPool"), nil
	end
	local dropped = copyAccessory(droppedOrReason :: DataConfig.ProfileAccessory)
	local nextProfile = cloneProfile(profile)
	table.insert(nextProfile.accessories, dropped)
	return true, nextProfile, dropped
end

function EquipmentSessionDomain.grantDroppedEquipment(
	profile: DataConfig.PlayerProfile,
	dropped: EquipmentDropRules.DroppedGear,
	maxTotalGear: number?,
	allowOverflow: boolean?
): (boolean, DataConfig.PlayerProfile | string)
	local cap = 200
	if isPositiveInt(maxTotalGear) then
		cap = maxTotalGear :: number
	elseif isFiniteNumber(maxTotalGear) and (maxTotalGear :: number) >= 1 then
		cap = math.floor(maxTotalGear :: number)
	end
	local total = #profile.weapons + #profile.armors + #profile.accessories
	if allowOverflow ~= true and total >= cap then
		return false, "EquipmentInventoryFull"
	end
	if type(dropped) ~= "table" then
		return false, "InvalidDrop"
	end

	local category = (dropped :: any).category
	local nextProfile = cloneProfile(profile)
	if category == "Weapon" then
		local weapon = (dropped :: any).weapon
		if type(weapon) ~= "table" or type(weapon.uid) ~= "string" or weapon.uid == "" then
			return false, "InvalidDrop"
		end
		table.insert(nextProfile.weapons, copyWeapon(weapon))
	elseif category == "Armor" then
		local armor = (dropped :: any).armor
		if type(armor) ~= "table" or type(armor.uid) ~= "string" or armor.uid == "" then
			return false, "InvalidDrop"
		end
		table.insert(nextProfile.armors, copyArmor(armor))
	elseif category == "Accessory" then
		local accessory = (dropped :: any).accessory
		if type(accessory) ~= "table" or type(accessory.uid) ~= "string" or accessory.uid == "" then
			return false, "InvalidDrop"
		end
		table.insert(nextProfile.accessories, copyAccessory(accessory))
	else
		return false, "InvalidDrop"
	end
	return true, nextProfile
end

function EquipmentSessionDomain.equipWeapon(
	profile: DataConfig.PlayerProfile,
	weaponUid: string?
): (boolean, DataConfig.PlayerProfile | string)
	if weaponUid ~= nil and (type(weaponUid) ~= "string" or findWeapon(profile, weaponUid) == nil) then
		return false, "ItemNotOwned"
	end
	local nextProfile = cloneProfile(profile)
	nextProfile.equippedWeaponUid = weaponUid
	return true, nextProfile
end

local function slotIsUnlocked(profile: DataConfig.PlayerProfile, slot: string): boolean
	local highestCleared = (profile :: any).highestClearedFloor
	if type(highestCleared) ~= "number" then
		-- Adapters still omit this field until TASK-201; treat omitted as fully unlocked.
		highestCleared = 15
	end
	return EquipmentSlotUnlockRules.isSlotUnlocked(slot, highestCleared, EquipmentSlotUnlockRules.defaultFloorConfigs())
end

function EquipmentSessionDomain.equipArmor(
	profile: DataConfig.PlayerProfile,
	slot: CraftingRules.ArmorSlot,
	armorUid: string?
): (boolean, DataConfig.PlayerProfile | string)
	if not EquipmentStatsRules.isValidArmorSlot(slot) then
		return false, "InvalidSlot"
	end
	if armorUid ~= nil and not slotIsUnlocked(profile, slot) then
		return false, "SlotLocked"
	end
	if armorUid ~= nil then
		local piece = findArmor(profile, armorUid)
		if piece == nil then
			return false, "ItemNotOwned"
		end
		if piece.slot ~= slot then
			return false, "ArmorSlotMismatch"
		end
	end
	local nextProfile = cloneProfile(profile)
	nextProfile.equippedArmor[slot] = armorUid
	return true, nextProfile
end

function EquipmentSessionDomain.equipAccessory(
	profile: DataConfig.PlayerProfile,
	equipSlot: EquipmentStatsRules.AccessoryEquipSlot,
	accessoryUid: string?
): (boolean, DataConfig.PlayerProfile | string)
	if type(equipSlot) ~= "string" or ACCESSORY_EQUIP_SLOTS[equipSlot] ~= true then
		return false, "InvalidSlot"
	end
	if accessoryUid ~= nil and not slotIsUnlocked(profile, equipSlot) then
		return false, "SlotLocked"
	end
	if accessoryUid ~= nil then
		local item = findAccessory(profile, accessoryUid)
		if item == nil then
			return false, "ItemNotOwned"
		end
		if not EquipmentStatsRules.canEquipAccessoryInSlot(equipSlot, item) then
			return false, "AccessorySlotMismatch"
		end
		for otherSlot, otherUid in profile.equippedAccessories do
			if otherUid == accessoryUid and otherSlot ~= equipSlot then
				return false, "DuplicateAccessoryUid"
			end
		end
	end
	local nextProfile = cloneProfile(profile)
	nextProfile.equippedAccessories[equipSlot] = accessoryUid
	return true, nextProfile
end

local ACCESSORY_BEST_SLOTS = { "Necklace", "Earring", "RingL", "RingR", "Charm" }

local function readTier(entry: any): number
	if type(entry) ~= "table" or type(entry.tier) ~= "number" then
		return 0
	end
	local tier = entry.tier
	if tier ~= tier or tier < 0 or tier >= math.huge then
		return 0
	end
	return tier
end

function EquipmentSessionDomain.autoEquipBest(
	profile: DataConfig.PlayerProfile,
	catalog: EquipmentTableLoader.LoadedEquipmentData,
	statOptions: StatOptions?
): (boolean, DataConfig.PlayerProfile | string, EquipmentSnapshot?)
	if
		type(profile) ~= "table"
		or type(profile.weapons) ~= "table"
		or type(profile.armors) ~= "table"
		or type(profile.accessories) ~= "table"
		or type(catalog) ~= "table"
	then
		return false, "InvalidProfile", nil
	end

	local preferredWeaponType: string? = nil
	if type(profile.equippedWeaponUid) == "string" then
		local equippedWeapon = findWeapon(profile, profile.equippedWeaponUid)
		if equippedWeapon ~= nil then
			preferredWeaponType = equippedWeapon.weaponType
		end
	end

	local weapons: { EquipmentUiRules.GearSummaryItem } = {}
	local weaponsById = if type(catalog.weaponsById) == "table" then catalog.weaponsById else {}
	for _, weapon in profile.weapons do
		if type(weapon) == "table" and type(weapon.uid) == "string" and weapon.uid ~= "" then
			local affixes = if type(weapon.affixes) == "table" then weapon.affixes else {}
			table.insert(weapons, {
				uid = weapon.uid,
				category = "Weapon",
				templateId = weapon.templateId,
				slot = "Weapon",
				gradeId = weapon.gradeId,
				tier = readTier(weaponsById[weapon.templateId]),
				weaponType = weapon.weaponType,
				affixes = affixes :: any,
			})
		end
	end

	local armors: { EquipmentUiRules.GearSummaryItem } = {}
	local armorsById = if type(catalog.armorsById) == "table" then catalog.armorsById else {}
	for _, piece in profile.armors do
		if type(piece) == "table" and type(piece.uid) == "string" and piece.uid ~= "" then
			local affixes = if type(piece.affixes) == "table" then piece.affixes else {}
			table.insert(armors, {
				uid = piece.uid,
				category = "Armor",
				templateId = piece.templateId,
				slot = piece.slot,
				gradeId = piece.gradeId,
				tier = readTier(armorsById[piece.templateId]),
				setId = piece.setId,
				affixes = affixes :: any,
			})
		end
	end

	local accessories: { EquipmentUiRules.GearSummaryItem } = {}
	local accessoriesById = if type(catalog.accessoriesById) == "table" then catalog.accessoriesById else {}
	for _, item in profile.accessories do
		if type(item) == "table" and type(item.uid) == "string" and item.uid ~= "" then
			local affixes = if type(item.affixes) == "table" then item.affixes else {}
			table.insert(accessories, {
				uid = item.uid,
				category = "Accessory",
				templateId = item.templateId,
				slot = item.slot,
				gradeId = item.gradeId,
				tier = readTier(accessoriesById[item.templateId]),
				affixes = affixes :: any,
			})
		end
	end

	local best = EquipmentUiRules.pickBestLoadoutUids(weapons, armors, accessories, preferredWeaponType)
	local nextProfile = cloneProfile(profile)
	if type(best.weaponUid) == "string" and findWeapon(nextProfile, best.weaponUid) ~= nil then
		nextProfile.equippedWeaponUid = best.weaponUid
	end
	for slot, uid in best.armorBySlot do
		if type(slot) == "string" and type(uid) == "string" then
			local piece = findArmor(nextProfile, uid)
			if piece ~= nil and piece.slot == slot and slotIsUnlocked(profile, slot) then
				nextProfile.equippedArmor[slot] = uid
			end
		end
	end

	local assignedAccessory: { [string]: string } = {}
	for _, slot in ACCESSORY_BEST_SLOTS do
		local uid = best.accessoryBySlot[slot]
		if type(uid) == "string" then
			local item = findAccessory(nextProfile, uid)
			if
				item ~= nil
				and slotIsUnlocked(profile, slot)
				and EquipmentStatsRules.canEquipAccessoryInSlot(slot :: EquipmentStatsRules.AccessoryEquipSlot, item)
			then
				assignedAccessory[slot] = uid
				nextProfile.equippedAccessories[slot] = uid
			end
		end
	end
	for slot, uid in nextProfile.equippedAccessories do
		if type(uid) == "string" and assignedAccessory[slot] ~= uid then
			for _, assignedUid in assignedAccessory do
				if assignedUid == uid then
					nextProfile.equippedAccessories[slot] = nil
					break
				end
			end
		end
	end

	local resolved =
		EquipmentSessionDomain.resolveCombatStats(nextProfile, catalog, equippedWeaponType(nextProfile), 0, statOptions)
	local valid, reason = EquipmentStatsRules.validateLoadout(resolved.loadout)
	if not valid then
		return false, if type(reason) == "string" then reason else "InvalidLoadout", nil
	end
	local snapshot =
		EquipmentSessionDomain.buildSnapshot(nextProfile, catalog, equippedWeaponType(nextProfile), 0, statOptions)
	return true, nextProfile, snapshot
end

-- Lv 1+ profiles never collapse to 0 earned SP, even if the level table failed to load.
local function totalEarnedSkillPoints(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData
): number
	local total = HunterLevelRules.getTotalEarnedSkillPoints(profile.hunterLevel, data.hunterLevelsByLevel)
	if total <= 0 and next(data.hunterLevelsByLevel) == nil then
		local level = profile.hunterLevel
		if type(level) ~= "number" or level ~= level or level < 1 or level >= math.huge then
			level = 1
		end
		return math.max(1, math.floor(level))
	end
	return total
end

function EquipmentSessionDomain.reconcileSkillState(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData
): (DataConfig.PlayerProfile, boolean)
	local totalEarned = totalEarnedSkillPoints(profile, data)
	local reconciled = SkillTreeRules.reconcileRanks(
		numericRanks(profile.skillRanks),
		data.skillNodesById :: { [number]: SkillTreeRules.SkillNodeConfig },
		profile.hunterLevel,
		totalEarned
	)
	if reconciled.changed or profile.skillPoints ~= reconciled.remainingPoints then
		local nextProfile = cloneProfile(profile)
		nextProfile.skillRanks = stringRanks(reconciled.ranks)
		nextProfile.skillPoints = reconciled.remainingPoints
		return nextProfile, true
	end
	return profile, false
end

function EquipmentSessionDomain.applySkillTree(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	proposedRanks: { [number]: number }
): (boolean, DataConfig.PlayerProfile | string)
	local totalEarned = totalEarnedSkillPoints(profile, data)
	local applied, result = SkillTreeRules.applySnapshot(
		profile.hunterLevel,
		totalEarned,
		data.skillNodesById :: { [number]: SkillTreeRules.SkillNodeConfig },
		proposedRanks
	)
	if not applied or type(result) ~= "table" then
		return false, failureReason(result, "InvalidPayload")
	end
	local snapshot = result :: SkillTreeRules.ReconciledSkillTree
	local nextProfile = cloneProfile(profile)
	nextProfile.skillRanks = stringRanks(snapshot.ranks)
	nextProfile.skillPoints = snapshot.remainingPoints
	return true, nextProfile
end

function EquipmentSessionDomain.resetSkillTree(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData
): (boolean, DataConfig.PlayerProfile | string, number)
	local totalEarned = totalEarnedSkillPoints(profile, data)
	local reconciled = SkillTreeRules.reconcileRanks(
		numericRanks(profile.skillRanks),
		data.skillNodesById :: { [number]: SkillTreeRules.SkillNodeConfig },
		profile.hunterLevel,
		totalEarned
	)
	local reset = SkillTreeRules.resetRanks(totalEarned)
	local nextProfile = cloneProfile(profile)
	nextProfile.skillRanks = {}
	nextProfile.skillPoints = reset.remainingPoints
	return true, nextProfile, reconciled.spentPoints
end

function EquipmentSessionDomain.upgradeSkillNode(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	nodeId: number
): (boolean, DataConfig.PlayerProfile | string)
	local ok, stateOrReason = SkillTreeRules.upgrade({
		hunterLevel = profile.hunterLevel,
		skillPoints = profile.skillPoints,
		gold = profile.gold,
		ranks = numericRanks(profile.skillRanks),
	}, data.skillNodesById :: { [number]: SkillTreeRules.SkillNodeConfig }, nodeId)
	if not ok or type(stateOrReason) ~= "table" then
		return false, failureReason(stateOrReason, "UnknownNode")
	end
	local nextState = stateOrReason :: SkillTreeRules.SkillTreeState
	local nextProfile = cloneProfile(profile)
	nextProfile.skillPoints = nextState.skillPoints
	nextProfile.gold = nextState.gold
	nextProfile.skillRanks = stringRanks(nextState.ranks)
	return true, nextProfile
end

function EquipmentSessionDomain.resolveCombatStats(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	activeWeaponType: CraftingRules.WeaponType,
	_masteryDamagePctPerPoint: number,
	statOptions: StatOptions?
): ResolvedCombatProfile
	local armor: { [CraftingRules.ArmorSlot]: CraftingRules.ArmorInstance? } = {}
	for slot, uid in profile.equippedArmor do
		if type(uid) == "string" then
			local piece = findArmor(profile, uid)
			if piece ~= nil then
				armor[slot :: CraftingRules.ArmorSlot] = copyArmor(piece)
			end
		end
	end

	local accessories: { [EquipmentStatsRules.AccessoryEquipSlot]: AccessoryDropRules.AccessoryInstance? } = {}
	for slot, uid in profile.equippedAccessories do
		if type(uid) == "string" then
			local item = findAccessory(profile, uid)
			if item ~= nil then
				accessories[slot :: EquipmentStatsRules.AccessoryEquipSlot] = copyAccessory(item)
			end
		end
	end

	local weapon: CraftingRules.WeaponInstance? = nil
	if type(profile.equippedWeaponUid) == "string" then
		local equipped = findWeapon(profile, profile.equippedWeaponUid)
		if equipped ~= nil then
			weapon = copyWeapon(equipped)
		end
	end

	local levelConfig = data.hunterLevelsByLevel[profile.hunterLevel]
	if levelConfig == nil then
		levelConfig = data.hunterLevelsByLevel[1]
	end
	local hunterBaseDamage = 0
	local hunterBaseHP = 0
	if levelConfig ~= nil then
		hunterBaseDamage = levelConfig.baseDamage
		hunterBaseHP = levelConfig.baseHP
	end

	local skillModifiers = SkillTreeRules.computeModifiers(
		numericRanks(profile.skillRanks),
		data.skillNodesById :: { [number]: SkillTreeRules.SkillNodeConfig },
		activeWeaponType,
		profile.hunterLevel
	)
	local loadout: EquipmentStatsRules.Loadout = {
		weapon = weapon,
		armor = armor,
		accessories = accessories,
	}
	local totalStats = EquipmentStatsRules.computeTotalStats({
		hunterBaseDamage = hunterBaseDamage,
		hunterBaseHP = hunterBaseHP,
		loadout = loadout,
		weaponTemplates = data.weaponTemplatesById,
		armorTemplates = data.armorTemplatesById,
		gradeStatMultById = data.gradeStatMultById,
		armorSets = data.armorSetsById,
		skillDamagePctAdd = skillModifiers.baseDamagePct,
		skillHpPctAdd = skillModifiers.baseHpPct,
		skillCriRateAdd = skillModifiers.criRateAdd,
		skillCritDamageAdd = skillModifiers.critDamageAdd,
		masteryDamageMult = 1,
		baseCritRate = if statOptions ~= nil then statOptions.baseCritRate else nil,
		critRateCap = if statOptions ~= nil then statOptions.critRateCap else nil,
		defenseConstantK = if statOptions ~= nil then statOptions.defenseConstantK else nil,
		enableSetBonuses = if statOptions ~= nil then statOptions.enableSetBonuses else nil,
	})
	return {
		loadout = loadout,
		skillModifiers = skillModifiers,
		totalStats = totalStats,
	}
end

function EquipmentSessionDomain.buildSnapshot(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	activeWeaponType: CraftingRules.WeaponType,
	masteryDamagePctPerPoint: number,
	statOptions: StatOptions?
): EquipmentSnapshot
	local reconciled = EquipmentSessionDomain.reconcileSkillState(profile, data)
	local copy = cloneProfile(reconciled)
	local resolved = EquipmentSessionDomain.resolveCombatStats(
		reconciled,
		data,
		activeWeaponType,
		masteryDamagePctPerPoint,
		statOptions
	)
	return {
		hunterLevel = copy.hunterLevel,
		hunterExp = copy.hunterExp,
		highestClearedFloor = if type(copy.highestClearedFloor) == "number" then copy.highestClearedFloor else 0,
		skillPoints = copy.skillPoints,
		gold = copy.gold,
		materials = copy.materials,
		skillRanks = copy.skillRanks,
		weapons = copy.weapons,
		armors = copy.armors,
		accessories = copy.accessories,
		equippedWeaponUid = copy.equippedWeaponUid,
		equippedArmor = copy.equippedArmor,
		equippedAccessories = copy.equippedAccessories,
		totalStats = copyTotalStats(resolved.totalStats),
		skillModifiers = copyModifiers(resolved.skillModifiers),
	}
end

return EquipmentSessionDomain
