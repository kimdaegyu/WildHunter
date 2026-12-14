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
local CombatSessionDomain = require(script.Parent.Parent.Domain.CombatSessionDomain)
local EquipmentSessionDomain = require(script.Parent.Parent.Domain.EquipmentSessionDomain)
local RequestGate = require(script.Parent.Parent.Domain.RequestGate)
local IdleLoopAdapter = require(script.Parent.IdleLoopAdapter)

local EquipmentRuntimeAdapter = {}

export type PlayerCombatContext = {
	equipmentStats: CombatSessionDomain.CombatEquipmentStats,
	dodgeCooldownMult: number,
	maxHp: number,
}

local ACCESSORY_EQUIP_SLOTS: { [string]: boolean } = {
	RingL = true,
	RingR = true,
	EarringL = true,
	EarringR = true,
	Necklace = true,
}

local started = false
local masteryPct = 1
local equipmentData: EquipmentTableLoader.LoadedEquipmentData? = nil
local dismantleConfig: DismantleRules.EquipDismantleConfig? = nil
local floorByBossId: { [number]: number } = {}
local requestGate: RequestGate.RequestGate<number>? = nil
local actionEvent: RemoteEvent? = nil
local stateEvent: RemoteEvent? = nil
local actionConnection: RBXScriptConnection? = nil
local addedConnection: RBXScriptConnection? = nil
local removingConnection: RBXScriptConnection? = nil
local sessionReadyDisconnect: (() -> ())? = nil
local characterConnections: { [number]: RBXScriptConnection } = {}
local rng = Random.new()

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

local function readPositiveInt(value: unknown): number?
	if type(value) ~= "number" or value ~= value or value < 1 or value >= math.huge or value ~= math.floor(value) then
		return nil
	end
	return value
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
	return EquipmentSessionDomain.buildSnapshot(profile, data, activeWeaponType(userId), masteryPct)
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
	local resolved =
		EquipmentSessionDomain.resolveCombatStats(profile, data, activeWeaponType(player.UserId), masteryPct)
	local hp = finiteOr(resolved.totalStats.hp, 0)
	if hp < 0 then
		hp = 0
	end
	writeHealth(humanoid, math.max(100, hp), freshSpawn)
end

