--!strict
-- Left-middle equipment rail and the Gear / Craft / Skill Tree modal.
-- Every player-facing string comes from LocalizationKeys. Visuals use Style 1 UITheme.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local InputMode = require(ReplicatedStorage.Core.InputMode)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local TableData = require(ReplicatedStorage.Core.TableData)
local EquipmentTableLoader = require(ReplicatedStorage.Shared.Config.EquipmentTableLoader)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local BigNumberRules = require(ReplicatedStorage.Shared.Rules.BigNumberRules)
local CraftingRules = require(ReplicatedStorage.Shared.Rules.CraftingRules)
local EquipmentUiRules = require(ReplicatedStorage.Shared.Rules.EquipmentUiRules)
local MonetizationRules = require(ReplicatedStorage.Shared.Rules.MonetizationRules)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local SkillTreeUiRules = require(ReplicatedStorage.Shared.Rules.SkillTreeUiRules)
local UITheme = require(script.Parent.UI.UITheme)
local UiMotion = require(script.Parent.UI.UiMotion)
local SkillTreeView = require(script.Parent.UI.SkillTreeView)
local GradeCard = require(script.Parent.UI.Components.GradeCard)
local PopButton = require(script.Parent.UI.Components.PopButton)
local SoundManager = require(script.Parent.Systems.SoundManager)
local UiAssetPreloader = require(ReplicatedStorage.Core.UiAssetPreloader)

local TOAST_SECONDS = 2.5
local FULL_SAFE_ATTR = "FullSafeModalOpen"
local FULL_SAFE_OWNER_ATTR = "FullSafeModalOwner"
local FULL_SAFE_OWNER = "Equipment"
local ARMOR_SLOTS = { "Head", "Shoulder", "Torso", "Bracers", "Hands", "Belt", "Legs", "Feet" }
local ACCESSORY_EQUIP_SLOTS = { "Necklace", "Earring", "RingL", "RingR", "Charm" }
local MATERIAL_IDS = { 101, 102, 105 }

local SLOT_KEYS: { [string]: string } = {
	Head = LocalizationKeys.Slot_Head,
	Torso = LocalizationKeys.Slot_Torso,
	Shoulder = LocalizationKeys.Slot_Shoulder,
	Hands = LocalizationKeys.Slot_Hands,
	Bracers = LocalizationKeys.Slot_Bracers,
	Belt = LocalizationKeys.Slot_Belt,
	Legs = LocalizationKeys.Slot_Legs,
	Feet = LocalizationKeys.Slot_Feet,
	RingL = LocalizationKeys.Slot_RingL,
	RingR = LocalizationKeys.Slot_RingR,
	Earring = LocalizationKeys.Slot_Earring,
	Charm = LocalizationKeys.Slot_Charm,
	Necklace = LocalizationKeys.Slot_Necklace,
}

local STAT_NAME_KEYS: { [string]: string } = {
	AttackPower = LocalizationKeys.Stat_AttackPower,
	CritRate = LocalizationKeys.Stat_CritRate,
	MaxHP = LocalizationKeys.Stat_MaxHP,
	Defense = LocalizationKeys.Stat_Defense,
	Focus = LocalizationKeys.Stat_Focus,
	MoveSpeed = LocalizationKeys.Stat_MoveSpeed,
	EvadeDistance = LocalizationKeys.Stat_EvadeDistance,
	EnergyGain = LocalizationKeys.Stat_EnergyGain,
	SkillHealBonus = LocalizationKeys.Stat_SkillHealBonus,
	EnclosureGoldRate = LocalizationKeys.Stat_EnclosureGoldRate,
	DummyMasteryRate = LocalizationKeys.Stat_DummyMasteryRate,
	MythicDropDouble = LocalizationKeys.Stat_MythicDropDouble,
}

type TabId = "Gear" | "Craft" | "Skills"
type GearCategory = "Weapon" | "Armor" | "Accessory"
type GearFilter = "All" | GearCategory
type CenterView = "Inspector" | "AllStats"

type AffixView = {
	statKey: string,
	value: number,
	isFixed: boolean,
}

type OwnedWeapon = {
	uid: string,
	templateId: number,
	gradeId: number,
	itemLevel: number?,
	affixes: { AffixView },
	locked: boolean,
}

type OwnedArmor = {
	uid: string,
	templateId: number,
	slot: string,
	gradeId: number,
	itemLevel: number?,
	affixes: { AffixView },
	locked: boolean,
}

type OwnedAccessory = {
	uid: string,
	templateId: number,
	slot: string,
	gradeId: number,
	itemLevel: number?,
	damage: number,
	hp: number,
	criRate: number,
	affixes: { AffixView },
	locked: boolean,
}

type StageView = {
	totalPoints: number,
	maxLevel: number,
	effectiveLevel: number,
	excessPoints: number,
	effectValue: number,
	maxPerkActive: boolean,
}

type TotalView = {
	damage: number,
	hp: number,
	criRate: number,
	activeSets: { [number]: number },
	defense: number,
	defenseDmgMult: number,
	stages: { [string]: StageView },
}

type InspectItem = {
	category: GearCategory,
	uid: string,
	templateId: number,
	gradeId: number,
	itemLevel: number?,
	slot: string,
	locked: boolean,
	affixes: { AffixView },
	legacyText: string,
	title: string,
}

type Snapshot = {
	hunterLevel: number,
	highestClearedFloor: number,
	skillPoints: number,
	gold: number,
	materials: { [string]: number },
	skillRanks: { [string]: number },
	weapons: { OwnedWeapon },
	armors: { OwnedArmor },
	accessories: { OwnedAccessory },
	equippedWeaponUid: string?,
	equippedArmor: { [string]: string },
	equippedAccessories: { [string]: string },
	totalStats: TotalView,
}

type CraftedView = {
	templateId: number,
	gradeId: number,
}

type DismantleView = {
	dismantledUids: { string },
	goldGained: number,
}

type SyncView = {
	snapshot: Snapshot,
	lastAction: string,
	ok: boolean,
	reason: string?,
	crafted: CraftedView?,
	dismantleResult: DismantleView?,
	inventoryFull: boolean,
	refundedSkillPoints: number?,
}

type TextArgs = { [string]: string | number }

local player = Players.LocalPlayer
if player == nil then
	return
end

Localization.preloadAsync()

local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
if remotes == nil then
	warn("[EquipmentHud] Remotes folder missing")
	return
end
local actionInstance = remotes:WaitForChild(RemoteNames.EquipmentAction, 30)
local stateInstance = remotes:WaitForChild(RemoteNames.EquipmentStateSync, 30)
if
	actionInstance == nil
	or not actionInstance:IsA("RemoteEvent")
	or stateInstance == nil
	or not stateInstance:IsA("RemoteEvent")
then
	warn("[EquipmentHud] Equipment remotes missing")
	return
end
local actionRemote = actionInstance
local stateRemote = stateInstance
local monetizationActionRemote: RemoteEvent? = nil
local monetizationStateRemote: RemoteEvent? = nil
do
	local mAct = remotes:FindFirstChild(RemoteNames.MonetizationAction)
		or remotes:WaitForChild(RemoteNames.MonetizationAction, 5)
	if mAct ~= nil and mAct:IsA("RemoteEvent") then
		monetizationActionRemote = mAct
	end
	local mState = remotes:FindFirstChild(RemoteNames.MonetizationStateSync)
		or remotes:WaitForChild(RemoteNames.MonetizationStateSync, 5)
	if mState ~= nil and mState:IsA("RemoteEvent") then
		monetizationStateRemote = mState
	end
end

local catalog = EquipmentTableLoader.build({
	weapons = TableData.rows("WeaponItemDataSheet"),
	armorParts = TableData.rows("ArmorPartDataSheet"),
	armorSets = TableData.rows("ArmorSetDataSheet"),
	accessories = TableData.rows("AccessoryDataSheet"),
	skillTree = TableData.rows("SkillTreeDataSheet"),
	grades = TableData.rows("GradeDataSheet"),
	hunterLevels = TableData.rows("HunterLevelDataSheet"),
	items = TableData.rows("ItemDataSheet"),
})
local skillNodes = catalog.skillNodesById

local gradeNameKeys: { [number]: string } = {}
for _, row in TableData.rows("GradeDataSheet") do
	local id = tonumber(row.Id)
	local key = row.NameKey
	if id ~= nil and id == math.floor(id) and id > 0 and type(key) == "string" and key ~= "" then
		gradeNameKeys[id] = key
	end
end

local inventoryMaxTotal = 200
local critRateCap = 0.80
local masteryPctPerPoint = 1
for _, row in TableData.rows("ConstDataSheet") do
	if row.Key == "EquipInventoryMaxTotal" then
		local parsed = tonumber(row.Value)
		if parsed ~= nil and parsed >= 1 and parsed < math.huge then
			inventoryMaxTotal = math.floor(parsed)
		end
	elseif row.Key == "CritRateCap" then
		local parsed = tonumber(row.Value)
		if parsed ~= nil and parsed > 0 and parsed <= 1 then
			critRateCap = parsed
		end
	elseif row.Key == "MasteryDamagePctPerPoint" then
		local parsed = tonumber(row.Value)
		if parsed ~= nil and parsed > 0 and parsed < math.huge then
			masteryPctPerPoint = parsed
		end
	end
end

local readSnapshot: (value: unknown) -> Snapshot
local readSync: (payload: unknown) -> SyncView?
local numericMap: (source: { [string]: number }) -> { [number]: number }
do
	local function readFinite(value: unknown): number?
		if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
			return value
		end
		return nil
	end

	local function readInt(value: unknown): number?
		local parsed = readFinite(value)
		if parsed == nil or parsed ~= math.floor(parsed) then
			return nil
		end
		return parsed
	end

	local function readNonNegative(value: unknown, fallback: number): number
		local parsed = readFinite(value)
		if parsed == nil or parsed < 0 then
			return fallback
		end
		return parsed
	end

	local function readNumberMap(value: unknown): { [string]: number }
		local result: { [string]: number } = {}
		if type(value) ~= "table" then
			return result
		end
		for key, raw in value :: { [any]: any } do
			local id: string? = nil
			if type(key) == "string" then
				id = key
			elseif type(key) == "number" then
				id = tostring(key)
			end
			local amount = readFinite(raw)
			if id ~= nil and id ~= "" and amount ~= nil and amount >= 0 then
				result[id] = amount
			end
		end
		return result
	end

	local function readStringMap(value: unknown): { [string]: string }
		local result: { [string]: string } = {}
		if type(value) ~= "table" then
			return result
		end
		for key, raw in value :: { [any]: any } do
			if type(key) == "string" and type(raw) == "string" and raw ~= "" then
				result[key] = raw
			end
		end
		return result
	end

	local function readActiveSets(value: unknown): { [number]: number }
		local result: { [number]: number } = {}
		if type(value) ~= "table" then
			return result
		end
		for key, raw in value :: { [any]: any } do
			local setId = if type(key) == "number" then key else tonumber(key)
			local count = readFinite(raw)
			if setId ~= nil and setId == math.floor(setId) and setId > 0 and count ~= nil and count > 0 then
				result[setId] = count
			end
		end
		return result
	end

	function numericMap(source: { [string]: number }): { [number]: number }
		local result: { [number]: number } = {}
		for key, amount in source do
			local id = tonumber(key)
			if id ~= nil and id == math.floor(id) and id > 0 then
				result[id] = amount
			end
		end
		return result
	end

	local function readAffixes(value: unknown): { AffixView }
		local list: { AffixView } = {}
		if type(value) ~= "table" then
			return list
		end
		for _, raw in value :: { any } do
			if type(raw) == "table" then
				local row = raw :: { [string]: any }
				local amount = readFinite(row.value)
				if type(row.statKey) == "string" and row.statKey ~= "" and amount ~= nil then
					table.insert(list, {
						statKey = row.statKey,
						value = amount,
						isFixed = row.isFixed == true,
					})
				end
			end
		end
		return list
	end

	local function readStages(value: unknown): { [string]: StageView }
		local result: { [string]: StageView } = {}
		if type(value) ~= "table" then
			return result
		end
		for key, raw in value :: { [any]: any } do
			if type(key) == "string" and key ~= "" and type(raw) == "table" then
				local row = raw :: { [string]: any }
				result[key] = {
					totalPoints = readNonNegative(row.totalPoints, 0),
					maxLevel = readNonNegative(row.maxLevel, 0),
					effectiveLevel = readNonNegative(row.effectiveLevel, 0),
					excessPoints = readNonNegative(row.excessPoints, 0),
					effectValue = readNonNegative(row.effectValue, 0),
					maxPerkActive = row.maxPerkActive == true,
				}
			end
		end
		return result
	end

	local function readWeapons(value: unknown): { OwnedWeapon }
		local list: { OwnedWeapon } = {}
		if type(value) ~= "table" then
			return list
		end
		for _, raw in value :: { any } do
			if type(raw) == "table" then
				local row = raw :: { [string]: any }
				local templateId = readInt(row.templateId)
				local gradeId = readInt(row.gradeId)
				if type(row.uid) == "string" and row.uid ~= "" and templateId ~= nil and gradeId ~= nil then
					table.insert(list, {
						uid = row.uid,
						templateId = templateId,
						gradeId = gradeId,
						itemLevel = readInt(row.itemLevel),
						affixes = readAffixes(row.affixes),
						locked = row.locked == true,
					})
				end
			end
		end
		return list
	end

	local function readArmors(value: unknown): { OwnedArmor }
		local list: { OwnedArmor } = {}
		if type(value) ~= "table" then
			return list
		end
		for _, raw in value :: { any } do
			if type(raw) == "table" then
				local row = raw :: { [string]: any }
				local templateId = readInt(row.templateId)
				local gradeId = readInt(row.gradeId)
				if
					type(row.uid) == "string"
					and row.uid ~= ""
					and type(row.slot) == "string"
					and templateId ~= nil
					and gradeId ~= nil
				then
					table.insert(list, {
						uid = row.uid,
						templateId = templateId,
						slot = row.slot,
						gradeId = gradeId,
						itemLevel = readInt(row.itemLevel),
						affixes = readAffixes(row.affixes),
						locked = row.locked == true,
					})
				end
			end
		end
		return list
	end

	local function readAccessories(value: unknown): { OwnedAccessory }
		local list: { OwnedAccessory } = {}
		if type(value) ~= "table" then
			return list
		end
		for _, raw in value :: { any } do
			if type(raw) == "table" then
				local row = raw :: { [string]: any }
				local templateId = readInt(row.templateId)
				local gradeId = readInt(row.gradeId)
				if
					type(row.uid) == "string"
					and row.uid ~= ""
					and type(row.slot) == "string"
					and templateId ~= nil
					and gradeId ~= nil
				then
					table.insert(list, {
						uid = row.uid,
						templateId = templateId,
						slot = row.slot,
						gradeId = gradeId,
						itemLevel = readInt(row.itemLevel),
						damage = readNonNegative(row.damage, 0),
						hp = readNonNegative(row.hp, 0),
						criRate = readNonNegative(row.criRate, 0),
						affixes = readAffixes(row.affixes),
						locked = row.locked == true,
					})
				end
			end
		end
		return list
	end

	local function readStats(value: unknown): TotalView
		local damage = 0
		local hp = 0
		local criRate = 0
		local defense = 0
		local defenseDmgMult = 1
		local activeSets: { [number]: number } = {}
		local stages: { [string]: StageView } = {}
		if type(value) == "table" then
			local row = value :: { [string]: any }
			damage = readNonNegative(row.damage, 0)
			hp = readNonNegative(row.hp, 0)
			criRate = readNonNegative(row.criRate, 0)
			defense = readNonNegative(row.defense, 0)
			local multiplier = readFinite(row.defenseDmgMult)
			if multiplier ~= nil then
				defenseDmgMult = math.clamp(multiplier, 0, 1)
			end
			activeSets = readActiveSets(row.activeSets)
			stages = readStages(row.stages)
		end
		return {
			damage = damage,
			hp = hp,
			criRate = criRate,
			activeSets = activeSets,
			defense = defense,
			defenseDmgMult = defenseDmgMult,
			stages = stages,
		}
	end

	function readSnapshot(value: unknown): Snapshot
		local row = if type(value) == "table" then value :: { [string]: any } else {}
		local hunterLevel = readInt(row.hunterLevel)
		local highestClearedFloor = readInt(row.highestClearedFloor)
		if highestClearedFloor == nil then
			local attrCleared = player:GetAttribute("HighestClearedFloor")
			if type(attrCleared) == "number" and attrCleared == attrCleared and attrCleared >= 0 then
				highestClearedFloor = math.floor(attrCleared)
			end
		end
		local skillPoints = readInt(row.skillPoints)
		local equippedWeaponUid: string? = nil
		if type(row.equippedWeaponUid) == "string" and row.equippedWeaponUid ~= "" then
			equippedWeaponUid = row.equippedWeaponUid
		end
		return {
			hunterLevel = if hunterLevel ~= nil and hunterLevel > 0 then hunterLevel else 1,
			highestClearedFloor = if highestClearedFloor ~= nil and highestClearedFloor >= 0
				then highestClearedFloor
				else 0,
			skillPoints = if skillPoints ~= nil and skillPoints > 0 then skillPoints else 0,
			gold = readNonNegative(row.gold, 0),
			materials = readNumberMap(row.materials),
			skillRanks = readNumberMap(row.skillRanks),
			weapons = readWeapons(row.weapons),
			armors = readArmors(row.armors),
			accessories = readAccessories(row.accessories),
			equippedWeaponUid = equippedWeaponUid,
			equippedArmor = readStringMap(row.equippedArmor),
			equippedAccessories = readStringMap(row.equippedAccessories),
			totalStats = readStats(row.totalStats),
		}
	end

	local function readCrafted(value: unknown): CraftedView?
		if type(value) ~= "table" then
			return nil
		end
		local row = value :: { [string]: any }
		local templateId = readInt(row.templateId)
		local gradeId = readInt(row.gradeId)
		if templateId == nil or gradeId == nil then
			return nil
		end
		return {
			templateId = templateId,
			gradeId = gradeId,
		}
	end

	local function readDismantle(value: unknown): DismantleView?
		if type(value) ~= "table" then
			return nil
		end
		local row = value :: { [string]: any }
		local uids: { string } = {}
		if type(row.dismantledUids) == "table" then
			for _, uid in row.dismantledUids :: { any } do
				if type(uid) == "string" and uid ~= "" then
					table.insert(uids, uid)
				end
			end
		end
		return {
			dismantledUids = uids,
			goldGained = readNonNegative(row.goldGained, 0),
		}
	end

	function readSync(payload: unknown): SyncView?
		if type(payload) ~= "table" then
			return nil
		end
		local body = payload :: { [string]: any }
		if type(body.snapshot) ~= "table" then
			return nil
		end
		local crafted = readCrafted(body.craftedWeapon)
		if crafted == nil then
			crafted = readCrafted(body.craftedArmor)
		end
		return {
			snapshot = readSnapshot(body.snapshot),
			lastAction = if type(body.lastAction) == "string" then body.lastAction else "",
			ok = body.ok == true,
			reason = if type(body.reason) == "string" then body.reason else nil,
			crafted = crafted,
			dismantleResult = readDismantle(body.dismantleResult),
			inventoryFull = body.inventoryFull == true,
			refundedSkillPoints = if type(body.refundedSkillPoints) == "number"
					and body.refundedSkillPoints == body.refundedSkillPoints
					and body.refundedSkillPoints > -math.huge
					and body.refundedSkillPoints < math.huge
				then body.refundedSkillPoints
				else nil,
		}
	end
