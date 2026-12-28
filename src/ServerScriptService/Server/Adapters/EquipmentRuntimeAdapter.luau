--!strict
-- Thin equipment runtime: crafting, equip, skill upgrades, combat stat lookup, and loot grants.
-- Profile writes go through IdleLoopAdapter so DocumentService stays single-sourced.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(script.Parent.Parent.Core.DataConfig)
local TableData = require(ReplicatedStorage.Core.TableData)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local EquipmentTableLoader = require(ReplicatedStorage.Shared.Config.EquipmentTableLoader)
local CraftingRules = require(ReplicatedStorage.Shared.Rules.CraftingRules)
local DismantleRules = require(ReplicatedStorage.Shared.Rules.DismantleRules)
local EquipmentStatsRules = require(ReplicatedStorage.Shared.Rules.EquipmentStatsRules)
local EquipmentAffixRules = require(ReplicatedStorage.Shared.Rules.EquipmentAffixRules)
local CombatSessionDomain = require(script.Parent.Parent.Domain.CombatSessionDomain)
local IdleSessionDomain = require(script.Parent.Parent.Domain.IdleSessionDomain)
local EquipmentSessionDomain = require(script.Parent.Parent.Domain.EquipmentSessionDomain)
local EquipmentDropRules = require(ReplicatedStorage.Shared.Rules.EquipmentDropRules)
local EquipmentSlotUnlockRules = require(ReplicatedStorage.Shared.Rules.EquipmentSlotUnlockRules)
local HunterLevelRules = require(ReplicatedStorage.Shared.Rules.HunterLevelRules)
local RequestGate = require(script.Parent.Parent.Domain.RequestGate)
local IdleLoopAdapter = require(script.Parent.IdleLoopAdapter)

local EquipmentRuntimeAdapter = {}

export type GrantedGearDrop = {
	category: EquipmentDropRules.DroppedGearCategory,
	templateId: number,
	nameKey: string?,
	gradeId: number,
	uid: string,
	weapon: DataConfig.ProfileWeapon?,
	armor: DataConfig.ProfileArmor?,
	accessory: DataConfig.ProfileAccessory?,
}

export type PlayerCombatContext = {
	equipmentStats: CombatSessionDomain.CombatEquipmentStats,
	dodgeCooldownMult: number,
	maxHp: number,
	defense: number,
	defenseDmgMult: number,
	stages: EquipmentStatsRules.StageMap,
}

local started = false
local masteryPct = 1
local statOptions: EquipmentSessionDomain.StatOptions = {}
local equipmentData: EquipmentTableLoader.LoadedEquipmentData? = nil
local dismantleConfig: DismantleRules.EquipDismantleConfig? = nil
local floorByBossId: { [number]: number } = {}
local floorMaxItemLvByFloor: { [number]: number } = {}
local floorUnlockConfigs: { [number]: EquipmentSlotUnlockRules.FloorUnlockConfig } = {}
local requestGate: RequestGate.RequestGate<number>? = nil
local actionEvent: RemoteEvent? = nil
local stateEvent: RemoteEvent? = nil
local actionConnection: RBXScriptConnection? = nil
local addedConnection: RBXScriptConnection? = nil
local removingConnection: RBXScriptConnection? = nil
local sessionReadyDisconnect: (() -> ())? = nil
local characterConnections: { [number]: RBXScriptConnection } = {}
local rng = Random.new()
local dropTuning = {
	fieldChance = 0.12,
	bossCount = 2,
	inventoryCap = 200,
	weapons = {} :: { EquipmentDropRules.WeaponDropTemplate },
	armors = {} :: { EquipmentDropRules.ArmorDropTemplate },
	accessories = {} :: { EquipmentDropRules.AccessoryDropTemplate },
}

local function isWeaponType(value: string): boolean
	return value == "Greatsword" or value == "Hammer" or value == "DualBlades" or value == "Staff"
end

local function finiteOr(value: number, fallback: number): number
	if type(value) ~= "number" or value ~= value or value >= math.huge or value <= -math.huge then
		return fallback
	end
	return value
end

local function finiteNonNeg(value: number, fallback: number): number
	local finite = finiteOr(value, fallback)
	if finite < 0 then
		return fallback
	end
	return finite
end

local function stageParts(
	stages: EquipmentStatsRules.StageMap,
	key: EquipmentAffixRules.StagedStatKey
): (number, boolean, number)
	local stage = stages[key]
	if stage == nil then
		return 0, false, 0
	end
	return finiteNonNeg(stage.effectValue, 0), stage.maxPerkActive == true, finiteNonNeg(stage.effectiveLevel, 0)
end

local function readMasteryPct(constRows: { TableData.Row }): number
	for _, row in constRows do
		if row.Key == "MasteryDamagePctPerPoint" then
			local value = tonumber(row.Value)
			if value ~= nil and value == value and value >= 0 and value < math.huge then
				return value
			end
		end
	end
	return 1
end

local function readStatOptions(constRows: { TableData.Row }): EquipmentSessionDomain.StatOptions
	local options: EquipmentSessionDomain.StatOptions = {}
	for _, row in constRows do
		local value = tonumber(row.Value)
		if value ~= nil and value == value and value >= 0 and value < math.huge then
			if row.Key == "BaseCritRate" then
				options.baseCritRate = value
			elseif row.Key == "CritRateCap" then
				options.critRateCap = value
			elseif row.Key == "DefenseConstantK" and value > 0 then
				options.defenseConstantK = value
			end
		end
	end
	return options
end

local function newUid(prefix: string): string
	return prefix .. "-" .. HttpService:GenerateGUID(false)
end

local function nextRoll(): number
	return rng:NextNumber()
end

