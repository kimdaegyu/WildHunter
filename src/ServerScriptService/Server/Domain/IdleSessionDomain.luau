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
local CageCarryRules = if rulesRoot
	then require(rulesRoot.CageCarryRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/CageCarryRules")
local DismantleRules = if rulesRoot
	then require(rulesRoot.DismantleRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/DismantleRules")
local DummyAutoTrainRules = if rulesRoot
	then require(rulesRoot.DummyAutoTrainRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/DummyAutoTrainRules")
local BigNumberRules = if rulesRoot
	then require(rulesRoot.BigNumberRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BigNumberRules")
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
	cageInventoryMaxSlots: number,
	monsterInventoryMaxSlots: number,
	monsterDismantleGoldSec: number,
	cageSellGoldSec: number,
	dummyAuto: DummyAutoTrainRules.DummyAutoConfig,
	dummyExpPerHitByLevel: { [number]: number },
	dummyPrefabByLevel: { [number]: string },
}

export type IdleBonusOptions = {
	goldBonusMult: number?,
	offlineCapMult: number?,
	masteryBonusMult: number?,
	dummyExpBonusMult: number?,
	expPassMult: number?,
	monthlyBoostMult: number?,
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
	offlineElapsedSec: number,
	pendingOfflineGold: number,
	serverNow: number,
	carryingCage: DataConfig.ProfileCarriedCage?,
	cageInventory: { DataConfig.ProfileStoredCage },
	cageInventoryMaxSlots: number,
	monsterInventoryMaxSlots: number,
	entryBlockReason: CageCarryRules.EntryBlockReason?,
	dummyMasteryPerSec: number,
	dummyExpPerHit: number,
}

local FOREST_EGG_KEY = "Egg.ForestEgg.Name"

local function numberField(row: { [string]: string }, key: string): number
	local value = tonumber(row[key])
	if value == nil or value ~= value or value == math.huge or value == -math.huge then
		error("IdleSessionDomain: bad number " .. key, 2)
	end
	return value
end

local function optionalNumber(row: { [string]: string }, key: string): number?
	local raw = row[key]
	if type(raw) ~= "string" or raw == "" then
		return nil
	end
	local value = tonumber(raw)
	if value == nil or value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	return value
end

local function optionalText(row: { [string]: string }, key: string): string?
	local raw = row[key]
	if type(raw) ~= "string" then
		return nil
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$")
	if trimmed == nil or trimmed == "" then
		return nil
	end
	return trimmed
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

local function constOr(rows: { { [string]: string } }, key: string, fallback: number): number
	local value = constNumber(rows, key)
	if value == nil then
		return fallback
	end
	return value
end

local function copyMonsters(list: { any }): { DataConfig.ProfileMonster }
	local copy: { DataConfig.ProfileMonster } = {}
	for _, monster in list do
		local entry: DataConfig.ProfileMonster = {
			uid = monster.uid,
			monsterId = monster.monsterId,
			gradeId = monster.gradeId,
		}
		if type(monster.locked) == "boolean" then
			entry.locked = monster.locked
		end
		table.insert(copy, entry)
	end
	return copy
end

local function isRolledGradeId(value: any): boolean
	return type(value) == "number"
		and value == value
		and value % 1 == 0
		and value >= 1
		and value <= 5
		and value < math.huge
end

local function copyEggs(list: { any }): { DataConfig.ProfileEgg }
	local copy: { DataConfig.ProfileEgg } = {}
	for _, egg in list do
		local nextEgg: DataConfig.ProfileEgg = {
			uid = egg.uid,
			eggId = egg.eggId,
			placedAt = egg.placedAt,
			hatchReadyAt = egg.hatchReadyAt,
		}
		if type(egg.slotIndex) == "number" then
			nextEgg.slotIndex = egg.slotIndex
		end
		if isRolledGradeId(egg.rolledGradeId) then
			nextEgg.rolledGradeId = egg.rolledGradeId
		end
		table.insert(copy, nextEgg)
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

local function copyAffixes(list: any): { DataConfig.ProfileAffix }?
	if type(list) ~= "table" then
		return nil
	end
	local copy: { DataConfig.ProfileAffix } = {}
	for _, affix in ipairs(list) do
		local entry: DataConfig.ProfileAffix = {
			statKey = affix.statKey,
			value = affix.value,
		}
		if type(affix.isFixed) == "boolean" then
			entry.isFixed = affix.isFixed
		end
		table.insert(copy, entry)
	end
	return copy
end

local function copyWeapons(list: any): { DataConfig.ProfileWeapon }
	local copy: { DataConfig.ProfileWeapon } = {}
	if type(list) ~= "table" then
		return copy
	end
	for _, weapon in ipairs(list) do
		local entry: DataConfig.ProfileWeapon = {
			uid = weapon.uid,
			templateId = weapon.templateId,
			weaponType = weapon.weaponType,
			gradeId = weapon.gradeId,
			affixes = copyAffixes(weapon.affixes),
		}
		if type(weapon.locked) == "boolean" then
			entry.locked = weapon.locked
		end
		if type(weapon.itemLevel) == "number" then
			(entry :: any).itemLevel = weapon.itemLevel
		end
		table.insert(copy, entry)
	end
	return copy
end

local function copyArmors(list: any): { DataConfig.ProfileArmor }
	local copy: { DataConfig.ProfileArmor } = {}
	if type(list) ~= "table" then
		return copy
	end
	for _, armor in ipairs(list) do
		local entry: DataConfig.ProfileArmor = {
			uid = armor.uid,
			templateId = armor.templateId,
			slot = armor.slot,
			setId = armor.setId,
			gradeId = armor.gradeId,
			affixes = copyAffixes(armor.affixes),
		}
		if type(armor.locked) == "boolean" then
			entry.locked = armor.locked
		end
		if type(armor.itemLevel) == "number" then
			(entry :: any).itemLevel = armor.itemLevel
		end
		table.insert(copy, entry)
	end
	return copy
end

local function copyAccessories(list: any): { DataConfig.ProfileAccessory }
	local copy: { DataConfig.ProfileAccessory } = {}
	if type(list) ~= "table" then
		return copy
	end
	for _, accessory in ipairs(list) do
		local entry: DataConfig.ProfileAccessory = {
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
			entry.locked = accessory.locked
		end
		if type(accessory.itemLevel) == "number" then
			(entry :: any).itemLevel = accessory.itemLevel
		end
		table.insert(copy, entry)
	end
	return copy
end

local function copyCarryingCage(value: any): DataConfig.ProfileCarriedCage?
	if type(value) ~= "table" then
		return nil
	end
	local carried: DataConfig.ProfileCarriedCage = {
		uid = value.uid,
		eggId = value.eggId,
		acquiredAt = value.acquiredAt,
		sourceFloor = value.sourceFloor,
	}
	if isRolledGradeId(value.rolledGradeId) then
		carried.rolledGradeId = value.rolledGradeId
	end
	return carried
end

local function copyCageInventory(list: any): { DataConfig.ProfileStoredCage }
	local copy: { DataConfig.ProfileStoredCage } = {}
	if type(list) ~= "table" then
		return copy
	end
	for _, cage in list do
		if type(cage) == "table" then
			local stored: DataConfig.ProfileStoredCage = {
				uid = cage.uid,
				eggId = cage.eggId,
				acquiredAt = cage.acquiredAt,
			}
			if type(cage.locked) == "boolean" then
				stored.locked = cage.locked
			end
			if isRolledGradeId(cage.rolledGradeId) then
				stored.rolledGradeId = cage.rolledGradeId
			end
			table.insert(copy, stored)
		end
	end
	return copy
end

function IdleSessionDomain.cloneProfile(profile: DataConfig.PlayerProfile): DataConfig.PlayerProfile
	local equippedWeaponUid: string? = nil
	if type(profile.equippedWeaponUid) == "string" then
		equippedWeaponUid = profile.equippedWeaponUid
	end
	local cloned: DataConfig.PlayerProfile = {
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
		carryingCage = copyCarryingCage(profile.carryingCage),
		cageInventory = copyCageInventory(profile.cageInventory),
		tutorialCompleted = if profile.tutorialCompleted == true
			then true
			elseif profile.tutorialCompleted == false then false
			else nil,
		highestClearedFloor = if type(profile.highestClearedFloor) == "number" then profile.highestClearedFloor else 0,
		expPassTier = if type(profile.expPassTier) == "number" then profile.expPassTier else 0,
		monthlyBoostExpiresAt = if type(profile.monthlyBoostExpiresAt) == "number"
			then profile.monthlyBoostExpiresAt
			else 0,
		processedReceipts = copyStringNumberMap(profile.processedReceipts),
		pendingOfflineGold = if type(profile.pendingOfflineGold) == "number"
				and profile.pendingOfflineGold > 0
			then profile.pendingOfflineGold
			else nil,
		pendingOfflineElapsedSec = if type(profile.pendingOfflineElapsedSec) == "number"
				and profile.pendingOfflineElapsedSec > 0
			then profile.pendingOfflineElapsedSec
			else nil,
	}
	return cloned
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

local function safeMult(value: number?, fallback: number): number
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge then
		return fallback
	end
	return value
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
			gradeId: number,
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
			gradeId = numberField(row, "GradeId"),
		}
		if row.NameKey == FOREST_EGG_KEY then
			starterEggId = eggId
			foundForestEgg = true
		end
	end
	if not foundForestEgg then
		starterEggId = 1
	end

	local penLevels: { [number]: PenIdleRules.PenLevelConfig } = {}
	local dummyLevels: { [number]: { upgradeGoldCost: number, masteryPerHit: number } } = {}
	local dummyExpPerHitByLevel: { [number]: number } = {}
	local dummyPrefabByLevel: { [number]: string } = {}
	for _, row in tables.facilities do
		local level = numberField(row, "Level")
		if row.FacilityType == "Pen" then
			local prefab = row.PenPrefabName
			local trimmed = if type(prefab) == "string" then string.match(prefab, "^%s*(.-)%s*$") else nil
			penLevels[level] = {
				upgradeGoldCost = numberField(row, "UpgradeGoldCost"),
				penSlots = numberField(row, "PenSlots"),
				penGoldMult = numberField(row, "PenGoldMult"),
				penHatchSpeedMult = numberField(row, "PenHatchSpeedMult"),
				penPrefabName = if trimmed ~= "" then trimmed else nil,
			}
		elseif row.FacilityType == "Dummy" then
			local masteryPerHit = numberField(row, "DummyMasteryPerHit")
			dummyLevels[level] = {
				upgradeGoldCost = numberField(row, "UpgradeGoldCost"),
				masteryPerHit = masteryPerHit,
			}
			local dummyExp = optionalNumber(row, "DummyExpPerHit")
			dummyExpPerHitByLevel[level] = if dummyExp ~= nil then dummyExp else masteryPerHit
			local dummyPrefab = optionalText(row, "DummyPrefabName")
			if dummyPrefab ~= nil then
				dummyPrefabByLevel[level] = dummyPrefab
			end
		end
	end

	local maxEggQueue = constNumber(tables.consts, "PenEggMaxQueue") or requireConst(tables.consts, "MaxEggQueue")
	local offlineHours = requireConst(tables.consts, "OfflineGoldCapHours")
	local masteryPct = requireConst(tables.consts, "MasteryDamagePctPerPoint")
	local dummyAuto = DummyAutoTrainRules.defaultConfig()
	local monsterInventoryMaxSlots = math.max(1, math.floor(constOr(tables.consts, "MonsterInventoryMaxSlots", 200)))

	return {
		pen = {
			maxEggQueue = maxEggQueue,
			maxInventoryMonsters = monsterInventoryMaxSlots,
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
		cageInventoryMaxSlots = constOr(tables.consts, "CageInventoryMaxSlots", 100),
		monsterInventoryMaxSlots = monsterInventoryMaxSlots,
		monsterDismantleGoldSec = constOr(tables.consts, "MonsterDismantleGoldSec", 120),
		cageSellGoldSec = constOr(tables.consts, "CageSellGoldSec", 60),
		dummyAuto = {
			autoRadiusStuds = constOr(tables.consts, "DummyAutoRadiusStuds", dummyAuto.autoRadiusStuds),
			exitOffsetRightStuds = constOr(tables.consts, "DummyExitOffsetRightStuds", dummyAuto.exitOffsetRightStuds),
			attackIntervalSec = constOr(tables.consts, "DummyAutoAttackIntervalSec", dummyAuto.attackIntervalSec),
			reentryCooldownSec = dummyAuto.reentryCooldownSec,
			orbitSpeedDegPerSec = constOr(tables.consts, "DummyAutoOrbitSpeedDegPerSec", 45),
			orbitRadiusStuds = constOr(tables.consts, "DummyAutoOrbitRadiusStuds", 4.5),
			masteryTickSec = constOr(tables.consts, "DummyAutoMasteryTickSec", 1),
		},
		dummyExpPerHitByLevel = dummyExpPerHitByLevel,
		dummyPrefabByLevel = dummyPrefabByLevel,
	}
end

local function offlineCapSeconds(config: IdleConfig, bonuses: IdleBonusOptions?): number
	local mult = if bonuses ~= nil then bonuses.offlineCapMult else nil
	return math.max(0, config.pen.offlineCapSeconds * safeMult(mult, 1))
end

local function cappedOfflineElapsed(lastActiveUnix: number, now: number, capSeconds: number): number
	if
		not (lastActiveUnix > 0 and type(now) == "number" and now == now and now < math.huge and now > lastActiveUnix)
	then
		return 0
	end
	local elapsed = now - lastActiveUnix
	if elapsed ~= elapsed or elapsed >= math.huge then
		return 0
	end
	return math.min(math.max(0, elapsed), math.max(0, capSeconds))
end

function IdleSessionDomain.onJoin(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	now: number,
	bonuses: IdleBonusOptions?
): (DataConfig.PlayerProfile, number, number)
	local earned = 0
	local elapsed = cappedOfflineElapsed(profile.lastActiveUnix, now, offlineCapSeconds(config, bonuses))
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	if profile.lastActiveUnix > 0 and type(now) == "number" and now == now and now > profile.lastActiveUnix then
		local _accrued, gained = PenIdleRules.accrueGold(
			toPenState(profile),
			config.pen,
			now,
			true,
			if bonuses ~= nil then bonuses.goldBonusMult else nil,
			if bonuses ~= nil then bonuses.offlineCapMult else nil
		)
		earned = gained
		if earned > 0 then
			local priorPending = if type(profile.pendingOfflineGold) == "number"
					and profile.pendingOfflineGold > 0
				then profile.pendingOfflineGold
				else 0
			nextProfile.pendingOfflineGold = BigNumberRules.add(priorPending, earned)
			local priorElapsed = if type(profile.pendingOfflineElapsedSec) == "number"
					and profile.pendingOfflineElapsedSec > 0
				then profile.pendingOfflineElapsedSec
				else 0
			nextProfile.pendingOfflineElapsedSec = priorElapsed + elapsed
		end
	end
	nextProfile.lastActiveUnix = unixStamp(now)
	nextProfile.penEggs = copyEggs(
		PenIdleRules.normalizeEggSlots(nextProfile.penEggs :: { PenIdleRules.IncubatingEgg }, config.pen.maxEggQueue)
	)
	return nextProfile, earned, elapsed
end

function IdleSessionDomain.claimOfflineGold(
	profile: DataConfig.PlayerProfile
): (boolean, DataConfig.PlayerProfile | string, number)
	local pending = if type(profile.pendingOfflineGold) == "number"
			and profile.pendingOfflineGold == profile.pendingOfflineGold
			and profile.pendingOfflineGold > 0
			and profile.pendingOfflineGold < math.huge
		then profile.pendingOfflineGold
		else 0
	if pending <= 0 then
		return false, "NoPendingOfflineGold", 0
	end
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.gold = BigNumberRules.add(profile.gold, pending)
	nextProfile.pendingOfflineGold = nil
	nextProfile.pendingOfflineElapsedSec = nil
	return true, nextProfile, pending
end

function IdleSessionDomain.tick(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	now: number,
	bonuses: IdleBonusOptions?
): (DataConfig.PlayerProfile, number)
	local stamped = unixStamp(now)
	if stamped <= profile.lastActiveUnix then
		return IdleSessionDomain.cloneProfile(profile), 0
	end
	local accrued, earned = PenIdleRules.accrueGold(
		toPenState(profile),
		config.pen,
		stamped,
		false,
		if bonuses ~= nil then bonuses.goldBonusMult else nil,
		if bonuses ~= nil then bonuses.offlineCapMult else nil
	)
	local nextProfile = applyPen(profile, accrued)
	nextProfile.lastActiveUnix = stamped
	return nextProfile, earned
end

function IdleSessionDomain.grantGold(
	profile: DataConfig.PlayerProfile,
	amount: number
): (boolean, DataConfig.PlayerProfile | string)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount >= math.huge then
		return false, "InvalidAmount"
	end
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.gold = BigNumberRules.add(nextProfile.gold, amount)
	return true, nextProfile
end

-- Replaces gold. `0` and `BigNumberRules.MAX_CAP` are valid. The input profile is never mutated.
function IdleSessionDomain.setGold(
	profile: DataConfig.PlayerProfile,
	amount: number
): (boolean, DataConfig.PlayerProfile | string)
	if
		type(amount) ~= "number"
		or amount ~= amount
		or amount < 0
		or amount >= math.huge
		or amount > BigNumberRules.MAX_CAP
	then
		return false, "InvalidAmount"
	end
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.gold = amount
	return true, nextProfile
end

function IdleSessionDomain.placeEgg(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	eggId: number,
	eggUid: string,
	now: number,
	rolledGradeId: number?
): (boolean, DataConfig.PlayerProfile | string)
	local placedOk, placedOrReason =
		PenIdleRules.placeEgg(toPenState(profile), config.pen, eggId, eggUid, finiteTime(now), rolledGradeId)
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
): (
	boolean,
	DataConfig.PlayerProfile | string,
	PenIdleRules.MonsterInstance?,
	number?,
	PenIdleRules.HatchDestination?,
	number?
)
	local stamp = finiteTime(now)
	local resolvedUid = eggUid
	local resolvedEggId: number? = nil
	if resolvedUid == nil then
		for _, egg in profile.penEggs do
			if PenIdleRules.canHatch(egg, stamp) then
				resolvedUid = egg.uid
				resolvedEggId = egg.eggId
				break
			end
		end
	else
		for _, egg in profile.penEggs do
			if egg.uid == resolvedUid then
				resolvedEggId = egg.eggId
				break
			end
		end
	end
	if resolvedUid == nil then
		return false, "NoReadyEgg", nil, nil
	end

	local resolvedDestination = destination
	if resolvedDestination == nil then
		local levelCfg = config.pen.penLevels[profile.penLevel]
		local slots = if levelCfg ~= nil then levelCfg.penSlots else 0
		resolvedDestination = if #profile.penMonsters < slots then "Pen" else "Inventory"
	end

	local hatchedOk, hatchedOrReason, monster, slotIndex =
		PenIdleRules.hatchEgg(toPenState(profile), config.pen, resolvedUid, resolvedDestination, monsterUid, stamp, rng)
	if not hatchedOk then
		return false, failureReason(hatchedOrReason, "NotReady"), nil, nil
	end
	local hatchedSlot = if type(slotIndex) == "number" then slotIndex else nil
	local hatchedDestination: PenIdleRules.HatchDestination? = if resolvedDestination == "Pen"
			or resolvedDestination == "Inventory"
		then resolvedDestination
		else nil
	return true,
		applyPen(profile, hatchedOrReason :: PenIdleRules.PenState),
		monster,
		hatchedSlot,
		hatchedDestination,
		resolvedEggId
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
	monsterUid: string,
	config: IdleConfig?
): (boolean, DataConfig.PlayerProfile | string)
	local recalledOk, recalledOrReason =
		PenIdleRules.recallMonster(toPenState(profile), monsterUid, if config ~= nil then config.pen else nil)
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

function IdleSessionDomain.computeDummyExpPerHit(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	bonuses: IdleBonusOptions?
): number
	local dummyCfg = config.mastery.dummyLevels[profile.dummyLevel]
	local perHit = if dummyCfg ~= nil then dummyCfg.masteryPerHit else 0
	if type(config.dummyExpPerHitByLevel) == "table" then
		local loaded = config.dummyExpPerHitByLevel[profile.dummyLevel]
		if type(loaded) == "number" and loaded == loaded and loaded >= 0 and loaded < math.huge then
			perHit = loaded
		end
	end
	local dummyExpBonus = 1
	local expPass = 1
	local monthly = 1
	if bonuses ~= nil then
		dummyExpBonus = safeMult(bonuses.dummyExpBonusMult, safeMult(bonuses.masteryBonusMult, 1))
		expPass = safeMult(bonuses.expPassMult, 1)
		monthly = safeMult(bonuses.monthlyBoostMult, 1)
	end
	local gained = perHit * dummyExpBonus * expPass * monthly
	if gained ~= gained or gained < 0 or gained == math.huge then
		return 0
	end
	return gained
end

function IdleSessionDomain.hitDummy(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	weaponType: MasteryRules.WeaponType,
	bonuses: IdleBonusOptions?
): (boolean, DataConfig.PlayerProfile | string, number?)
	if not MasteryRules.isValidWeaponType(weaponType) then
		return false, "InvalidWeapon", nil
	end
	local dummyCfg = config.mastery.dummyLevels[profile.dummyLevel]
	if dummyCfg == nil then
		return false, "UnknownDummyLevel", nil
	end
	local gained = IdleSessionDomain.computeDummyExpPerHit(profile, config, bonuses)
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.hunterExp = BigNumberRules.add(profile.hunterExp, gained)
	return true, nextProfile, gained
end

local function monsterDismantleConfig(config: IdleConfig): DismantleRules.MonsterDismantleConfig
	local grades: { [number]: { penGoldMult: number } } = {}
	for gradeId, grade in config.pen.grades do
		grades[gradeId] = {
			penGoldMult = grade.penGoldMult,
		}
	end
	local monsters: { [number]: { penGoldPerSec: number } } = {}
	for monsterId, monster in config.pen.monsters do
		monsters[monsterId] = {
			penGoldPerSec = monster.penGoldPerSec,
		}
	end
	return {
		monsterDismantleGoldSec = config.monsterDismantleGoldSec,
		grades = grades,
		monsters = monsters,
	}
end

local function applyMonsterDismantle(
	profile: DataConfig.PlayerProfile,
	ok: boolean,
	result: DismantleRules.MonsterDismantleResult,
	reason: string?
): (
	boolean,
	DataConfig.PlayerProfile | string,
	DismantleRules.MonsterDismantleResult?
)
	if not ok then
		return false, failureReason(reason, "NothingToDismantle"), result
	end
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.monsterInventory = copyMonsters(result.remainingInventory)
	nextProfile.gold = BigNumberRules.add(profile.gold, result.goldGained)
	return true, nextProfile, result
end

function IdleSessionDomain.canEnterDungeon(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig
): (boolean, CageCarryRules.EntryBlockReason?)
	return CageCarryRules.canEnterDungeon(profile.carryingCage, profile.cageInventory, config.cageInventoryMaxSlots)
end

function IdleSessionDomain.canEnablePvp(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig
): (boolean, CageCarryRules.EntryBlockReason?)
	return CageCarryRules.canEnablePvp(profile.carryingCage, profile.cageInventory, config.cageInventoryMaxSlots)
end

function IdleSessionDomain.rollCageGrade(eggId: number, config: IdleConfig, rng: () -> number): number
	local eggCfg = config.pen.eggs[eggId]
	if eggCfg == nil then
		return 1
	end
	local weights = eggCfg.gradeWeights
	if type(weights) == "table" and #weights > 0 then
		local rolled = WeightedRollRules.roll(weights, rng)
		if isRolledGradeId(rolled) then
			return rolled
		end
		return CageCarryRules.resolveCageVisualGrade(nil, rolled)
	end
	return CageCarryRules.resolveCageVisualGrade(nil, eggCfg.gradeId)
end

function IdleSessionDomain.startCarryCage(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	uid: string,
	eggId: number,
	acquiredAt: number,
	sourceFloor: number,
	rolledGradeId: number?
): (boolean, DataConfig.PlayerProfile | string)
	if config.pen.eggs[eggId] == nil then
		return false, "UnknownEgg"
	end
	local startedOk, carried, reason =
		CageCarryRules.startCarry(profile.carryingCage, uid, eggId, acquiredAt, sourceFloor, rolledGradeId)
	if not startedOk or carried == nil then
		return false, failureReason(reason, "AlreadyCarryingCage")
	end
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.carryingCage = carried
	return true, nextProfile
end

function IdleSessionDomain.placeCarriedCageInPen(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	now: number
): (boolean, DataConfig.PlayerProfile | string)
	local carried = profile.carryingCage
	if carried == nil then
		return false, "NoCarriedCage"
	end
	local placedOk, placedOrReason = PenIdleRules.placeEgg(
		toPenState(profile),
		config.pen,
		carried.eggId,
		carried.uid,
		finiteTime(now),
		carried.rolledGradeId
	)
	if not placedOk then
		return false, failureReason(placedOrReason, "EggQueueFull")
	end
	local nextProfile = applyPen(profile, placedOrReason :: PenIdleRules.PenState)
	nextProfile.carryingCage = nil
	return true, nextProfile
end

function IdleSessionDomain.storeCarriedCageInInventory(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig
): (boolean, DataConfig.PlayerProfile | string)
	local storedOk, nextInventory, reason =
		CageCarryRules.storeCarriedCage(profile.carryingCage, profile.cageInventory, config.cageInventoryMaxSlots)
	if not storedOk then
		return false, failureReason(reason, "NoCarriedCage")
	end
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.carryingCage = nil
	nextProfile.cageInventory = nextInventory
	return true, nextProfile
end

function IdleSessionDomain.placeStoredCageInPen(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	cageUid: string,
	now: number
): (boolean, DataConfig.PlayerProfile | string)
	local takenOk, taken, nextInventory, reason = CageCarryRules.takeStoredCage(profile.cageInventory, cageUid)
	if not takenOk or taken == nil then
		return false, failureReason(reason, "CageNotFound")
	end
	local placedOk, placedOrReason = PenIdleRules.placeEgg(
		toPenState(profile),
		config.pen,
		taken.eggId,
		taken.uid,
		finiteTime(now),
		taken.rolledGradeId
	)
	if not placedOk then
		return false, failureReason(placedOrReason, "EggQueueFull")
	end
	local nextProfile = applyPen(profile, placedOrReason :: PenIdleRules.PenState)
	nextProfile.cageInventory = nextInventory
	return true, nextProfile
end

function IdleSessionDomain.setMonsterLocked(
	profile: DataConfig.PlayerProfile,
	monsterUid: string,
	locked: boolean
): (boolean, DataConfig.PlayerProfile | string)
	if type(monsterUid) ~= "string" or monsterUid == "" or type(locked) ~= "boolean" then
		return false, "MonsterNotFound"
	end
	local found = false
	for _, monster in profile.penMonsters do
		if monster.uid == monsterUid then
			found = true
			break
		end
	end
	if not found then
		for _, monster in profile.monsterInventory do
			if monster.uid == monsterUid then
				found = true
				break
			end
		end
	end
	if not found then
		return false, "MonsterNotFound"
	end

	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	for _, monster in nextProfile.penMonsters do
		if monster.uid == monsterUid then
			monster.locked = locked
		end
	end
	for _, monster in nextProfile.monsterInventory do
		if monster.uid == monsterUid then
			monster.locked = locked
		end
	end
	return true, nextProfile
end

function IdleSessionDomain.dismantleMonsters(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	targetUids: { string }
): (
	boolean,
	DataConfig.PlayerProfile | string,
	DismantleRules.MonsterDismantleResult?
)
	local ok, result, reason = DismantleRules.dismantleMonsters(
		profile.monsterInventory,
		profile.penMonsters,
		targetUids,
		monsterDismantleConfig(config)
	)
	return applyMonsterDismantle(profile, ok, result, reason)
end

function IdleSessionDomain.dismantleMonstersByMaxGrade(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	maxGradeId: number
): (
	boolean,
	DataConfig.PlayerProfile | string,
	DismantleRules.MonsterDismantleResult?
)
	local ok, result, reason = DismantleRules.dismantleMonstersByMaxGrade(
		profile.monsterInventory,
		profile.penMonsters,
		maxGradeId,
		monsterDismantleConfig(config)
	)
	return applyMonsterDismantle(profile, ok, result, reason)
end

local function cageSellConfig(config: IdleConfig): DismantleRules.CageSellConfig
	local grades: { [number]: { penGoldMult: number } } = {}
	for gradeId, grade in config.pen.grades do
		grades[gradeId] = { penGoldMult = grade.penGoldMult }
	end
	local monsters: { [number]: { penGoldPerSec: number } } = {}
	for monsterId, monster in config.pen.monsters do
		monsters[monsterId] = { penGoldPerSec = monster.penGoldPerSec }
	end
	local eggs: {
		[number]: { gradeId: number?, monsterWeights: { { id: number, weight: number } } },
	} = {}
	for eggId, egg in config.pen.eggs do
		eggs[eggId] = {
			gradeId = egg.gradeId,
			monsterWeights = egg.monsterWeights,
		}
	end
	return {
		cageSellGoldSec = config.cageSellGoldSec,
		grades = grades,
		monsters = monsters,
		eggs = eggs,
	}
end

local function applyCageSell(
	profile: DataConfig.PlayerProfile,
	ok: boolean,
	result: DismantleRules.CageSellResult,
	reason: string?
): (boolean, DataConfig.PlayerProfile | string, DismantleRules.CageSellResult?)
	if not ok then
		return false, failureReason(reason, "NothingToSell"), result
	end
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.cageInventory = copyCageInventory(result.remainingCages)
	nextProfile.gold = BigNumberRules.add(profile.gold, result.goldGained)
	return true, nextProfile, result
end

function IdleSessionDomain.setCageLocked(
	profile: DataConfig.PlayerProfile,
	cageUid: string,
	locked: boolean
): (boolean, DataConfig.PlayerProfile | string)
	if type(cageUid) ~= "string" or cageUid == "" or type(locked) ~= "boolean" then
		return false, "CageNotFound"
	end
	local found = false
	for _, cage in profile.cageInventory do
		if cage.uid == cageUid then
			found = true
			break
		end
	end
	if not found then
		return false, "CageNotFound"
	end
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	for _, cage in nextProfile.cageInventory do
		if cage.uid == cageUid then
			cage.locked = locked
			break
		end
	end
	return true, nextProfile
end

function IdleSessionDomain.sellCages(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	targetUids: { string }
): (boolean, DataConfig.PlayerProfile | string, DismantleRules.CageSellResult?)
	local ok, result, reason = DismantleRules.sellCages(profile.cageInventory, targetUids, cageSellConfig(config))
	return applyCageSell(profile, ok, result, reason)
end

function IdleSessionDomain.sellCagesByMaxGrade(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	maxGradeId: number
): (
	boolean,
	DataConfig.PlayerProfile | string,
	DismantleRules.CageSellResult?
)
	local ok, result, reason =
		DismantleRules.sellCagesByMaxGrade(profile.cageInventory, maxGradeId, cageSellConfig(config))
	return applyCageSell(profile, ok, result, reason)
end

function IdleSessionDomain.sellCarriedCage(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig
): (boolean, DataConfig.PlayerProfile | string, number)
	local carried = profile.carryingCage
	if carried == nil then
		return false, "NoCarriedCage", 0
	end
	local refund = DismantleRules.computeCageSellGold(carried.eggId, carried.rolledGradeId, cageSellConfig(config))
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.carryingCage = nil
	nextProfile.gold = BigNumberRules.add(profile.gold, refund)
	return true, nextProfile, refund
end

function IdleSessionDomain.buildSnapshot(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	now: number,
	pvpEnabled: boolean,
	activeWeaponType: MasteryRules.WeaponType,
	offlineEarned: number?,
	bonuses: IdleBonusOptions?,
	offlineElapsedSec: number?
): IdleSnapshot
	local levelCfg = config.pen.penLevels[profile.penLevel]
	local nextPenCfg = config.pen.penLevels[profile.penLevel + 1]
	local nextDummyCfg = config.mastery.dummyLevels[profile.dummyLevel + 1]
	local dummyLevelCfg = config.mastery.dummyLevels[profile.dummyLevel]
	local masteryPerHit = if dummyLevelCfg ~= nil then dummyLevelCfg.masteryPerHit else 0
	local earned = 0
	if
		type(offlineEarned) == "number"
		and offlineEarned == offlineEarned
		and offlineEarned > 0
		and offlineEarned < math.huge
	then
		earned = offlineEarned
	end
	local elapsedSec = 0
	if
		type(offlineElapsedSec) == "number"
		and offlineElapsedSec == offlineElapsedSec
		and offlineElapsedSec > 0
		and offlineElapsedSec < math.huge
	then
		elapsedSec = offlineElapsedSec
	end

	return {
		gold = profile.gold,
		goldPerSec = PenIdleRules.calculateGoldPerSec(
			toPenState(profile),
			config.pen,
			if bonuses ~= nil then bonuses.goldBonusMult else nil
		),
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
		offlineElapsedSec = elapsedSec,
		pendingOfflineGold = if type(profile.pendingOfflineGold) == "number"
				and profile.pendingOfflineGold > 0
			then profile.pendingOfflineGold
			else 0,
		serverNow = finiteTime(now),
		carryingCage = copyCarryingCage(profile.carryingCage),
		cageInventory = copyCageInventory(profile.cageInventory),
		cageInventoryMaxSlots = config.cageInventoryMaxSlots,
		monsterInventoryMaxSlots = config.monsterInventoryMaxSlots,
		entryBlockReason = CageCarryRules.getEntryBlockReason(
			profile.carryingCage,
			profile.cageInventory,
			config.cageInventoryMaxSlots
		),
		dummyMasteryPerSec = DummyAutoTrainRules.computeMasteryPerSec(
			masteryPerHit,
			DummyAutoTrainRules.resolveMasteryTickSec(config.dummyAuto)
		) * safeMult(if bonuses ~= nil then bonuses.masteryBonusMult else nil, 1),
		dummyExpPerHit = IdleSessionDomain.computeDummyExpPerHit(profile, config, bonuses),
	}
end

return IdleSessionDomain