end

local function formatPct(fraction: number): string
	if fraction ~= fraction or fraction >= math.huge or fraction <= -math.huge then
		return "0"
	end
	local pct = fraction * 100
	local rounded = math.floor(pct * 10 + 0.5) / 10
	if math.abs(rounded - math.floor(rounded + 0.5)) < 1e-6 then
		return tostring(math.floor(rounded + 0.5))
	end
	return string.format("%.1f", rounded)
end

local function tr(key: string, args: TextArgs?): string
	return Localization.getText(key, player, args)
end

local function joinDot(parts: { string }): string
	local kept: { string } = {}
	for _, part in parts do
		if part ~= "" then
			table.insert(kept, part)
		end
	end
	return table.concat(kept, " · ")
end

local function errorKey(reason: string?): string
	if reason == "EquipmentInventoryFull" then
		return LocalizationKeys.Equip_Err_InventoryFull
	elseif reason == "NothingToDismantle" then
		return LocalizationKeys.Equip_Err_NothingToDismantle
	elseif reason == "HunterLevelTooLow" then
		return LocalizationKeys.Equip_Err_LowLevel
	elseif reason == "InsufficientGold" then
		return LocalizationKeys.Equip_Err_NoGold
	elseif reason == "InsufficientMaterials" then
		return LocalizationKeys.Equip_Err_NoMats
	elseif reason == "InsufficientSkillPoints" then
		return LocalizationKeys.Equip_Err_NoSkillPoints
	elseif reason == "MissingPrerequisite" then
		return LocalizationKeys.Equip_Err_Prereq
	elseif reason == "InDungeon" then
		return LocalizationKeys.SkillUi_Err_InDungeon
	end
	return LocalizationKeys.Equip_Err_ActionFailed
end

local function gradeLabel(gradeId: number): string
	local key = gradeNameKeys[gradeId]
	if key == nil then
		return ""
	end
	return tr(key)
end

local function slotLabel(slot: string): string
	local key = SLOT_KEYS[slot]
	if key == nil then
		return ""
	end
	return tr(key)
end

local function findWeapon(snapshot: Snapshot, uid: string?): OwnedWeapon?
	if uid == nil then
		return nil
	end
	for _, weapon in snapshot.weapons do
		if weapon.uid == uid then
			return weapon
		end
	end
	return nil
end

local function findArmor(snapshot: Snapshot, uid: string?): OwnedArmor?
	if uid == nil then
		return nil
	end
	for _, armor in snapshot.armors do
		if armor.uid == uid then
			return armor
		end
	end
	return nil
end

local function findAccessory(snapshot: Snapshot, uid: string?): OwnedAccessory?
	if uid == nil then
		return nil
	end
	for _, accessory in snapshot.accessories do
		if accessory.uid == uid then
			return accessory
		end
	end
	return nil
end

local function slotHolding(equipped: { [string]: string }, uid: string): string?
	for slot, equippedUid in equipped do
		if equippedUid == uid then
			return slot
		end
	end
	return nil
end

local function firstEmpty(equipped: { [string]: string }, slots: { string }, fallback: string): string
	for _, slot in slots do
		local uid = equipped[slot]
		if uid == nil or uid == "" then
			return slot
		end
	end
	return fallback
end

local function accessoryTarget(kind: string, equipped: { [string]: string }): string
	if kind == "Ring" then
		return firstEmpty(equipped, { "RingL", "RingR" }, "RingL")
	end
	if kind == "Earring" then
		return "Earring"
	end
	if kind == "Charm" then
		return "Charm"
	end
	return "Necklace"
end

local function itemName(nameKey: string?): string
	if nameKey == nil or nameKey == "" then
		return ""
	end
	return tr(nameKey)
end

local function weaponTitle(templateId: number): string
	local entry = catalog.weaponsById[templateId]
	if entry == nil then
		return ""
	end
	return itemName(entry.nameKey)
end

local function armorTitle(templateId: number): string
	local entry = catalog.armorsById[templateId]
	if entry == nil then
		return ""
	end
	return itemName(entry.nameKey)
end

local function accessoryTitle(templateId: number): string
	local entry = catalog.accessoriesById[templateId]
	if entry == nil then
		return ""
	end
	return itemName(entry.nameKey)
end

local function weaponStat(templateId: number): string
	local entry = catalog.weaponsById[templateId]
	if entry == nil then
		return ""
	end
	return tr(LocalizationKeys.Equip_Stat_Damage, {
		value = BigNumberRules.format(entry.baseDamage),
	})
end

local function armorStat(templateId: number): string
	local entry = catalog.armorsById[templateId]
	if entry == nil then
		return ""
	end
	if entry.bonusDamage > 0 then
		return tr(LocalizationKeys.Equip_Stat_Damage, {
			value = BigNumberRules.format(entry.bonusDamage),
		})
	end
	return tr(LocalizationKeys.Equip_Stat_HP, {
		value = BigNumberRules.format(entry.bonusHP),
	})
end

local function accessoryStat(accessory: OwnedAccessory): string
	if accessory.damage > 0 then
		return tr(LocalizationKeys.Equip_Stat_Damage, {
			value = BigNumberRules.format(accessory.damage),
		})
	end
	if accessory.hp > 0 then
		return tr(LocalizationKeys.Equip_Stat_HP, {
			value = BigNumberRules.format(accessory.hp),
		})
	end
	return tr(LocalizationKeys.Equip_Stat_Crit, {
		pct = formatPct(accessory.criRate),
	})
end

local function matLine(materials: { [number]: number }, costs: { CraftingRules.MaterialCost }): string
	local parts: { string } = {}
	for _, cost in costs do
		local entry = catalog.itemsById[cost.itemId]
		local have = materials[cost.itemId] or 0
		local name = if entry ~= nil then itemName(entry.nameKey) else ""
		table.insert(parts, name .. " " .. tostring(math.floor(have)) .. "/" .. tostring(math.floor(cost.count)))
	end
	return table.concat(parts, "  ")
end

local playerGui = player:WaitForChild("PlayerGui")
local hud = ResponsiveUiRules.EQUIPMENT_HUD
local canvas = ResponsiveCanvas.create(playerGui, "EquipmentHud", {
	displayOrder = 25,
	resetOnSpawn = false,
	replaceExisting = true,
})

-- Mockup spacing in 1920x1080 design units.
local METRICS = table.freeze({
	cardPad = 12,
	columnGap = 14,
	sectionPad = 10,
	gridGap = 10,
	sectionHeader = 28,
	statsCardHeight = 204,
	chipHeight = 64,
	bodyTopGap = 4,
	bodyBottomGap = 14,
	headerInset = 10,
	heroMin = 150,
	heroMax = 230,
	sectionGapMax = 36,
	actionHeight = 56,
	inspectHeaderHeight = 104,
	inspectIconSize = 96,
})

-- Live board sizes written by applyShellLayout and read when the board is rebuilt.
local boardMetrics = {
	heroHeight = 190,
	armorSide = 128,
	accessorySide = 100,
}

local cleaned = false
local stopInputMode: (() -> ())? = nil
local toastToken = 0
local activeTab: TabId = "Gear"
local gearFilter: GearFilter = "All"
local centerView: CenterView = "Inspector"
local preferredRing: EquipmentUiRules.RingSlotChoice = "RingL"
local gradeSortDesc = true
local selectedGear: { category: GearCategory, uid: string }? = nil
local masteryByWeapon: { [string]: number } = {}
local activeWeaponType = "Greatsword"
local latest = readSnapshot(nil)
local refreshGear: () -> () = function() end
local connections: { RBXScriptConnection } = {}
local dynamicConnections: { RBXScriptConnection } = {}
local liveButtons: { PopButton.PopButtonHandle } = {}
local liveTiles: { GradeCard.SlotTileHandle } = {}
local stopLocale: (() -> ())? = nil

local COLOR = {
	textPrimary = UITheme.color(UIThemeTokens.COLORS.TextPrimary),
	textMuted = UITheme.color(UIThemeTokens.COLORS.TextMuted),
	strokeColor = UITheme.color(UIThemeTokens.COLORS.StrokeDark),
	accentEmerald = UITheme.color(UIThemeTokens.COLORS.AccentEmerald),
	accentCrimson = UITheme.color(UIThemeTokens.COLORS.AccentCrimson),
	accentAmber = UITheme.color(UIThemeTokens.COLORS.AccentAmber),
	affixGold = UITheme.color("#FACC15"),
	masteryColor = UITheme.color("#E879F9"),
	sectionColor = UITheme.color(UITheme.SECTION_HEX),
	accessoryHeaderColor = UITheme.color(UITheme.SECTION_ACCESSORY_HEX),
	skillHeaderColor = UITheme.color(UITheme.SECTION_SKILL_HEX),
}

local modalOpen = false
local skillTreeView: SkillTreeView.SkillTreeViewHandle? = nil
local skillPointBadge: Frame? = nil

local rail = Instance.new("Frame")
rail.Name = "LeftMenuRail"
rail.AnchorPoint = Vector2.new(0, 0.5)
rail.Position = UDim2.new(0, hud.edgeMargin, hud.leftRailAnchorY, 0)
rail.Size = UDim2.fromOffset(hud.leftRailWidth, hud.leftRailHeight)
rail.BackgroundTransparency = 1
rail.BorderSizePixel = 0
rail.Active = false
rail.ZIndex = 50
rail.Parent = canvas.root

local railPad = Instance.new("UIPadding")
railPad.PaddingTop = UDim.new(0, 11)
railPad.PaddingBottom = UDim.new(0, 11)
railPad.PaddingLeft = UDim.new(0, 12)
railPad.PaddingRight = UDim.new(0, 12)
railPad.Parent = rail

local railLayout = Instance.new("UIListLayout")
railLayout.FillDirection = Enum.FillDirection.Vertical
railLayout.Padding = UDim.new(0, hud.leftButtonGap)
railLayout.SortOrder = Enum.SortOrder.LayoutOrder
railLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
railLayout.Parent = rail

local menuSize = UDim2.fromOffset(hud.leftRailWidth - 24, hud.leftButtonHeight)

local function makeLabel(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	maxSize: number,
	xAlign: Enum.TextXAlignment
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Position = position
	label.Size = size
	label.Font = Enum.Font.GothamBold
	label.Text = ""
	label.TextXAlignment = xAlign
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = COLOR.textPrimary
	label.ZIndex = 4
	ResponsiveCanvas.fitText(label, maxSize, 8)
	UITheme.applyStroke(label, COLOR.strokeColor, UIThemeTokens.STROKES.text, 0)
	label.Parent = parent
	return label
end

-- Uppercase 20px slate section header (no outline, matches the mockup's quiet captions).
local function makeSectionHeader(parent: Instance, name: string, position: UDim2, size: UDim2, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Position = position
	label.Size = size
	label.Font = Enum.Font.GothamBold
	label.Text = ""
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = color
	label.ZIndex = 4
	ResponsiveCanvas.fitText(label, 20, 8)
	label.Parent = parent
	return label
end

local function addPadding(parent: Instance, pixels: number)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, pixels)
	padding.PaddingBottom = UDim.new(0, pixels)
	padding.PaddingLeft = UDim.new(0, pixels)
	padding.PaddingRight = UDim.new(0, pixels)
	padding.Parent = parent
end

-- PanelInset 9-Slice host with a borderless, scrollbar-free ScrollingFrame inside (ScrollBarThickness = 0).
local function makeScroll(parent: Instance, name: string, position: UDim2, size: UDim2): ScrollingFrame
	local panel = UITheme.createPanel("Inset", name .. "Panel", parent)
	panel.Position = position
	panel.Size = size
	panel.ZIndex = 2
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = name
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(METRICS.sectionPad, METRICS.sectionPad)
	scroll.Size = UDim2.new(1, -METRICS.sectionPad * 2, 1, -METRICS.sectionPad * 2)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = 0
	scroll.ScrollBarImageTransparency = 1
	scroll.ElasticBehavior = Enum.ElasticBehavior.Never
	scroll.ClipsDescendants = true
	scroll.ZIndex = 3
	scroll.Parent = panel
	return scroll
end

local function addList(parent: Instance, padding: number): UIListLayout
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, padding)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = parent
	return list
end

local function makePill(parent: Instance, name: string, iconId: number, width: number, rightOffset: number): TextLabel
	local pill = UITheme.createPanel("Inset", name, parent)
	pill.AnchorPoint = Vector2.new(1, 0.5)
	pill.Position = UDim2.new(1, -rightOffset, 0.5, 0)
	pill.Size = UDim2.fromOffset(width, 48)
	pill.ZIndex = 4
	local pillIcon = Instance.new("ImageLabel")
	pillIcon.Name = "Icon"
	pillIcon.AnchorPoint = Vector2.new(0, 0.5)
	pillIcon.Position = UDim2.new(0, 10, 0.5, 0)
	pillIcon.Size = UDim2.fromOffset(32, 32)
	pillIcon.BackgroundTransparency = 1
	pillIcon.BorderSizePixel = 0
	pillIcon.ScaleType = Enum.ScaleType.Fit
	pillIcon.Active = false
	pillIcon.ZIndex = 5
	pillIcon.Parent = pill
	if not HudIconUtil.applyIcon(pillIcon, iconId) then
		pillIcon.Visible = false
	end
	return makeLabel(pill, "Value", UDim2.fromOffset(48, 0), UDim2.new(1, -56, 1, 0), 24, Enum.TextXAlignment.Left)
end

-- The Roblox TopBar inset is read live and converted to design px so the window never overlaps [Roblox][=][Chat][Gear].
local function computeShellLayout(): ResponsiveUiRules.FullSafeModalLayout
	local metrics = canvas.getMetrics()
	local scale = if metrics.scale > 0 then metrics.scale else 1
	local topInsetDesignPx = GuiService:GetGuiInset().Y / scale
	return ResponsiveUiRules.computeFullSafeModalLayout(
		metrics.virtualWidth,
		metrics.virtualHeight,
		InputMode.get() == "Touch",
		topInsetDesignPx
	)
end

-- The Skills board switches to its phone layout by physical screen size, never by input mode: InputMode reports
-- "Touch" on touchscreen laptops and after Studio's device emulator, which put 1080p PCs into the phone layout.
local function isCompactSkillLayout(): boolean
	return canvas.getMetrics().isCompact == true
end

local shellLayout = computeShellLayout()

local backdrop = Instance.new("Frame")
backdrop.Name = "EquipmentModal"
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
backdrop.BackgroundTransparency = 0.45
backdrop.BorderSizePixel = 0
backdrop.Active = true
backdrop.Visible = false
backdrop.ZIndex = 60
backdrop.Parent = canvas.root

local shellWindow = UITheme.createPanel("Modal", "Window", backdrop)
shellWindow.AnchorPoint = Vector2.new(0.5, 0)
shellWindow.Position = UDim2.new(0.5, 0, 0, shellLayout.modalTop)
shellWindow.Size = UDim2.fromOffset(shellLayout.modalWidth, shellLayout.modalHeight)
shellWindow.Active = true
shellWindow.ClipsDescendants = true
shellWindow.ZIndex = 1

local shellHeader = Instance.new("Frame")
shellHeader.Name = "Header"
shellHeader.Position = UDim2.fromOffset(METRICS.headerInset, METRICS.headerInset)
shellHeader.Size = UDim2.new(1, -METRICS.headerInset * 2, 0, shellLayout.headerHeight - METRICS.headerInset)
shellHeader.BackgroundColor3 = UITheme.color(UITheme.HEADER_HEX)
shellHeader.BorderSizePixel = 0
shellHeader.Active = false
shellHeader.ZIndex = 3
UITheme.applyCorner(shellHeader, 14)
shellHeader.Parent = shellWindow

do
	local headerRule = Instance.new("Frame")
	headerRule.Name = "HeaderRule"
	headerRule.AnchorPoint = Vector2.new(0, 1)
	headerRule.Position = UDim2.new(0, 14, 1, 0)
	headerRule.Size = UDim2.new(1, -28, 0, 2)
	headerRule.BackgroundColor3 = UITheme.color(UITheme.HEADER_RULE_HEX)
	headerRule.BorderSizePixel = 0
	headerRule.Active = false
	headerRule.Parent = shellHeader
end

local tabHost = Instance.new("Frame")
tabHost.Name = "Tabs"
tabHost.BackgroundTransparency = 1
tabHost.BorderSizePixel = 0
tabHost.AnchorPoint = Vector2.new(0, 0.5)
tabHost.Position = UDim2.new(0, 14, 0.5, 0)
tabHost.Size = UDim2.fromOffset(560, 52)
tabHost.Active = false
tabHost.Parent = shellHeader

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 8)
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Parent = tabHost

local capacityLabel = makePill(shellHeader, "CapacityPill", HudIconUtil.Ids.UiBag, 190, 76)
local goldLabel = makePill(shellHeader, "GoldPill", HudIconUtil.Ids.Gold, 200, 276)

-- Skills tab header: `Lv. X` + `SP: free / total` replace the Gold / Bag pills while the tab is active.
local skillHeader: {
	levelPill: GuiObject,
	levelLabel: TextLabel,
	spPill: GuiObject,
	spLabel: TextLabel,
	refresh: () -> (),
	enter: () -> (),
} =
	{} :: any
do
	local spLabel = makePill(shellHeader, "SkillSpPill", HudIconUtil.Ids.Gold, 230, 76)
	local levelLabel = makePill(shellHeader, "SkillLevelPill", 0, 132, 316)
	spLabel.TextColor3 = UITheme.color("#FDE047")
	levelLabel.TextColor3 = UITheme.color("#F8FAFC")
	levelLabel.TextXAlignment = Enum.TextXAlignment.Center
	levelLabel.Position = UDim2.fromOffset(10, 0)
	levelLabel.Size = UDim2.new(1, -20, 1, 0)
	local levelPill = levelLabel.Parent :: GuiObject
	local levelIcon = levelPill:FindFirstChild("Icon")
	if levelIcon ~= nil and levelIcon:IsA("GuiObject") then
		levelIcon.Visible = false
	end
	local spPill = spLabel.Parent :: GuiObject
	levelPill.Visible = false
	spPill.Visible = false
	skillHeader.levelPill = levelPill
	skillHeader.levelLabel = levelLabel
	skillHeader.spPill = spPill
	skillHeader.spLabel = spLabel

	skillHeader.refresh = function()
		local onSkills = activeTab == "Skills"
		levelPill.Visible = onSkills
		spPill.Visible = onSkills
		local bagPill = capacityLabel.Parent :: GuiObject
		local goldPill = goldLabel.Parent :: GuiObject
		bagPill.Visible = not onSkills
		goldPill.Visible = not onSkills
		if not onSkills then
			return
		end
		local level = latest.hunterLevel
		local free = latest.skillPoints
		local total = latest.skillPoints
		local tree = skillTreeView
		if tree ~= nil then
			level, free, total = tree:getSummary()
		end
		levelLabel.Text = tr(LocalizationKeys.Equip_Req_Level, { level = level })
		spLabel.Text = tr(LocalizationKeys.SkillUi_SpSummary, { free = free, total = total })
	end

	-- Called whenever the Skills tab becomes active: re-pick PC vs phone layout and pull a fresh server snapshot
	-- if the cached one still looks un-reconciled (no SP and nothing invested).
	skillHeader.enter = function()
		local tree = skillTreeView
		if tree ~= nil then
			tree:setLayoutMode(isCompactSkillLayout())
		end
		if latest.skillPoints <= 0 and next(latest.skillRanks) == nil then
			actionRemote:FireServer("RequestSync")
		end
	end
