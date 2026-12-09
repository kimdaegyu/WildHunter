--!strict
-- Pure 1F idle session transitions. Inputs are never mutated.
-- Shared rules resolve through script ancestry in Roblox and relative requires under Lune.

local loadModule = require :: any
local rulesRoot = if script then (script.Parent.Parent.Parent.Parent :: any).ReplicatedStorage.Shared.Rules else nil
local coreRoot = if script then (script.Parent.Parent :: any).Core else nil

local PenIdleRules = if rulesRoot
	then require(rulesRoot.PenIdleRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/PenIdleRules")
local MasteryRules = if rulesRoot
	then require(rulesRoot.MasteryRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/MasteryRules")
local WeightedRollRules = if rulesRoot
	then require(rulesRoot.WeightedRollRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/WeightedRollRules")
local DataConfig = if coreRoot then require(coreRoot.DataConfig) else loadModule("../Core/DataConfig")

local IdleSessionDomain = {}

export type IdleTablesInput = {
	consts: { { [string]: string } },
	grades: { { [string]: string } },
	monsters: { { [string]: string } },
	eggs: { { [string]: string } },
	facilities: { { [string]: string } },
}

export type IdleConfig = {
	pen: PenIdleRules.PenConfig,
	mastery: MasteryRules.MasteryConfig,
	starterEggId: number,
}

export type IdleSnapshot = {
	gold: number,
	goldPerSec: number,
	hunterLevel: number,
	penLevel: number,
	dummyLevel: number,
	penSlotsMax: number,
	maxEggQueue: number,
	nextPenCost: number?,
	nextDummyCost: number?,
	masteryByWeapon: DataConfig.WeaponMastery,
	activeWeaponType: MasteryRules.WeaponType,
	eggs: { DataConfig.ProfileEgg },
	deployedMonsters: { DataConfig.ProfileMonster },
	inventoryMonsters: { DataConfig.ProfileMonster },
	inventoryCount: number,
	pvpEnabled: boolean,
	offlineEarned: number,
	serverNow: number,
}

local FOREST_EGG_KEY = "Egg.ForestEgg.Name"

local function numberField(row: { [string]: string }, key: string): number
	local value = tonumber(row[key])
	if value == nil or value ~= value or value == math.huge or value == -math.huge then
		error("IdleSessionDomain: bad number " .. key, 2)
	end
	return value
end

local function constNumber(rows: { { [string]: string } }, key: string): number?
	for _, row in rows do
		if row.Key == key then
			return numberField(row, "Value")
		end
	end
	return nil
end

local function requireConst(rows: { { [string]: string } }, key: string): number
	local value = constNumber(rows, key)
	if value == nil then
		error("IdleSessionDomain: missing const " .. key, 2)
	end
	return value
end

local function copyMonsters(list: { any }): { DataConfig.ProfileMonster }
	local copy: { DataConfig.ProfileMonster } = {}
	for _, monster in list do
		table.insert(copy, {
			uid = monster.uid,
			monsterId = monster.monsterId,
			gradeId = monster.gradeId,
		})
	end
	return copy
end

local function copyEggs(list: { any }): { DataConfig.ProfileEgg }
	local copy: { DataConfig.ProfileEgg } = {}
	for _, egg in list do
		table.insert(copy, {
			uid = egg.uid,
			eggId = egg.eggId,
			placedAt = egg.placedAt,
			hatchReadyAt = egg.hatchReadyAt,
		})
	end
	return copy
end

local function copyMastery(mastery: DataConfig.WeaponMastery): DataConfig.WeaponMastery
	return {
		Greatsword = mastery.Greatsword,
		Hammer = mastery.Hammer,
		DualBlades = mastery.DualBlades,
		Staff = mastery.Staff,
	}
end

local function copySettings(value: any): DataConfig.ProfileSettings?
	if type(value) ~= "table" then
		return nil
	end
	local settings = value :: DataConfig.ProfileSettings
	return {
		sfxVolume = settings.sfxVolume,
		bgmVolume = settings.bgmVolume,
		reducedVfx = settings.reducedVfx,
		showDamageText = settings.showDamageText,
		cameraShake = settings.cameraShake,
		locale = settings.locale,
	}
end

local function copyStringNumberMap(source: any): { [string]: number }
	local copy: { [string]: number } = {}
	if type(source) ~= "table" then
		return copy
	end
	for key, value in pairs(source) do
		copy[key] = value
	end
	return copy
end

local function copyStringStringMap(source: any): { [string]: string }
	local copy: { [string]: string } = {}
	if type(source) ~= "table" then
		return copy
	end
	for key, value in pairs(source) do
		copy[key] = value
	end
	return copy
end

local function copyWeapons(list: any): { DataConfig.ProfileWeapon }
	local copy: { DataConfig.ProfileWeapon } = {}
	if type(list) ~= "table" then
		return copy
	end
	for _, weapon in ipairs(list) do
		table.insert(copy, {
			uid = weapon.uid,
			templateId = weapon.templateId,
			weaponType = weapon.weaponType,
			gradeId = weapon.gradeId,
		})
	end
	return copy
end

local function copyArmors(list: any): { DataConfig.ProfileArmor }
	local copy: { DataConfig.ProfileArmor } = {}
	if type(list) ~= "table" then
		return copy
	end
	for _, armor in ipairs(list) do
		table.insert(copy, {
			uid = armor.uid,
			templateId = armor.templateId,
			slot = armor.slot,
			setId = armor.setId,
			gradeId = armor.gradeId,
		})
	end
	return copy
end

local function copyAccessories(list: any): { DataConfig.ProfileAccessory }
	local copy: { DataConfig.ProfileAccessory } = {}
	if type(list) ~= "table" then
		return copy
	end
	for _, accessory in ipairs(list) do
		table.insert(copy, {
			uid = accessory.uid,
			templateId = accessory.templateId,
			slot = accessory.slot,
			gradeId = accessory.gradeId,
			damage = accessory.damage,
			hp = accessory.hp,
			criRate = accessory.criRate,
		})
	end
	return copy
end

function IdleSessionDomain.cloneProfile(profile: DataConfig.PlayerProfile): DataConfig.PlayerProfile
	local equippedWeaponUid: string? = nil
	if type(profile.equippedWeaponUid) == "string" then
		equippedWeaponUid = profile.equippedWeaponUid
	end
	return {
		schemaVersion = profile.schemaVersion,
		gold = profile.gold,
		gems = profile.gems,
		hunterLevel = profile.hunterLevel,
		hunterExp = profile.hunterExp,
		unlockedZoneId = profile.unlockedZoneId,
		highestBossId = profile.highestBossId,
		penLevel = profile.penLevel,
		dummyLevel = profile.dummyLevel,
		weaponMastery = copyMastery(profile.weaponMastery),
		penEggs = copyEggs(profile.penEggs),
		penMonsters = copyMonsters(profile.penMonsters),
		monsterInventory = copyMonsters(profile.monsterInventory),
		lastActiveUnix = profile.lastActiveUnix,
		skillPoints = if type(profile.skillPoints) == "number" then profile.skillPoints else 0,
		materials = copyStringNumberMap(profile.materials),
		skillRanks = copyStringNumberMap(profile.skillRanks),
		weapons = copyWeapons(profile.weapons),
		armors = copyArmors(profile.armors),
		accessories = copyAccessories(profile.accessories),
		equippedWeaponUid = equippedWeaponUid,
		equippedArmor = copyStringStringMap(profile.equippedArmor),
		equippedAccessories = copyStringStringMap(profile.equippedAccessories),
		settings = copySettings(profile.settings),
	}
end

local function toPenState(profile: DataConfig.PlayerProfile): PenIdleRules.PenState
	return {
		penLevel = profile.penLevel,
		gold = profile.gold,
		eggs = copyEggs(profile.penEggs),
		deployedMonsters = copyMonsters(profile.penMonsters),
		inventoryMonsters = copyMonsters(profile.monsterInventory),
		lastGoldTickAt = profile.lastActiveUnix,
	}
end

local function toMastery(profile: DataConfig.PlayerProfile): MasteryRules.MasteryState
	return {
		dummyLevel = profile.dummyLevel,
		gold = profile.gold,
		masteryByWeapon = copyMastery(profile.weaponMastery),
	}
end

local function integerStamp(value: number, fallback: number): number
	if type(value) == "number" and value >= 0 and value < math.huge and value % 1 == 0 then
		return value
	end
	return fallback
end

local function applyPen(profile: DataConfig.PlayerProfile, penState: PenIdleRules.PenState): DataConfig.PlayerProfile
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.gold = penState.gold
	nextProfile.penLevel = penState.penLevel
	nextProfile.penEggs = copyEggs(penState.eggs)
	nextProfile.penMonsters = copyMonsters(penState.deployedMonsters)
	nextProfile.monsterInventory = copyMonsters(penState.inventoryMonsters)
	nextProfile.lastActiveUnix = integerStamp(penState.lastGoldTickAt, profile.lastActiveUnix)
	return nextProfile
end

local function applyMastery(
	profile: DataConfig.PlayerProfile,
	state: MasteryRules.MasteryState
): DataConfig.PlayerProfile
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.gold = state.gold
	nextProfile.dummyLevel = state.dummyLevel
	nextProfile.weaponMastery = {
		Greatsword = state.masteryByWeapon.Greatsword or 0,
		Hammer = state.masteryByWeapon.Hammer or 0,
		DualBlades = state.masteryByWeapon.DualBlades or 0,
		Staff = state.masteryByWeapon.Staff or 0,
	}
	return nextProfile
end

local function finiteTime(now: number): number
	if type(now) ~= "number" or now ~= now or now == math.huge or now == -math.huge then
		return 0
	end
	return math.max(0, now)
end

local function unixStamp(now: number): number
	return math.floor(finiteTime(now))
end

local function failureReason(value: any, fallback: string): string
	if type(value) == "string" then
		return value
	end
	return fallback
end

function IdleSessionDomain.buildConfig(tables: IdleTablesInput): IdleConfig
	local grades: { [number]: { penGoldMult: number, defaultRollWeight: number } } = {}
	for _, row in tables.grades do
		grades[numberField(row, "Id")] = {
			penGoldMult = numberField(row, "PenGoldMult"),
			defaultRollWeight = numberField(row, "DefaultRollWeight"),
		}
	end

	local monsters: { [number]: { penGoldPerSec: number } } = {}
	for _, row in tables.monsters do
		monsters[numberField(row, "Id")] = {
			penGoldPerSec = numberField(row, "PenGoldPerSec"),
		}
	end

	local parseWeights = (WeightedRollRules :: any).parseWeights
	if type(parseWeights) ~= "function" then
		parseWeights = WeightedRollRules.parseWeightList
	end

	local eggs: {
		[number]: {
			hatchSeconds: number,
			monsterWeights: { WeightedRollRules.WeightedEntry },
			gradeWeights: { WeightedRollRules.WeightedEntry },
		},
	} =
		{}
	local starterEggId = 1
	local foundForestEgg = false
	for _, row in tables.eggs do
		local eggId = numberField(row, "Id")
		eggs[eggId] = {
			hatchSeconds = numberField(row, "HatchSeconds"),
			monsterWeights = parseWeights(row.MonsterWeights),
			gradeWeights = parseWeights(row.MonsterGradeWeights),
		}
		if row.NameKey == FOREST_EGG_KEY then
			starterEggId = eggId
			foundForestEgg = true
		end
	end
	if not foundForestEgg then
		starterEggId = 1
	end

	local penLevels: {
		[number]: {
			upgradeGoldCost: number,
			penSlots: number,
			penGoldMult: number,
			penHatchSpeedMult: number,
		},
	} =
		{}
	local dummyLevels: { [number]: { upgradeGoldCost: number, masteryPerHit: number } } = {}
	for _, row in tables.facilities do
		local level = numberField(row, "Level")
		if row.FacilityType == "Pen" then
			penLevels[level] = {
				upgradeGoldCost = numberField(row, "UpgradeGoldCost"),
				penSlots = numberField(row, "PenSlots"),
				penGoldMult = numberField(row, "PenGoldMult"),
				penHatchSpeedMult = numberField(row, "PenHatchSpeedMult"),
			}
		elseif row.FacilityType == "Dummy" then
			dummyLevels[level] = {
				upgradeGoldCost = numberField(row, "UpgradeGoldCost"),
				masteryPerHit = numberField(row, "DummyMasteryPerHit"),
			}
		end
	end

	local maxEggQueue = constNumber(tables.consts, "PenEggMaxQueue") or requireConst(tables.consts, "MaxEggQueue")
	local offlineHours = requireConst(tables.consts, "OfflineGoldCapHours")
	local masteryPct = requireConst(tables.consts, "MasteryDamagePctPerPoint")

	return {
		pen = {
			maxEggQueue = maxEggQueue,
			offlineCapSeconds = offlineHours * 3600,
			grades = grades,
			monsters = monsters,
			eggs = eggs,
			penLevels = penLevels,
		},
		mastery = {
			damagePctPerPoint = masteryPct,
			dummyLevels = dummyLevels,
		},
		starterEggId = starterEggId,
	}
end

function IdleSessionDomain.onJoin(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	now: number
): (DataConfig.PlayerProfile, number)
	local earned = 0
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	if profile.lastActiveUnix > 0 and type(now) == "number" and now == now and now > profile.lastActiveUnix then
		local accrued, gained = PenIdleRules.accrueGold(toPenState(profile), config.pen, now, true)
		nextProfile = applyPen(profile, accrued)
		earned = gained
	end
	nextProfile.lastActiveUnix = unixStamp(now)
	return nextProfile, earned
end

function IdleSessionDomain.tick(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	now: number
): (DataConfig.PlayerProfile, number)
	local stamped = unixStamp(now)
	if stamped <= profile.lastActiveUnix then
		return IdleSessionDomain.cloneProfile(profile), 0
	end
	local accrued, earned = PenIdleRules.accrueGold(toPenState(profile), config.pen, stamped, false)
	local nextProfile = applyPen(profile, accrued)
	nextProfile.lastActiveUnix = stamped
	return nextProfile, earned
end

function IdleSessionDomain.placeEgg(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	eggId: number,
	eggUid: string,
	now: number
): (boolean, DataConfig.PlayerProfile | string)
	local placedOk, placedOrReason =
		PenIdleRules.placeEgg(toPenState(profile), config.pen, eggId, eggUid, finiteTime(now))
	if not placedOk then
		return false, failureReason(placedOrReason, "UnknownEgg")
	end
	return true, applyPen(profile, placedOrReason :: PenIdleRules.PenState)
end

function IdleSessionDomain.hatchEgg(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	eggUid: string?,
	destination: PenIdleRules.HatchDestination?,
	monsterUid: string,
	now: number,
	rng: () -> number
): (boolean, DataConfig.PlayerProfile | string, PenIdleRules.MonsterInstance?)
	local stamp = finiteTime(now)
	local resolvedUid = eggUid
	if resolvedUid == nil then
		for _, egg in profile.penEggs do
			if PenIdleRules.canHatch(egg, stamp) then
				resolvedUid = egg.uid
				break
			end
		end
	end
	if resolvedUid == nil then
		return false, "NoReadyEgg", nil
	end

	local resolvedDestination = destination
	if resolvedDestination == nil then
		local levelCfg = config.pen.penLevels[profile.penLevel]
		local slots = if levelCfg ~= nil then levelCfg.penSlots else 0
		resolvedDestination = if #profile.penMonsters < slots then "Pen" else "Inventory"
	end

	local hatchedOk, hatchedOrReason, monster =
		PenIdleRules.hatchEgg(toPenState(profile), config.pen, resolvedUid, resolvedDestination, monsterUid, stamp, rng)
	if not hatchedOk then
		return false, failureReason(hatchedOrReason, "NotReady"), nil
	end
	return true, applyPen(profile, hatchedOrReason :: PenIdleRules.PenState), monster
end

function IdleSessionDomain.upgradePen(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig
): (boolean, DataConfig.PlayerProfile | string)
	local upgradedOk, upgradedOrReason = PenIdleRules.upgradePen(toPenState(profile), config.pen)
	if not upgradedOk then
		return false, failureReason(upgradedOrReason, "MaxLevel")
	end
	return true, applyPen(profile, upgradedOrReason :: PenIdleRules.PenState)
end

function IdleSessionDomain.deployMonster(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	monsterUid: string
): (boolean, DataConfig.PlayerProfile | string)
	local deployedOk, deployedOrReason = PenIdleRules.deployMonster(toPenState(profile), config.pen, monsterUid)
	if not deployedOk then
		return false, failureReason(deployedOrReason, "MonsterNotFound")
	end
	return true, applyPen(profile, deployedOrReason :: PenIdleRules.PenState)
end

function IdleSessionDomain.recallMonster(
	profile: DataConfig.PlayerProfile,
	monsterUid: string
): (boolean, DataConfig.PlayerProfile | string)
	local recalledOk, recalledOrReason = PenIdleRules.recallMonster(toPenState(profile), monsterUid)
	if not recalledOk then
		return false, failureReason(recalledOrReason, "MonsterNotFound")
	end
	return true, applyPen(profile, recalledOrReason :: PenIdleRules.PenState)
end

function IdleSessionDomain.swapMonster(
	profile: DataConfig.PlayerProfile,
	deployedUid: string,
	inventoryUid: string
): (boolean, DataConfig.PlayerProfile | string)
	local swappedOk, swappedOrReason = PenIdleRules.swapMonster(toPenState(profile), deployedUid, inventoryUid)
	if not swappedOk then
		return false, failureReason(swappedOrReason, "MonsterNotFound")
	end
	return true, applyPen(profile, swappedOrReason :: PenIdleRules.PenState)
end

function IdleSessionDomain.autoDeployBest(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig
): (boolean, DataConfig.PlayerProfile | string, boolean)
	local optimizedOk, optimizedOrReason, changed = PenIdleRules.autoDeployBest(toPenState(profile), config.pen)
	if not optimizedOk then
		return false, failureReason(optimizedOrReason, "UnknownPenLevel"), false
	end
	return true, applyPen(profile, optimizedOrReason :: PenIdleRules.PenState), changed
end

function IdleSessionDomain.releaseMonster(
	profile: DataConfig.PlayerProfile,
	monsterUid: string
): (boolean, DataConfig.PlayerProfile | string, PenIdleRules.MonsterInstance?)
	local releasedOk, releasedOrReason, removed = PenIdleRules.releaseMonster(toPenState(profile), monsterUid)
	if not releasedOk then
		return false, failureReason(releasedOrReason, "MonsterNotFound"), nil
	end
	return true, applyPen(profile, releasedOrReason :: PenIdleRules.PenState), removed
end

function IdleSessionDomain.upgradeDummy(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig
): (boolean, DataConfig.PlayerProfile | string)
	local upgradedOk, upgradedOrReason = MasteryRules.upgradeDummy(toMastery(profile), config.mastery)
	if not upgradedOk then
		return false, failureReason(upgradedOrReason, "MaxLevel")
	end
	return true, applyMastery(profile, upgradedOrReason :: MasteryRules.MasteryState)
end

function IdleSessionDomain.hitDummy(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	weaponType: MasteryRules.WeaponType
): (boolean, DataConfig.PlayerProfile | string, number?)
	local hitOk, hitOrReason, mastery = MasteryRules.applyDummyHit(toMastery(profile), config.mastery, weaponType, 1)
	if not hitOk then
		return false, failureReason(hitOrReason, "InvalidWeapon"), nil
	end
	return true, applyMastery(profile, hitOrReason :: MasteryRules.MasteryState), mastery
end

function IdleSessionDomain.buildSnapshot(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	now: number,
	pvpEnabled: boolean,
	activeWeaponType: MasteryRules.WeaponType,
	offlineEarned: number?
): IdleSnapshot
	local levelCfg = config.pen.penLevels[profile.penLevel]
	local nextPenCfg = config.pen.penLevels[profile.penLevel + 1]
	local nextDummyCfg = config.mastery.dummyLevels[profile.dummyLevel + 1]
	local earned = 0
	if
		type(offlineEarned) == "number"
		and offlineEarned == offlineEarned
		and offlineEarned > 0
		and offlineEarned < math.huge
	then
		earned = offlineEarned
	end

	return {
		gold = profile.gold,
		goldPerSec = PenIdleRules.calculateGoldPerSec(toPenState(profile), config.pen),
		hunterLevel = profile.hunterLevel,
		penLevel = profile.penLevel,
		dummyLevel = profile.dummyLevel,
		penSlotsMax = if levelCfg ~= nil then levelCfg.penSlots else 0,
		maxEggQueue = config.pen.maxEggQueue,
		nextPenCost = if nextPenCfg ~= nil then nextPenCfg.upgradeGoldCost else nil,
		nextDummyCost = if nextDummyCfg ~= nil then nextDummyCfg.upgradeGoldCost else nil,
		masteryByWeapon = copyMastery(profile.weaponMastery),
		activeWeaponType = activeWeaponType,
		eggs = copyEggs(profile.penEggs),
		deployedMonsters = copyMonsters(profile.penMonsters),
		inventoryMonsters = copyMonsters(profile.monsterInventory),
		inventoryCount = #profile.monsterInventory,
		pvpEnabled = pvpEnabled,
		offlineEarned = earned,
		serverNow = finiteTime(now),
	}
end

return IdleSessionDomain