local function ensureRemote(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("RemoteEvent") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function ensureRemotes(): (RemoteEvent, RemoteEvent)
	local existing = ReplicatedStorage:FindFirstChild(RemoteNames.Folder)
	local folder: Folder
	if existing ~= nil and existing:IsA("Folder") then
		folder = existing
	else
		if existing ~= nil then
			existing:Destroy()
		end
		folder = Instance.new("Folder")
		folder.Name = RemoteNames.Folder
		folder.Parent = ReplicatedStorage
	end
	return ensureRemote(folder, RemoteNames.EquipmentAction), ensureRemote(folder, RemoteNames.EquipmentStateSync)
end

local function readPayload(value: unknown): { [string]: any }?
	if value == nil then
		return {}
	end
	if type(value) ~= "table" then
		return nil
	end
	return value :: { [string]: any }
end

local function dungeonAdapter(): any
	return (require :: any)(script.Parent.DungeonRuntimeAdapter)
end

local function isInDungeon(userId: number): boolean
	return dungeonAdapter().getPlayerFloor(userId) ~= nil
end

local function readPositiveInt(value: unknown): number?
	if type(value) ~= "number" or value ~= value or value < 1 or value >= math.huge or value ~= math.floor(value) then
		return nil
	end
	return value
end

local function readSkillRankMap(value: unknown): { [number]: number }?
	if type(value) ~= "table" then
		return nil
	end
	local parsed: { [number]: number } = {}
	local count = 0
	for key, rank in value do
		count += 1
		if count > 64 then
			return nil
		end
		local nodeId: number? = nil
		if type(key) == "number" then
			nodeId = key
		elseif type(key) == "string" then
			nodeId = tonumber(key)
		end
		if nodeId == nil or nodeId ~= nodeId or nodeId < 1 or nodeId >= math.huge or nodeId ~= math.floor(nodeId) then
			return nil
		end
		if type(rank) ~= "number" or rank ~= rank or rank < 0 or rank >= math.huge or rank ~= math.floor(rank) then
			return nil
		end
		parsed[nodeId] = rank
	end
	return parsed
end

local function readOptionalUid(value: unknown): (boolean, string?)
	if value == nil then
		return true, nil
	end
	if type(value) ~= "string" or #value == 0 or #value > 80 then
		return false, nil
	end
	return true, value
end

local function readGearUids(value: unknown): { string }?
	if type(value) ~= "table" then
		return nil
	end
	local length = #value
	if length < 1 or length > 100 then
		return nil
	end
	local uids: { string } = {}
	local count = 0
	for key, rawUid in value do
		local index = readPositiveInt(key)
		local valid, uid = readOptionalUid(rawUid)
		if index == nil or index > length or not valid or uid == nil then
			return nil
		end
		uids[index] = uid
		count += 1
	end
	return if count == length then uids else nil
end

local function activeWeaponType(userId: number): CraftingRules.WeaponType
	local bridge = IdleLoopAdapter.getCombatBridge(userId)
	if bridge ~= nil and isWeaponType(bridge.weaponType) then
		return bridge.weaponType
	end
	return "Greatsword"
end

local function findWeapon(profile: DataConfig.PlayerProfile, uid: string?): DataConfig.ProfileWeapon?
	if type(uid) ~= "string" then
		return nil
	end
	for _, weapon in profile.weapons do
		if weapon.uid == uid then
			return weapon
		end
	end
	return nil
end

local function commitProfile(userId: number, nextProfile: DataConfig.PlayerProfile): boolean
	if DataConfig.check(nextProfile) ~= true then
		warn("[Equipment] DataConfig.check rejected profile update for userId=" .. tostring(userId))
		return false
	end
	if IdleLoopAdapter.updateProfile(userId, nextProfile) ~= true then
		warn("[Equipment] IdleLoopAdapter.updateProfile failed for userId=" .. tostring(userId))
		return false
	end
	return true
end

local function buildSnapshot(userId: number): EquipmentSessionDomain.EquipmentSnapshot?
	local data = equipmentData
	local profile = IdleLoopAdapter.getProfile(userId)
	if data == nil or profile == nil then
		return nil
	end
	return EquipmentSessionDomain.buildSnapshot(profile, data, activeWeaponType(userId), masteryPct, statOptions)
end

local function humanoidOf(character: Model, waitForChild: boolean): Humanoid?
	local existing = character:FindFirstChildOfClass("Humanoid")
	if existing ~= nil or not waitForChild then
		return existing
	end
	local ok, child = pcall(function()
		return character:WaitForChild("Humanoid", 5)
	end)
	if ok and child ~= nil and child:IsA("Humanoid") then
		return child
	end
	return nil
end

local function writeHealth(humanoid: Humanoid, newMax: number, freshSpawn: boolean)
	if freshSpawn or humanoid.Health <= 0 then
		humanoid.MaxHealth = newMax
		if freshSpawn then
			humanoid.Health = newMax
		end
		return
	end
	local oldMax = humanoid.MaxHealth
	local ratio = 1
	if oldMax == oldMax and oldMax > 0 and oldMax < math.huge then
		ratio = humanoid.Health / oldMax
	end
	if ratio ~= ratio or ratio < 0 or ratio > 1 then
		ratio = 1
	end
	local desired = math.clamp(ratio * newMax, 1, newMax)
	if newMax >= humanoid.MaxHealth then
		humanoid.MaxHealth = newMax
		humanoid.Health = desired
	else
		humanoid.Health = math.min(desired, humanoid.MaxHealth)
		humanoid.MaxHealth = newMax
		humanoid.Health = desired
	end
end

local function replicateHybridAttributes(
	player: Player?,
	defense: number,
	activeWeapon: string,
	stages: EquipmentStatsRules.StageMap
)
	if player == nil or player.Parent == nil then
		return
	end
	local moveEffect, moveMax = stageParts(stages, "MoveSpeed")
	local evadeEffect, evadeMax = stageParts(stages, "EvadeDistance")
	local focusEffect = stageParts(stages, "Focus")
	local _, dummyMax = stageParts(stages, "DummyMasteryRate")
	player:SetAttribute("EquipDefense", finiteNonNeg(defense, 0))
	player:SetAttribute("MoveSpeedMult", 1 + moveEffect)
	player:SetAttribute("MoveSpeedNonCombatBonus", if moveMax then 0.10 else 0)
	player:SetAttribute("EvadeDistMult", 1 + evadeEffect)
	player:SetAttribute("EvadePostHasteActive", evadeMax)
	player:SetAttribute("FocusChargeReduce", if activeWeapon == "DualBlades" then 0 else focusEffect)
	player:SetAttribute("DummyFreeSpecialActive", dummyMax)
end

local function applyHumanoidWalkSpeed(player: Player, humanoid: Humanoid)
	local moveMult = player:GetAttribute("MoveSpeedMult")
	local bonus = player:GetAttribute("MoveSpeedNonCombatBonus")
	local move = if type(moveMult) == "number" and moveMult == moveMult and moveMult < math.huge then moveMult else 1
	local extra = if type(bonus) == "number" and bonus == bonus and bonus < math.huge then bonus else 0
	humanoid.WalkSpeed = EquipmentAffixRules.BASE_WALK_SPEED * math.max(0, move + extra)
end

local function applyHumanoidHealth(player: Player, character: Model?, freshSpawn: boolean)
	local data = equipmentData
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if data == nil or profile == nil then
		return
	end
	if character == nil then
		character = player.Character
	end
	if character == nil or character.Parent == nil then
		return
	end
	local humanoid = humanoidOf(character, freshSpawn)
	if humanoid == nil or character.Parent == nil then
		return
	end
	local resolved = EquipmentSessionDomain.resolveCombatStats(
		profile,
		data,
		activeWeaponType(player.UserId),
		masteryPct,
		statOptions
	)
	local hp = finiteOr(resolved.totalStats.hp, 0)
	if hp < 0 then
		hp = 0
	end
	writeHealth(humanoid, math.max(100, hp), freshSpawn)
	replicateHybridAttributes(
		player,
		finiteNonNeg(resolved.totalStats.defense, 0),
		activeWeaponType(player.UserId),
		resolved.totalStats.stages
	)
	applyHumanoidWalkSpeed(player, humanoid)
end

local function fireResult(
	player: Player,
	action: string,
	ok: boolean,
	reason: string?,
	craftedWeapon: DataConfig.ProfileWeapon?,
	craftedArmor: DataConfig.ProfileArmor?,
	dismantleResult: EquipmentSessionDomain.GearDismantleResult?,
	extra: { [string]: any }?
)
	local remote = stateEvent
	if remote == nil or player.Parent == nil then
		return
	end
	local snapshot = buildSnapshot(player.UserId)
	if snapshot ~= nil then
		EquipmentRuntimeAdapter.replicateSkillModifiers(player, snapshot.skillModifiers)
		replicateHybridAttributes(
			player,
			snapshot.totalStats.defense,
			activeWeaponType(player.UserId),
			snapshot.totalStats.stages
		)
	end
	local payload: { [string]: any } = {
		snapshot = snapshot,
		lastAction = action,
		ok = ok,
	}
	if reason ~= nil then
		payload.reason = reason
	end
	if craftedWeapon ~= nil then
		payload.craftedWeapon = craftedWeapon
	end
	if craftedArmor ~= nil then
		payload.craftedArmor = craftedArmor
	end
	if dismantleResult ~= nil then
		payload.dismantleResult = dismantleResult
	end
	if extra ~= nil then
		for key, value in extra do
			payload[key] = value
		end
	end
	remote:FireClient(player, payload)
end

function EquipmentRuntimeAdapter.replicateSkillModifiers(
	player: Player?,
	modifiers: {
		skill1Unlocked: boolean,
		skill2Unlocked: boolean,
		skill1MoveDistMult: number,
		skill1CooldownMult: number,
		skill2RangeMult: number,
		skill2CooldownMult: number,
	}
)
	if player == nil or player.Parent == nil then
		return
	end
	local function mult(value: number, fallback: number): number
		local finite = finiteOr(value, fallback)
		if finite <= 0 then
			return fallback
		end
		return finite
	end
	player:SetAttribute("Skill1Unlocked", modifiers.skill1Unlocked == true)
	player:SetAttribute("Skill2Unlocked", modifiers.skill2Unlocked == true)
	player:SetAttribute("Skill1MoveDistMult", mult(modifiers.skill1MoveDistMult, 1))
	player:SetAttribute("Skill1CooldownMult", mult(modifiers.skill1CooldownMult, 1))
	player:SetAttribute("Skill2RangeMult", mult(modifiers.skill2RangeMult, 1))
	player:SetAttribute("Skill2CooldownMult", mult(modifiers.skill2CooldownMult, 1))
end

function EquipmentRuntimeAdapter.pushState(userId: number)
	local player = Players:GetPlayerByUserId(userId)
	if player == nil then
		return
	end
	fireResult(player, "RequestSync", true, nil, nil, nil)
end

function EquipmentRuntimeAdapter.resolvePlayerCombat(
	userId: number,
	activeWeapon: CraftingRules.WeaponType
): PlayerCombatContext?
	local data = equipmentData
	if data == nil or not isWeaponType(activeWeapon) then
		return nil
	end
	local profile = IdleLoopAdapter.getProfile(userId)
	if profile == nil then
		return nil
	end
	local equipped = findWeapon(profile, profile.equippedWeaponUid)
	local useStarterWeaponFloor = true
	local resolvedProfile = profile
	if equipped ~= nil and equipped.weaponType == activeWeapon then
		useStarterWeaponFloor = false
	elseif equipped ~= nil then
		local stripped = table.clone(profile)
		stripped.equippedWeaponUid = nil
		resolvedProfile = stripped
	end
	local resolved =
		EquipmentSessionDomain.resolveCombatStats(resolvedProfile, data, activeWeapon, masteryPct, statOptions)
	local skillDodge = finiteOr(resolved.skillModifiers.dodgeCooldownMult, 1)
	local reduceAdd = finiteOr(resolved.totalStats.dodgeCooldownReduceAdd, 0)
	local dodgeCooldownMult = math.max(0.2, skillDodge * (1 - reduceAdd))
	if dodgeCooldownMult ~= dodgeCooldownMult or dodgeCooldownMult >= math.huge then
		dodgeCooldownMult = 1
	end
	local hp = finiteOr(resolved.totalStats.hp, 0)
	if hp < 0 then
		hp = 0
	end
	local skill = resolved.skillModifiers
	local stages = resolved.totalStats.stages
	local energyEffect, energyMax = stageParts(stages, "EnergyGain")
	local _, focusMax, focusLevel = stageParts(stages, "Focus")
	local healEffect, healMax = stageParts(stages, "SkillHealBonus")
	local energyMult = 1 + energyEffect
	if activeWeapon == "DualBlades" then
		energyMult += EquipmentAffixRules.getFocusDualBladesGaugeBonus(focusLevel)
	end
	local positiveMult = function(value: number, fallback: number): number
		local finite = finiteOr(value, fallback)
		if finite <= 0 then
			return fallback
		end
		return finite
	end
	local player = Players:GetPlayerByUserId(userId)
	EquipmentRuntimeAdapter.replicateSkillModifiers(player, skill)
	replicateHybridAttributes(player, finiteNonNeg(resolved.totalStats.defense, 0), activeWeapon, stages)
	return {
		equipmentStats = {
			totalDamage = finiteNonNeg(resolved.totalStats.damage, 0),
			criRate = math.clamp(finiteOr(resolved.totalStats.criRate, 0), 0, 1),
			critDamageAdd = finiteNonNeg(resolved.totalStats.critDamageAdd, 0),
			stunMult = finiteNonNeg(resolved.totalStats.stunMult, 1),
			partBreakMult = finiteNonNeg(resolved.totalStats.partBreakMult, 1),
			gaugeGainMult = finiteNonNeg(skill.gaugeGainMult, 1) * energyMult,
			useStarterWeaponFloor = useStarterWeaponFloor,
			skill1Unlocked = skill.skill1Unlocked == true,
			skill2Unlocked = skill.skill2Unlocked == true,
			skill1DamageMult = positiveMult(skill.skill1DamageMult, 1),
			skill2DamageMult = positiveMult(skill.skill2DamageMult, 1),
			skill1CooldownMult = positiveMult(skill.skill1CooldownMult, 1),
			skill2CooldownMult = positiveMult(skill.skill2CooldownMult, 1),
			skill2RangeMult = positiveMult(skill.skill2RangeMult, 1),
			skill1MoveDistMult = positiveMult(skill.skill1MoveDistMult, 1),
			skillPartBreakMult = positiveMult(skill.partBreakMult, 1),
			skillStunMult = positiveMult(skill.stunMult, 1),
			specialDamagePct = finiteNonNeg(skill.specialDamagePct, 0),
			knockdownPct = finiteNonNeg(skill.knockdownPct, 0),
			overdriveDurationPct = finiteNonNeg(skill.overdriveDurationPct, 0),
			bossDamagePct = finiteNonNeg(skill.bossDamagePct, 0),
			focusMaxPerkActive = focusMax,
			skillHealBonusMult = 1 + healEffect,
			skillHealMaxPerkActive = healMax,
			energyGainMaxPerkActive = energyMax,
		},
		dodgeCooldownMult = dodgeCooldownMult,
		maxHp = hp,
		defense = finiteNonNeg(resolved.totalStats.defense, 0),
		defenseDmgMult = math.clamp(finiteOr(resolved.totalStats.defenseDmgMult, 1), 0, 1),
		stages = resolved.totalStats.stages,
	}
end

function EquipmentRuntimeAdapter.resolveIdleBonuses(userId: number): IdleSessionDomain.IdleBonusOptions
	local empty: IdleSessionDomain.IdleBonusOptions = {
		goldBonusMult = 1,
		offlineCapMult = 1,
		masteryBonusMult = 1,
	}
	local data = equipmentData
	if data == nil or type(userId) ~= "number" then
		return empty
	end
	local profile = IdleLoopAdapter.getProfile(userId)
	if profile == nil then
		return empty
	end
	local resolved =
		EquipmentSessionDomain.resolveCombatStats(profile, data, activeWeaponType(userId), masteryPct, statOptions)
	local goldEffect, goldMax = stageParts(resolved.totalStats.stages, "EnclosureGoldRate")
	local masteryEffect = stageParts(resolved.totalStats.stages, "DummyMasteryRate")
	return {
		goldBonusMult = 1 + goldEffect,
		offlineCapMult = if goldMax then 1.25 else 1,
		masteryBonusMult = 1 + masteryEffect,
		dummyExpBonusMult = 1 + masteryEffect,
	}
end

-- Prefab id for the weapon the player holds: the equipped weapon when it matches `weaponType`,
-- otherwise the first catalog entry of that type (the starter weapon the combat floor assumes).
function EquipmentRuntimeAdapter.getEquippedWeaponModelAssetId(
	userId: number,
	weaponType: CraftingRules.WeaponType
): string?
	local data = equipmentData
	if data == nil then
		return nil
	end
	local profile = IdleLoopAdapter.getProfile(userId)
	if profile ~= nil then
		local equipped = findWeapon(profile, profile.equippedWeaponUid)
		if equipped ~= nil and equipped.weaponType == weaponType then
			local entry = data.weaponsById[equipped.templateId]
			if entry ~= nil and entry.modelAssetId ~= "" then
				return entry.modelAssetId
			end
		end
	end
	for _, entry in data.weaponList do
		if entry.weaponType == weaponType and entry.modelAssetId ~= "" then
			return entry.modelAssetId
		end
	end
	return nil
end

function EquipmentRuntimeAdapter.grantMaterials(
	userId: number,
	drops: { EquipmentSessionDomain.MaterialDelta }
): boolean
	local profile = IdleLoopAdapter.getProfile(userId)
	if profile == nil or type(drops) ~= "table" then
		return false
	end
	local nextProfile = EquipmentSessionDomain.addMaterials(profile, drops)
	if not commitProfile(userId, nextProfile) then
		return false
	end
	EquipmentRuntimeAdapter.pushState(userId)
	return true
end

local function syncHunterProgressAttributes(
	player: Player,
	hunterLevel: number,
	hunterExp: number,
	hunterLevelsById: { [number]: HunterLevelRules.HunterLevelConfig }
)
	local level = 1
	if
		type(hunterLevel) == "number"
		and hunterLevel == hunterLevel
		and hunterLevel > -math.huge
		and hunterLevel < math.huge
	then
		level = math.max(1, math.floor(hunterLevel))
	end
	local exp = 0
	if type(hunterExp) == "number" and hunterExp == hunterExp and hunterExp > -math.huge and hunterExp < math.huge then
		exp = math.max(0, hunterExp)
	end
	player:SetAttribute("HunterLevel", level)
	player:SetAttribute("HunterExp", exp)
	local currentCfg = hunterLevelsById[level]
	local nextCfg = hunterLevelsById[level + 1]
	local required = 0
	if currentCfg ~= nil and nextCfg ~= nil and currentCfg.requiredExp > 0 then
		required = currentCfg.requiredExp
	end
	player:SetAttribute("HunterRequiredExp", required)
	player:SetAttribute("HunterExpRequired", required)
end

function EquipmentRuntimeAdapter.grantHunterExp(
	userId: number,
	amount: number,
	newlyUnlockedSlot: string?
): (boolean, number, number)
	local data = equipmentData
	local profile = IdleLoopAdapter.getProfile(userId)
	if data == nil or profile == nil then
		return false, 0, 0
	end
	if type(amount) ~= "number" or amount ~= amount or amount < 0 or amount >= math.huge then
		return false, profile.hunterLevel, profile.hunterExp
	end
	local oldLevel = profile.hunterLevel
	if amount == 0 then
		local idlePlayer = Players:GetPlayerByUserId(userId)
		if idlePlayer ~= nil then
			syncHunterProgressAttributes(idlePlayer, profile.hunterLevel, profile.hunterExp, data.hunterLevelsByLevel)
			if type(newlyUnlockedSlot) == "string" and newlyUnlockedSlot ~= "" then
				IdleLoopAdapter.fireHunterLevelUp(idlePlayer, {
					oldLevel = oldLevel,
					newLevel = oldLevel,
					skillPointsGained = 0,
					milestones = {},
					newlyUnlockedSlot = newlyUnlockedSlot,
				})
			end
		end
		return true, profile.hunterLevel, profile.hunterExp
	end
	local nextProfile, levelsGained, skillPointsGained = EquipmentSessionDomain.grantHunterExp(profile, data, amount)
	if not commitProfile(userId, nextProfile) then
		return false, profile.hunterLevel, profile.hunterExp
	end
	EquipmentRuntimeAdapter.pushState(userId)
	local grantedPlayer = Players:GetPlayerByUserId(userId)
	if grantedPlayer ~= nil then
		syncHunterProgressAttributes(
			grantedPlayer,
			nextProfile.hunterLevel,
			nextProfile.hunterExp,
			data.hunterLevelsByLevel
		)
		if levelsGained > 0 then
			applyHumanoidHealth(grantedPlayer, grantedPlayer.Character, false)
		end
		if levelsGained > 0 or (type(newlyUnlockedSlot) == "string" and newlyUnlockedSlot ~= "") then
			IdleLoopAdapter.fireHunterLevelUp(grantedPlayer, {
				oldLevel = oldLevel,
				newLevel = nextProfile.hunterLevel,
				skillPointsGained = skillPointsGained,
				milestones = HunterLevelRules.collectReachedMilestones(oldLevel, nextProfile.hunterLevel),
				newlyUnlockedSlot = newlyUnlockedSlot,
			})
		end
	end
	return true, nextProfile.hunterLevel, nextProfile.hunterExp
end

function EquipmentRuntimeAdapter.setHunterLevel(userId: number, level: number): (boolean, string, number?)
	local data = equipmentData
	local profile = IdleLoopAdapter.getProfile(userId)
	if data == nil or profile == nil then
		return false, "Failed", nil
	end
	local replaced, nextOrReason = EquipmentSessionDomain.setHunterLevel(profile, data, level)
	if not replaced or type(nextOrReason) ~= "table" then
		local reason = if type(nextOrReason) == "string" then nextOrReason else "Failed"
		return false, reason, nil
	end
	if not commitProfile(userId, nextOrReason) then
		return false, "Failed", nil
	end
	EquipmentRuntimeAdapter.pushState(userId)
	local player = Players:GetPlayerByUserId(userId)
	if player ~= nil then
		syncHunterProgressAttributes(player, nextOrReason.hunterLevel, nextOrReason.hunterExp, data.hunterLevelsByLevel)
		if nextOrReason.hunterLevel ~= profile.hunterLevel then
			applyHumanoidHealth(player, player.Character, false)
		end
	end
	return true, "HunterLevelSet", nextOrReason.hunterLevel
end

function EquipmentRuntimeAdapter.grantBossAccessory(
	userId: number,
	bossMonsterId: number
): (boolean, DataConfig.ProfileAccessory?)
	local data = equipmentData
	local profile = IdleLoopAdapter.getProfile(userId)
	if data == nil or profile == nil or readPositiveInt(bossMonsterId) == nil then
		return false, nil
	end
	local granted, nextOrReason, accessory =
		EquipmentSessionDomain.grantBossAccessoryDrop(profile, data, bossMonsterId, newUid("acc"), nextRoll)
	if not granted or type(nextOrReason) ~= "table" then
		return false, nil
	end
	if not commitProfile(userId, nextOrReason :: DataConfig.PlayerProfile) then
		return false, nil
	end
	EquipmentRuntimeAdapter.pushState(userId)
	return true, accessory
end

local function readDropNumber(constRows: { TableData.Row }, key: string): number?
	for _, row in constRows do
		if row.Key == key then
			local value = tonumber(row.Value)
			if value ~= nil and value == value and value >= 0 and value < math.huge then
				return value
			end
		end
	end
	return nil
end

local function loadDropTuning(constRows: { TableData.Row })
	local chance = readDropNumber(constRows, "FieldMobEquipDropChance")
	if chance ~= nil then
		dropTuning.fieldChance = chance
	end
	local bossCount = readDropNumber(constRows, "BossEquipDropCount")
	if bossCount ~= nil and bossCount >= 1 then
		dropTuning.bossCount = math.floor(bossCount)
	end
	local cap = readDropNumber(constRows, "EquipInventoryMaxTotal")
	if cap ~= nil and cap >= 1 then
		dropTuning.inventoryCap = math.floor(cap)
	end
end

local function loadDropTemplates(data: EquipmentTableLoader.LoadedEquipmentData)
	local weapons: { EquipmentDropRules.WeaponDropTemplate } = {}
	for _, entry in data.weaponList do
		table.insert(weapons, {
			id = entry.id,
			weaponType = entry.weaponType,
			tier = entry.tier,
			baseDamage = entry.baseDamage,
			nameKey = entry.nameKey,
			canDrop = entry.canDrop,
			isStarter = entry.isStarter,
			fixedBaseOverrides = entry.recipe.fixedBaseOverrides,
		})
	end
	local armors: { EquipmentDropRules.ArmorDropTemplate } = {}
	for _, entry in data.armorList do
		table.insert(armors, {
			id = entry.id,
			slot = entry.slot,
			setId = entry.setId,
			tier = entry.tier,
			bonusHP = entry.bonusHP,
			bonusDefense = entry.bonusDefense,
			bonusDamage = entry.bonusDamage,
			nameKey = entry.nameKey,
			fixedBaseOverrides = entry.recipe.fixedBaseOverrides,
		})
	end
	local accessories: { EquipmentDropRules.AccessoryDropTemplate } = {}
	for _, entry in data.accessoryTemplates do
		local catalog = data.accessoriesById[entry.id]
		table.insert(accessories, {
			id = entry.id,
			slot = entry.slot,
			tier = entry.tier,
			sourceBossId = entry.sourceBossId,
			dropWeight = entry.dropWeight,
			nameKey = if catalog ~= nil then catalog.nameKey else nil,
			baseAttackPower = entry.baseAttackPower,
			fixedBaseOverrides = entry.fixedBaseOverrides,
			isShopOnly = entry.isShopOnly,
		})
	end
	dropTuning.weapons = weapons
	dropTuning.armors = armors
	dropTuning.accessories = accessories
end

local function playerMagicFind(_userId: number, _profile: DataConfig.PlayerProfile): number
	return 0
end

local function toGranted(dropped: EquipmentDropRules.DroppedGear): GrantedGearDrop
	local uid = ""
	local weapon: DataConfig.ProfileWeapon? = nil
	local armor: DataConfig.ProfileArmor? = nil
	local accessory: DataConfig.ProfileAccessory? = nil
	if dropped.weapon ~= nil then
		uid = dropped.weapon.uid
		weapon = dropped.weapon :: DataConfig.ProfileWeapon
	elseif dropped.armor ~= nil then
		uid = dropped.armor.uid
		armor = dropped.armor :: DataConfig.ProfileArmor
	elseif dropped.accessory ~= nil then
		uid = dropped.accessory.uid
		accessory = dropped.accessory :: DataConfig.ProfileAccessory
	end
	return {
		category = dropped.category,
		templateId = dropped.templateId,
		nameKey = dropped.nameKey,
		gradeId = dropped.gradeId,
		uid = uid,
		weapon = weapon,
		armor = armor,
		accessory = accessory,
	}
end

local function fireInventoryFull(userId: number, grantedAny: boolean)
	local player = Players:GetPlayerByUserId(userId)
	local remote = stateEvent
	if player == nil or remote == nil or player.Parent == nil then
		return
	end
	remote:FireClient(player, {
		snapshot = buildSnapshot(userId),
		lastAction = "DiabloDrop",
		ok = grantedAny,
		reason = "EquipmentInventoryFull",
		inventoryFull = true,
	})
end

local function dropUid(category: EquipmentDropRules.DroppedGearCategory): string
	local prefix = if category == "Weapon" then "wpn" elseif category == "Armor" then "arm" else "acc"
	return newUid(prefix)
end

local function floorOrOne(value: number): number
	if type(value) ~= "number" or value ~= value or value < 1 or value >= math.huge then
		return 1
	end
	return math.floor(value)
end

local function applyRolledDrops(
	userId: number,
	profile: DataConfig.PlayerProfile,
	rolled: { EquipmentDropRules.DroppedGear },
	allowOverflow: boolean?
): ({ GrantedGearDrop }, boolean)
	local working = profile
	local granted: { GrantedGearDrop } = {}
	local inventoryFull = false
	for _, dropped in rolled do
		local accepted, nextOrReason =
			EquipmentSessionDomain.grantDroppedEquipment(working, dropped, dropTuning.inventoryCap, allowOverflow)
		if accepted and type(nextOrReason) == "table" then
			working = nextOrReason :: DataConfig.PlayerProfile
			table.insert(granted, toGranted(dropped))
		elseif nextOrReason == "EquipmentInventoryFull" then
			inventoryFull = true
		end
	end
	if #granted > 0 then
		if not commitProfile(userId, working) then
			return {}, false
		end
		EquipmentRuntimeAdapter.pushState(userId)
	end
	if inventoryFull then
		fireInventoryFull(userId, #granted > 0)
	end
	return granted, inventoryFull
end

local function rollGear(
	userId: number,
	profile: DataConfig.PlayerProfile,
	source: EquipmentDropRules.DropSource,
	floorNumber: number,
	bossId: number?,
	count: number,
	guaranteed: boolean?
): { EquipmentDropRules.DroppedGear }
	local data = equipmentData
	if data == nil then
		return {}
	end
	local floor = floorOrOne(floorNumber)
	local highestCleared = if type(profile.highestClearedFloor) == "number" then profile.highestClearedFloor else 0
	local configs = if next(floorUnlockConfigs) ~= nil
		then floorUnlockConfigs
		else EquipmentSlotUnlockRules.defaultFloorConfigs()
	local unlockedSlots = EquipmentSlotUnlockRules.getUnlockedSlots(highestCleared, configs)
	return EquipmentDropRules.rollDrops({
		source = source,
		floor = floor,
		bossId = bossId,
		magicFindBonus = playerMagicFind(userId, profile),
		baseDropChance = if source == "FieldMob" then dropTuning.fieldChance else 1,
		guaranteed = if guaranteed == true then true else nil,
		weaponTemplates = dropTuning.weapons,
		armorTemplates = dropTuning.armors,
		accessoryTemplates = dropTuning.accessories,
		gradeStatMultById = data.gradeStatMultById,
		hunterLevel = profile.hunterLevel,
		floorMaxItemLv = floorMaxItemLvByFloor[floor],
		unlockedSlots = unlockedSlots,
	}, count, dropUid, nextRoll)
end

function EquipmentRuntimeAdapter.tryGrantFieldDrops(
	userId: number,
	floorNumber: number,
	killCount: number
): ({ GrantedGearDrop }, boolean)
	local profile = IdleLoopAdapter.getProfile(userId)
	if equipmentData == nil or profile == nil or type(killCount) ~= "number" then
		return {}, false
	end
	local kills = math.floor(killCount)
	if kills ~= kills or kills < 1 or kills >= math.huge then
		return {}, false
	end
	if kills > 64 then
		kills = 64
	end
	return applyRolledDrops(
		userId,
		profile,
		rollGear(userId, profile, "FieldMob", floorNumber, nil, kills, false),
		false
	)
end

function EquipmentRuntimeAdapter.grantEliteDrops(
	userId: number,
	floorNumber: number,
	dropCount: number
): ({ GrantedGearDrop }, boolean)
	local profile = IdleLoopAdapter.getProfile(userId)
	if equipmentData == nil or profile == nil or type(dropCount) ~= "number" then
		return {}, false
	end
	local drops = math.floor(dropCount)
	if drops ~= drops or drops < 1 or drops >= math.huge then
		return {}, false
	end
	if drops > 64 then
		drops = 64
	end
	return applyRolledDrops(userId, profile, rollGear(userId, profile, "FieldMob", floorNumber, nil, drops, true), true)
end

function EquipmentRuntimeAdapter.grantBossDrops(
	userId: number,
	floorNumber: number,
	bossMonsterId: number,
	dropRollMult: number?
): ({ GrantedGearDrop }, boolean)
	local profile = IdleLoopAdapter.getProfile(userId)
	local bossId = readPositiveInt(bossMonsterId)
	if equipmentData == nil or profile == nil or bossId == nil then
		return {}, false
	end
	local count = dropTuning.bossCount
	if count < 1 then
		count = 2
	end
	local mult = 1
	if
		type(dropRollMult) == "number"
		and dropRollMult == dropRollMult
		and dropRollMult >= 1
		and dropRollMult < math.huge
	then
		mult = math.floor(dropRollMult)
	end
	return applyRolledDrops(userId, profile, rollGear(userId, profile, "Boss", floorNumber, bossId, count * mult), true)
end

local function fail(player: Player, action: string, reason: string)
	fireResult(player, action, false, reason, nil, nil)
end

local function onCraftWeapon(player: Player, _body: { [string]: any })
	fail(player, "CraftWeapon", "CraftDisabledPendingEnhance")
end

local function onCraftArmor(player: Player, _body: { [string]: any })
	fail(player, "CraftArmor", "CraftDisabledPendingEnhance")
end

local function onEquipWeapon(player: Player, body: { [string]: any })
	local uidOk, weaponUid = readOptionalUid(body.weaponUid)
	if not uidOk then
		fail(player, "EquipWeapon", "InvalidUid")
		return
	end
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		fail(player, "EquipWeapon", "NoSession")
		return
	end
	local equippedOk, nextOrReason = EquipmentSessionDomain.equipWeapon(profile, weaponUid)
	if not equippedOk or type(nextOrReason) ~= "table" then
		local reason = if type(nextOrReason) == "string" then nextOrReason else "EquipFailed"
		fail(player, "EquipWeapon", reason)
		return
	end
	local nextProfile = nextOrReason :: DataConfig.PlayerProfile
	if not commitProfile(player.UserId, nextProfile) then
		fail(player, "EquipWeapon", "InvalidProfile")
		return
	end
	if type(nextProfile.equippedWeaponUid) == "string" then
		local equipped = findWeapon(nextProfile, nextProfile.equippedWeaponUid)
		if equipped ~= nil then
			IdleLoopAdapter.setActiveWeapon(player.UserId, equipped.weaponType)
		end
	end
	fireResult(player, "EquipWeapon", true, nil, nil, nil)
end

local function onEquipArmor(player: Player, body: { [string]: any })
	if type(body.slot) ~= "string" or not EquipmentStatsRules.isValidArmorSlot(body.slot) then
		fail(player, "EquipArmor", "InvalidSlot")
		return
	end
	local uidOk, armorUid = readOptionalUid(body.armorUid)
	if not uidOk then
		fail(player, "EquipArmor", "InvalidUid")
		return
	end
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		fail(player, "EquipArmor", "NoSession")
		return
	end
	local equippedOk, nextOrReason =
		EquipmentSessionDomain.equipArmor(profile, body.slot :: CraftingRules.ArmorSlot, armorUid)
	if not equippedOk or type(nextOrReason) ~= "table" then
		local reason = if type(nextOrReason) == "string" then nextOrReason else "EquipFailed"
		fail(player, "EquipArmor", reason)
		return
	end
	if not commitProfile(player.UserId, nextOrReason :: DataConfig.PlayerProfile) then
		fail(player, "EquipArmor", "InvalidProfile")
		return
	end
	applyHumanoidHealth(player, player.Character, false)
	fireResult(player, "EquipArmor", true, nil, nil, nil)
end

local function onEquipAccessory(player: Player, body: { [string]: any })
	if type(body.equipSlot) ~= "string" or not EquipmentStatsRules.isValidAccessoryEquipSlot(body.equipSlot) then
		fail(player, "EquipAccessory", "InvalidSlot")
		return
	end
	local uidOk, accessoryUid = readOptionalUid(body.accessoryUid)
	if not uidOk then
		fail(player, "EquipAccessory", "InvalidUid")
		return
	end
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		fail(player, "EquipAccessory", "NoSession")
		return
	end
	local equippedOk, nextOrReason = EquipmentSessionDomain.equipAccessory(
		profile,
		body.equipSlot :: EquipmentStatsRules.AccessoryEquipSlot,
		accessoryUid
	)
	if not equippedOk or type(nextOrReason) ~= "table" then
		local reason = if type(nextOrReason) == "string" then nextOrReason else "EquipFailed"
		fail(player, "EquipAccessory", reason)
		return
	end
	if not commitProfile(player.UserId, nextOrReason :: DataConfig.PlayerProfile) then
		fail(player, "EquipAccessory", "InvalidProfile")
		return
	end
	applyHumanoidHealth(player, player.Character, false)
	fireResult(player, "EquipAccessory", true, nil, nil, nil)
end

local function onUpgradeSkill(player: Player, body: { [string]: any })
	if isInDungeon(player.UserId) then
		fail(player, "UpgradeSkillNode", "InDungeon")
		return
	end
	local data = equipmentData
	local nodeId = readPositiveInt(body.nodeId)
	if data == nil or nodeId == nil then
		fail(player, "UpgradeSkillNode", "InvalidId")
		return
	end
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		fail(player, "UpgradeSkillNode", "NoSession")
		return
	end
	local upgradedOk, nextOrReason = EquipmentSessionDomain.upgradeSkillNode(profile, data, nodeId)
	if not upgradedOk or type(nextOrReason) ~= "table" then
		local reason = if type(nextOrReason) == "string" then nextOrReason else "UpgradeFailed"
		fail(player, "UpgradeSkillNode", reason)
		return
	end
	if not commitProfile(player.UserId, nextOrReason :: DataConfig.PlayerProfile) then
		fail(player, "UpgradeSkillNode", "InvalidProfile")
		return
	end
	applyHumanoidHealth(player, player.Character, false)
	fireResult(player, "UpgradeSkillNode", true, nil, nil, nil)
end

local function onApplySkillTree(player: Player, body: { [string]: any })
	if isInDungeon(player.UserId) then
		fail(player, "ApplySkillTree", "InDungeon")
		return
	end
	local data = equipmentData
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if data == nil or profile == nil then
		fail(player, "ApplySkillTree", "NoSession")
		return
	end
	local parsed = readSkillRankMap(body.ranks)
	if parsed == nil then
		fail(player, "ApplySkillTree", "InvalidRank")
		return
	end
	local appliedOk, nextOrReason = EquipmentSessionDomain.applySkillTree(profile, data, parsed)
	if not appliedOk or type(nextOrReason) ~= "table" then
		local reason = if type(nextOrReason) == "string" then nextOrReason else "InvalidPayload"
		fail(player, "ApplySkillTree", reason)
		return
	end
	if not commitProfile(player.UserId, nextOrReason :: DataConfig.PlayerProfile) then
		fail(player, "ApplySkillTree", "InvalidProfile")
		return
	end
	applyHumanoidHealth(player, player.Character, false)
	fireResult(player, "ApplySkillTree", true, nil, nil, nil)
end

local function onResetSkillTree(player: Player)
	if isInDungeon(player.UserId) then
		fail(player, "ResetSkillTree", "InDungeon")
		return
	end
	local data = equipmentData
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if data == nil or profile == nil then
		fail(player, "ResetSkillTree", "NoSession")
		return
	end
	local resetOk, nextOrReason, refunded = EquipmentSessionDomain.resetSkillTree(profile, data)
	if not resetOk or type(nextOrReason) ~= "table" then
		local reason = if type(nextOrReason) == "string" then nextOrReason else "ResetFailed"
		fail(player, "ResetSkillTree", reason)
		return
	end
	if not commitProfile(player.UserId, nextOrReason :: DataConfig.PlayerProfile) then
		fail(player, "ResetSkillTree", "InvalidProfile")
		return
	end
	applyHumanoidHealth(player, player.Character, false)
	local refund = if type(refunded) == "number" then refunded else 0
	fireResult(player, "ResetSkillTree", true, nil, nil, nil, nil, { refundedSkillPoints = refund })
end

local function onGearAction(player: Player, action: string, body: { [string]: any })
	local category = body.category
	if category ~= "Weapon" and category ~= "Armor" and category ~= "Accessory" then
		fail(player, action, "InvalidCategory")
		return
	end
	local userId = player.UserId
	local profile = IdleLoopAdapter.getProfile(userId)
	local data = equipmentData
	local config = dismantleConfig
	if profile == nil or data == nil or config == nil then
		fail(player, action, "NoSession")
		return
	end

	local ok: boolean
	local nextOrReason: DataConfig.PlayerProfile | string
	local result: EquipmentSessionDomain.GearDismantleResult? = nil
	if action == "SetGearLocked" then
		local valid, uid = readOptionalUid(body.uid)
		local locked = body.locked
		if not valid or uid == nil then
			fail(player, action, "InvalidUid")
			return
		elseif type(locked) ~= "boolean" then
			fail(player, action, "InvalidLocked")
			return
		end
		ok, nextOrReason = EquipmentSessionDomain.setGearLocked(profile, category, uid, locked)
	elseif action == "DismantleGear" then
		local uids = readGearUids(body.uids)
		if uids == nil then
			fail(player, action, "InvalidUids")
			return
		end
		ok, nextOrReason, result =
			EquipmentSessionDomain.dismantleGear(profile, data, category, uids, config, floorByBossId)
	else
		local maxGradeId = readPositiveInt(body.maxGradeId)
		if maxGradeId == nil or maxGradeId > 5 then
			fail(player, action, "InvalidMaxGrade")
			return
		end
		ok, nextOrReason, result =
			EquipmentSessionDomain.dismantleGearByMaxGrade(profile, data, category, maxGradeId, config, floorByBossId)
	end

	if not ok or type(nextOrReason) ~= "table" then
		fail(player, action, if type(nextOrReason) == "string" then nextOrReason else "GearActionFailed")
	elseif not commitProfile(userId, nextOrReason) then
		fail(player, action, "InvalidProfile")
	else
		fireResult(player, action, true, nil, nil, nil, result)
	end
end

local function refreshEquippedPresentation(player: Player)
	local character = player.Character
	if character == nil then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil then
		applyHumanoidWalkSpeed(player, humanoid)
	end
	-- Drop the cached 3D weapon so the combat visual scan rebuilds it from the new template.
	local held = character:FindFirstChild("EquippedWeapon")
	if held ~= nil then
		held:Destroy()
	end
end

local function onAutoEquipBest(player: Player)
	local data = equipmentData
	if data == nil then
		fail(player, "AutoEquipBest", "NoSession")
		return
	end
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		fail(player, "AutoEquipBest", "NoSession")
		return
	end
	local equippedOk, nextOrReason = EquipmentSessionDomain.autoEquipBest(profile, data, statOptions)
	if not equippedOk or type(nextOrReason) ~= "table" then
		local reason = if type(nextOrReason) == "string" then nextOrReason else "EquipFailed"
		fail(player, "AutoEquipBest", reason)
		return
	end
	local nextProfile = nextOrReason :: DataConfig.PlayerProfile
	if not commitProfile(player.UserId, nextProfile) then
		fail(player, "AutoEquipBest", "InvalidProfile")
		return
	end
	if type(nextProfile.equippedWeaponUid) == "string" then
		local equipped = findWeapon(nextProfile, nextProfile.equippedWeaponUid)
		if equipped ~= nil then
			IdleLoopAdapter.setActiveWeapon(player.UserId, equipped.weaponType)
		end
	end
	applyHumanoidHealth(player, player.Character, false)
	refreshEquippedPresentation(player)
	fireResult(player, "AutoEquipBest", true, nil, nil, nil)
end

local function onEquipmentAction(player: Player, action: unknown, payload: unknown)
	if player.Parent == nil or type(action) ~= "string" or requestGate == nil then
		return
	end
	if requestGate:check(player.UserId, action) ~= true then
		return
	end
	local body = readPayload(payload)
	if body == nil then
		fail(player, action, "BadPayload")
		return
	end
	if action == "RequestSync" then
		local loaded = equipmentData
		local profile = IdleLoopAdapter.getProfile(player.UserId)
		if loaded ~= nil and profile ~= nil then
			local reconciled, changed = EquipmentSessionDomain.reconcileSkillState(profile, loaded)
			if changed then
				commitProfile(player.UserId, reconciled)
			end
		end
		fireResult(player, action, true, nil, nil, nil)
	elseif action == "CraftWeapon" then
		onCraftWeapon(player, body)
	elseif action == "CraftArmor" then
		onCraftArmor(player, body)
	elseif action == "EquipWeapon" then
		onEquipWeapon(player, body)
	elseif action == "EquipArmor" then
		onEquipArmor(player, body)
	elseif action == "EquipAccessory" then
		onEquipAccessory(player, body)
	elseif action == "AutoEquipBest" then
		onAutoEquipBest(player)
	elseif action == "UpgradeSkillNode" then
		onUpgradeSkill(player, body)
	elseif action == "ApplySkillTree" then
		onApplySkillTree(player, body)
	elseif action == "ResetSkillTree" then
		onResetSkillTree(player)
	elseif action == "SetGearLocked" or action == "DismantleGear" or action == "DismantleGearByGrade" then
		onGearAction(player, action, body)
	end
end

local function watchPlayer(player: Player)
	if characterConnections[player.UserId] ~= nil then
		return
	end
	characterConnections[player.UserId] = player.CharacterAdded:Connect(function(character)
		task.defer(function()
			if player.Parent == nil or character.Parent == nil then
				return
			end
			applyHumanoidHealth(player, character, true)
		end)
	end)
	local character = player.Character
	if character ~= nil then
		applyHumanoidHealth(player, character, false)
	end
end

local function forgetPlayer(player: Player)
	local userId = player.UserId
	local connection = characterConnections[userId]
	if connection ~= nil then
		connection:Disconnect()
		characterConnections[userId] = nil
	end
	if requestGate ~= nil then
		requestGate:forget(userId)
	end
end

function EquipmentRuntimeAdapter.init()
	if started then
		return
	end
	started = true
	local constRows = TableData.rows("ConstDataSheet")
	masteryPct = readMasteryPct(constRows)
	statOptions = readStatOptions(constRows)
	loadDropTuning(constRows)
	local data = EquipmentTableLoader.build({
		weapons = TableData.rows("WeaponItemDataSheet"),
		armorParts = TableData.rows("ArmorPartDataSheet"),
		armorSets = TableData.rows("ArmorSetDataSheet"),
		accessories = TableData.rows("AccessoryDataSheet"),
		skillTree = TableData.rows("SkillTreeDataSheet"),
		grades = TableData.rows("GradeDataSheet"),
		hunterLevels = TableData.rows("HunterLevelDataSheet"),
		items = TableData.rows("ItemDataSheet"),
	})
	equipmentData = data
	loadDropTemplates(data)
	dismantleConfig = EquipmentSessionDomain.buildDismantleConfig(data, constRows)
	for _, row in TableData.rows("DungeonDataSheet") do
		local bossId = readPositiveInt(tonumber(row.BossMonsterId))
		local floor = readPositiveInt(tonumber(row.Floor))
		if bossId ~= nil and floor ~= nil then
			floorByBossId[bossId] = math.min(floor, floorByBossId[bossId] or floor)
		end
		if floor ~= nil then
			local maxLv = readPositiveInt(tonumber(row.FloorMaxItemLv))
			if maxLv ~= nil then
				floorMaxItemLvByFloor[floor] = math.clamp(maxLv, 1, 99)
			end
			floorUnlockConfigs[floor] = {
				unlockEquipSlot = if type(row.UnlockEquipSlot) == "string" then row.UnlockEquipSlot else "",
			}
		end
	end
	actionEvent, stateEvent = ensureRemotes()
	requestGate = RequestGate.new({
		Actions = {
			RequestSync = 0.25,
			CraftWeapon = 0.35,
			CraftArmor = 0.35,
			EquipWeapon = 0.2,
			EquipArmor = 0.2,
			EquipAccessory = 0.2,
			AutoEquipBest = 0.35,
			UpgradeSkillNode = 0.25,
			ApplySkillTree = 0.25,
			ResetSkillTree = 0.35,
			SetGearLocked = 0.15,
			DismantleGear = 0.25,
			DismantleGearByGrade = 0.35,
		},
		Capacity = 12,
		RefillPerSecond = 6,
		MaxActionLength = 32,
		Clock = os.clock,
	})
	actionConnection = actionEvent.OnServerEvent:Connect(onEquipmentAction)
	sessionReadyDisconnect = IdleLoopAdapter.onSessionReady(function(player: Player)
		applyHumanoidHealth(player, player.Character, false)
		local loaded = equipmentData
		local profile = IdleLoopAdapter.getProfile(player.UserId)
		if loaded ~= nil and profile ~= nil then
			local ensured = DataConfig.ensureStarterWeapon(profile)
			if ensured ~= profile and commitProfile(player.UserId, ensured) then
				profile = ensured
			end
			local reconciled, changed = EquipmentSessionDomain.reconcileSkillState(profile, loaded)
			if changed and commitProfile(player.UserId, reconciled) then
				profile = reconciled
			end
			syncHunterProgressAttributes(player, profile.hunterLevel, profile.hunterExp, loaded.hunterLevelsByLevel)
		end
		EquipmentRuntimeAdapter.pushState(player.UserId)
	end)
	addedConnection = Players.PlayerAdded:Connect(watchPlayer)
	removingConnection = Players.PlayerRemoving:Connect(forgetPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	game:BindToClose(function()
		if actionConnection ~= nil then
			actionConnection:Disconnect()
			actionConnection = nil
		end
		if addedConnection ~= nil then
			addedConnection:Disconnect()
			addedConnection = nil
		end
		if removingConnection ~= nil then
			removingConnection:Disconnect()
			removingConnection = nil
		end
		if sessionReadyDisconnect ~= nil then
			sessionReadyDisconnect()
			sessionReadyDisconnect = nil
		end
		for userId, connection in characterConnections do
			connection:Disconnect()
			characterConnections[userId] = nil
		end
	end)
end

return EquipmentRuntimeAdapter