end

local shellBody = Instance.new("Frame")
shellBody.Name = "Body"
shellBody.BackgroundTransparency = 1
shellBody.BorderSizePixel = 0
shellBody.Position = UDim2.fromOffset(14, shellLayout.headerHeight + METRICS.bodyTopGap)
shellBody.Size = UDim2.new(1, -28, 1, -(shellLayout.headerHeight + METRICS.bodyTopGap + METRICS.bodyBottomGap))
shellBody.Active = false
shellBody.Parent = shellWindow

local toastLabel =
	makeLabel(shellWindow, "Toast", UDim2.fromOffset(600, 24), UDim2.fromOffset(600, 40), 22, Enum.TextXAlignment.Left)
toastLabel.Visible = false
toastLabel.ZIndex = 8

local pages = Instance.new("Frame")
pages.Name = "Pages"
pages.BackgroundTransparency = 1
pages.BorderSizePixel = 0
pages.Size = UDim2.fromScale(1, 1)
pages.Active = false
pages.Parent = shellBody

local gearPage = Instance.new("Frame")
gearPage.Name = "GearPage"
gearPage.BackgroundTransparency = 1
gearPage.BorderSizePixel = 0
gearPage.Size = UDim2.fromScale(1, 1)
gearPage.Active = false
gearPage.Parent = pages

local leftColumn = Instance.new("Frame")
leftColumn.Name = "EquippedColumn"
leftColumn.BackgroundTransparency = 1
leftColumn.BorderSizePixel = 0
leftColumn.Size = UDim2.new(0, shellLayout.leftColWidth, 1, 0)
leftColumn.Active = false
leftColumn.Parent = gearPage

local centerColumn = Instance.new("Frame")
centerColumn.Name = "StatsColumn"
centerColumn.BackgroundTransparency = 1
centerColumn.BorderSizePixel = 0
centerColumn.Position = UDim2.fromOffset(shellLayout.leftColWidth + METRICS.columnGap, 0)
centerColumn.Size = UDim2.new(0, shellLayout.centerColWidth, 1, 0)
centerColumn.Active = false
centerColumn.Parent = gearPage

local rightColumn = Instance.new("Frame")
rightColumn.Name = "BagColumn"
rightColumn.BackgroundTransparency = 1
rightColumn.BorderSizePixel = 0
rightColumn.Position =
	UDim2.fromOffset(shellLayout.leftColWidth + shellLayout.centerColWidth + METRICS.columnGap * 2, 0)
rightColumn.Size = UDim2.new(0, shellLayout.rightColWidth, 1, 0)
rightColumn.Active = false
rightColumn.Parent = gearPage

-- Column 1: EQUIPPED 14-SLOT BOARD (weapon hero banner + armor 4x2 + accessories 5x1), no 3D preview, no set UI.
local boardBody = Instance.new("Frame")
boardBody.Name = "BoardBody"
boardBody.BackgroundTransparency = 1
boardBody.BorderSizePixel = 0
boardBody.Size = UDim2.fromScale(1, 1)
boardBody.Active = false
boardBody.ZIndex = 2

local boardList = Instance.new("UIListLayout")
boardList.FillDirection = Enum.FillDirection.Vertical
boardList.Padding = UDim.new(0, METRICS.sectionPad)
boardList.SortOrder = Enum.SortOrder.LayoutOrder
boardList.Parent = boardBody
addPadding(boardBody, METRICS.cardPad)

local ui: {
	boardTitle: TextLabel,
	weaponHost: Frame,
	armorSection: ImageLabel,
	armorHeaderLabel: TextLabel,
	armorHost: Frame,
	armorGrid: UIGridLayout,
	accessorySection: ImageLabel,
	accessoryHeaderLabel: TextLabel,
	accessoryHost: Frame,
	accessoryGrid: UIGridLayout,
	statsTitle: TextLabel,
	viewHost: ImageLabel,
	lowerHost: Frame,
	inspectorHost: Frame,
	allStatsHost: Frame,
	bagTitle: TextLabel,
	sortHost: Frame,
	filterHost: Frame,
	bagScroll: ScrollingFrame,
	bagGrid: UIGridLayout,
	utilityHost: Frame,
	emptyLabel: TextLabel,
	stageScroll: ScrollingFrame,
	weaponMasteryLabel: TextLabel?,
} =
	{} :: any

do
	local boardCard = UITheme.createPanel("Card", "BoardCard", leftColumn)
	boardCard.Size = UDim2.fromScale(1, 1)
	boardBody.Parent = boardCard

	ui.boardTitle = makeSectionHeader(
		boardBody,
		"BoardTitle",
		UDim2.fromOffset(0, 0),
		UDim2.new(1, 0, 0, METRICS.sectionHeader),
		COLOR.sectionColor
	)
	ui.boardTitle.LayoutOrder = 1

	ui.weaponHost = Instance.new("Frame")
	ui.weaponHost.Name = "WeaponHero"
	ui.weaponHost.LayoutOrder = 2
	ui.weaponHost.BackgroundTransparency = 1
	ui.weaponHost.BorderSizePixel = 0
	ui.weaponHost.Size = UDim2.new(1, 0, 0, boardMetrics.heroHeight)
	ui.weaponHost.Active = false
	ui.weaponHost.Parent = boardBody

	local function makeBoardSection(
		name: string,
		order: number,
		headerColor: Color3
	): (ImageLabel, TextLabel, Frame, UIGridLayout)
		local section = UITheme.createPanel("Inset", name, boardBody)
		section.LayoutOrder = order
		section.Size = UDim2.new(1, 0, 0, 200)
		local title = makeSectionHeader(
			section,
			"Title",
			UDim2.fromOffset(METRICS.sectionPad, METRICS.sectionPad),
			UDim2.new(1, -METRICS.sectionPad * 2, 0, METRICS.sectionHeader),
			headerColor
		)
		local host = Instance.new("Frame")
		host.Name = "Slots"
		host.BackgroundTransparency = 1
		host.BorderSizePixel = 0
		host.Position = UDim2.fromOffset(METRICS.sectionPad, METRICS.sectionPad + METRICS.sectionHeader + 6)
		host.Size = UDim2.new(1, -METRICS.sectionPad * 2, 1, -(METRICS.sectionPad * 2 + METRICS.sectionHeader + 6))
		host.Active = false
		host.Parent = section
		local grid = Instance.new("UIGridLayout")
		grid.CellPadding = UDim2.fromOffset(METRICS.gridGap, METRICS.gridGap)
		grid.CellSize = UDim2.fromOffset(96, 96)
		grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
		grid.SortOrder = Enum.SortOrder.LayoutOrder
		grid.Parent = host
		return section, title, host, grid
	end

	ui.armorSection, ui.armorHeaderLabel, ui.armorHost, ui.armorGrid =
		makeBoardSection("ArmorSection", 3, COLOR.sectionColor)
	ui.armorGrid.FillDirectionMaxCells = 4
	ui.accessorySection, ui.accessoryHeaderLabel, ui.accessoryHost, ui.accessoryGrid =
		makeBoardSection("AccessorySection", 4, COLOR.accessoryHeaderColor)
	ui.accessoryGrid.FillDirectionMaxCells = 5
end

-- Column 2: TOTAL STATS card (segmented toggle + 2x2 stat chips) and the Inspector / All Stats card.

type ChipView = {
	name: TextLabel,
	value: TextLabel,
}
local chipViews: { [string]: ChipView } = {}

do
	local statsCard = UITheme.createPanel("Card", "StatsCard", centerColumn)
	statsCard.Size = UDim2.new(1, 0, 0, METRICS.statsCardHeight)

	local statsPad = METRICS.cardPad
	local togglePillWidth = math.floor(shellLayout.centerColWidth * 0.56)
	ui.statsTitle = makeSectionHeader(
		statsCard,
		"StatsTitle",
		UDim2.fromOffset(statsPad + 2, 10),
		UDim2.new(1, -(togglePillWidth + statsPad * 2 + 10), 0, 32),
		COLOR.sectionColor
	)
	ui.statsTitle.TextTruncate = Enum.TextTruncate.None
	ResponsiveCanvas.fitText(ui.statsTitle, 22, 8)

	ui.viewHost = UITheme.createPanel("Inset", "ViewToggle", statsCard)
	ui.viewHost.AnchorPoint = Vector2.new(1, 0)
	ui.viewHost.Position = UDim2.new(1, -METRICS.cardPad, 0, 10)
	ui.viewHost.Size = UDim2.fromOffset(togglePillWidth, 40)

	local chipHost = Instance.new("Frame")
	chipHost.Name = "ContinuousChips"
	chipHost.BackgroundTransparency = 1
	chipHost.BorderSizePixel = 0
	chipHost.Position = UDim2.fromOffset(METRICS.cardPad, 58)
	chipHost.Size = UDim2.new(1, -METRICS.cardPad * 2, 1, -(58 + METRICS.cardPad))
	chipHost.Active = false
	chipHost.Parent = statsCard
	local chipGrid = Instance.new("UIGridLayout")
	chipGrid.CellPadding = UDim2.fromOffset(METRICS.gridGap, METRICS.gridGap)
	chipGrid.CellSize = UDim2.new(0.5, -METRICS.gridGap / 2, 0, METRICS.chipHeight)
	chipGrid.SortOrder = Enum.SortOrder.LayoutOrder
	chipGrid.Parent = chipHost

	local function makeChip(key: string, order: number, iconId: number)
		local chip = UITheme.createPanel("Inset", key .. "Chip", chipHost)
		chip.LayoutOrder = order
		local chipIcon = Instance.new("ImageLabel")
		chipIcon.Name = "StatIcon"
		chipIcon.AnchorPoint = Vector2.new(0, 0.5)
		chipIcon.Position = UDim2.new(0, 12, 0.5, 0)
		chipIcon.Size = UDim2.fromOffset(40, 40)
		chipIcon.BackgroundTransparency = 1
		chipIcon.BorderSizePixel = 0
		chipIcon.ScaleType = Enum.ScaleType.Fit
		chipIcon.Active = false
		chipIcon.ZIndex = 4
		chipIcon.Parent = chip
		if not HudIconUtil.applyIcon(chipIcon, iconId) then
			chipIcon.Visible = false
		end
		local chipName =
			makeSectionHeader(chip, "Name", UDim2.new(0, 62, 0, 7), UDim2.new(1, -70, 0, 20), COLOR.textMuted)
		local chipValue =
			makeLabel(chip, "Value", UDim2.new(0, 62, 0, 27), UDim2.new(1, -70, 0, 30), 26, Enum.TextXAlignment.Left)
		chipViews[key] = {
			name = chipName,
			value = chipValue,
		}
	end

	makeChip("AttackPower", 1, HudIconUtil.Ids.StatAttackPower)
	makeChip("CritRate", 2, HudIconUtil.Ids.StatCritRate)
	makeChip("MaxHP", 3, HudIconUtil.Ids.StatMaxHP)
	makeChip("Defense", 4, HudIconUtil.Ids.StatDefense)

	local lowerCard = UITheme.createPanel("Card", "LowerCard", centerColumn)
	lowerCard.Position = UDim2.fromOffset(0, METRICS.statsCardHeight + METRICS.columnGap)
	lowerCard.Size = UDim2.new(1, 0, 1, -(METRICS.statsCardHeight + METRICS.columnGap))
	ui.lowerHost = Instance.new("Frame")
	ui.lowerHost.Name = "LowerHost"
	ui.lowerHost.BackgroundTransparency = 1
	ui.lowerHost.BorderSizePixel = 0
	ui.lowerHost.Size = UDim2.fromScale(1, 1)
	ui.lowerHost.Active = false
	ui.lowerHost.ZIndex = 2
	ui.lowerHost.Parent = lowerCard

	ui.inspectorHost = Instance.new("Frame")
	ui.inspectorHost.Name = "Inspector"
	ui.inspectorHost.BackgroundTransparency = 1
	ui.inspectorHost.BorderSizePixel = 0
	ui.inspectorHost.Size = UDim2.fromScale(1, 1)
	ui.inspectorHost.Active = false
	ui.inspectorHost.Parent = ui.lowerHost

	ui.allStatsHost = Instance.new("Frame")
	ui.allStatsHost.Name = "AllStats"
	ui.allStatsHost.BackgroundTransparency = 1
	ui.allStatsHost.BorderSizePixel = 0
	ui.allStatsHost.Size = UDim2.fromScale(1, 1)
	ui.allStatsHost.Visible = false
	ui.allStatsHost.Active = false
	ui.allStatsHost.Parent = ui.lowerHost

	-- Persistent Staged Skills scroller. Rebuilding it on every sync snapped CanvasPosition to (0, 0).
	ui.stageScroll = makeScroll(
		ui.allStatsHost,
		"Stages",
		UDim2.fromOffset(METRICS.cardPad, 54),
		UDim2.new(1, -METRICS.cardPad * 2, 1, -(54 + METRICS.cardPad))
	)
	ui.stageScroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	ui.stageScroll.CanvasSize = UDim2.fromOffset(0, 0)
	addList(ui.stageScroll, 6)
end

-- Column 3: INVENTORY BAG (header + Sort pill, segmented filter bar, 1:1 tile grid, Auto Best / Batch Dismantle).

do
	local bagCard = UITheme.createPanel("Card", "BagCard", rightColumn)
	bagCard.Size = UDim2.fromScale(1, 1)

	ui.bagTitle = makeSectionHeader(
		bagCard,
		"BagTitle",
		UDim2.fromOffset(METRICS.cardPad + 2, 10),
		UDim2.new(0.5, 0, 0, 40),
		COLOR.sectionColor
	)

	ui.sortHost = Instance.new("Frame")
	ui.sortHost.Name = "SortHost"
	ui.sortHost.AnchorPoint = Vector2.new(1, 0)
	ui.sortHost.Position = UDim2.new(1, -METRICS.cardPad, 0, 10)
	ui.sortHost.Size = UDim2.fromOffset(150, 40)
	ui.sortHost.BackgroundTransparency = 1
	ui.sortHost.BorderSizePixel = 0
	ui.sortHost.Active = false
	ui.sortHost.Parent = bagCard

	local filterBar = UITheme.createPanel("Inset", "FilterBar", bagCard)
	filterBar.Position = UDim2.fromOffset(METRICS.cardPad, 56)
	filterBar.Size = UDim2.new(1, -METRICS.cardPad * 2, 0, 48)
	ui.filterHost = Instance.new("Frame")
	ui.filterHost.Name = "Segments"
	ui.filterHost.BackgroundTransparency = 1
	ui.filterHost.BorderSizePixel = 0
	ui.filterHost.Position = UDim2.fromOffset(4, 4)
	ui.filterHost.Size = UDim2.new(1, -8, 1, -8)
	ui.filterHost.Active = false
	ui.filterHost.ZIndex = 3
	ui.filterHost.Parent = filterBar

	ui.bagScroll = makeScroll(
		bagCard,
		"Inventory",
		UDim2.fromOffset(METRICS.cardPad, 112),
		UDim2.new(1, -METRICS.cardPad * 2, 1, -(112 + 52 + METRICS.cardPad * 2))
	)
	ui.bagGrid = Instance.new("UIGridLayout")
	ui.bagGrid.CellPadding = UDim2.fromOffset(METRICS.gridGap, METRICS.gridGap)
	ui.bagGrid.CellSize = UDim2.fromOffset(shellLayout.bagTileSize, shellLayout.bagTileSize)
	ui.bagGrid.FillDirectionMaxCells = shellLayout.bagColumns
	ui.bagGrid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	ui.bagGrid.SortOrder = Enum.SortOrder.LayoutOrder
	ui.bagGrid.Parent = ui.bagScroll
	addPadding(ui.bagScroll, 4)
	ui.bagScroll.AutomaticCanvasSize = Enum.AutomaticSize.None

	local bagFade = Instance.new("Frame")
	bagFade.Name = "BagFade"
	bagFade.AnchorPoint = Vector2.new(0.5, 1)
	bagFade.Position = UDim2.new(0.5, 0, 1, -(52 + METRICS.cardPad * 2 + 4))
	bagFade.Size = UDim2.new(1, -METRICS.cardPad * 2 - 12, 0, 34)
	bagFade.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
	bagFade.BorderSizePixel = 0
	bagFade.Active = false
	bagFade.ZIndex = 6
	bagFade.Parent = bagCard
	local bagGradient = Instance.new("UIGradient")
	bagGradient.Rotation = 90
	bagGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	bagGradient.Parent = bagFade

	ui.utilityHost = Instance.new("Frame")
	ui.utilityHost.Name = "BagActions"
	ui.utilityHost.AnchorPoint = Vector2.new(0, 1)
	ui.utilityHost.Position = UDim2.new(0, METRICS.cardPad, 1, -METRICS.cardPad)
	ui.utilityHost.Size = UDim2.new(1, -METRICS.cardPad * 2, 0, 52)
	ui.utilityHost.BackgroundTransparency = 1
	ui.utilityHost.BorderSizePixel = 0
	ui.utilityHost.Active = false
	ui.utilityHost.Parent = bagCard
	local utilityLayout = Instance.new("UIListLayout")
	utilityLayout.FillDirection = Enum.FillDirection.Horizontal
	utilityLayout.Padding = UDim.new(0, METRICS.gridGap)
	utilityLayout.SortOrder = Enum.SortOrder.LayoutOrder
	utilityLayout.Parent = ui.utilityHost

	ui.emptyLabel = makeLabel(
		bagCard,
		"EmptyInventory",
		UDim2.fromOffset(METRICS.cardPad + 12, 124),
		UDim2.new(1, -(METRICS.cardPad + 12) * 2, 0, 48),
		22,
		Enum.TextXAlignment.Left
	)
	ui.emptyLabel.Visible = false
	ui.emptyLabel.ZIndex = 8
end

local craftPage = Instance.new("Frame")
craftPage.Name = "CraftPage"
craftPage.BackgroundTransparency = 1
craftPage.BorderSizePixel = 0
craftPage.Size = UDim2.fromScale(1, 1)
craftPage.Visible = false
craftPage.Active = false
craftPage.Parent = pages

local materialHeader =
	makeLabel(craftPage, "MaterialHeader", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 30), 32, Enum.TextXAlignment.Left)
local materialBody =
	makeLabel(craftPage, "MaterialBody", UDim2.fromOffset(0, 30), UDim2.new(1, 0, 0, 32), 22, Enum.TextXAlignment.Left)
local craftScroll = makeScroll(craftPage, "Recipes", UDim2.fromOffset(0, 70), UDim2.new(1, 0, 1, -70))
addList(craftScroll, 8)

local skillPage = Instance.new("Frame")
skillPage.Name = "SkillPage"
skillPage.BackgroundTransparency = 1
skillPage.BorderSizePixel = 0
skillPage.Size = UDim2.fromScale(1, 1)
skillPage.Visible = false
skillPage.Active = false
skillPage.Parent = pages

