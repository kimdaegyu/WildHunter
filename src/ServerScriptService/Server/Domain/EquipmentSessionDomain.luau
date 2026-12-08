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
local AccessoryDropRules = if sharedRoot
	then require(sharedRoot.Rules.AccessoryDropRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/AccessoryDropRules")
local SkillTreeRules = if sharedRoot
	then require(sharedRoot.Rules.SkillTreeRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/SkillTreeRules")
local HunterLevelRules = if sharedRoot
	then require(sharedRoot.Rules.HunterLevelRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/HunterLevelRules")

local EquipmentSessionDomain = {}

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
	RingL = true,
	RingR = true,
	EarringL = true,
	EarringR = true,
	Necklace = true,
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

local function copyWeapon(weapon: DataConfig.ProfileWeapon): DataConfig.ProfileWeapon
	return {
		uid = weapon.uid,
		templateId = weapon.templateId,
		weaponType = weapon.weaponType,
		gradeId = weapon.gradeId,
	}
end

local function copyArmor(armor: DataConfig.ProfileArmor): DataConfig.ProfileArmor
	return {
		uid = armor.uid,
		templateId = armor.templateId,
		slot = armor.slot,
		setId = armor.setId,
		gradeId = armor.gradeId,
	}
end

local function copyAccessory(accessory: DataConfig.ProfileAccessory): DataConfig.ProfileAccessory
	return {
		uid = accessory.uid,
		templateId = accessory.templateId,
		slot = accessory.slot,
		gradeId = accessory.gradeId,
		damage = accessory.damage,
		hp = accessory.hp,
		criRate = accessory.criRate,
	}
end

local function copyTotalStats(stats: EquipmentStatsRules.TotalStats): EquipmentStatsRules.TotalStats
	local activeSets: { [number]: number } = {}
	for setId, count in stats.activeSets do
		activeSets[setId] = count
	end
	return {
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
	}, entry.recipe, data.defaultGradeWeights, uid, rng)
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
	}, entry.recipe, data.defaultGradeWeights, uid, rng)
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
	local ok, droppedOrReason =
		AccessoryDropRules.rollBossDrop(bossMonsterId, data.accessoryTemplates, data.gradeStatMultById, uid, rng)
	if not ok or type(droppedOrReason) ~= "table" then
		return false, failureReason(droppedOrReason, "NoBossDropPool"), nil
	end
	local dropped = copyAccessory(droppedOrReason :: DataConfig.ProfileAccessory)
	local nextProfile = cloneProfile(profile)
	table.insert(nextProfile.accessories, dropped)
	return true, nextProfile, dropped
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

function EquipmentSessionDomain.equipArmor(
	profile: DataConfig.PlayerProfile,
	slot: CraftingRules.ArmorSlot,
	armorUid: string?
): (boolean, DataConfig.PlayerProfile | string)
	if not EquipmentStatsRules.isValidArmorSlot(slot) then
		return false, "InvalidSlot"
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

function EquipmentSessionDomain.upgradeSkillNode(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	nodeId: number
): (boolean, DataConfig.PlayerProfile | string)
	local ok, stateOrReason = SkillTreeRules.upgrade({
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
	masteryDamagePctPerPoint: number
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
		activeWeaponType
	)
	local masteryPoints = 0
	local storedMastery = (profile.weaponMastery :: any)[activeWeaponType]
	if isFiniteNumber(storedMastery) then
		masteryPoints = storedMastery
	end
	local pct = if isFiniteNumber(masteryDamagePctPerPoint) then masteryDamagePctPerPoint else 0
	local masteryDamageMult = 1 + (masteryPoints * pct / 100)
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
		skillDamageMult = skillModifiers.damageMult,
		skillCriRateAdd = skillModifiers.criRateAdd,
		masteryDamageMult = masteryDamageMult,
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
	masteryDamagePctPerPoint: number
): EquipmentSnapshot
	local copy = cloneProfile(profile)
	local resolved =
		EquipmentSessionDomain.resolveCombatStats(profile, data, activeWeaponType, masteryDamagePctPerPoint)
	return {
		hunterLevel = copy.hunterLevel,
		hunterExp = copy.hunterExp,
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
