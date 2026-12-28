--!strict
-- Player persistence schema & validation for WildHunter (DocumentService v1.2.2).
-- Schema v6 (Clean Pre-Launch Dev Reset — WildHunter_Dev_v6):
--   adds highestClearedFloor, expPassTier, monthlyBoostExpiresAt, processedReceipts, and per-item itemLevel.
-- Do NOT change storeName / scope / keyPrefix after live launch.
-- Gold, hunterExp, and weapon mastery are 8-byte finite numbers in 0..1e250, including fractional values.
-- Persisted maps use string keys so DataStore JSON encoding stays stable.

local loadModule = require :: any
local EquipmentAffixRules = if script
	then require((script.Parent.Parent.Parent.Parent :: any).ReplicatedStorage.Shared.Rules.EquipmentAffixRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/EquipmentAffixRules")
local TutorialRules = if script
	then require((script.Parent.Parent.Parent.Parent :: any).ReplicatedStorage.Shared.Rules.TutorialRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/TutorialRules")

local SCHEMA_VERSION = 6
local CURRENCY_MAX = 1e250
local MAX_AFFIXES = 8
local MAX_FLOOR = 15
local MAX_EXP_PASS_TIER = 5
local MAX_ITEM_LEVEL = 99

export type ProfileAffix = {
	statKey: string,
	value: number,
	isFixed: boolean?,
}

export type ProfileMonster = {
	uid: string,
	monsterId: number,
	gradeId: number,
	locked: boolean?,
}

export type ProfileEgg = {
	uid: string,
	eggId: number,
	placedAt: number,
	hatchReadyAt: number,
	slotIndex: number?,
	rolledGradeId: number?,
}

export type WeaponMastery = {
	Greatsword: number,
	Hammer: number,
	DualBlades: number,
	Staff: number,
}

export type ProfileWeapon = {
	uid: string,
	templateId: number,
	weaponType: "Greatsword" | "Hammer" | "DualBlades" | "Staff",
	gradeId: number,
	itemLevel: number?,
	affixes: { ProfileAffix }?,
	locked: boolean?,
}

export type ProfileArmor = {
	uid: string,
	templateId: number,
	slot: "Head" | "Shoulder" | "Torso" | "Bracers" | "Hands" | "Belt" | "Legs" | "Feet",
	setId: number,
	gradeId: number,
	itemLevel: number?,
	affixes: { ProfileAffix }?,
	locked: boolean?,
}

export type ProfileAccessory = {
	uid: string,
	templateId: number,
	slot: "Necklace" | "Earring" | "Ring" | "Charm",
	gradeId: number,
	itemLevel: number?,
	damage: number?,
	hp: number?,
	criRate: number?,
	affixes: { ProfileAffix }?,
	locked: boolean?,
}

export type ProfileCarriedCage = {
	uid: string,
	eggId: number,
	acquiredAt: number,
	sourceFloor: number,
	rolledGradeId: number?,
}

export type ProfileStoredCage = {
	uid: string,
	eggId: number,
	acquiredAt: number,
	locked: boolean?,
	rolledGradeId: number?,
}

export type ProfileSettings = {
	sfxVolume: number,
	bgmVolume: number,
	reducedVfx: boolean,
	showDamageText: boolean,
	cameraShake: boolean,
	locale: "en-us" | "ko",
}

export type PlayerProfile = {
	schemaVersion: number,
	gold: number,
	gems: number,
	hunterLevel: number,
	hunterExp: number,
	unlockedZoneId: number,
	highestBossId: number,
	penLevel: number,
	dummyLevel: number,
	weaponMastery: WeaponMastery,
	penEggs: { ProfileEgg },
	penMonsters: { ProfileMonster },
	monsterInventory: { ProfileMonster },
	lastActiveUnix: number,
	skillPoints: number,
	materials: { [string]: number },
	skillRanks: { [string]: number },
	weapons: { ProfileWeapon },
	armors: { ProfileArmor },
	accessories: { ProfileAccessory },
	equippedWeaponUid: string?,
	equippedArmor: { [string]: string },
	equippedAccessories: { [string]: string },
	settings: ProfileSettings?,
	carryingCage: ProfileCarriedCage?,
	cageInventory: { ProfileStoredCage },
	tutorialCompleted: boolean?,
	highestClearedFloor: number,
	expPassTier: number,
	monthlyBoostExpiresAt: number,
	processedReceipts: { [string]: number },
	pendingOfflineGold: number?,
	pendingOfflineElapsedSec: number?,
}

local WEAPON_TYPES = { "Greatsword", "Hammer", "DualBlades", "Staff" }

local WEAPON_TYPE_SET: { [string]: boolean } = {
	Greatsword = true,
	Hammer = true,
	DualBlades = true,
	Staff = true,
}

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

local ACCESSORY_TEMPLATE_SET: { [string]: boolean } = {
	Necklace = true,
	Earring = true,
	Ring = true,
	Charm = true,
}

local ACCESSORY_EQUIP_SET: { [string]: boolean } = {
	Necklace = true,
	Earring = true,
	RingL = true,
	RingR = true,
	Charm = true,
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isNonNegativeInt(value: any): boolean
	return isFiniteNumber(value) and value >= 0 and value % 1 == 0
end

local function isPositiveInt(value: any): boolean
	return isNonNegativeInt(value) and value >= 1
end

local function isGradeId(value: any): boolean
	return isPositiveInt(value) and value <= 5
end

local function isCurrency(value: any): boolean
	return isFiniteNumber(value) and value >= 0 and value <= CURRENCY_MAX
end

local function isTimestamp(value: any): boolean
	return isFiniteNumber(value) and value >= 0
end

local function isNonNegativeFinite(value: any): boolean
	return isFiniteNumber(value) and value >= 0
end

local function isUnitInterval(value: any): boolean
	return isFiniteNumber(value) and value >= 0 and value <= 1
end

local function isAffixEntry(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	local statKey = value.statKey
	if type(statKey) ~= "string" or not EquipmentAffixRules.isValidStatKey(statKey) then
		return false
	end
	if not isNonNegativeFinite(value.value) then
		return false
	end
	if EquipmentAffixRules.isStagedStat(statKey) and not isPositiveInt(value.value) then
		return false
	end
	if statKey == "CritRate" and value.value > 1 then
		return false
	end
	return value.isFixed == nil or type(value.isFixed) == "boolean"
end

-- `affixes` is nil OR a dense array of 1..MAX_AFFIXES valid entries.
local function isOptionalAffixes(value: any): boolean
	if value == nil then
		return true
	end
	if type(value) ~= "table" then
		return false
	end
	local count = 0
	for _ in pairs(value) do
		count += 1
	end
	if count < 1 or count > MAX_AFFIXES or count ~= #value then
		return false
	end
	for _, entry in ipairs(value) do
		if not isAffixEntry(entry) then
			return false
		end
	end
	return true
end

local function isOptionalSettings(value: any): boolean
	if value == nil then
		return true
	end
	if type(value) ~= "table" then
		return false
	end
	return isUnitInterval(value.sfxVolume)
		and isUnitInterval(value.bgmVolume)
		and type(value.reducedVfx) == "boolean"
		and type(value.showDamageText) == "boolean"
		and type(value.cameraShake) == "boolean"
		and (value.locale == "en-us" or value.locale == "ko")
end

local function isArray(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	local count = 0
	for _ in pairs(value) do
		count += 1
	end
	return count == #value
end

local function isCanonicalIdKey(key: any): boolean
	if type(key) ~= "string" or string.match(key, "^[1-9]%d*$") == nil then
		return false
	end
	local id = tonumber(key)
	if not isPositiveInt(id) then
		return false
	end
	return tostring(id) == key
end

local function isPositiveIntMap(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	for key, count in pairs(value) do
		if not isCanonicalIdKey(key) or not isPositiveInt(count) then
			return false
		end
	end
	return true
end

local function isUidMap(value: any, allowedKeys: { [string]: boolean }): boolean
	if type(value) ~= "table" then
		return false
	end
	for key, uid in pairs(value) do
		if type(key) ~= "string" or allowedKeys[key] ~= true or type(uid) ~= "string" or uid == "" then
			return false
		end
	end
	return true
end

local function isMonsterEntry(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	return type(value.uid) == "string"
		and isPositiveInt(value.monsterId)
		and isPositiveInt(value.gradeId)
		and value.gradeId <= 5
		and (value.locked == nil or type(value.locked) == "boolean")
end

local function isEggEntry(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	return type(value.uid) == "string"
		and isPositiveInt(value.eggId)
		and isTimestamp(value.placedAt)
		and isTimestamp(value.hatchReadyAt)
		and (value.slotIndex == nil or (isPositiveInt(value.slotIndex) and value.slotIndex <= 8))
		and (value.rolledGradeId == nil or isGradeId(value.rolledGradeId))
end

local function isOptionalItemLevel(value: any): boolean
	return value == nil or (isPositiveInt(value) and value <= MAX_ITEM_LEVEL)
end

local function isReceiptLedger(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	for key, stamp in pairs(value) do
		if type(key) ~= "string" or key == "" or not isTimestamp(stamp) then
			return false
		end
	end
	return true
end

local function isWeaponEntry(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	return type(value.uid) == "string"
		and value.uid ~= ""
		and isPositiveInt(value.templateId)
		and type(value.weaponType) == "string"
		and WEAPON_TYPE_SET[value.weaponType] == true
		and isGradeId(value.gradeId)
		and isOptionalItemLevel(value.itemLevel)
		and isOptionalAffixes(value.affixes)
		and (value.locked == nil or type(value.locked) == "boolean")
end

local function isArmorEntry(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	return type(value.uid) == "string"
		and value.uid ~= ""
		and isPositiveInt(value.templateId)
		and type(value.slot) == "string"
		and ARMOR_SLOT_SET[value.slot] == true
		and isPositiveInt(value.setId)
		and isGradeId(value.gradeId)
		and isOptionalItemLevel(value.itemLevel)
		and isOptionalAffixes(value.affixes)
		and (value.locked == nil or type(value.locked) == "boolean")
end

local function isAccessoryEntry(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	return type(value.uid) == "string"
		and value.uid ~= ""
		and isPositiveInt(value.templateId)
		and type(value.slot) == "string"
		and ACCESSORY_TEMPLATE_SET[value.slot] == true
		and isGradeId(value.gradeId)
		and isOptionalItemLevel(value.itemLevel)
		and (value.damage == nil or isNonNegativeFinite(value.damage))
		and (value.hp == nil or isNonNegativeFinite(value.hp))
		and (value.criRate == nil or isUnitInterval(value.criRate))
		and isOptionalAffixes(value.affixes)
		and (value.locked == nil or type(value.locked) == "boolean")
end

local function isSourceFloor(value: any): boolean
	return isPositiveInt(value) and value <= 15
end

local function isCarriedCage(value: any): boolean
	if value == nil then
		return true
	end
	if type(value) ~= "table" then
		return false
	end
	return type(value.uid) == "string"
		and value.uid ~= ""
		and isPositiveInt(value.eggId)
		and isTimestamp(value.acquiredAt)
		and isSourceFloor(value.sourceFloor)
		and (value.rolledGradeId == nil or isGradeId(value.rolledGradeId))
end

local function isStoredCage(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	return type(value.uid) == "string"
		and value.uid ~= ""
		and isPositiveInt(value.eggId)
		and isTimestamp(value.acquiredAt)
		and (value.locked == nil or type(value.locked) == "boolean")
		and (value.rolledGradeId == nil or isGradeId(value.rolledGradeId))
end

local function isEntryList(value: any, checkEntry: (any) -> boolean): boolean
	if not isArray(value) then
		return false
	end
	for _, entry in ipairs(value) do
		if not checkEntry(entry) then
			return false
		end
	end
	return true
end

local function isWeaponMastery(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	for _, weaponType in ipairs(WEAPON_TYPES) do
		if not isCurrency(value[weaponType]) then
			return false
		end
	end
	return true
end

local function isOptionalString(value: any): boolean
	return value == nil or type(value) == "string"
end

local function isOptionalBoolean(value: any): boolean
	return value == nil or type(value) == "boolean"
end

local function listCount(value: any): number
	if type(value) ~= "table" then
		return 0
	end
	return #value
end

local STARTER_WEAPON_UID = "starter_weapon_1000"
local STARTER_WEAPON_TEMPLATE_ID = 1000
local STARTER_WEAPON_BASE_ATK = 18

local function createStarterWeapon(): ProfileWeapon
	return {
		uid = STARTER_WEAPON_UID,
		templateId = STARTER_WEAPON_TEMPLATE_ID,
		weaponType = "Greatsword",
		gradeId = 1,
		itemLevel = 1,
		affixes = { { statKey = "AttackPower", value = STARTER_WEAPON_BASE_ATK, isFixed = true } },
		locked = false,
	}
end

local function ensureStarterWeapon(profile: PlayerProfile): PlayerProfile
	if #profile.weapons == 0 and profile.equippedWeaponUid == nil then
		local nextProfile = table.clone(profile)
		nextProfile.weapons = { createStarterWeapon() }
		nextProfile.equippedWeaponUid = STARTER_WEAPON_UID
		return nextProfile
	end
	return profile
end

local DataConfig = {
	SCHEMA_VERSION = SCHEMA_VERSION,
	STARTER_WEAPON_UID = STARTER_WEAPON_UID,
	STARTER_WEAPON_TEMPLATE_ID = STARTER_WEAPON_TEMPLATE_ID,
	STARTER_WEAPON_BASE_ATK = STARTER_WEAPON_BASE_ATK,
	storeName = "WildHunter_Dev_v6",
	studioScope = "studio",
	liveScope = "live",
	keyPrefix = "Player_",
	default = {
		schemaVersion = SCHEMA_VERSION,
		gold = 0,
		gems = 0,
		hunterLevel = 1,
		hunterExp = 0,
		unlockedZoneId = 1,
		highestBossId = 0,
		penLevel = 1,
		dummyLevel = 1,
		weaponMastery = {
			Greatsword = 0,
			Hammer = 0,
			DualBlades = 0,
			Staff = 0,
		},
		penEggs = {},
		penMonsters = {},
		monsterInventory = {},
		lastActiveUnix = 0,
		skillPoints = 1,
		materials = {},
		skillRanks = {},
		weapons = { createStarterWeapon() },
		armors = {},
		accessories = {},
		equippedWeaponUid = STARTER_WEAPON_UID,
		equippedArmor = {},
		equippedAccessories = {},
		settings = nil,
		carryingCage = nil,
		cageInventory = {},
		tutorialCompleted = false,
		highestClearedFloor = 0,
		expPassTier = 0,
		monthlyBoostExpiresAt = 0,
		processedReceipts = {},
	} :: PlayerProfile,
	check = function(value: any): (boolean, any)
		if type(value) ~= "table" then
			return false, value
		end
		local valid = value.schemaVersion == SCHEMA_VERSION
			and isCurrency(value.gold)
			and isNonNegativeInt(value.gems)
			and isPositiveInt(value.hunterLevel)
			and isCurrency(value.hunterExp)
			and isPositiveInt(value.unlockedZoneId)
			and isNonNegativeInt(value.highestBossId)
			and isPositiveInt(value.penLevel)
			and isPositiveInt(value.dummyLevel)
			and isWeaponMastery(value.weaponMastery)
			and isEntryList(value.penEggs, isEggEntry)
			and isEntryList(value.penMonsters, isMonsterEntry)
			and isEntryList(value.monsterInventory, isMonsterEntry)
			and isNonNegativeInt(value.lastActiveUnix)
			and isNonNegativeInt(value.skillPoints)
			and isPositiveIntMap(value.materials)
			and isPositiveIntMap(value.skillRanks)
			and isEntryList(value.weapons, isWeaponEntry)
			and isEntryList(value.armors, isArmorEntry)
			and isEntryList(value.accessories, isAccessoryEntry)
			and isOptionalString(value.equippedWeaponUid)
			and isUidMap(value.equippedArmor, ARMOR_SLOT_SET)
			and isUidMap(value.equippedAccessories, ACCESSORY_EQUIP_SET)
			and isOptionalSettings(value.settings)
			and isCarriedCage(value.carryingCage)
			and isEntryList(value.cageInventory, isStoredCage)
			and isOptionalBoolean(value.tutorialCompleted)
			and isNonNegativeInt(value.highestClearedFloor)
			and value.highestClearedFloor <= MAX_FLOOR
			and isNonNegativeInt(value.expPassTier)
			and value.expPassTier <= MAX_EXP_PASS_TIER
			and isTimestamp(value.monthlyBoostExpiresAt)
			and isReceiptLedger(value.processedReceipts)
			and (value.pendingOfflineGold == nil or isCurrency(value.pendingOfflineGold))
			and (value.pendingOfflineElapsedSec == nil or isNonNegativeFinite(value.pendingOfflineElapsedSec))
		return valid, value
	end,
	migrations = {},
}

function DataConfig.createStarterWeapon(): ProfileWeapon
	return createStarterWeapon()
end

function DataConfig.ensureStarterWeapon(profile: PlayerProfile): PlayerProfile
	return ensureStarterWeapon(profile)
end

function DataConfig.isTutorialCompleted(profile: PlayerProfile): boolean
	return not TutorialRules.shouldEnterTutorial(
		profile.tutorialCompleted,
		profile.highestBossId,
		listCount(profile.penMonsters),
		listCount(profile.penEggs),
		profile.carryingCage ~= nil
	)
end

return DataConfig