local function pointInside(gui: GuiObject, x: number, y: number): boolean
	local origin = gui.AbsolutePosition
	local size = gui.AbsoluteSize
	return x >= origin.X and y >= origin.Y and x <= origin.X + size.X and y <= origin.Y + size.Y
end

local function syncRail()
	if rail.Parent ~= nil then
		rail.Visible = player:GetAttribute(FULL_SAFE_ATTR) ~= true
	end
end

local skillOpenSeq = 0

local function setModalOpen(open: boolean)
	if not open then
		skillOpenSeq += 1
	end
	modalOpen = open
	if open then
		backdrop.Visible = true
		player:SetAttribute(FULL_SAFE_OWNER_ATTR, FULL_SAFE_OWNER)
		player:SetAttribute(FULL_SAFE_ATTR, true)
		UiMotion.setBlurOwner("EquipmentModal", true)
		UiMotion.playModalOpen(shellWindow)
	else
		UiMotion.setBlurOwner("EquipmentModal", false)
		if backdrop.Visible then
			UiMotion.playModalClose(shellWindow, nil, function()
				if not modalOpen then
					backdrop.Visible = false
				end
			end)
		else
			backdrop.Visible = false
		end
		if player:GetAttribute(FULL_SAFE_OWNER_ATTR) == FULL_SAFE_OWNER then
			player:SetAttribute(FULL_SAFE_OWNER_ATTR, nil)
			player:SetAttribute(FULL_SAFE_ATTR, false)
		end
	end
	syncRail()
end

local function hideForOtherOwner()
	local owner = player:GetAttribute(FULL_SAFE_OWNER_ATTR)
	if owner ~= nil and owner ~= FULL_SAFE_OWNER then
		skillOpenSeq += 1
		if modalOpen then
			modalOpen = false
			UiMotion.setBlurOwner("EquipmentModal", false)
			backdrop.Visible = false
			syncRail()
		end
	end
end

-- Re-derives every size that depends on the live canvas / safe area. Positions of the window stay anchored
-- at (0.5, 0) + modalTop so the Roblox TopBar is never covered.
local function applyShellLayout()
	shellLayout = computeShellLayout()
	shellWindow.AnchorPoint = Vector2.new(0.5, 0)
	shellWindow.Position = UDim2.new(0.5, 0, 0, shellLayout.modalTop)
	shellWindow.Size = UDim2.fromOffset(shellLayout.modalWidth, shellLayout.modalHeight)
	shellHeader.Size = UDim2.new(1, -METRICS.headerInset * 2, 0, shellLayout.headerHeight - METRICS.headerInset)
	shellBody.Position = UDim2.fromOffset(14, shellLayout.headerHeight + METRICS.bodyTopGap)
	shellBody.Size = UDim2.new(1, -28, 1, -(shellLayout.headerHeight + METRICS.bodyTopGap + METRICS.bodyBottomGap))
	toastLabel.Size = UDim2.fromOffset(math.max(240, shellLayout.modalWidth - 600 - 520), 40)

	leftColumn.Size = UDim2.new(0, shellLayout.leftColWidth, 1, 0)
	centerColumn.Position = UDim2.fromOffset(shellLayout.leftColWidth + METRICS.columnGap, 0)
	centerColumn.Size = UDim2.new(0, shellLayout.centerColWidth, 1, 0)
	rightColumn.Position =
		UDim2.fromOffset(shellLayout.leftColWidth + shellLayout.centerColWidth + METRICS.columnGap * 2, 0)
	rightColumn.Size = UDim2.new(0, shellLayout.rightColWidth, 1, 0)

	-- Left board: square 4x2 armor + 5x1 accessory tiles, weapon hero takes the leftover band (clamped), the
	-- remaining slack is spread as even gaps so no dead void opens between sections.
	local bodyHeight = shellLayout.modalHeight - (shellLayout.headerHeight + METRICS.bodyTopGap + METRICS.bodyBottomGap)
	local innerWidth = shellLayout.leftColWidth - METRICS.cardPad * 2
	local innerHeight = bodyHeight - METRICS.cardPad * 2
	local gap = METRICS.gridGap
	local pad = METRICS.sectionPad
	local armorSide = math.floor((innerWidth - pad * 2 - gap * 3) / 4)
	local accessorySide = math.floor((innerWidth - pad * 2 - gap * 4) / 5)
	local sectionChrome = pad * 2 + METRICS.sectionHeader + 6
	local armorSectionHeight = sectionChrome + armorSide * 2 + gap
	local accessorySectionHeight = sectionChrome + accessorySide
	local fixed = METRICS.sectionHeader + armorSectionHeight + accessorySectionHeight
	local free = innerHeight - fixed
	local heroHeight = math.clamp(free - gap * 3, METRICS.heroMin, METRICS.heroMax)
	local sectionGap = math.clamp(math.floor((free - heroHeight) / 3), gap, METRICS.sectionGapMax)
	boardMetrics.heroHeight = heroHeight
	boardMetrics.armorSide = armorSide
	boardMetrics.accessorySide = accessorySide
	boardList.Padding = UDim.new(0, sectionGap)
	ui.weaponHost.Size = UDim2.new(1, 0, 0, heroHeight)
	ui.armorSection.Size = UDim2.new(1, 0, 0, armorSectionHeight)
	ui.armorGrid.CellSize = UDim2.fromOffset(armorSide, armorSide)
	ui.accessorySection.Size = UDim2.new(1, 0, 0, accessorySectionHeight)
	ui.accessoryGrid.CellSize = UDim2.fromOffset(accessorySide, accessorySide)

	-- Right bag: tile size accounts for the 4px scroll padding so the configured column count never wraps.
	local bagInner = shellLayout.rightColWidth - METRICS.cardPad * 2 - METRICS.sectionPad * 2 - 8
	local bagTile = math.floor((bagInner - (shellLayout.bagColumns - 1) * METRICS.gridGap) / shellLayout.bagColumns)
	ui.bagGrid.CellSize = UDim2.fromOffset(bagTile, bagTile)
	ui.bagGrid.FillDirectionMaxCells = shellLayout.bagColumns

	local statsPad = METRICS.cardPad
	local togglePillWidth = math.floor(shellLayout.centerColWidth * 0.56)
	ui.viewHost.Size = UDim2.fromOffset(togglePillWidth, 40)
	ui.statsTitle.Size = UDim2.new(1, -(togglePillWidth + statsPad * 2 + 10), 0, 32)
end

local modal = {
	setTitle = function(_self: any, _title: string) end,
	setBadge = function(_self: any, _badgeText: string?) end,
	open = function(_self: any)
		if not modalOpen then
			applyShellLayout()
			setModalOpen(true)
		end
	end,
	close = function(_self: any)
		if not modalOpen then
			return
		end
		local tree = skillTreeView
		if activeTab == "Skills" and tree ~= nil and tree:isDirty() then
			tree:requestDiscardConfirm(function()
				if modalOpen then
					setModalOpen(false)
					SoundManager.playCue("UiClose")
				end
			end)
			return
		end
		setModalOpen(false)
		SoundManager.playCue("UiClose")
	end,
	confirmIfSkillDirty = function(_self: any, proceed: () -> ())
		local tree = skillTreeView
		if activeTab == "Skills" and tree ~= nil and tree:isDirty() then
			tree:requestDiscardConfirm(proceed)
		else
			proceed()
		end
	end,
	isOpen = function(_self: any): boolean
		return modalOpen
	end,
	destroy = function(_self: any)
		setModalOpen(false)
		UiMotion.setBlurOwner("EquipmentModal", false)
		if backdrop.Parent ~= nil then
			backdrop:Destroy()
		end
	end,
}

local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local function trackDynamic(connection: RBXScriptConnection)
	table.insert(dynamicConnections, connection)
end

local function rememberButton(button: PopButton.PopButtonHandle)
	table.insert(liveButtons, button)
end

local function clearDynamic()
	for _, connection in dynamicConnections do
		connection:Disconnect()
	end
	table.clear(dynamicConnections)
	for _, tile in liveTiles do
		tile:destroy()
	end
	table.clear(liveTiles)
	for _, button in liveButtons do
		button:destroy()
	end
	table.clear(liveButtons)
end

local function wipe(frame: Instance, preserve: Instance?)
	for _, child in frame:GetChildren() do
		if preserve ~= nil and child == preserve then
			continue
		end
		local keepLayout = child:IsA("UIListLayout") or child:IsA("UIPadding") or child:IsA("UIGridLayout")
		if not keepLayout then
			child:Destroy()
		end
	end
end

-- Centered icon stamped on top of a PopButton face (UiCloseX / UiLock / UiUnlock).
local function mountButtonIcon(handle: PopButton.PopButtonHandle, iconId: number, sizePx: number): ImageLabel?
	local host = handle.button.Parent
	if host == nil then
		return nil
	end
	local stamp = Instance.new("ImageLabel")
	stamp.Name = "ButtonIcon"
	stamp.AnchorPoint = Vector2.new(0.5, 0.5)
	stamp.Position = UDim2.new(0.5, 0, 0.46, 0)
	stamp.Size = UDim2.fromOffset(sizePx, sizePx)
	stamp.BackgroundTransparency = 1
	stamp.BorderSizePixel = 0
	stamp.ScaleType = Enum.ScaleType.Fit
	stamp.Active = false
	stamp.ZIndex = 5
	stamp.Parent = host
	if not HudIconUtil.applyIcon(stamp, iconId) then
		stamp:Destroy()
		return nil
	end
	return stamp
end

type SegmentHandle = {
	button: TextButton,
	setText: (text: string) -> (),
	setActive: (active: boolean) -> (),
}

-- Equal-width segmented tab inside a PanelInset bar. The active segment shows a glossy Pop skin.
local function makeSegment(
	parent: Instance,
	name: string,
	index: number,
	count: number,
	activeSkin: UITheme.SkinKey,
	dynamic: boolean,
	onActivated: () -> ()
): SegmentHandle
	local holder = Instance.new("Frame")
	holder.Name = name
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Position = UDim2.new((index - 1) / count, 1, 0, 0)
	holder.Size = UDim2.new(1 / count, -2, 1, 0)
	holder.Active = false
	holder.ZIndex = 4
	holder.Parent = parent

	local face = Instance.new("ImageLabel")
	face.Name = "Face"
	face.Size = UDim2.fromScale(1, 1)
	face.BorderSizePixel = 0
	face.Active = false
	face.Visible = false
	face.ZIndex = 4
	UITheme.applySkin(face, activeSkin)
	face.Parent = holder

	local button = Instance.new("TextButton")
	button.Name = "Button"
	button.Size = UDim2.fromScale(1, 1)
	button.BackgroundTransparency = 1
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Font = Enum.Font.GothamBold
	button.Text = ""
	button.TextColor3 = COLOR.textMuted
	button.TextXAlignment = Enum.TextXAlignment.Center
	button.TextYAlignment = Enum.TextYAlignment.Center
	button.ZIndex = 5
	ResponsiveCanvas.fitText(button, 20, 8)
	local segmentPadding = Instance.new("UIPadding")
	segmentPadding.PaddingTop = UDim.new(0, 3)
	segmentPadding.PaddingBottom = UDim.new(0, 8)
	segmentPadding.PaddingLeft = UDim.new(0, 8)
	segmentPadding.PaddingRight = UDim.new(0, 8)
	segmentPadding.Parent = button
	local textStroke = UITheme.applyStroke(button, COLOR.strokeColor, UIThemeTokens.STROKES.text, 0)
	textStroke.Enabled = false
	button.Parent = holder

	local connection = button.Activated:Connect(onActivated)
	if dynamic then
		trackDynamic(connection)
	else
		track(connection)
	end

	return {
		button = button,
		setText = function(text: string)
			button.Text = text
		end,
		setActive = function(active: boolean)
			face.Visible = active
			textStroke.Enabled = active
			button.TextColor3 = if active then COLOR.textPrimary else COLOR.textMuted
		end,
	}
end

local function fireAction(action: string, body: { [string]: any })
	actionRemote:FireServer(action, body)
end

local function fireWeapon(uid: string?)
	SoundManager.playCue("UiClick")
	local body: { [string]: any } = {}
	if uid ~= nil then
		body.weaponUid = uid
	end
	fireAction("EquipWeapon", body)
end

local function fireArmor(slot: string, uid: string?)
	SoundManager.playCue("UiClick")
	local body: { [string]: any } = {
		slot = slot,
	}
	if uid ~= nil then
		body.armorUid = uid
	end
	fireAction("EquipArmor", body)
end

local function fireAccessory(slot: string, uid: string?)
	SoundManager.playCue("UiClick")
	local body: { [string]: any } = {
		equipSlot = slot,
	}
	if uid ~= nil then
		body.accessoryUid = uid
	end
	fireAction("EquipAccessory", body)
end

-- Single atomic request: the server picks and equips the best loadout in one transaction.
local function fireAutoEquipBest()
	SoundManager.playCue("UiClick")
	fireAction("AutoEquipBest", {})
end

local function addActionRow(
	parent: Instance,
	order: number,
	title: string,
	detail: string,
	buttonText: string,
	enabled: boolean,
	onActivated: () -> ()
)
	local row = UITheme.createPanel("Card", "ActionRow", parent)
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -8, 0, 96)

	local titleLabel =
		makeLabel(row, "Title", UDim2.fromOffset(16, 8), UDim2.new(1, -216, 0, 32), 26, Enum.TextXAlignment.Left)
	titleLabel.Text = title
	local detailLabel =
		makeLabel(row, "Detail", UDim2.fromOffset(16, 42), UDim2.new(1, -216, 0, 44), 20, Enum.TextXAlignment.Left)
	detailLabel.Text = detail
	detailLabel.TextColor3 = COLOR.textMuted

	local button = PopButton.create({
		name = "RowAction",
		parent = row,
		size = UDim2.fromOffset(168, 56),
		position = UDim2.new(1, -16, 0.5, 0),
		anchorPoint = Vector2.new(1, 0.5),
		variant = "Primary",
		text = buttonText,
		maxTextSize = 26,
		minTextSize = 20,
		onActivated = onActivated,
	})
	button:setEnabled(enabled)
	rememberButton(button)
end

local function statName(statKey: string): string
	local key = STAT_NAME_KEYS[statKey]
	if key == nil then
		return ""
	end
	return tr(key)
end

local function queueRefresh()
	task.defer(function()
		if not cleaned then
			refreshGear()
		end
	end)
end

local function chooseGear(category: GearCategory, uid: string)
	selectedGear = {
		category = category,
		uid = uid,
	}
	centerView = "Inspector"
	SoundManager.playCue("UiClick")
	queueRefresh()
end

local function resolveInspect(snapshot: Snapshot): InspectItem?
	local picked = selectedGear
	if picked == nil then
		return nil
	end
	if picked.category == "Weapon" then
		local item = findWeapon(snapshot, picked.uid)
		if item == nil then
			selectedGear = nil
			return nil
		end
		return {
			category = "Weapon",
			uid = item.uid,
			templateId = item.templateId,
			gradeId = item.gradeId,
			itemLevel = item.itemLevel,
			slot = "Weapon",
			locked = item.locked,
			affixes = item.affixes,
			legacyText = weaponStat(item.templateId),
			title = weaponTitle(item.templateId),
		}
	elseif picked.category == "Armor" then
		local item = findArmor(snapshot, picked.uid)
		if item == nil then
			selectedGear = nil
			return nil
		end
		return {
			category = "Armor",
			uid = item.uid,
			templateId = item.templateId,
			gradeId = item.gradeId,
			itemLevel = item.itemLevel,
			slot = item.slot,
			locked = item.locked,
			affixes = item.affixes,
			legacyText = armorStat(item.templateId),
			title = armorTitle(item.templateId),
		}
	end
	local item = findAccessory(snapshot, picked.uid)
	if item == nil then
		selectedGear = nil
		return nil
	end
	return {
		category = "Accessory",
		uid = item.uid,
		templateId = item.templateId,
		gradeId = item.gradeId,
		itemLevel = item.itemLevel,
		slot = item.slot,
		locked = item.locked,
		affixes = item.affixes,
		legacyText = accessoryStat(item),
		title = accessoryTitle(item.templateId),
	}
end

local function inspectSlotText(snapshot: Snapshot, item: InspectItem): string
	if item.category == "Weapon" then
		return tr(LocalizationKeys.Equip_Section_Weapon)
	elseif item.category == "Armor" then
		return slotLabel(item.slot)
	end
	local held = slotHolding(snapshot.equippedAccessories, item.uid)
	if held ~= nil then
		return slotLabel(held)
	end
	if item.slot == "Ring" then
		return tr(LocalizationKeys.Equip_Slot_Ring)
	end
	return slotLabel(item.slot)
end

local function itemEquipped(snapshot: Snapshot, item: InspectItem): boolean
	if item.category == "Weapon" then
		return snapshot.equippedWeaponUid == item.uid
	elseif item.category == "Armor" then
		return snapshot.equippedArmor[item.slot] == item.uid
	end
	return slotHolding(snapshot.equippedAccessories, item.uid) ~= nil
end

local function toggleEquip(item: InspectItem)
	if item.category == "Weapon" then
		if latest.equippedWeaponUid == item.uid then
			fireWeapon(nil)
		else
			fireWeapon(item.uid)
		end
		return
	end
	if item.category == "Armor" then
		if latest.equippedArmor[item.slot] == item.uid then
			fireArmor(item.slot, nil)
		else
			fireArmor(item.slot, item.uid)
		end
		return
	end
	local held = slotHolding(latest.equippedAccessories, item.uid)
	if held ~= nil then
		fireAccessory(held, nil)
	elseif item.slot == "Ring" then
		fireAccessory(preferredRing, item.uid)
	else
		fireAccessory(accessoryTarget(item.slot, latest.equippedAccessories), item.uid)
	end
end

local function catalogTier(category: GearCategory, templateId: number): number?
	if category == "Weapon" then
		local entry = catalog.weaponsById[templateId]
		return if entry ~= nil then entry.tier else nil
	elseif category == "Armor" then
		local entry = catalog.armorsById[templateId]
		return if entry ~= nil then entry.tier else nil
	end
	local entry = catalog.accessoriesById[templateId]
	return if entry ~= nil then entry.tier else nil
end

local function summaryItem(
	category: GearCategory,
	uid: string,
	templateId: number,
	slot: string,
	gradeId: number,
	affixes: { AffixView }
): EquipmentUiRules.GearSummaryItem
	return {
		uid = uid,
		category = category,
		templateId = templateId,
		slot = slot,
		gradeId = gradeId,
		tier = catalogTier(category, templateId),
		affixes = affixes :: any,
	}
end

local function attackSum(affixes: { AffixView }): number
	local total = 0
	for _, entry in affixes do
		if entry.statKey == "AttackPower" then
			total += entry.value
		end
	end
	return total
end

local function gradeTextColor(gradeId: number): Color3
	return UITheme.color(UIThemeTokens.getGradeStyle(gradeId).textHex)
end

-- Stat icon (9035..9046) pinned to the left of a row; returns nil when the stat has no dedicated icon.
local function mountStatIcon(parent: Instance, statKey: string, sizePx: number, x: number): ImageLabel?
	local iconId = HudIconUtil.StatIconByKey[statKey]
	local stat = Instance.new("ImageLabel")
	stat.Name = "StatIcon"
	stat.AnchorPoint = Vector2.new(0, 0.5)
	stat.Position = UDim2.new(0, x, 0.5, 0)
	stat.Size = UDim2.fromOffset(sizePx, sizePx)
	stat.BackgroundTransparency = 1
	stat.BorderSizePixel = 0
	stat.ScaleType = Enum.ScaleType.Fit
	stat.Active = false
	stat.ZIndex = 5
	stat.Parent = parent
	if iconId == nil or not HudIconUtil.applyIcon(stat, iconId) then
		stat:Destroy()
		return nil
	end
	return stat