local function fireResult(
	player: Player,
	action: string,
	ok: boolean,
	reason: string?,
	craftedWeapon: DataConfig.ProfileWeapon?,
	craftedArmor: DataConfig.ProfileArmor?,
	dismantleResult: EquipmentSessionDomain.GearDismantleResult?
)
	local remote = stateEvent
	if remote == nil or player.Parent == nil then
		return
	end
	local payload: { [string]: any } = {
		snapshot = buildSnapshot(player.UserId),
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
	remote:FireClient(player, payload)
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
	local resolved = EquipmentSessionDomain.resolveCombatStats(resolvedProfile, data, activeWeapon, masteryPct)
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
	return {
		equipmentStats = {
			totalDamage = finiteNonNeg(resolved.totalStats.damage, 0),
			criRate = math.clamp(finiteOr(resolved.totalStats.criRate, 0), 0, 1),
			critDamageAdd = finiteNonNeg(resolved.totalStats.critDamageAdd, 0),
			stunMult = finiteNonNeg(resolved.totalStats.stunMult, 1),
			partBreakMult = finiteNonNeg(resolved.totalStats.partBreakMult, 1),
			gaugeGainMult = finiteNonNeg(resolved.skillModifiers.gaugeGainMult, 1),
			useStarterWeaponFloor = useStarterWeaponFloor,
		},
		dodgeCooldownMult = dodgeCooldownMult,
		maxHp = hp,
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

function EquipmentRuntimeAdapter.grantHunterExp(userId: number, amount: number): (boolean, number, number)
	local data = equipmentData
	local profile = IdleLoopAdapter.getProfile(userId)
	if data == nil or profile == nil then
		return false, 0, 0
	end
	if type(amount) ~= "number" or amount ~= amount or amount < 0 or amount >= math.huge then
		return false, profile.hunterLevel, profile.hunterExp
	end
	if amount == 0 then
		return true, profile.hunterLevel, profile.hunterExp
	end
	local nextProfile, levelsGained = EquipmentSessionDomain.grantHunterExp(profile, data, amount)
	if not commitProfile(userId, nextProfile) then
		return false, profile.hunterLevel, profile.hunterExp
	end
	EquipmentRuntimeAdapter.pushState(userId)
	if levelsGained > 0 then
		local player = Players:GetPlayerByUserId(userId)
		if player ~= nil then
			applyHumanoidHealth(player, player.Character, false)
		end
	end
	return true, nextProfile.hunterLevel, nextProfile.hunterExp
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

local function fail(player: Player, action: string, reason: string)
	fireResult(player, action, false, reason, nil, nil)
end

local function onCraftWeapon(player: Player, body: { [string]: any })
	local data = equipmentData
	local templateId = readPositiveInt(body.templateId)
	if data == nil or templateId == nil then
		fail(player, "CraftWeapon", "InvalidId")
		return
	end
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		fail(player, "CraftWeapon", "NoSession")
		return
	end
	local craftedOk, nextOrReason, crafted =
		EquipmentSessionDomain.craftWeapon(profile, data, templateId, newUid("wpn"), nextRoll)
	if not craftedOk or type(nextOrReason) ~= "table" then
		local reason = if type(nextOrReason) == "string" then nextOrReason else "CraftFailed"
		fail(player, "CraftWeapon", reason)
		return
	end
	if not commitProfile(player.UserId, nextOrReason :: DataConfig.PlayerProfile) then
		fail(player, "CraftWeapon", "InvalidProfile")
		return
	end
	fireResult(player, "CraftWeapon", true, nil, crafted, nil)
end

local function onCraftArmor(player: Player, body: { [string]: any })
	local data = equipmentData
	local templateId = readPositiveInt(body.templateId)
	if data == nil or templateId == nil then
		fail(player, "CraftArmor", "InvalidId")
		return
	end
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		fail(player, "CraftArmor", "NoSession")
		return
	end
	local craftedOk, nextOrReason, crafted =
		EquipmentSessionDomain.craftArmor(profile, data, templateId, newUid("arm"), nextRoll)
	if not craftedOk or type(nextOrReason) ~= "table" then
		local reason = if type(nextOrReason) == "string" then nextOrReason else "CraftFailed"
		fail(player, "CraftArmor", reason)
		return
	end
	if not commitProfile(player.UserId, nextOrReason :: DataConfig.PlayerProfile) then
		fail(player, "CraftArmor", "InvalidProfile")
		return
	end
	fireResult(player, "CraftArmor", true, nil, nil, crafted)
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
	if type(body.equipSlot) ~= "string" or ACCESSORY_EQUIP_SLOTS[body.equipSlot] ~= true then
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
	elseif action == "UpgradeSkillNode" then
		onUpgradeSkill(player, body)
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
	local data = EquipmentTableLoader.build({
		weapons = TableData.rows("WeaponDataSheet"),
		armorParts = TableData.rows("ArmorPartDataSheet"),
		armorSets = TableData.rows("ArmorSetDataSheet"),
		accessories = TableData.rows("AccessoryDataSheet"),
		skillTree = TableData.rows("SkillTreeDataSheet"),
		grades = TableData.rows("GradeDataSheet"),
		hunterLevels = TableData.rows("HunterLevelDataSheet"),
		items = TableData.rows("ItemDataSheet"),
	})
	equipmentData = data
	dismantleConfig = EquipmentSessionDomain.buildDismantleConfig(data, constRows)
	for _, row in TableData.rows("DungeonDataSheet") do
		local bossId = readPositiveInt(tonumber(row.BossMonsterId))
		local floor = readPositiveInt(tonumber(row.Floor))
		if bossId ~= nil and floor ~= nil then
			floorByBossId[bossId] = math.min(floor, floorByBossId[bossId] or floor)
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
			UpgradeSkillNode = 0.25,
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
