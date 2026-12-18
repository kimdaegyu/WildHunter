--!strict
-- Player persistence schema & validation for WildHunter (DocumentService v1.2.2).
-- Schema v5 aligns gear to 14 slots (Bracers/Belt/Earring/Charm) and stores rolled hybrid `affixes` on gear.
-- Schema v4 adds Capture Cage carry/inventory and optional lock flags on monsters and gear.
-- Schema v3 adds optional player settings (audio, VFX, camera shake, locale).
-- Schema v2 adds materials, crafted gear, boss accessories, and skill-tree ranks.
-- Do NOT change storeName / scope / keyPrefix after live launch.
-- Gold and weapon mastery are 8-byte finite numbers in 0..1e250, including fractional values.
-- Persisted maps use string keys so DataStore JSON encoding stays stable.

local loadModule = require :: any
local EquipmentAffixRules = if script
	then require((script.Parent.Parent.Parent.Parent :: any).ReplicatedStorage.Shared.Rules.EquipmentAffixRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/EquipmentAffixRules")
local TutorialRules = if script
	then require((script.Parent.Parent.Parent.Parent :: any).ReplicatedStorage.Shared.Rules.TutorialRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/TutorialRules")

local CURRENCY_MAX = 1e250
local MAX_AFFIXES = 8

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
	affixes: { ProfileAffix }?,
	locked: boolean?,
}

export type ProfileArmor = {
	uid: string,
	templateId: number,
	slot: "Head" | "Shoulder" | "Torso" | "Bracers" | "Hands" | "Belt" | "Legs" | "Feet",
	setId: number,
	gradeId: number,
	affixes: { ProfileAffix }?,
	locked: boolean?,
}

export type ProfileAccessory = {
	uid: string,
	templateId: number,
	slot: "Necklace" | "Earring" | "Ring" | "Charm",
	gradeId: number,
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

-- v4 -> v5 slot remaps (R15 limb names became the Belt / Bracers equipment slots).
local LEGACY_ARMOR_SLOT_REMAP: { [string]: string } = {
	UpperArm = "Belt",
	LowerArm = "Bracers",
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

local function copyNumber(value: any, fallback: number): number
	if type(value) == "number" then
		return value
	end
	return fallback
end

-- Copies a well-formed affix list; anything malformed collapses to nil so legacy fallbacks apply.
local function copyAffixes(value: any): { ProfileAffix }?
	if not isOptionalAffixes(value) or value == nil then
		return nil
	end
	local copy: { ProfileAffix } = {}
	for _, entry in ipairs(value) do
		local affix: ProfileAffix = {
			statKey = entry.statKey,
			value = entry.value,
		}
		if type(entry.isFixed) == "boolean" then
			affix.isFixed = entry.isFixed
		end
		table.insert(copy, affix)
	end
	return copy
end

local function copyMonsterList(value: any): { ProfileMonster }
	local copy: { ProfileMonster } = {}
	if type(value) ~= "table" then
		return copy
	end
	for _, monster in ipairs(value) do
		if type(monster) == "table" then
			local monsterCopy: ProfileMonster = {
				uid = monster.uid,
				monsterId = monster.monsterId,
				gradeId = monster.gradeId,
			}
			if type(monster.locked) == "boolean" then
				monsterCopy.locked = monster.locked
			end
			table.insert(copy, monsterCopy)
		end
	end
	return copy
end

local function copyEggList(value: any): { ProfileEgg }
	local copy: { ProfileEgg } = {}
	if type(value) ~= "table" then
		return copy
	end
	for _, egg in ipairs(value) do
		if type(egg) == "table" then
			local eggCopy: ProfileEgg = {
				uid = egg.uid,
				eggId = egg.eggId,
				placedAt = egg.placedAt,
				hatchReadyAt = egg.hatchReadyAt,
			}
			if type(egg.slotIndex) == "number" then
				eggCopy.slotIndex = egg.slotIndex
			end
			if isGradeId(egg.rolledGradeId) then
				eggCopy.rolledGradeId = egg.rolledGradeId
			end
			table.insert(copy, eggCopy)
		end
	end
	return copy
end

local function copyWeaponList(value: any): { ProfileWeapon }
	local copy: { ProfileWeapon } = {}
	if type(value) ~= "table" then
		return copy
	end
	for _, weapon in ipairs(value) do
		if type(weapon) == "table" then
			local weaponCopy: ProfileWeapon = {
				uid = weapon.uid,
				templateId = weapon.templateId,
				weaponType = weapon.weaponType,
				gradeId = weapon.gradeId,
				affixes = copyAffixes(weapon.affixes),
			}
			if type(weapon.locked) == "boolean" then
				weaponCopy.locked = weapon.locked
			end
			table.insert(copy, weaponCopy)
		end
	end
	return copy
end

local function copyArmorList(value: any): { ProfileArmor }
	local copy: { ProfileArmor } = {}
	if type(value) ~= "table" then
		return copy
	end
	for _, armor in ipairs(value) do
		if type(armor) == "table" then
			local armorCopy: ProfileArmor = {
				uid = armor.uid,
				templateId = armor.templateId,
				slot = armor.slot,
				setId = armor.setId,
				gradeId = armor.gradeId,
				affixes = copyAffixes(armor.affixes),
			}
			if type(armor.locked) == "boolean" then
				armorCopy.locked = armor.locked
			end
			table.insert(copy, armorCopy)
		end
	end
	return copy
end

local function copyAccessoryList(value: any): { ProfileAccessory }
	local copy: { ProfileAccessory } = {}
	if type(value) ~= "table" then
		return copy
	end
	for _, accessory in ipairs(value) do
		if type(accessory) == "table" then
			local accessoryCopy: ProfileAccessory = {
				uid = accessory.uid,
				templateId = accessory.templateId,
				slot = accessory.slot,
				gradeId = accessory.gradeId,
				damage = accessory.damage,
				hp = accessory.hp,
				criRate = accessory.criRate,
				affixes = copyAffixes(accessory.affixes),
			}
			if type(accessory.locked) == "boolean" then
				accessoryCopy.locked = accessory.locked
			end
			table.insert(copy, accessoryCopy)
		end
	end
	return copy
end

local function copyStringNumberMap(value: any): { [string]: number }
	local copy: { [string]: number } = {}
	if type(value) ~= "table" then
		return copy
	end
	for key, count in pairs(value) do
		copy[key] = count
	end
	return copy
end

local function copySettings(value: any): ProfileSettings?
	if type(value) ~= "table" then
		return nil
	end
	local settings = value :: ProfileSettings
	return {
		sfxVolume = settings.sfxVolume,
		bgmVolume = settings.bgmVolume,
		reducedVfx = settings.reducedVfx,
		showDamageText = settings.showDamageText,
		cameraShake = settings.cameraShake,
		locale = settings.locale,
	}
end

local function copyStringStringMap(value: any): { [string]: string }
	local copy: { [string]: string } = {}
	if type(value) ~= "table" then
		return copy
	end
	for key, uid in pairs(value) do
		copy[key] = uid
	end
	return copy
end

local function migrateV1ToV2(data: any): any
	if type(data) ~= "table" then
		return data
	end
	local mastery = data.weaponMastery
	local equippedWeaponUid: string? = nil
	if type(data.equippedWeaponUid) == "string" then
		equippedWeaponUid = data.equippedWeaponUid
	end
	return {
		schemaVersion = 2,
		gold = copyNumber(data.gold, 0),
		gems = copyNumber(data.gems, 0),
		hunterLevel = copyNumber(data.hunterLevel, 1),
		hunterExp = copyNumber(data.hunterExp, 0),
		unlockedZoneId = copyNumber(data.unlockedZoneId, 1),
		highestBossId = copyNumber(data.highestBossId, 0),
		penLevel = copyNumber(data.penLevel, 1),
		dummyLevel = copyNumber(data.dummyLevel, 1),
		weaponMastery = {
			Greatsword = if type(mastery) == "table" then copyNumber(mastery.Greatsword, 0) else 0,
			Hammer = if type(mastery) == "table" then copyNumber(mastery.Hammer, 0) else 0,
			DualBlades = if type(mastery) == "table" then copyNumber(mastery.DualBlades, 0) else 0,
			Staff = if type(mastery) == "table" then copyNumber(mastery.Staff, 0) else 0,
		},
		penEggs = copyEggList(data.penEggs),
		penMonsters = copyMonsterList(data.penMonsters),
		monsterInventory = copyMonsterList(data.monsterInventory),
		lastActiveUnix = copyNumber(data.lastActiveUnix, 0),
		skillPoints = copyNumber(data.skillPoints, 0),
		materials = copyStringNumberMap(data.materials),
		skillRanks = copyStringNumberMap(data.skillRanks),
		weapons = copyWeaponList(data.weapons),
		armors = copyArmorList(data.armors),
		accessories = copyAccessoryList(data.accessories),
		equippedWeaponUid = equippedWeaponUid,
		equippedArmor = copyStringStringMap(data.equippedArmor),
		equippedAccessories = copyStringStringMap(data.equippedAccessories),
	}
end

local function migrateV2ToV3(data: any): any
	if type(data) ~= "table" then
		return data
	end
	local nextData = migrateV1ToV2(data)
	nextData.schemaVersion = 3
	if isOptionalSettings(data.settings) and type(data.settings) == "table" then
		nextData.settings = copySettings(data.settings)
	else
		nextData.settings = nil
	end
	return nextData
end

local function copyValidCarriedCage(value: any): ProfileCarriedCage?
	if type(value) ~= "table" or not isCarriedCage(value) then
		return nil
	end
	local carried: ProfileCarriedCage = {
		uid = value.uid,
		eggId = value.eggId,
		acquiredAt = value.acquiredAt,
		sourceFloor = value.sourceFloor,
	}
	if isGradeId(value.rolledGradeId) then
		carried.rolledGradeId = value.rolledGradeId
	end
	return carried
end

local function copyValidCageInventory(value: any): { ProfileStoredCage }
	if not isEntryList(value, isStoredCage) then
		return {}
	end
	local copy: { ProfileStoredCage } = {}
	for _, cage in ipairs(value) do
		local stored: ProfileStoredCage = {
			uid = cage.uid,
			eggId = cage.eggId,
			acquiredAt = cage.acquiredAt,
		}
		if type(cage.locked) == "boolean" then
			stored.locked = cage.locked
		end
		if isGradeId(cage.rolledGradeId) then
			stored.rolledGradeId = cage.rolledGradeId
		end
		table.insert(copy, stored)
	end
	return copy
end

local function migrateV3ToV4(data: any): any
	if type(data) ~= "table" then
		return data
	end
	local nextData = migrateV2ToV3(data)
	nextData.schemaVersion = 4
	nextData.carryingCage = copyValidCarriedCage(data.carryingCage)
	nextData.cageInventory = copyValidCageInventory(data.cageInventory)
	return nextData
end

local function remapEquippedArmor(value: any): { [string]: string }
	local mapped: { [string]: string } = {}
	if type(value) ~= "table" then
		return mapped
	end
	-- Canonical slot keys win over remapped legacy keys; unknown keys are dropped.
	for key, uid in pairs(value) do
		if type(key) == "string" and ARMOR_SLOT_SET[key] == true and type(uid) == "string" and uid ~= "" then
			mapped[key] = uid
		end
	end
	for legacyKey, canonicalKey in pairs(LEGACY_ARMOR_SLOT_REMAP) do
		local uid = value[legacyKey]
		if type(uid) == "string" and uid ~= "" and mapped[canonicalKey] == nil then
			mapped[canonicalKey] = uid
		end
	end
	return mapped
end

local function remapEquippedAccessories(value: any): { [string]: string }
	local mapped: { [string]: string } = {}
	if type(value) ~= "table" then
		return mapped
	end
	for key, uid in pairs(value) do
		if type(key) == "string" and ACCESSORY_EQUIP_SET[key] == true and type(uid) == "string" and uid ~= "" then
			mapped[key] = uid
		end
	end
	-- EarringL becomes the single Earring slot; EarringR is unequipped (the item stays in `accessories`).
	local legacyEarring = value.EarringL
	if type(legacyEarring) == "string" and legacyEarring ~= "" and mapped.Earring == nil then
		mapped.Earring = legacyEarring
	end
	return mapped
end

local function hydrateAccessoryAffixes(accessory: ProfileAccessory)
	if accessory.affixes ~= nil then
		return
	end
	local affixes: { ProfileAffix } = {}
	local damage = accessory.damage
	local hp = accessory.hp
	local criRate = accessory.criRate
	if damage ~= nil and isNonNegativeFinite(damage) and damage > 0 then
		table.insert(affixes, { statKey = "AttackPower", value = damage })
	end
	if hp ~= nil and isNonNegativeFinite(hp) and hp > 0 then
		table.insert(affixes, { statKey = "MaxHP", value = hp })
	end
	if criRate ~= nil and isUnitInterval(criRate) and criRate > 0 then
		table.insert(affixes, { statKey = "CritRate", value = criRate })
	end
	if #affixes > 0 then
		accessory.affixes = affixes
	end
end

local function migrateV4ToV5(data: any): any
	if type(data) ~= "table" then
		return data
	end
	local nextData = migrateV3ToV4(data)
	nextData.schemaVersion = 5
	for _, armor in ipairs(nextData.armors) do
		local canonical = LEGACY_ARMOR_SLOT_REMAP[armor.slot]
		if canonical ~= nil then
			armor.slot = canonical
		end
	end
	nextData.equippedArmor = remapEquippedArmor(nextData.equippedArmor)
	nextData.equippedAccessories = remapEquippedAccessories(nextData.equippedAccessories)
	for _, accessory in ipairs(nextData.accessories) do
		hydrateAccessoryAffixes(accessory)
	end
	return nextData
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
	STARTER_WEAPON_UID = STARTER_WEAPON_UID,
	STARTER_WEAPON_TEMPLATE_ID = STARTER_WEAPON_TEMPLATE_ID,
	STARTER_WEAPON_BASE_ATK = STARTER_WEAPON_BASE_ATK,
	storeName = "WildHunter_Player_v1",
	studioScope = "studio",
	liveScope = "live",
	keyPrefix = "Player_",
	default = {
		schemaVersion = 5,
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
	} :: PlayerProfile,
	check = function(value: any): (boolean, any)
		if type(value) ~= "table" then
			return false, value
		end
		local valid = value.schemaVersion == 5
			and isCurrency(value.gold)
			and isNonNegativeInt(value.gems)
			and isPositiveInt(value.hunterLevel)
			and isNonNegativeInt(value.hunterExp)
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
		return valid, value
	end,
	migrations = {
		{
			backwardsCompatible = false,
			migrate = migrateV1ToV2,
		},
		{
			backwardsCompatible = false,
			migrate = migrateV2ToV3,
		},
		{
			backwardsCompatible = false,
			migrate = migrateV3ToV4,
		},
		{
			backwardsCompatible = false,
			migrate = migrateV4ToV5,
		},
	},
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