end

local function newTile(options: GradeCard.SlotTileOptions): GradeCard.SlotTileHandle
	local tile = GradeCard.createSlot(options)
	table.insert(liveTiles, tile)
	return tile
end

local function formatDelta(row: EquipmentUiRules.InlineAffixDiffRow): string
	if row.direction == "Same" then
		return ""
	end
	local magnitude = math.abs(row.delta)
	local body = if row.isPercent
		then string.format("%.1f%%", math.clamp(magnitude * 100, 0, 100))
		else BigNumberRules.format(magnitude)
	if row.direction == "Up" then
		return "▲ +" .. body
	end
	return "▼ -" .. body
end

local function directionColor(direction: EquipmentUiRules.DiffDirection): Color3
	if direction == "Up" then
		return COLOR.accentEmerald
	elseif direction == "Down" then
		return COLOR.accentCrimson
	end
	return COLOR.textMuted
end

local function masteryTextForEquipped(snapshot: Snapshot): string?
	local equipped = findWeapon(snapshot, snapshot.equippedWeaponUid)
	if equipped == nil then
		return nil
	end
	local template = catalog.weaponsById[equipped.templateId]
	local weaponType = if template ~= nil then template.weaponType else activeWeaponType
	local points = masteryByWeapon[weaponType] or 0
	return tr(LocalizationKeys.Hud_Mastery, {
		pct = formatPct(points * masteryPctPerPoint),
	})
end

local function polishEmptySlotLabels(host: Instance)
	for _, child in host:GetChildren() do
		local caption = child:FindFirstChild("SlotLabel")
		if caption ~= nil and caption:IsA("TextLabel") then
			caption.Size = UDim2.new(1, -4, 0, 18)
			caption.TextTruncate = Enum.TextTruncate.None
			caption.TextWrapped = false
			ResponsiveCanvas.fitText(caption, 14, 6)
		end
	end
end

local function restoreScrollY(scroll: ScrollingFrame, savedY: number, canvasHeight: number)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	scroll.CanvasSize = UDim2.fromOffset(0, canvasHeight)
	local windowY = scroll.AbsoluteWindowSize.Y
	if windowY <= 0 then
		windowY = scroll.AbsoluteSize.Y
	end
	local maxScrollY = math.max(0, canvasHeight - windowY)
	scroll.CanvasPosition = Vector2.new(0, math.clamp(savedY, 0, maxScrollY))
end

local function attachItemLevelBadge(tileRoot: GuiObject, itemLevel: number?)
	local lv = if type(itemLevel) == "number" and itemLevel >= 1 then math.clamp(math.floor(itemLevel), 1, 99) else 1
	local badge = Instance.new("Frame")
	badge.Name = "ItemLevelBadge"
	badge.AnchorPoint = Vector2.new(0, 0)
	badge.Position = UDim2.fromOffset(4, 4)
	badge.Size = UDim2.fromOffset(46, 20)
	badge.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
	badge.BackgroundTransparency = 0.15
	badge.BorderSizePixel = 0
	badge.Active = false
	badge.ZIndex = 8
	UITheme.applyCorner(badge, 6)
	UITheme.applyStroke(badge, COLOR.strokeColor, 1.5, 0)
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = COLOR.affixGold
	label.Text = tr(LocalizationKeys.Equip_ItemLevel_Badge, { level = lv })
	label.AutoLocalize = false
	label.Active = false
	label.ZIndex = 9
	ResponsiveCanvas.fitText(label, 14, 8)
	label.Parent = badge
	badge.Parent = tileRoot
end

local function attachSlotLockOverlay(tileRoot: GuiObject, unlockFloor: number?)
	local overlay = Instance.new("Frame")
	overlay.Name = "SlotLockOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(8, 12, 22)
	overlay.BackgroundTransparency = 0.28
	overlay.BorderSizePixel = 0
	overlay.Active = true
	overlay.ZIndex = 12
	UITheme.applyCorner(overlay, UIThemeTokens.CORNERS.slot)

	local padlock = Instance.new("ImageLabel")
	padlock.Name = "Padlock"
	padlock.AnchorPoint = Vector2.new(0.5, 0.5)
	padlock.Position = UDim2.fromScale(0.5, 0.36)
	padlock.Size = UDim2.fromOffset(28, 28)
	padlock.BackgroundTransparency = 1
	padlock.ScaleType = Enum.ScaleType.Fit
	padlock.Active = false
	padlock.ZIndex = 13
	HudIconUtil.applyIcon(padlock, HudIconUtil.Ids.UiLock)
	padlock.Parent = overlay

	local hint = Instance.new("TextLabel")
	hint.Name = "UnlockHint"
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -4)
	hint.Size = UDim2.new(1, -6, 0, 22)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.GothamBlack
	hint.TextColor3 = COLOR.accentAmber
	hint.Text = if unlockFloor ~= nil then tr(LocalizationKeys.Equip_Slot_LockedHint, { floor = unlockFloor }) else ""
	hint.AutoLocalize = false
	hint.Active = false
	hint.ZIndex = 13
	ResponsiveCanvas.fitText(hint, 14, 8)
	UITheme.applyStroke(hint, COLOR.strokeColor, 1.5, 0)
	hint.Parent = overlay

	overlay.Parent = tileRoot
end

local GearView = {}

local function setChip(key: string, valueText: string, valueColor: Color3)
	local view = chipViews[key]
	if view == nil then
		return
	end
	view.name.Text = UITheme.sectionText(statName(key))
	view.value.Text = valueText
	view.value.TextColor3 = valueColor
end

function GearView.buildStatChips(snapshot: Snapshot)
	local summary = EquipmentUiRules.formatContinuousSummary(snapshot.totalStats :: any, critRateCap)
	setChip("AttackPower", summary.attackText, COLOR.textPrimary)
	setChip("CritRate", summary.critRatePctText, if summary.critCapped then COLOR.accentEmerald else COLOR.textPrimary)
	setChip("MaxHP", summary.maxHpText, COLOR.textPrimary)
	setChip("Defense", summary.defenseText .. " (" .. summary.defenseDrPctText .. ")", COLOR.textPrimary)
end

function GearView.buildBoard(snapshot: Snapshot, equippedWeapon: OwnedWeapon?)
	local weaponGrade: number? = nil
	if equippedWeapon ~= nil then
		weaponGrade = equippedWeapon.gradeId
	end

	-- Weapon hero: grade-framed banner, 1:1 icon box on the left, stacked title / ATK / Mastery on the right.
	local hero = Instance.new("ImageButton")
	hero.Name = "WeaponSlot"
	hero.Size = UDim2.fromScale(1, 1)
	hero.AutoButtonColor = false
	hero.Active = equippedWeapon ~= nil
	local heroSkin: UITheme.SkinKey = if weaponGrade ~= nil then UITheme.gradeSkinKey(weaponGrade) else "SlotEmpty"
	UITheme.applySkin(hero, heroSkin)
	hero.Parent = ui.weaponHost

	local boxSide = boardMetrics.heroHeight - 24
	local weaponSelected = selectedGear ~= nil and equippedWeapon ~= nil and selectedGear.uid == equippedWeapon.uid
	local weaponTile = newTile({
		name = "WeaponIcon",
		parent = hero,
		size = UDim2.fromOffset(boxSide, boxSide),
		gradeId = weaponGrade,
		templateId = if equippedWeapon ~= nil then equippedWeapon.templateId else nil,
		emptyIconId = HudIconUtil.Ids.SlotEmptyWeapon,
		selected = weaponSelected,
		locked = equippedWeapon ~= nil and equippedWeapon.locked,
	})
	weaponTile.root.AnchorPoint = Vector2.new(0, 0.5)
	weaponTile.root.Position = UDim2.new(0, 12, 0.5, 0)

	local textX = 12 + boxSide + 18
	local textSize = UDim2.new(1, -(textX + 14), 0.22, 0)
	local weaponName = makeLabel(hero, "Name", UDim2.new(0, textX, 0.08, 0), textSize, 30, Enum.TextXAlignment.Left)
	local weaponMeta = makeLabel(hero, "Meta", UDim2.new(0, textX, 0.31, 0), textSize, 20, Enum.TextXAlignment.Left)
	local weaponAtk = makeLabel(hero, "Attack", UDim2.new(0, textX, 0.53, 0), textSize, 24, Enum.TextXAlignment.Left)
	local weaponMastery =
		makeLabel(hero, "Mastery", UDim2.new(0, textX, 0.75, 0), textSize, 22, Enum.TextXAlignment.Left)
	weaponMeta.TextColor3 = COLOR.textMuted
	weaponAtk.TextColor3 = COLOR.affixGold
	weaponMastery.TextColor3 = COLOR.masteryColor
	local masteryText = masteryTextForEquipped(snapshot)
	ui.weaponMasteryLabel = if masteryText ~= nil then weaponMastery else nil

	if equippedWeapon == nil then
		weaponName.Text = tr(LocalizationKeys.Equip_Section_Weapon)
		weaponMeta.Text = tr(LocalizationKeys.Equip_Empty_Slot)
	else
		local weaponUid = equippedWeapon.uid
		local template = catalog.weaponsById[equippedWeapon.templateId]
		weaponName.Text = weaponTitle(equippedWeapon.templateId)
		weaponName.TextColor3 = gradeTextColor(equippedWeapon.gradeId)
		weaponMeta.Text = gradeLabel(equippedWeapon.gradeId)
		local attackValue = attackSum(equippedWeapon.affixes)
		if attackValue <= 0 and template ~= nil then
			attackValue = template.baseDamage
		end
		weaponAtk.Text = tr(LocalizationKeys.Equip_Stat_Summary, {
			name = statName("AttackPower"),
			value = "+" .. BigNumberRules.format(math.max(attackValue, 0)),
		})
		weaponMastery.Text = masteryText or ""
		trackDynamic(hero.Activated:Connect(function()
			chooseGear("Weapon", weaponUid)
		end))
	end

	local highestCleared = snapshot.highestClearedFloor
	if equippedWeapon ~= nil then
		attachItemLevelBadge(weaponTile.root, equippedWeapon.itemLevel)
	end
	for index, slot in ARMOR_SLOTS do
		local lockState = EquipmentUiRules.getSlotLockState(slot, highestCleared)
		local armor = findArmor(snapshot, snapshot.equippedArmor[slot])
		local onPress: (() -> ())? = nil
		if not lockState.locked and armor ~= nil then
			local armorUid = armor.uid
			onPress = function()
				chooseGear("Armor", armorUid)
			end
		end
		local tile = newTile({
			name = slot,
			parent = ui.armorHost,
			layoutOrder = index,
			square = true,
			gradeId = if not lockState.locked and armor ~= nil then armor.gradeId else nil,
			templateId = if not lockState.locked and armor ~= nil then armor.templateId else nil,
			emptyIconId = HudIconUtil.EmptySlotBySlot[slot],
			slotLabel = slotLabel(slot),
			selected = not lockState.locked and armor ~= nil and selectedGear ~= nil and selectedGear.uid == armor.uid,
			locked = not lockState.locked and armor ~= nil and armor.locked,
			onActivated = onPress,
		})
		if lockState.locked then
			attachSlotLockOverlay(tile.root, lockState.unlockFloor)
		elseif armor ~= nil then
			attachItemLevelBadge(tile.root, armor.itemLevel)
		end
	end

	for index, slot in ACCESSORY_EQUIP_SLOTS do
		local lockState = EquipmentUiRules.getSlotLockState(slot, highestCleared)
		local accessory = findAccessory(snapshot, snapshot.equippedAccessories[slot])
		local onPress: (() -> ())? = nil
		if not lockState.locked and accessory ~= nil then
			local accessoryUid = accessory.uid
			onPress = function()
				chooseGear("Accessory", accessoryUid)
			end
		end
		local tile = newTile({
			name = slot,
			parent = ui.accessoryHost,
			layoutOrder = index,
			square = true,
			gradeId = if not lockState.locked and accessory ~= nil then accessory.gradeId else nil,
			templateId = if not lockState.locked and accessory ~= nil then accessory.templateId else nil,
			emptyIconId = HudIconUtil.EmptySlotBySlot[slot],
			slotLabel = slotLabel(slot),
			selected = not lockState.locked
				and accessory ~= nil
				and selectedGear ~= nil
				and selectedGear.uid == accessory.uid,
			locked = not lockState.locked and accessory ~= nil and accessory.locked,
			onActivated = onPress,
		})
		if lockState.locked then
			attachSlotLockOverlay(tile.root, lockState.unlockFloor)
		elseif accessory ~= nil then
			attachItemLevelBadge(tile.root, accessory.itemLevel)
		end
	end

	polishEmptySlotLabels(ui.armorHost)
	polishEmptySlotLabels(ui.accessoryHost)
end

local function addAffixRow(scroll: ScrollingFrame, order: number, row: EquipmentUiRules.InlineAffixDiffRow)
	local rowHeight = math.floor(shellLayout.stagedRowHeight * 0.62)
	local frame = Instance.new("Frame")
	frame.Name = "AffixRow"
	frame.LayoutOrder = order
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = UDim2.new(1, 0, 0, rowHeight)
	frame.Active = false
	frame.Parent = scroll

	local iconSize = math.floor(rowHeight * 0.66)
	mountStatIcon(frame, row.statKey, iconSize, 4)
	local nameX = iconSize + 14
	local fontSize = shellLayout.stagedTitleSize
	local name = makeLabel(
		frame,
		"Name",
		UDim2.fromOffset(nameX, 0),
		UDim2.new(0.5, -nameX, 1, 0),
		fontSize,
		Enum.TextXAlignment.Left
	)
	local label = statName(row.statKey)
	if row.isFixed then
		label = tr(LocalizationKeys.Equip_Affix_FixedTag) .. " " .. label
		name.TextColor3 = COLOR.affixGold
	end
	name.Text = label

	if row.isStaged then
		local beforeLv = math.floor(row.stageBeforeLv or 0)
		local afterLv = math.floor(row.stageAfterLv or 0)
		local maxLv = math.floor(row.stageMaxLv or 0)
		local beforeText = tr(LocalizationKeys.Equip_Stage_Level, { level = beforeLv, max = maxLv })
		local afterText = tr(LocalizationKeys.Equip_Stage_Level, { level = afterLv, max = maxLv })
		local extra = ""
		local color = COLOR.textPrimary
		if (row.stageAfterExcess or 0) > 0 then
			extra = " " .. tr(LocalizationKeys.Equip_Stage_Excess, { n = math.floor(row.stageAfterExcess or 0) })
			color = COLOR.accentCrimson
		elseif afterLv >= maxLv and maxLv > 0 then
			extra = " " .. tr(LocalizationKeys.Equip_Stage_MaxPerk)
			color = COLOR.affixGold
		elseif row.direction == "Down" then
			color = COLOR.accentCrimson
		elseif row.direction == "Up" then
			color = COLOR.accentEmerald
		end
		local staged = makeLabel(
			frame,
			"Staged",
			UDim2.fromScale(0.5, 0),
			UDim2.new(0.5, -8, 1, 0),
			shellLayout.stagedDescSize,
			Enum.TextXAlignment.Right
		)
		staged.Text = beforeText .. " -> " .. afterText .. extra
		staged.TextColor3 = color
		return
	end

	local valueText = if row.isPercent
		then string.format("%.1f%%", math.clamp(row.candidateValue * 100, 0, 100))
		else BigNumberRules.format(math.max(row.candidateValue, 0))
	local value = makeLabel(
		frame,
		"Value",
		UDim2.fromScale(0.5, 0),
		UDim2.new(0.24, 0, 1, 0),
		fontSize,
		Enum.TextXAlignment.Right
	)
	value.Text = valueText
	value.TextColor3 = if row.isFixed then COLOR.affixGold else COLOR.textPrimary
	local diff = makeLabel(
		frame,
		"Diff",
		UDim2.fromScale(0.74, 0),
		UDim2.new(0.26, -8, 1, 0),
		shellLayout.stagedDescSize,
		Enum.TextXAlignment.Right
	)
	diff.Text = formatDelta(row)
	diff.TextColor3 = directionColor(row.direction)
end

function GearView.buildInspector(
	snapshot: Snapshot,
	detail: InspectItem?,
	equippedMap: { [string]: EquipmentUiRules.GearSummaryItem }
)
	local pad = METRICS.cardPad
	local headerHeight = METRICS.inspectHeaderHeight
	local equippedNow = detail ~= nil and itemEquipped(snapshot, detail)

	if detail == nil then
		local hint = makeLabel(
			ui.inspectorHost,
			"Hint",
			UDim2.fromOffset(pad + 6, pad + 6),
			UDim2.new(1, -(pad + 6) * 2, 0, 60),
			22,
			Enum.TextXAlignment.Left
		)
		hint.Text = tr(LocalizationKeys.Equip_Detail_SelectHint)
		hint.TextColor3 = COLOR.textMuted
	else
		local header = Instance.new("Frame")
		header.Name = "InspectHeader"
		header.BackgroundTransparency = 1
		header.BorderSizePixel = 0
		header.Position = UDim2.fromOffset(pad, pad)
		header.Size = UDim2.new(1, -pad * 2, 0, headerHeight)
		header.Active = false
		header.Parent = ui.inspectorHost

		local iconSide = METRICS.inspectIconSize
		newTile({
			name = "InspectIcon",
			parent = header,
			size = UDim2.fromOffset(iconSide, iconSide),
			gradeId = detail.gradeId,
			templateId = detail.templateId,
		})
		local textX = iconSide + 14
		local gradeColor = gradeTextColor(detail.gradeId)
		local title = makeLabel(
			header,
			"Title",
			UDim2.fromOffset(textX, 0),
			UDim2.new(1, -(textX + 56), 0, 38),
			28,
			Enum.TextXAlignment.Left
		)
		title.Text = detail.title
		title.TextColor3 = gradeColor
		local tier = catalogTier(detail.category, detail.templateId)
		local subtitle = makeLabel(
			header,
			"Subtitle",
			UDim2.fromOffset(textX, 42),
			UDim2.new(1, -(textX + 8), 0, 28),
			22,
			Enum.TextXAlignment.Left
		)
		subtitle.Text = joinDot({
			tr(LocalizationKeys.Equip_ItemLevel_Badge, { level = detail.itemLevel or 1 }),
			gradeLabel(detail.gradeId),
			inspectSlotText(snapshot, detail) .. if tier ~= nil then " " .. tostring(tier) else "",
		})
		subtitle.TextColor3 = gradeColor
		if detail.slot == "Charm" then
			local shopOnly = makeLabel(
				header,
				"ShopExclusive",
				UDim2.fromOffset(textX, 72),
				UDim2.new(1, -(textX + 8), 0, 26),
				20,
				Enum.TextXAlignment.Left
			)
			shopOnly.Text = tr(LocalizationKeys.Equip_Label_CharmShopOnly)
			shopOnly.TextColor3 = COLOR.accentAmber
		end

		local pickedItem = detail
		local lockButton = PopButton.create({
			name = "LockToggle",
			parent = header,
			size = UDim2.fromOffset(48, 48),
			position = UDim2.new(1, 0, 0, 0),
			anchorPoint = Vector2.new(1, 0),
			variant = if detail.locked then "Reward" else "Neutral",
			text = "",
			onActivated = function()
				SoundManager.playCue("UiClick")
				fireAction("SetGearLocked", {
					category = pickedItem.category,
					uid = pickedItem.uid,
					locked = not pickedItem.locked,
				})
			end,
		})
		mountButtonIcon(lockButton, if detail.locked then HudIconUtil.Ids.UiLock else HudIconUtil.Ids.UiUnlock, 30)
		rememberButton(lockButton)

		local listTop = pad + headerHeight + 8
		local showRingPick = detail.slot == "Ring" and not equippedNow
		if showRingPick then
			local ringBar = UITheme.createPanel("Inset", "RingBar", ui.inspectorHost)
			ringBar.Position = UDim2.fromOffset(pad, listTop)
			ringBar.Size = UDim2.new(1, -pad * 2, 0, 48)
			local ringHost = Instance.new("Frame")
			ringHost.Name = "Segments"
			ringHost.BackgroundTransparency = 1
			ringHost.BorderSizePixel = 0
			ringHost.Position = UDim2.fromOffset(4, 4)
			ringHost.Size = UDim2.new(1, -8, 1, -8)
			ringHost.Active = false
			ringHost.ZIndex = 3
			ringHost.Parent = ringBar
			local choices: { EquipmentUiRules.RingSlotChoice } = { "RingL", "RingR" }
			for ringIndex, choice in choices do
				local ringChoice = choice
				local segment = makeSegment(ringHost, choice, ringIndex, 2, "BtnAction", true, function()
					preferredRing = ringChoice
					SoundManager.playCue("UiClick")
					queueRefresh()
				end)
				segment.setText(
					tr(
						if choice == "RingL"
							then LocalizationKeys.Equip_Compare_VsRingL
							else LocalizationKeys.Equip_Compare_VsRingR
					)
				)
				segment.setActive(preferredRing == choice)
			end
			listTop += 48 + 8
		end

		local candidate =
			summaryItem(detail.category, detail.uid, detail.templateId, detail.slot, detail.gradeId, detail.affixes)
		local diff = EquipmentUiRules.computeInlineDiff(
			candidate,
			equippedMap,
			snapshot.totalStats.stages :: any,
			snapshot.totalStats.activeSets,
			preferredRing
		)
		local diffScroll = makeScroll(
			ui.inspectorHost,
			"Diff",
			UDim2.fromOffset(pad, listTop),
			UDim2.new(1, -pad * 2, 1, -(listTop + METRICS.actionHeight + pad * 2))
		)
		addList(diffScroll, 4)
		local rowOrder = 0
		if diff.compareEquippedUid == nil then
			local emptyTarget = makeLabel(
				diffScroll,
				"EmptyTarget",
				UDim2.fromOffset(0, 0),
				UDim2.new(1, 0, 0, 30),
				20,
				Enum.TextXAlignment.Left
			)
			emptyTarget.LayoutOrder = rowOrder
			emptyTarget.Text = tr(LocalizationKeys.Equip_Compare_NoEquipped)
			emptyTarget.TextColor3 = COLOR.textMuted
		end
		for _, row in diff.rows do
			rowOrder += 1
			addAffixRow(diffScroll, rowOrder, row)
		end
	end

	-- Bottom CTA bar: two wide 50/50 Pop buttons (EQUIP / UNEQUIP emerald + DISMANTLE crimson).
	local actionRow = Instance.new("Frame")
	actionRow.Name = "DetailActions"
	actionRow.AnchorPoint = Vector2.new(0, 1)
	actionRow.Position = UDim2.new(0, pad, 1, -pad)
	actionRow.Size = UDim2.new(1, -pad * 2, 0, METRICS.actionHeight)
	actionRow.BackgroundTransparency = 1
	actionRow.BorderSizePixel = 0
	actionRow.Active = false
	actionRow.Parent = ui.inspectorHost
	local actionLayout = Instance.new("UIListLayout")
	actionLayout.FillDirection = Enum.FillDirection.Horizontal
	actionLayout.Padding = UDim.new(0, METRICS.gridGap)
	actionLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actionLayout.Parent = actionRow

	local equipButton = PopButton.create({
		name = "EquipToggle",
		parent = actionRow,
		size = UDim2.new(0.5, -METRICS.gridGap / 2, 1, 0),
		layoutOrder = 1,
		variant = "Primary",
		text = tr(if equippedNow then LocalizationKeys.Equip_Btn_Unequip else LocalizationKeys.Equip_Btn_Equip),
		maxTextSize = 24,
		minTextSize = 8,
		onActivated = function()
			if detail ~= nil then
				toggleEquip(detail)
			end
		end,
	})
	equipButton:setEnabled(detail ~= nil)
	rememberButton(equipButton)
	local dismantleButton = PopButton.create({
		name = "DismantleOne",
		parent = actionRow,
		size = UDim2.new(0.5, -METRICS.gridGap / 2, 1, 0),
		layoutOrder = 2,
		variant = "Danger",
		text = tr(LocalizationKeys.Equip_Btn_Dismantle),
		maxTextSize = 24,
		minTextSize = 8,
		onActivated = function()
			if detail == nil then
				return
			end
			SoundManager.playCue("UiClick")
			fireAction("DismantleGear", {
				category = detail.category,
				uids = { detail.uid },
			})
		end,
	})
	dismantleButton:setEnabled(detail ~= nil and not detail.locked and not equippedNow)
	rememberButton(dismantleButton)
end

function GearView.buildAllStats(snapshot: Snapshot)
	local pad = METRICS.cardPad
	local header = makeSectionHeader(
		ui.allStatsHost,
		"StagedHeader",
		UDim2.fromOffset(pad + 4, pad),
		UDim2.new(0.58, 0, 0, 34),
		COLOR.skillHeaderColor
	)
	header.Text = UITheme.sectionText(tr(LocalizationKeys.Equip_Label_StagedSkills))

	local perkBadge = Instance.new("Frame")
	perkBadge.Name = "MaxPerkBadge"
	perkBadge.AnchorPoint = Vector2.new(1, 0)
	perkBadge.Position = UDim2.new(1, -pad, 0, pad + 2)
	perkBadge.Size = UDim2.fromOffset(140, 30)
	perkBadge.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.AccentGold)
	perkBadge.BackgroundTransparency = 0.82
	perkBadge.BorderSizePixel = 0
	perkBadge.Active = false
	perkBadge.ZIndex = 3
	UITheme.applyCorner(perkBadge, UIThemeTokens.CORNERS.badge)
	UITheme.applyStroke(perkBadge, UITheme.color(UIThemeTokens.COLORS.AccentGold), 2, 0)
	perkBadge.Parent = ui.allStatsHost
	local perk =
		makeLabel(perkBadge, "MaxPerk", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 18, Enum.TextXAlignment.Center)
	perk.Text = tr(LocalizationKeys.Equip_Label_MaxPerk)
	perk.TextColor3 = COLOR.affixGold

	local stageScroll = ui.stageScroll
	local savedY = stageScroll.CanvasPosition.Y
	wipe(stageScroll)
	local rowHeight = shellLayout.stagedRowHeight
	local iconSize = math.floor(rowHeight * 0.5)
	local textX = 14 + iconSize + 10
	local lineHeight = math.floor(rowHeight * 0.46)
	local stageRows = EquipmentUiRules.buildStageRows(snapshot.totalStats.stages :: any)
	for index, stage in stageRows do
		local rowFrame = Instance.new("Frame")
		rowFrame.Name = stage.statKey
		rowFrame.LayoutOrder = index
		rowFrame.BackgroundColor3 = UITheme.color("#1B2740")
		rowFrame.BorderSizePixel = 0
		rowFrame.Size = UDim2.new(1, 0, 0, rowHeight)
		rowFrame.Active = false
		UITheme.applyCorner(rowFrame, UIThemeTokens.CORNERS.badge)
		rowFrame.Parent = stageScroll

		local accentColor = if stage.status == "Excess"
			then COLOR.accentCrimson
			elseif stage.status == "Max" then COLOR.affixGold
			elseif stage.status == "Growing" then COLOR.accentEmerald
			else COLOR.textMuted
		local accent = Instance.new("Frame")
		accent.Name = "Accent"
		accent.Position = UDim2.fromOffset(4, 8)
		accent.Size = UDim2.new(0, 4, 1, -16)
		accent.BackgroundColor3 = accentColor
		accent.BorderSizePixel = 0
		accent.Active = false
		accent.Parent = rowFrame
		UITheme.applyCorner(accent, 2)
		mountStatIcon(rowFrame, stage.statKey, iconSize, 14)

		local title = makeLabel(
			rowFrame,
			"Title",
			UDim2.new(0, textX, 0, 4),
			UDim2.new(0.4, -textX, 0, lineHeight),
			shellLayout.stagedTitleSize,
			Enum.TextXAlignment.Left
		)
		title.Text = statName(stage.statKey)
		local pips = makeLabel(
			rowFrame,
			"Pips",
			UDim2.new(0.4, 0, 0, 4),
			UDim2.new(0.28, 0, 0, lineHeight),
			shellLayout.stagedDescSize,
			Enum.TextXAlignment.Left
		)
		pips.Text = stage.pipsText
		pips.TextColor3 = if stage.status == "Excess" or stage.status == "Max"
			then COLOR.affixGold
			elseif stage.status == "Growing" then COLOR.accentEmerald
			else COLOR.textMuted
		local levelText = tr(LocalizationKeys.Equip_Stage_Level, {
			level = math.floor(stage.effectiveLevel),
			max = math.floor(stage.maxLevel),
		})
		local badgeText = levelText
		local badgeColor = COLOR.textMuted
		if stage.status == "Excess" then
			badgeText = tr(LocalizationKeys.Equip_Stage_Excess, { n = math.floor(stage.excessPoints) })
			badgeColor = COLOR.accentCrimson
		elseif stage.status == "Max" or stage.maxPerkActive then
			badgeText = tr(LocalizationKeys.Equip_Stage_MaxPerk)
			badgeColor = COLOR.affixGold
		elseif stage.status == "Growing" then
			badgeColor = COLOR.textPrimary
		end
		local level = makeLabel(
			rowFrame,
			"Level",
			UDim2.new(0.68, 0, 0, 4),
			UDim2.new(0.32, -12, 0, lineHeight),
			shellLayout.stagedTitleSize,
			Enum.TextXAlignment.Right
		)
		level.Text = badgeText
		level.TextColor3 = badgeColor

		local effect = ""
		if stage.statKey == "MythicDropDouble" and stage.effectiveLevel >= 1 then
			effect = tr(LocalizationKeys.Stat_MythicDropDouble_Desc)
		elseif stage.effectValue > 0 then
			effect = string.format("+%.0f%%", stage.effectValue * 100)
		end
		local desc = makeLabel(
			rowFrame,
			"Desc",
			UDim2.new(0, textX, 0, math.floor(rowHeight * 0.5)),
			UDim2.new(1, -(textX + 12), 0, lineHeight),
			shellLayout.stagedDescSize,
			Enum.TextXAlignment.Left
		)
		desc.Text = effect
		desc.TextColor3 = if stage.status == "Excess"
			then COLOR.accentCrimson
			elseif stage.maxPerkActive then COLOR.affixGold
			else COLOR.textMuted
	end
	local totalHeight = #stageRows * rowHeight + math.max(0, #stageRows - 1) * 6 + 12
	restoreScrollY(stageScroll, savedY, totalHeight)
end

function GearView.buildBag(snapshot: Snapshot)
	local sortButton = PopButton.create({
		name = "GradeSort",
		parent = ui.sortHost,
		size = UDim2.fromScale(1, 1),
		variant = "Reward",
		text = tr(LocalizationKeys.Equip_Sort_Grade) .. if gradeSortDesc then " ↓" else " ↑",
		maxTextSize = 20,
		minTextSize = 8,
		onActivated = function()
			gradeSortDesc = not gradeSortDesc
			SoundManager.playCue("UiClick")
			queueRefresh()
		end,
	})
	rememberButton(sortButton)

	local filters: { { id: GearFilter, key: string } } = {
		{ id = "All", key = LocalizationKeys.Equip_Filter_All },
		{ id = "Weapon", key = LocalizationKeys.Equip_Filter_Weapon },
		{ id = "Armor", key = LocalizationKeys.Equip_Filter_Armor },
		{ id = "Accessory", key = LocalizationKeys.Equip_Filter_Accessory },
	}
	for index, filter in filters do
		local filterId = filter.id
		local segment = makeSegment(ui.filterHost, "Filter" .. filterId, index, #filters, "BtnAction", true, function()
			if gearFilter ~= filterId then
				gearFilter = filterId
				SoundManager.playCue("UiClick")
				queueRefresh()
			end
		end)
		segment.setText(tr(filter.key))
		segment.setActive(gearFilter == filterId)
	end

	type BagEntry = {
		category: GearCategory,
		uid: string,
		gradeId: number,
		itemLevel: number?,
		templateId: number,
		locked: boolean,
		equipped: boolean,
	}
	local entries: { BagEntry } = {}
	local function pushEntry(entry: BagEntry)
		if gearFilter ~= "All" and gearFilter ~= entry.category then
			return
		end
		table.insert(entries, entry)
	end
	for _, weapon in snapshot.weapons do
		pushEntry({
			category = "Weapon",
			uid = weapon.uid,
			gradeId = weapon.gradeId,
			itemLevel = weapon.itemLevel,
			templateId = weapon.templateId,
			locked = weapon.locked,
			equipped = snapshot.equippedWeaponUid == weapon.uid,
		})
	end
	for _, armor in snapshot.armors do
		pushEntry({
			category = "Armor",
			uid = armor.uid,
			gradeId = armor.gradeId,
			itemLevel = armor.itemLevel,
			templateId = armor.templateId,
			locked = armor.locked,
			equipped = snapshot.equippedArmor[armor.slot] == armor.uid,
		})
	end
	for _, accessory in snapshot.accessories do
		pushEntry({
			category = "Accessory",
			uid = accessory.uid,
			gradeId = accessory.gradeId,
			itemLevel = accessory.itemLevel,
			templateId = accessory.templateId,
			locked = accessory.locked,
			equipped = slotHolding(snapshot.equippedAccessories, accessory.uid) ~= nil,
		})
	end
	table.sort(entries, function(a: BagEntry, b: BagEntry): boolean
		if a.gradeId ~= b.gradeId then
			if gradeSortDesc then
				return a.gradeId > b.gradeId
			end
			return a.gradeId < b.gradeId
		end
		return a.uid < b.uid
	end)
	for index, entry in entries do
		local category = entry.category
		local uid = entry.uid
		local tile = newTile({
			name = "BagTile",
			parent = ui.bagScroll,
			layoutOrder = index,
			square = true,
			gradeId = entry.gradeId,
			templateId = entry.templateId,
			selected = selectedGear ~= nil and selectedGear.uid == uid,
			equipped = entry.equipped,
			locked = entry.locked,
			onActivated = function()
				chooseGear(category, uid)
			end,
		})
		attachItemLevelBadge(tile.root, entry.itemLevel)
	end
	ui.emptyLabel.Visible = #entries == 0
	ui.emptyLabel.Text = tr(LocalizationKeys.Equip_Empty_Inventory)

	local halfWidth = UDim2.new(0.5, -METRICS.gridGap / 2, 1, 0)
	local autoBest = PopButton.create({
		name = "AutoBest",
		parent = ui.utilityHost,
		size = halfWidth,
		layoutOrder = 1,
		variant = "Reward",
		text = tr(LocalizationKeys.Equip_Btn_AutoBest),
		maxTextSize = 24,
		minTextSize = 8,
		onActivated = fireAutoEquipBest,
	})
	rememberButton(autoBest)
	local batchCategory: GearCategory? = if gearFilter ~= "All"
		then gearFilter
		elseif selectedGear ~= nil then selectedGear.category
		else nil
	local batch = PopButton.create({
		name = "BatchDismantle",
		parent = ui.utilityHost,
		size = halfWidth,
		layoutOrder = 2,
		variant = "Danger",
		text = tr(LocalizationKeys.Equip_Btn_BatchDismantle),
		maxTextSize = 24,
		minTextSize = 8,
		onActivated = function()
			if batchCategory == nil then
				return
			end
			SoundManager.playCue("UiClick")
			fireAction("DismantleGearByGrade", {
				category = batchCategory,
				maxGradeId = 2,
			})
		end,
	})
	batch:setEnabled(batchCategory ~= nil)
	rememberButton(batch)
end

local viewInner = Instance.new("Frame")
viewInner.Name = "Segments"
viewInner.BackgroundTransparency = 1
viewInner.BorderSizePixel = 0
viewInner.Position = UDim2.fromOffset(4, 4)
viewInner.Size = UDim2.new(1, -8, 1, -8)
viewInner.Active = false
viewInner.ZIndex = 3
viewInner.Parent = ui.viewHost

local inspectorSeg = makeSegment(viewInner, "InspectorTab", 1, 2, "BtnPrimary", false, function()
	if centerView == "Inspector" then
		return
	end
	centerView = "Inspector"
	SoundManager.playCue("UiClick")
	refreshGear()
end)
local allStatsSeg = makeSegment(viewInner, "AllStatsTab", 2, 2, "BtnAction", false, function()
	if centerView == "AllStats" then
		return
	end
	centerView = "AllStats"
	SoundManager.playCue("UiClick")
	refreshGear()
end)

local function buildGear(snapshot: Snapshot)
	GearView.buildStatChips(snapshot)
	inspectorSeg.setActive(centerView == "Inspector")
	allStatsSeg.setActive(centerView == "AllStats")
	ui.inspectorHost.Visible = centerView == "Inspector"
	ui.allStatsHost.Visible = centerView == "AllStats"

	local equippedMap: { [string]: EquipmentUiRules.GearSummaryItem } = {}
	local equippedWeapon = findWeapon(snapshot, snapshot.equippedWeaponUid)
	if equippedWeapon ~= nil then
		equippedMap.Weapon = summaryItem(
			"Weapon",
			equippedWeapon.uid,
			equippedWeapon.templateId,
			"Weapon",
			equippedWeapon.gradeId,
			equippedWeapon.affixes
		)
	end
	for _, slot in ARMOR_SLOTS do
		local armor = findArmor(snapshot, snapshot.equippedArmor[slot])
		if armor ~= nil then
			equippedMap[slot] =
				summaryItem("Armor", armor.uid, armor.templateId, armor.slot, armor.gradeId, armor.affixes)
		end
	end
	for _, slot in ACCESSORY_EQUIP_SLOTS do
		local accessory = findAccessory(snapshot, snapshot.equippedAccessories[slot])
		if accessory ~= nil then
			equippedMap[slot] = summaryItem(
				"Accessory",
				accessory.uid,
				accessory.templateId,
				accessory.slot,
				accessory.gradeId,
				accessory.affixes
			)
		end
	end

	GearView.buildBoard(snapshot, equippedWeapon)
	if centerView == "Inspector" then
		GearView.buildInspector(snapshot, resolveInspect(snapshot), equippedMap)
	else
		GearView.buildAllStats(snapshot)
	end
	GearView.buildBag(snapshot)
end

local function buildCraft(snapshot: Snapshot)
	local materials = numericMap(snapshot.materials)
	local wallet: CraftingRules.CraftWalletState = {
		hunterLevel = snapshot.hunterLevel,
		gold = snapshot.gold,
		materials = materials,
	}
	materialHeader.Text = tr(LocalizationKeys.Equip_Section_Materials)
	local chunks: { string } = {
		tr(LocalizationKeys.Equip_Cost_Gold, {
			amount = BigNumberRules.format(snapshot.gold),
		}),
	}
	for _, itemId in MATERIAL_IDS do
		local entry = catalog.itemsById[itemId]
		if entry ~= nil then
			local have = materials[itemId] or 0
			table.insert(chunks, itemName(entry.nameKey) .. " " .. tostring(math.floor(have)))
		end
	end
	materialBody.Text = table.concat(chunks, "  ")

	local order = 1
	for _, entry in catalog.weaponList do
		local recipe = entry.recipe
		if recipe.canCraft == false then
			continue
		end
		local templateId = entry.id
		local affordable = CraftingRules.canCraft(wallet, recipe.craftHunterLv, recipe.craftGold, recipe.craftMats)
		local detail = joinDot({
			tr(LocalizationKeys.Equip_Section_Weapon),
			tr(LocalizationKeys.Equip_Req_Level, { level = recipe.craftHunterLv }),
			tr(LocalizationKeys.Equip_Cost_Gold, { amount = BigNumberRules.format(recipe.craftGold) }),
			matLine(materials, recipe.craftMats),
		})
		addActionRow(
			craftScroll,
			order,
			itemName(entry.nameKey),
			detail,
			tr(LocalizationKeys.Equip_Btn_Craft),
			affordable,
			function()
				fireAction("CraftWeapon", { templateId = templateId })
			end
		)
		order += 1
	end
	for _, entry in catalog.armorList do
		local recipe = entry.recipe
		local templateId = entry.id
		local affordable = CraftingRules.canCraft(wallet, recipe.unlockHunterLv, recipe.craftGold, recipe.craftMats)
		local detail = joinDot({
			slotLabel(entry.slot),
			tr(LocalizationKeys.Equip_Req_Level, { level = recipe.unlockHunterLv }),
			tr(LocalizationKeys.Equip_Cost_Gold, { amount = BigNumberRules.format(recipe.craftGold) }),
			matLine(materials, recipe.craftMats),
		})
		addActionRow(
			craftScroll,
			order,
			itemName(entry.nameKey),
			detail,
			tr(LocalizationKeys.Equip_Btn_Craft),
			affordable,
			function()
				fireAction("CraftArmor", { templateId = templateId })
			end
		)
		order += 1
	end
end

local function inDungeonNow(): boolean
	local floorId = player:GetAttribute("ActiveFloor")
	return type(floorId) == "number" and floorId > 0
end

do
	local tree = SkillTreeView.create(skillPage, catalog, {
		onApply = function(ranksPayload: { [string]: number })
			fireAction("ApplySkillTree", { ranks = ranksPayload })
		end,
		onReset = function()
			fireAction("ResetSkillTree", {})
		end,
		onSummary = function()
			skillHeader.refresh()
		end,
	})
	tree:setLayoutMode(isCompactSkillLayout())
	skillTreeView = tree
end

local function showToast(message: string, color: Color3)
	toastToken += 1
	local token = toastToken
	toastLabel.Text = message
	toastLabel.TextColor3 = color
	toastLabel.Visible = true
	task.delay(TOAST_SECONDS, function()
		if token == toastToken and not cleaned then
			toastLabel.Visible = false
		end
	end)
end

local function presentToast(view: SyncView)
	if not view.ok or view.inventoryFull then
		SoundManager.playCue("UiError")
		local messageKey = if view.inventoryFull
			then LocalizationKeys.Equip_Err_InventoryFull
			else errorKey(view.reason)
		showToast(tr(messageKey), COLOR.accentCrimson)
		return
	end
	if view.lastAction == "DismantleGear" or view.lastAction == "DismantleGearByGrade" then
		local result = view.dismantleResult
		if result == nil or #result.dismantledUids == 0 then
			return
		end
		SoundManager.playCue("Upgrade")
		showToast(
			tr(LocalizationKeys.Equip_Toast_Dismantled, {
				count = #result.dismantledUids,
				gold = BigNumberRules.format(result.goldGained),
			}),
			COLOR.accentEmerald
		)
		return
	end
	if view.lastAction == "ApplySkillTree" then
		SoundManager.playCue("Upgrade")
		showToast(tr(LocalizationKeys.SkillUi_Toast_Applied), COLOR.accentEmerald)
		local tree = skillTreeView
		if tree ~= nil then
			tree:sync(view.snapshot, inDungeonNow(), true)
		end
		return
	end
	if view.lastAction == "ResetSkillTree" then
		SoundManager.playCue("Upgrade")
		showToast(
			tr(LocalizationKeys.SkillUi_Toast_Reset, {
				points = view.refundedSkillPoints or 0,
			}),
			COLOR.accentEmerald
		)
		local tree = skillTreeView
		if tree ~= nil then
			tree:sync(view.snapshot, inDungeonNow(), true)
		end
		return
	end
	if view.lastAction == "CraftWeapon" or view.lastAction == "CraftArmor" or view.lastAction == "UpgradeSkillNode" then
		SoundManager.playCue("Upgrade")
	end
	if view.lastAction == "CraftWeapon" or view.lastAction == "CraftArmor" then
		local crafted = view.crafted
		if crafted == nil then
			return
		end
		local name = if view.lastAction == "CraftWeapon"
			then weaponTitle(crafted.templateId)
			else armorTitle(crafted.templateId)
		local gradeText = gradeLabel(crafted.gradeId)
		if name == "" or gradeText == "" then
			return
		end
		showToast(
			tr(LocalizationKeys.Equip_Toast_Crafted, {
				grade = gradeText,
				name = name,
			}),
			UITheme.color(UIThemeTokens.getGradeStyle(crafted.gradeId).textHex)
		)
	elseif view.lastAction == "UpgradeSkillNode" then
		showToast(tr(LocalizationKeys.Equip_Toast_SkillUpgraded), UITheme.color(UIThemeTokens.COLORS.AccentEmerald))
	end
end

local gearMenu: PopButton.PopButtonHandle
local craftMenu: PopButton.PopButtonHandle
local skillMenu: PopButton.PopButtonHandle
local stepUpMenu: PopButton.PopButtonHandle
local stepUpTitleLabel: TextLabel? = nil
local stepUpPriceLabel: TextLabel? = nil
local stepUpActiveBadge: Frame? = nil
local stepUpActiveBadgeLabel: TextLabel? = nil
local monthlyBoostMenu: PopButton.PopButtonHandle
local quickEquipButton: PopButton.PopButtonHandle
local gearTab: PopButton.PopButtonHandle
local craftTab: PopButton.PopButtonHandle
local skillTab: PopButton.PopButtonHandle

local quickEquipHost = Instance.new("Frame")
quickEquipHost.Name = "QuickEquipToast"
quickEquipHost.AnchorPoint = Vector2.new(0.5, 0)
quickEquipHost.Position = UDim2.new(0.5, 0, 0, 146)
quickEquipHost.Size = UDim2.fromOffset(280, 56)
quickEquipHost.BackgroundTransparency = 1
quickEquipHost.BorderSizePixel = 0
quickEquipHost.Visible = false
quickEquipHost.Active = false
quickEquipHost.ZIndex = 52
quickEquipHost.Parent = canvas.root

quickEquipButton = PopButton.create({
	name = "QuickEquipBest",
	parent = quickEquipHost,
	size = UDim2.fromScale(1, 1),
	variant = "Reward",
	maxTextSize = 22,
	minTextSize = 10,
	onActivated = function()
		quickEquipHost.Visible = false
		fireAutoEquipBest()
	end,
})

local function formatExpMultNumber(mult: number): string
	local roundedInt = math.floor(mult + 0.5)
	if math.abs(mult - roundedInt) < 0.01 then
		return tostring(roundedInt)
	end
	return string.format("%.1f", math.floor(mult * 10 + 0.5) / 10)
end

local function refreshMonetizationButtons()
	local rawTier = player:GetAttribute("ExpPassTier")
	local tier = if type(rawTier) == "number" and rawTier == rawTier then math.clamp(math.floor(rawTier), 0, 5) else 0
	local nextTier = MonetizationRules.getNextStepUpTier(tier)
	local rawExpires = player:GetAttribute("MonthlyBoostExpiresAt")
	local expiresAt = if type(rawExpires) == "number" and rawExpires == rawExpires then rawExpires else 0
	local rawTotalMult = player:GetAttribute("TotalExpMultiplier")
	local totalMult = if type(rawTotalMult) == "number"
			and rawTotalMult == rawTotalMult
			and rawTotalMult > 0
			and rawTotalMult < math.huge
		then rawTotalMult
		else MonetizationRules.getTotalExpMultiplier(tier, expiresAt, os.time())

	stepUpMenu.root.Visible = true
	stepUpMenu:setText("")
	local titleLbl = stepUpTitleLabel
	local priceLbl = stepUpPriceLabel
	local badgeFrame = stepUpActiveBadge
	local badgeLbl = stepUpActiveBadgeLabel
	if nextTier == nil then
		stepUpMenu:setEnabled(false)
		local maxMult = MonetizationRules.getStepUpMultiplier(tier)
		if titleLbl ~= nil then
			titleLbl.Text = tr(LocalizationKeys.Hud_StepUpExp_Max, { mult = maxMult })
		end
		if priceLbl ~= nil then
			priceLbl.Text = tr(LocalizationKeys.Hud_StepUpExp_ActiveBadge, {
				mult = formatExpMultNumber(totalMult),
			})
			priceLbl.TextColor3 = UITheme.color(UIThemeTokens.COLORS.AccentEmerald)
		end
		if badgeFrame ~= nil then
			badgeFrame.Visible = false
		end
	else
		stepUpMenu:setEnabled(true)
		if titleLbl ~= nil then
			titleLbl.Text = tr(LocalizationKeys.Hud_StepUpExp_Title, { mult = nextTier.totalMult })
		end
		if priceLbl ~= nil then
			priceLbl.Text = tr(LocalizationKeys.Hud_StepUpExp_Price, { price = nextTier.priceRobux })
			priceLbl.TextColor3 = UITheme.color(UIThemeTokens.COLORS.AccentGold)
		end
		if badgeFrame ~= nil and badgeLbl ~= nil then
			local showBadge = totalMult > 1.0001
			badgeFrame.Visible = showBadge
			if showBadge then
				badgeLbl.Text = tr(LocalizationKeys.Hud_StepUpExp_ActiveBadge, {
					mult = formatExpMultNumber(totalMult),
				})
			end
		end
	end

	local remainingDays = MonetizationRules.getMonthlyBoostRemainingDays(expiresAt, os.time())
	if remainingDays > 0 then
		monthlyBoostMenu:setText(
			tr(LocalizationKeys.Hud_MonthlyBoost_Active, { days = remainingDays })
				.. " · "
				.. tr(LocalizationKeys.Hud_MonthlyBoost_Extend)
		)
	else
		monthlyBoostMenu:setText(tr(LocalizationKeys.Hud_MonthlyBoost_Btn))
	end
end

local function refreshQuickEquipToast(snapshot: Snapshot)
	quickEquipButton:setText(tr(LocalizationKeys.Equip_Btn_AutoBest))
	local inBossZone = player:GetAttribute("InBossZone") == true
	if modalOpen or inBossZone then
		quickEquipHost.Visible = false
		return
	end
	local weaponSummaries: { EquipmentUiRules.GearSummaryItem } = {}
	for _, weapon in snapshot.weapons do
		local tmpl = catalog.weaponsById[weapon.templateId]
		table.insert(weaponSummaries, {
			uid = weapon.uid,
			category = "Weapon",
			templateId = weapon.templateId,
			slot = "Weapon",
			gradeId = weapon.gradeId,
			itemLevel = weapon.itemLevel,
			tier = if tmpl ~= nil then tmpl.tier else 1,
			weaponType = if tmpl ~= nil then tmpl.weaponType else nil,
			affixes = weapon.affixes :: any,
		})
	end
	local armorSummaries: { EquipmentUiRules.GearSummaryItem } = {}
	for _, armor in snapshot.armors do
		local tmpl = catalog.armorsById[armor.templateId]
		table.insert(armorSummaries, {
			uid = armor.uid,
			category = "Armor",
			templateId = armor.templateId,
			slot = armor.slot,
			gradeId = armor.gradeId,
			itemLevel = armor.itemLevel,
			tier = if tmpl ~= nil then tmpl.tier else 1,
			affixes = armor.affixes :: any,
		})
	end
	local accSummaries: { EquipmentUiRules.GearSummaryItem } = {}
	for _, acc in snapshot.accessories do
		local tmpl = catalog.accessoriesById[acc.templateId]
		table.insert(accSummaries, {
			uid = acc.uid,
			category = "Accessory",
			templateId = acc.templateId,
			slot = acc.slot,
			gradeId = acc.gradeId,
			itemLevel = acc.itemLevel,
			tier = if tmpl ~= nil then tmpl.tier else 1,
			affixes = acc.affixes :: any,
		})
	end
	local preferredType: string? = nil
	local currentWeapon = findWeapon(snapshot, snapshot.equippedWeaponUid)
	if currentWeapon ~= nil then
		local tmpl = catalog.weaponsById[currentWeapon.templateId]
		if tmpl ~= nil then
			preferredType = tmpl.weaponType
		end
	end
	local hasBetter = EquipmentUiRules.hasBetterGearUpgrade(
		weaponSummaries,
		armorSummaries,
		accSummaries,
		snapshot.equippedWeaponUid,
		snapshot.equippedArmor,
		snapshot.equippedAccessories,
		snapshot.highestClearedFloor,
		preferredType
	)
	quickEquipHost.Visible = EquipmentUiRules.shouldShowQuickEquipToast(hasBetter, modalOpen, inBossZone)
end

local function render()
	local snapshot = latest
	local savedBagY = ui.bagScroll.CanvasPosition.Y
	modal:setTitle(tr(LocalizationKeys.Equip_Modal_Title))
	modal:setBadge(tr(LocalizationKeys.Equip_HunterBadge, {
		level = snapshot.hunterLevel,
		sp = snapshot.skillPoints,
	}))
	gearMenu:setText(tr(LocalizationKeys.Menu_Equipment_Btn))
	craftMenu:setText(tr(LocalizationKeys.Menu_Craft_Btn))
	skillMenu:setText(tr(LocalizationKeys.Menu_Skills_Btn))
	refreshMonetizationButtons()
	refreshQuickEquipToast(snapshot)
	gearTab:setText(tr(LocalizationKeys.Menu_Equipment_Btn))
	craftTab:setText(tr(LocalizationKeys.Menu_Craft_Btn))
	skillTab:setText(tr(LocalizationKeys.Menu_Skills_Btn))
	gearTab:setDimmed(activeTab ~= "Gear")
	craftTab:setDimmed(activeTab ~= "Craft")
	skillTab:setDimmed(activeTab ~= "Skills")
	inspectorSeg.setText(tr(LocalizationKeys.Equip_Tab_Inspector))
	allStatsSeg.setText(tr(LocalizationKeys.Equip_Tab_AllStats))
	ui.boardTitle.Text = UITheme.sectionText(tr(LocalizationKeys.Equip_Section_Board))
	ui.armorHeaderLabel.Text = UITheme.sectionText(tr(LocalizationKeys.Equip_Section_Armor))
	ui.accessoryHeaderLabel.Text = UITheme.sectionText(tr(LocalizationKeys.Equip_Section_Accessories))
	ui.statsTitle.Text = UITheme.sectionText(tr(LocalizationKeys.Equip_Section_TotalStats))
	ui.bagTitle.Text = UITheme.sectionText(tr(LocalizationKeys.Equip_Section_Bag))
	goldLabel.Text = BigNumberRules.format(snapshot.gold)
	local ownedCount = #snapshot.weapons + #snapshot.armors + #snapshot.accessories
	capacityLabel.Text = tr(LocalizationKeys.Equip_Bag_Capacity, {
		count = ownedCount,
		max = inventoryMaxTotal,
	})
	capacityLabel.TextColor3 = if ownedCount >= inventoryMaxTotal
		then COLOR.accentCrimson
		elseif ownedCount >= math.floor(inventoryMaxTotal * 0.9) then COLOR.accentAmber
		else COLOR.textPrimary

	ui.weaponMasteryLabel = nil
	clearDynamic()
	wipe(ui.weaponHost)
	wipe(ui.armorHost)
	wipe(ui.accessoryHost)
	wipe(ui.inspectorHost)
	wipe(ui.allStatsHost, ui.stageScroll.Parent)
	wipe(ui.sortHost)
	wipe(ui.filterHost)
	wipe(ui.bagScroll)
	wipe(ui.utilityHost)
	wipe(craftScroll)
	ui.emptyLabel.Visible = false
	gearPage.Visible = activeTab == "Gear"
	craftPage.Visible = activeTab == "Craft"
	skillPage.Visible = activeTab == "Skills"
	local badge = skillPointBadge
	if badge ~= nil then
		badge.Visible = SkillTreeUiRules.hasSpendablePoints(
			snapshot.hunterLevel,
			snapshot.skillPoints,
			numericMap(snapshot.skillRanks),
			skillNodes
		)
	end
	if activeTab == "Gear" then
		buildGear(snapshot)
	elseif activeTab == "Craft" then
		buildCraft(snapshot)
	end
	local tree = skillTreeView
	if activeTab == "Skills" and tree ~= nil then
		tree:sync(snapshot, inDungeonNow(), false)
	end
	skillHeader.refresh()

	local tiles = 0
	for _, child in ui.bagScroll:GetChildren() do
		if child:IsA("GuiObject") then
			tiles += 1
		end
	end
	local columns = math.max(1, ui.bagGrid.FillDirectionMaxCells)
	local rows = math.ceil(tiles / columns)
	local tileHeight = ui.bagGrid.CellSize.Y.Offset
	local tileGap = ui.bagGrid.CellPadding.Y.Offset
	local bagHeight = if rows > 0 then rows * tileHeight + math.max(0, rows - 1) * tileGap + 8 else 0
	restoreScrollY(ui.bagScroll, savedBagY, bagHeight)
end

refreshGear = render

local function runWhenPanelSkinsReady(callback: () -> ())
	skillOpenSeq += 1
	local seq = skillOpenSeq
	if UiAssetPreloader.isPanelSkinsLoaded() then
		callback()
		return
	end
	task.spawn(function()
		UiAssetPreloader.ensurePanelSkinsLoaded(1.5)
		if seq == skillOpenSeq then
			callback()
		end
	end)
end

local function openMenu(tab: TabId)
	if modal:isOpen() and activeTab == tab then
		modal:close()
		return
	end
	local function proceed()
		activeTab = tab
		if tab == "Skills" then
			skillHeader.enter()
		end
		render()
		if not modal:isOpen() then
			modal:open()
			SoundManager.playCue("UiOpen")
		end
	end
	if tab == "Skills" then
		runWhenPanelSkinsReady(proceed)
		return
	end
	skillOpenSeq += 1
	if modal:isOpen() and activeTab == "Skills" then
		modal:confirmIfSkillDirty(proceed)
	else
		proceed()
	end
end

local function selectTab(tab: TabId)
	local function proceed()
		SoundManager.playCue("UiClick")
		activeTab = tab
		if tab == "Skills" then
			skillHeader.enter()
		end
		render()
	end
	if tab == "Skills" then
		runWhenPanelSkinsReady(proceed)
		return
	end
	skillOpenSeq += 1
	if activeTab == "Skills" then
		modal:confirmIfSkillDirty(proceed)
	else
		proceed()
	end
end

gearMenu = PopButton.create({
	name = "GearMenu",
	parent = rail,
	size = menuSize,
	layoutOrder = 1,
	variant = "Primary",
	maxTextSize = 26,
	minTextSize = 8,
	onActivated = function()
		openMenu("Gear")
	end,
})
craftMenu = PopButton.create({
	name = "CraftMenu",
	parent = rail,
	size = menuSize,
	layoutOrder = 2,
	variant = "Action",
	maxTextSize = 26,
	minTextSize = 8,
	onActivated = function()
		openMenu("Craft")
	end,
})
-- Temporarily hide legacy Craft button until Equipment Enhancement revamp.
craftMenu.root.Visible = false
skillMenu = PopButton.create({
	name = "SkillMenu",
	parent = rail,
	size = menuSize,
	layoutOrder = 2,
	variant = "Reward",
	maxTextSize = 26,
	minTextSize = 8,
	onActivated = function()
		openMenu("Skills")
	end,
})
stepUpMenu = PopButton.create({
	name = "StepUpExpMenu",
	parent = rail,
	size = menuSize,
	layoutOrder = 3,
	variant = "Action",
	maxTextSize = 24,
	minTextSize = 8,
	onActivated = function()
		SoundManager.playCue("UiClick")
		if monetizationActionRemote ~= nil then
			monetizationActionRemote:FireServer("PromptStepUpPass")
		end
	end,
})
monthlyBoostMenu = PopButton.create({
	name = "MonthlyBoostMenu",
	parent = rail,
	size = menuSize,
	layoutOrder = 4,
	variant = "Action",
	maxTextSize = 20,
	minTextSize = 8,
	onActivated = function()
		SoundManager.playCue("UiClick")
		if monetizationActionRemote ~= nil then
			monetizationActionRemote:FireServer("PromptMonthlyBoost")
		end
	end,
})

local function mountRailIcon(handle: PopButton.PopButtonHandle, iconId: number)
	local host = handle.button.Parent
	if host == nil then
		return
	end
	local icon = Instance.new("ImageLabel")
	icon.Name = "RailIcon"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 10, 0.5, 0)
	icon.Size = UDim2.fromOffset(44, 44)
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Active = false
	icon.ZIndex = 5
	icon.Parent = host
	local applied = HudIconUtil.applyIcon(icon, iconId)
	icon.Visible = applied
	if not applied then
		return
	end
	local padding = handle.button:FindFirstChildOfClass("UIPadding")
	if padding ~= nil and padding:IsA("UIPadding") then
		padding.PaddingLeft = UDim.new(0, 58)
	end
	handle.button.TextXAlignment = Enum.TextXAlignment.Left
end

mountRailIcon(gearMenu, HudIconUtil.Ids.Equipment)
mountRailIcon(craftMenu, HudIconUtil.Ids.Craft)
mountRailIcon(skillMenu, HudIconUtil.Ids.Skills)
mountRailIcon(stepUpMenu, HudIconUtil.Ids.Mastery)

-- Reference-style "X8 EXP" bold 2-line HUD card with Robux sub-line & active multiplier pill.
do
	local faceHost = stepUpMenu.button.Parent
	if faceHost ~= nil then
		local title = Instance.new("TextLabel")
		title.Name = "StepUpTitle"
		title.BackgroundTransparency = 1
		title.BorderSizePixel = 0
		title.Position = UDim2.new(0, 58, 0, 4)
		title.Size = UDim2.new(1, -66, 0, 27)
		title.Font = Enum.Font.GothamBlack
		title.Text = ""
		title.TextColor3 = COLOR.textPrimary
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextYAlignment = Enum.TextYAlignment.Center
		title.AutoLocalize = false
		title.Active = false
		title.ZIndex = 6
		ResponsiveCanvas.fitText(title, 26, 12)
		UITheme.applyStroke(title, COLOR.strokeColor, UIThemeTokens.STROKES.text, 0)
		title.Parent = faceHost
		stepUpTitleLabel = title

		local price = Instance.new("TextLabel")
		price.Name = "StepUpPrice"
		price.BackgroundTransparency = 1
		price.BorderSizePixel = 0
		price.Position = UDim2.new(0, 58, 0, 30)
		price.Size = UDim2.new(1, -66, 0, 20)
		price.Font = Enum.Font.GothamBold
		price.Text = ""
		price.TextColor3 = UITheme.color(UIThemeTokens.COLORS.AccentGold)
		price.TextXAlignment = Enum.TextXAlignment.Left
		price.TextYAlignment = Enum.TextYAlignment.Center
		price.AutoLocalize = false
		price.Active = false
		price.ZIndex = 6
		ResponsiveCanvas.fitText(price, 18, 10)
		UITheme.applyStroke(price, COLOR.strokeColor, 2, 0)
		price.Parent = faceHost
		stepUpPriceLabel = price
	end

	local badge = Instance.new("Frame")
	badge.Name = "ActiveExpBadge"
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.Position = UDim2.new(1, 6, 0, -8)
	badge.Size = UDim2.fromOffset(78, 22)
	badge.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.AccentEmerald)
	badge.BorderSizePixel = 0
	badge.Visible = false
	badge.Active = false
	badge.ZIndex = 9
	UITheme.applyCorner(badge, 9)
	UITheme.applyStroke(badge, COLOR.strokeColor, 2, 0)
	badge.Parent = stepUpMenu.root

	local badgeLabel = Instance.new("TextLabel")
	badgeLabel.Name = "Label"
	badgeLabel.BackgroundTransparency = 1
	badgeLabel.BorderSizePixel = 0
	badgeLabel.Size = UDim2.fromScale(1, 1)
	badgeLabel.Font = Enum.Font.GothamBlack
	badgeLabel.Text = ""
	badgeLabel.TextColor3 = COLOR.textPrimary
	badgeLabel.TextXAlignment = Enum.TextXAlignment.Center
	badgeLabel.TextYAlignment = Enum.TextYAlignment.Center
	badgeLabel.AutoLocalize = false
	badgeLabel.Active = false
	badgeLabel.ZIndex = 10
	ResponsiveCanvas.fitText(badgeLabel, 15, 9)
	UITheme.applyStroke(badgeLabel, COLOR.strokeColor, 1.8, 0)
	badgeLabel.Parent = badge

	stepUpActiveBadge = badge
	stepUpActiveBadgeLabel = badgeLabel
end

do
	local badge = Instance.new("Frame")
	badge.Name = "SkillPointBadge"
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.Position = UDim2.new(1, 2, 0, -2)
	badge.Size = UDim2.fromOffset(14, 14)
	badge.BackgroundColor3 = COLOR.accentCrimson
	badge.BorderSizePixel = 0
	badge.Visible = false
	badge.ZIndex = 8
	badge.Parent = skillMenu.root
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = badge
	local stroke = Instance.new("UIStroke")
	stroke.Color = UITheme.color("#090D16")
	stroke.Thickness = 2
	stroke.Parent = badge
	skillPointBadge = badge
end

local tabSize = UDim2.fromOffset(176, 52)
gearTab = PopButton.create({
	name = "GearTab",
	parent = tabHost,
	size = tabSize,
	layoutOrder = 1,
	variant = "Primary",
	maxTextSize = 26,
	minTextSize = 8,
	onActivated = function()
		selectTab("Gear")
	end,
})
craftTab = PopButton.create({
	name = "CraftTab",
	parent = tabHost,
	size = tabSize,
	layoutOrder = 2,
	variant = "Action",
	maxTextSize = 26,
	minTextSize = 8,
	onActivated = function()
		selectTab("Craft")
	end,
})
craftTab.root.Visible = false
skillTab = PopButton.create({
	name = "SkillTab",
	parent = tabHost,
	size = tabSize,
	layoutOrder = 3,
	variant = "Reward",
	maxTextSize = 26,
	minTextSize = 8,
	onActivated = function()
		selectTab("Skills")
	end,
})

local closeButton = PopButton.create({
	name = "Close",
	parent = shellHeader,
	size = UDim2.fromOffset(52, 52),
	position = UDim2.new(1, -14, 0.5, 0),
	anchorPoint = Vector2.new(1, 0.5),
	variant = "Danger",
	text = "",
	maxTextSize = 28,
	minTextSize = 8,
	onActivated = function()
		modal:close()
	end,
})
if mountButtonIcon(closeButton, HudIconUtil.Ids.UiCloseX, 30) == nil then
	closeButton:setText("X")
end

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	toastToken += 1
	local stop = stopLocale
	stopLocale = nil
	if stop ~= nil then
		stop()
	end
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	local stopMode = stopInputMode
	stopInputMode = nil
	if stopMode ~= nil then
		stopMode()
	end
	clearDynamic()
	local tree = skillTreeView
	if tree ~= nil then
		tree:destroy()
	end
	skillTreeView = nil
	if player:GetAttribute(FULL_SAFE_OWNER_ATTR) == FULL_SAFE_OWNER then
		player:SetAttribute(FULL_SAFE_OWNER_ATTR, nil)
		player:SetAttribute(FULL_SAFE_ATTR, false)
	end
	closeButton:destroy()
	gearMenu:destroy()
	craftMenu:destroy()
	skillMenu:destroy()
	stepUpMenu:destroy()
	monthlyBoostMenu:destroy()
	quickEquipButton:destroy()
	gearTab:destroy()
	craftTab:destroy()
	skillTab:destroy()
	modal:destroy()
	canvas.destroy()
end

table.insert(
	connections,
	player:GetAttributeChangedSignal("ExpPassTier"):Connect(function()
		refreshMonetizationButtons()
	end)
)
table.insert(
	connections,
	player:GetAttributeChangedSignal("MonthlyBoostExpiresAt"):Connect(function()
		refreshMonetizationButtons()
	end)
)
table.insert(
	connections,
	player:GetAttributeChangedSignal("TotalExpMultiplier"):Connect(function()
		refreshMonetizationButtons()
	end)
)
table.insert(
	connections,
	player:GetAttributeChangedSignal("HighestClearedFloor"):Connect(function()
		local attrCleared = player:GetAttribute("HighestClearedFloor")
		if type(attrCleared) == "number" and attrCleared == attrCleared and attrCleared >= 0 then
			latest.highestClearedFloor = math.floor(attrCleared)
		end
		queueRefresh()
	end)
)
if monetizationStateRemote ~= nil then
	table.insert(
		connections,
		monetizationStateRemote.OnClientEvent:Connect(function()
			refreshMonetizationButtons()
		end)
	)
end

local function sameExceptGold(previous: Snapshot, nextSnapshot: Snapshot): boolean
	if previous.hunterLevel ~= nextSnapshot.hunterLevel or previous.skillPoints ~= nextSnapshot.skillPoints then
		return false
	end
	if previous.equippedWeaponUid ~= nextSnapshot.equippedWeaponUid then
		return false
	end

	local function numberMapSame(a: { [string]: number }, b: { [string]: number }): boolean
		for key, value in a do
			if b[key] ~= value then
				return false
			end
		end
		for key in b do
			if a[key] == nil then
				return false
			end
		end
		return true
	end

	if not numberMapSame(previous.materials, nextSnapshot.materials) then
		return false
	end
	if not numberMapSame(previous.skillRanks, nextSnapshot.skillRanks) then
		return false
	end

	local function stringMapSame(a: { [string]: string }, b: { [string]: string }): boolean
		for key, value in a do
			if b[key] ~= value then
				return false
			end
		end
		for key in b do
			if a[key] == nil then
				return false
			end
		end
		return true
	end

	if not stringMapSame(previous.equippedArmor, nextSnapshot.equippedArmor) then
		return false
	end
	if not stringMapSame(previous.equippedAccessories, nextSnapshot.equippedAccessories) then
		return false
	end

	local function affixesSame(a: { AffixView }, b: { AffixView }): boolean
		if #a ~= #b then
			return false
		end
		for index, row in a do
			local other = b[index]
			if other.statKey ~= row.statKey or other.value ~= row.value or other.isFixed ~= row.isFixed then
				return false
			end
		end
		return true
	end

	if #previous.weapons ~= #nextSnapshot.weapons then
		return false
	end
	for index, weapon in previous.weapons do
		local other = nextSnapshot.weapons[index]
		if
			other.uid ~= weapon.uid
			or other.templateId ~= weapon.templateId
			or other.gradeId ~= weapon.gradeId
			or other.locked ~= weapon.locked
			or not affixesSame(weapon.affixes, other.affixes)
		then
			return false
		end
	end
	if #previous.armors ~= #nextSnapshot.armors then
		return false
	end
	for index, armor in previous.armors do
		local other = nextSnapshot.armors[index]
		if
			other.uid ~= armor.uid
			or other.templateId ~= armor.templateId
			or other.slot ~= armor.slot
			or other.gradeId ~= armor.gradeId
			or other.locked ~= armor.locked
			or not affixesSame(armor.affixes, other.affixes)
		then
			return false
		end
	end
	if #previous.accessories ~= #nextSnapshot.accessories then
		return false
	end
	for index, accessory in previous.accessories do
		local other = nextSnapshot.accessories[index]
		if
			other.uid ~= accessory.uid
			or other.templateId ~= accessory.templateId
			or other.slot ~= accessory.slot
			or other.gradeId ~= accessory.gradeId
			or other.damage ~= accessory.damage
			or other.hp ~= accessory.hp
			or other.criRate ~= accessory.criRate
			or other.locked ~= accessory.locked
			or not affixesSame(accessory.affixes, other.affixes)
		then
			return false
		end
	end

	local previousStats = previous.totalStats
	local nextStats = nextSnapshot.totalStats
	if
		previousStats.damage ~= nextStats.damage
		or previousStats.hp ~= nextStats.hp
		or previousStats.criRate ~= nextStats.criRate
		or previousStats.defense ~= nextStats.defense
		or previousStats.defenseDmgMult ~= nextStats.defenseDmgMult
	then
		return false
	end
	for setId, count in previousStats.activeSets do
		if nextStats.activeSets[setId] ~= count then
			return false
		end
	end
	for setId in nextStats.activeSets do
		if previousStats.activeSets[setId] == nil then
			return false
		end
	end
	for statKey, stage in previousStats.stages do
		local other = nextStats.stages[statKey]
		if
			other == nil
			or other.totalPoints ~= stage.totalPoints
			or other.maxLevel ~= stage.maxLevel
			or other.effectiveLevel ~= stage.effectiveLevel
			or other.excessPoints ~= stage.excessPoints
			or other.effectValue ~= stage.effectValue
			or other.maxPerkActive ~= stage.maxPerkActive
		then
			return false
		end
	end
	for statKey in nextStats.stages do
		if previousStats.stages[statKey] == nil then
			return false
		end
	end
	return true
end

track(stateRemote.OnClientEvent:Connect(function(payload: unknown)
	local view = readSync(payload)
	if view == nil then
		return
	end
	local nextSnapshot = view.snapshot
	local goldOnly = sameExceptGold(latest, nextSnapshot)
	latest = nextSnapshot
	presentToast(view)
	if goldOnly then
		local gold = nextSnapshot.gold
		if gold == gold and gold > -math.huge and gold < math.huge then
			goldLabel.Text = BigNumberRules.format(gold)
		end
		return
	end
	render()
end))
stopLocale = Localization.onChanged(function()
	render()
end)
track(script.Destroying:Connect(cleanup))
track(canvas.onResized(function()
	applyShellLayout()
	local tree = skillTreeView
	if tree ~= nil then
		tree:setLayoutMode(isCompactSkillLayout())
	end
	if modalOpen and not cleaned then
		render()
	end
end))
stopInputMode = InputMode.onChanged(function()
	applyShellLayout()
	local tree = skillTreeView
	if tree ~= nil then
		tree:setLayoutMode(isCompactSkillLayout())
	end
	if modalOpen and not cleaned then
		render()
	end
end)
track(player:GetAttributeChangedSignal("ActiveFloor"):Connect(function()
	local tree = skillTreeView
	if cleaned then
		return
	end
	if tree ~= nil then
		tree:sync(latest, inDungeonNow(), false)
	end
	refreshQuickEquipToast(latest)
end))
track(player:GetAttributeChangedSignal("InBossZone"):Connect(function()
	if cleaned then
		return
	end
	refreshQuickEquipToast(latest)
end))
track(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
	if processed or not modalOpen then
		return
	end
	if input.KeyCode == Enum.KeyCode.Escape then
		modal:close()
	end
end))
track(backdrop.InputBegan:Connect(function(input: InputObject)
	local pointer = input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
	if pointer and not pointInside(shellWindow, input.Position.X, input.Position.Y) then
		modal:close()
	end
end))
track(player:GetAttributeChangedSignal(FULL_SAFE_ATTR):Connect(syncRail))
track(player:GetAttributeChangedSignal(FULL_SAFE_OWNER_ATTR):Connect(hideForOtherOwner))
track(player.CharacterAdded:Connect(function()
	if player:GetAttribute(FULL_SAFE_OWNER_ATTR) ~= FULL_SAFE_OWNER then
		if modalOpen then
			modalOpen = false
			backdrop.Visible = false
			syncRail()
		end
		return
	end
	if modalOpen then
		modal:close()
	else
		player:SetAttribute(FULL_SAFE_OWNER_ATTR, nil)
		player:SetAttribute(FULL_SAFE_ATTR, false)
	end
end))
local idleRemote = if remotes ~= nil then remotes:FindFirstChild(RemoteNames.IdleStateSync) else nil
if idleRemote ~= nil and idleRemote:IsA("RemoteEvent") then
	track(idleRemote.OnClientEvent:Connect(function(payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local body = payload :: { [string]: any }
		local mastery = body.masteryByWeapon
		if type(mastery) == "table" then
			local nextMap: { [string]: number } = {}
			for weaponType, points in mastery :: { [string]: any } do
				if type(weaponType) == "string" and type(points) == "number" then
					nextMap[weaponType] = points
				end
			end
			masteryByWeapon = nextMap
		end
		local weaponType = body.activeWeaponType
		if type(weaponType) == "string" then
			activeWeaponType = weaponType
		end
		local label = ui.weaponMasteryLabel
		local masteryText = masteryTextForEquipped(latest)
		if label ~= nil and label.Parent ~= nil and masteryText ~= nil then
			label.Text = masteryText
		end
		local gold = body.gold
		if type(gold) == "number" and gold == gold and gold > -math.huge and gold < math.huge then
			local safeGold = math.max(gold, 0)
			goldLabel.Text = BigNumberRules.format(safeGold)
			latest.gold = safeGold
		end
	end))
end

if player:GetAttribute(FULL_SAFE_OWNER_ATTR) == nil or player:GetAttribute(FULL_SAFE_OWNER_ATTR) == FULL_SAFE_OWNER then
	player:SetAttribute(FULL_SAFE_OWNER_ATTR, nil)
	player:SetAttribute(FULL_SAFE_ATTR, false)
end
applyShellLayout()
render()
actionRemote:FireServer("RequestSync")
