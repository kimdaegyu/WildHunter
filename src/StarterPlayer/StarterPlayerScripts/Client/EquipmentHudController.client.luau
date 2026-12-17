--!strict
-- Left-middle equipment rail and the Gear / Craft / Skill Tree modal.
-- Every player-facing string comes from LocalizationKeys. Visuals use Style 1 UITheme.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local EquipIconUtil = require(ReplicatedStorage.Core.EquipIconUtil)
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
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local SkillTreeRules = require(ReplicatedStorage.Shared.Rules.SkillTreeRules)
local UITheme = require(script.Parent.UI.UITheme)
local PopButton = require(script.Parent.UI.Components.PopButton)
local SoundManager = require(script.Parent.Systems.SoundManager)

local TOAST_SECONDS = 2.5
local FULL_SAFE_ATTR = "FullSafeModalOpen"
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

local SKILL_STAT_KEYS: { [string]: string } = {
	Skill1Unlock = LocalizationKeys.SkillStat_Skill1Unlock,
	Skill1MoveDistPct = LocalizationKeys.SkillStat_Skill1MoveDistPct,
	Skill1CooldownReducePct = LocalizationKeys.SkillStat_Skill1CooldownReducePct,
	Skill1DamagePct = LocalizationKeys.SkillStat_Skill1DamagePct,
	Skill2Unlock = LocalizationKeys.SkillStat_Skill2Unlock,
	Skill2RangePct = LocalizationKeys.SkillStat_Skill2RangePct,
	Skill2CooldownReducePct = LocalizationKeys.SkillStat_Skill2CooldownReducePct,
	Skill2DamagePct = LocalizationKeys.SkillStat_Skill2DamagePct,
	DodgeCooldownReducePct = LocalizationKeys.SkillStat_DodgeCooldownReducePct,
	PartBreakPct = LocalizationKeys.SkillStat_PartBreakPct,
	StunPct = LocalizationKeys.SkillStat_StunPct,
	MagicFindPct = LocalizationKeys.SkillStat_MagicFindPct,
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
	affixes: { AffixView },
	locked: boolean,
}

type OwnedArmor = {
	uid: string,
	templateId: number,
	slot: string,
	gradeId: number,
	affixes: { AffixView },
	locked: boolean,
}

type OwnedAccessory = {
	uid: string,
	templateId: number,
	slot: string,
	gradeId: number,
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
	slot: string,
	locked: boolean,
	affixes: { AffixView },
	legacyText: string,
	title: string,
}

type Snapshot = {
	hunterLevel: number,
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

local catalog = EquipmentTableLoader.build({
	weapons = TableData.rows("WeaponDataSheet"),
	armorParts = TableData.rows("ArmorPartDataSheet"),
	armorSets = TableData.rows("ArmorSetDataSheet"),
	accessories = TableData.rows("AccessoryDataSheet"),
	skillTree = TableData.rows("SkillTreeDataSheet"),
	grades = TableData.rows("GradeDataSheet"),
	hunterLevels = TableData.rows("HunterLevelDataSheet"),
	items = TableData.rows("ItemDataSheet"),
})
local skillNodes = catalog.skillNodesById :: { [number]: SkillTreeRules.SkillNodeConfig }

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

local function numericMap(source: { [string]: number }): { [number]: number }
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

local function readSnapshot(value: unknown): Snapshot
	local row = if type(value) == "table" then value :: { [string]: any } else {}
	local hunterLevel = readInt(row.hunterLevel)
	local skillPoints = readInt(row.skillPoints)
	local equippedWeaponUid: string? = nil
	if type(row.equippedWeaponUid) == "string" and row.equippedWeaponUid ~= "" then
		equippedWeaponUid = row.equippedWeaponUid
	end
	return {
		hunterLevel = if hunterLevel ~= nil and hunterLevel > 0 then hunterLevel else 1,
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

local function readSync(payload: unknown): SyncView?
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
	}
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

local function skillEffect(node: SkillTreeRules.SkillNodeConfig, rank: number): string
	local key = SKILL_STAT_KEYS[node.statType]
	if key == nil then
		return ""
	end
	return tr(key, {
		pct = formatPct(node.valuePerRank * math.max(1, rank)),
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

local cleaned = false
local stopInputMode: (() -> ())? = nil
local toastToken = 0
local activeTab: TabId = "Gear"
local gearFilter: GearFilter = "All"
local centerView: CenterView = "Inspector"
local preferredRing: EquipmentUiRules.RingSlotChoice = "RingL"
local highlightedSetId: number? = nil
local gradeSortDesc = true
local selectedGear: { category: GearCategory, uid: string }? = nil
local masteryByWeapon: { [string]: number } = {}
local activeWeaponType = "Greatsword"
local latest = readSnapshot(nil)
local refreshGear: () -> () = function() end
local connections: { RBXScriptConnection } = {}
local dynamicConnections: { RBXScriptConnection } = {}
local liveButtons: { PopButton.PopButtonHandle } = {}
local pulseTweens: { Tween } = {}
local stopLocale: (() -> ())? = nil

local textPrimary = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
local textMuted = UITheme.color(UIThemeTokens.COLORS.TextMuted)
local strokeColor = UITheme.color(UIThemeTokens.COLORS.StrokeDark)
local cardColor = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
local insetColor = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
local accentEmerald = UITheme.color(UIThemeTokens.COLORS.AccentEmerald)
local accentCrimson = UITheme.color(UIThemeTokens.COLORS.AccentCrimson)
local accentAmber = UITheme.color(UIThemeTokens.COLORS.AccentAmber)
local affixGold = UITheme.color("#FACC15")

local modalOpen = false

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
	label.TextColor3 = textPrimary
	label.ZIndex = 4
	ResponsiveCanvas.fitText(label, maxSize, 8)
	UITheme.applyStroke(label, strokeColor, UIThemeTokens.STROKES.text, 0)
	label.Parent = parent
	return label
end

local function makeScroll(parent: Instance, name: string, position: UDim2, size: UDim2): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = name
	scroll.BackgroundColor3 = insetColor
	scroll.BorderSizePixel = 0
	scroll.Position = position
	scroll.Size = size
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = 0
	scroll.ScrollBarImageColor3 = UITheme.color(UIThemeTokens.COLORS.StrokeRim)
	scroll.ZIndex = 3
	UITheme.applyCorner(scroll, UIThemeTokens.CORNERS.inset)
	scroll.Parent = parent
	return scroll
end

local function addList(parent: Instance, padding: number): UIListLayout
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, padding)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = parent
	return list
end

local function addPadding(parent: Instance, pixels: number)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, pixels)
	padding.PaddingBottom = UDim.new(0, pixels)
	padding.PaddingLeft = UDim.new(0, pixels)
	padding.PaddingRight = UDim.new(0, pixels)
	padding.Parent = parent
end

local shellLayout = ResponsiveUiRules.computeFullSafeModalLayout(1920, 1080, false)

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

local shellWindow = Instance.new("Frame")
shellWindow.Name = "Window"
shellWindow.AnchorPoint = Vector2.new(0.5, 0.5)
shellWindow.Position = UDim2.fromScale(0.5, 0.5)
shellWindow.Size = UDim2.fromOffset(shellLayout.modalWidth, shellLayout.modalHeight)
shellWindow.Active = true
shellWindow.ClipsDescendants = true
shellWindow.ZIndex = 1
shellWindow.Parent = backdrop
UITheme.applyPanelStyle(shellWindow, {
	corner = UIThemeTokens.CORNERS.modal,
})

local shellHeader = Instance.new("Frame")
shellHeader.Name = "Header"
shellHeader.Size = UDim2.new(1, 0, 0, shellLayout.headerHeight)
shellHeader.BorderSizePixel = 0
shellHeader.Active = false
shellHeader.ZIndex = 3
shellHeader.Parent = shellWindow
local headerPalette = UIThemeTokens.BUTTONS.Reward
UITheme.applyVerticalGradient(shellHeader, headerPalette.top, headerPalette.mid, headerPalette.bottom)

local tabHost = Instance.new("Frame")
tabHost.Name = "Tabs"
tabHost.BackgroundTransparency = 1
tabHost.BorderSizePixel = 0
tabHost.Position = UDim2.fromOffset(16, 14)
tabHost.Size = UDim2.fromOffset(560, 56)
tabHost.Active = false
tabHost.Parent = shellHeader

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 8)
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Parent = tabHost

local goldPill = Instance.new("Frame")
goldPill.Name = "GoldPill"
goldPill.AnchorPoint = Vector2.new(1, 0.5)
goldPill.Position = UDim2.new(1, -292, 0.5, 0)
goldPill.Size = UDim2.fromOffset(168, 44)
goldPill.BackgroundColor3 = accentAmber
goldPill.BorderSizePixel = 0
goldPill.Active = false
goldPill.Parent = shellHeader
UITheme.applyCorner(goldPill, UIThemeTokens.CORNERS.badge)

local goldLabel =
	makeLabel(goldPill, "Gold", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 24, Enum.TextXAlignment.Center)

local capacityPill = Instance.new("Frame")
capacityPill.Name = "CapacityPill"
capacityPill.AnchorPoint = Vector2.new(1, 0.5)
capacityPill.Position = UDim2.new(1, -116, 0.5, 0)
capacityPill.Size = UDim2.fromOffset(168, 44)
capacityPill.BackgroundColor3 = insetColor
capacityPill.BorderSizePixel = 0
capacityPill.Active = false
capacityPill.Parent = shellHeader
UITheme.applyCorner(capacityPill, UIThemeTokens.CORNERS.badge)

local capacityLabel =
	makeLabel(capacityPill, "Capacity", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 22, Enum.TextXAlignment.Center)

local shellBody = Instance.new("Frame")
shellBody.Name = "Body"
shellBody.BackgroundTransparency = 1
shellBody.BorderSizePixel = 0
shellBody.Position = UDim2.fromOffset(14, shellLayout.headerHeight)
shellBody.Size = UDim2.new(1, -28, 1, -(shellLayout.headerHeight + 14))
shellBody.Active = false
shellBody.Parent = shellWindow

local toastLabel = makeLabel(
	shellWindow,
	"Toast",
	UDim2.fromOffset(16, shellLayout.headerHeight - 28),
	UDim2.new(1, -32, 0, 28),
	22,
	Enum.TextXAlignment.Left
)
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
centerColumn.Position = UDim2.fromOffset(shellLayout.leftColWidth + 14, 0)
centerColumn.Size = UDim2.new(0, shellLayout.centerColWidth, 1, 0)
centerColumn.Active = false
centerColumn.Parent = gearPage

local rightColumn = Instance.new("Frame")
rightColumn.Name = "BagColumn"
rightColumn.BackgroundTransparency = 1
rightColumn.BorderSizePixel = 0
rightColumn.Position = UDim2.fromOffset(shellLayout.leftColWidth + shellLayout.centerColWidth + 28, 0)
rightColumn.Size = UDim2.new(0, shellLayout.rightColWidth, 1, 0)
rightColumn.Active = false
rightColumn.Parent = gearPage

local weaponHost = Instance.new("Frame")
weaponHost.Name = "WeaponHero"
weaponHost.BackgroundColor3 = cardColor
weaponHost.BorderSizePixel = 0
weaponHost.Size = UDim2.new(1, 0, 0, 156)
weaponHost.Active = false
weaponHost.Parent = leftColumn
UITheme.applyCorner(weaponHost, UIThemeTokens.CORNERS.inset)

local armorHost = Instance.new("Frame")
armorHost.Name = "ArmorGrid"
armorHost.BackgroundTransparency = 1
armorHost.BorderSizePixel = 0
armorHost.Position = UDim2.fromOffset(0, 164)
armorHost.Size = UDim2.new(1, 0, 1, -280)
armorHost.Active = false
armorHost.Parent = leftColumn
local armorGrid = Instance.new("UIGridLayout")
armorGrid.CellPadding = UDim2.fromOffset(8, 8)
armorGrid.CellSize = UDim2.fromOffset(120, 120)
armorGrid.FillDirectionMaxCells = 4
armorGrid.SortOrder = Enum.SortOrder.LayoutOrder
armorGrid.Parent = armorHost

local setHost = Instance.new("Frame")
setHost.Name = "SetStrip"
setHost.AnchorPoint = Vector2.new(0, 1)
setHost.Position = UDim2.new(0, 0, 1, -108)
setHost.Size = UDim2.new(1, 0, 0, 44)
setHost.BackgroundTransparency = 1
setHost.BorderSizePixel = 0
setHost.Active = false
setHost.Parent = leftColumn
local setLayout = Instance.new("UIListLayout")
setLayout.FillDirection = Enum.FillDirection.Horizontal
setLayout.Padding = UDim.new(0, 8)
setLayout.SortOrder = Enum.SortOrder.LayoutOrder
setLayout.Parent = setHost

local accessoryHost = Instance.new("Frame")
accessoryHost.Name = "AccessoryRail"
accessoryHost.AnchorPoint = Vector2.new(0, 1)
accessoryHost.Position = UDim2.fromScale(0, 1)
accessoryHost.Size = UDim2.new(1, 0, 0, 100)
accessoryHost.BackgroundTransparency = 1
accessoryHost.BorderSizePixel = 0
accessoryHost.Active = false
accessoryHost.Parent = leftColumn
local accessoryGrid = Instance.new("UIGridLayout")
accessoryGrid.CellPadding = UDim2.fromOffset(8, 0)
accessoryGrid.CellSize = UDim2.fromOffset(96, 96)
accessoryGrid.FillDirectionMaxCells = 5
accessoryGrid.SortOrder = Enum.SortOrder.LayoutOrder
accessoryGrid.Parent = accessoryHost

local statsHost = Instance.new("Frame")
statsHost.Name = "TotalStats"
statsHost.BackgroundColor3 = cardColor
statsHost.BorderSizePixel = 0
statsHost.Size = UDim2.new(1, 0, 0, 168)
statsHost.Active = false
statsHost.Parent = centerColumn
UITheme.applyCorner(statsHost, UIThemeTokens.CORNERS.inset)

local viewHost = Instance.new("Frame")
viewHost.Name = "ViewToggle"
viewHost.BackgroundTransparency = 1
viewHost.BorderSizePixel = 0
viewHost.Position = UDim2.fromOffset(10, 8)
viewHost.Size = UDim2.new(1, -20, 0, 44)
viewHost.Active = false
viewHost.Parent = statsHost
local viewLayout = Instance.new("UIListLayout")
viewLayout.FillDirection = Enum.FillDirection.Horizontal
viewLayout.Padding = UDim.new(0, 8)
viewLayout.Parent = viewHost

local chipHost = Instance.new("Frame")
chipHost.Name = "ContinuousChips"
chipHost.BackgroundTransparency = 1
chipHost.BorderSizePixel = 0
chipHost.Position = UDim2.fromOffset(10, 58)
chipHost.Size = UDim2.new(1, -20, 1, -66)
chipHost.Active = false
chipHost.Parent = statsHost
local chipGrid = Instance.new("UIGridLayout")
chipGrid.CellPadding = UDim2.fromOffset(8, 8)
chipGrid.CellSize = UDim2.new(0.5, -4, 0.5, -4)
chipGrid.SortOrder = Enum.SortOrder.LayoutOrder
chipGrid.Parent = chipHost

local function makeChip(name: string, order: number): TextLabel
	local chip = Instance.new("Frame")
	chip.Name = name
	chip.LayoutOrder = order
	chip.BackgroundColor3 = insetColor
	chip.BorderSizePixel = 0
	chip.Parent = chipHost
	UITheme.applyCorner(chip, UIThemeTokens.CORNERS.badge)
	return makeLabel(chip, "Value", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 22, Enum.TextXAlignment.Center)
end

local atkChip = makeChip("Attack", 1)
local critChip = makeChip("Crit", 2)
local hpChip = makeChip("Hp", 3)
local defChip = makeChip("Defense", 4)

local lowerPane = Instance.new("Frame")
lowerPane.Name = "LowerPane"
lowerPane.BackgroundTransparency = 1
lowerPane.BorderSizePixel = 0
lowerPane.Position = UDim2.fromOffset(0, 176)
lowerPane.Size = UDim2.new(1, 0, 1, -176)
lowerPane.Active = false
lowerPane.Parent = centerColumn

local inspectorHost = Instance.new("Frame")
inspectorHost.Name = "Inspector"
inspectorHost.BackgroundColor3 = cardColor
inspectorHost.BorderSizePixel = 0
inspectorHost.Size = UDim2.fromScale(1, 1)
inspectorHost.Active = false
inspectorHost.Parent = lowerPane
UITheme.applyCorner(inspectorHost, UIThemeTokens.CORNERS.inset)

local allStatsHost = Instance.new("Frame")
allStatsHost.Name = "AllStats"
allStatsHost.BackgroundColor3 = cardColor
allStatsHost.BorderSizePixel = 0
allStatsHost.Size = UDim2.fromScale(1, 1)
allStatsHost.Visible = false
allStatsHost.Active = false
allStatsHost.Parent = lowerPane
UITheme.applyCorner(allStatsHost, UIThemeTokens.CORNERS.inset)

local filterHost = Instance.new("Frame")
filterHost.Name = "BagFilters"
filterHost.BackgroundTransparency = 1
filterHost.BorderSizePixel = 0
filterHost.Size = UDim2.new(1, 0, 0, 96)
filterHost.Active = false
filterHost.Parent = rightColumn
local filterLayout = Instance.new("UIListLayout")
filterLayout.FillDirection = Enum.FillDirection.Horizontal
filterLayout.Padding = UDim.new(0, 6)
filterLayout.SortOrder = Enum.SortOrder.LayoutOrder
filterLayout.Wraps = true
filterLayout.Parent = filterHost

local bagScroll = makeScroll(rightColumn, "Inventory", UDim2.fromOffset(0, 104), UDim2.new(1, 0, 1, -172))
bagScroll.BackgroundTransparency = 0.15
local bagGrid = Instance.new("UIGridLayout")
bagGrid.CellPadding = UDim2.fromOffset(12, 12)
bagGrid.CellSize = UDim2.fromOffset(shellLayout.bagTileSize, shellLayout.bagTileSize)
bagGrid.FillDirectionMaxCells = shellLayout.bagColumns
bagGrid.SortOrder = Enum.SortOrder.LayoutOrder
bagGrid.Parent = bagScroll
addPadding(bagScroll, 8)

local bagFade = Instance.new("Frame")
bagFade.Name = "BagFade"
bagFade.AnchorPoint = Vector2.new(0, 1)
bagFade.Position = UDim2.new(0, 0, 1, -68)
bagFade.Size = UDim2.new(1, 0, 0, 36)
bagFade.BackgroundColor3 = UITheme.color("#0F172A")
bagFade.BorderSizePixel = 0
bagFade.Active = false
bagFade.ZIndex = 6
bagFade.Parent = rightColumn
local bagGradient = Instance.new("UIGradient")
bagGradient.Rotation = 90
bagGradient.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(1, 0),
})
bagGradient.Parent = bagFade

local utilityHost = Instance.new("Frame")
utilityHost.Name = "BagActions"
utilityHost.AnchorPoint = Vector2.new(0, 1)
utilityHost.Position = UDim2.fromScale(0, 1)
utilityHost.Size = UDim2.new(1, 0, 0, 56)
utilityHost.BackgroundTransparency = 1
utilityHost.BorderSizePixel = 0
utilityHost.Active = false
utilityHost.Parent = rightColumn
local utilityLayout = Instance.new("UIListLayout")
utilityLayout.FillDirection = Enum.FillDirection.Horizontal
utilityLayout.Padding = UDim.new(0, 8)
utilityLayout.SortOrder = Enum.SortOrder.LayoutOrder
utilityLayout.Parent = utilityHost

local emptyLabel = makeLabel(
	rightColumn,
	"EmptyInventory",
	UDim2.fromOffset(8, 112),
	UDim2.new(1, -16, 0, 48),
	22,
	Enum.TextXAlignment.Left
)
emptyLabel.Visible = false
emptyLabel.ZIndex = 5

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
addPadding(craftScroll, 8)

local skillPage = Instance.new("Frame")
skillPage.Name = "SkillPage"
skillPage.BackgroundTransparency = 1
skillPage.BorderSizePixel = 0
skillPage.Size = UDim2.fromScale(1, 1)
skillPage.Visible = false
skillPage.Active = false
skillPage.Parent = pages

local skillScroll = makeScroll(skillPage, "Nodes", UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1))
addList(skillScroll, 8)
addPadding(skillScroll, 8)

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

local function setModalOpen(open: boolean)
	modalOpen = open
	backdrop.Visible = open
	player:SetAttribute(FULL_SAFE_ATTR, open)
	syncRail()
end

local function applyShellLayout()
	local metrics = canvas.getMetrics()
	shellLayout = ResponsiveUiRules.computeFullSafeModalLayout(
		metrics.virtualWidth,
		metrics.virtualHeight,
		InputMode.get() == "Touch"
	)
	shellWindow.Size = UDim2.fromOffset(shellLayout.modalWidth, shellLayout.modalHeight)
	shellHeader.Size = UDim2.new(1, 0, 0, shellLayout.headerHeight)
	shellBody.Position = UDim2.fromOffset(14, shellLayout.headerHeight)
	shellBody.Size = UDim2.new(1, -28, 1, -(shellLayout.headerHeight + 14))
	toastLabel.Position = UDim2.fromOffset(16, math.max(0, shellLayout.headerHeight - 28))
	leftColumn.Size = UDim2.new(0, shellLayout.leftColWidth, 1, 0)
	centerColumn.Position = UDim2.fromOffset(shellLayout.leftColWidth + 14, 0)
	centerColumn.Size = UDim2.new(0, shellLayout.centerColWidth, 1, 0)
	rightColumn.Position = UDim2.fromOffset(shellLayout.leftColWidth + shellLayout.centerColWidth + 28, 0)
	rightColumn.Size = UDim2.new(0, shellLayout.rightColWidth, 1, 0)
	local accessorySide = math.max(72, math.floor((shellLayout.leftColWidth - 32) / 5))
	accessoryHost.Size = UDim2.new(1, 0, 0, accessorySide)
	accessoryGrid.CellSize = UDim2.fromOffset(accessorySide, accessorySide)
	setHost.Position = UDim2.new(0, 0, 1, -(accessorySide + 8))
	local armorTop = 164
	armorHost.Position = UDim2.fromOffset(0, armorTop)
	armorHost.Size = UDim2.new(1, 0, 1, -(armorTop + accessorySide + 52))
	local armorSide = math.max(64, math.floor((shellLayout.leftColWidth - 24) / 4))
	armorGrid.CellSize = UDim2.fromOffset(armorSide, armorSide)
	bagGrid.CellSize = UDim2.fromOffset(shellLayout.bagTileSize, shellLayout.bagTileSize)
	bagGrid.FillDirectionMaxCells = shellLayout.bagColumns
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
		if modalOpen then
			setModalOpen(false)
			SoundManager.playCue("UiClose")
		end
	end,
	isOpen = function(_self: any): boolean
		return modalOpen
	end,
	destroy = function(_self: any)
		setModalOpen(false)
		if backdrop.Parent ~= nil then
			backdrop:Destroy()
		end
	end,
}

local closeButton = PopButton.create({
	name = "Close",
	parent = shellHeader,
	size = UDim2.fromOffset(48, 48),
	position = UDim2.new(1, -14, 0.5, 0),
	anchorPoint = Vector2.new(1, 0.5),
	variant = "Danger",
	text = "X",
	maxTextSize = 28,
	minTextSize = 8,
	onActivated = function()
		modal:close()
	end,
})

local inspectorToggle = PopButton.create({
	name = "InspectorTab",
	parent = viewHost,
	size = UDim2.fromOffset(180, 40),
	layoutOrder = 1,
	variant = "Primary",
	maxTextSize = 22,
	minTextSize = 8,
	onActivated = function()
		if centerView == "Inspector" then
			return
		end
		centerView = "Inspector"
		SoundManager.playCue("UiClick")
		refreshGear()
	end,
})

local allStatsToggle = PopButton.create({
	name = "AllStatsTab",
	parent = viewHost,
	size = UDim2.fromOffset(180, 40),
	layoutOrder = 2,
	variant = "Neutral",
	maxTextSize = 22,
	minTextSize = 8,
	onActivated = function()
		if centerView == "AllStats" then
			return
		end
		centerView = "AllStats"
		SoundManager.playCue("UiClick")
		refreshGear()
	end,
})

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
	for _, pulse in pulseTweens do
		pulse:Cancel()
	end
	table.clear(pulseTweens)
	for _, button in liveButtons do
		button:destroy()
	end
	table.clear(liveButtons)
end

local function wipe(frame: Instance)
	for _, child in frame:GetChildren() do
		local keepLayout = child:IsA("UIListLayout") or child:IsA("UIPadding") or child:IsA("UIGridLayout")
		if not keepLayout then
			child:Destroy()
		end
	end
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

local function addSection(parent: Instance, order: number, key: string)
	local label =
		makeLabel(parent, "Section", UDim2.fromOffset(0, 0), UDim2.new(1, -8, 0, 34), 32, Enum.TextXAlignment.Left)
	label.LayoutOrder = order
	label.Text = tr(key)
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
	local row = Instance.new("Frame")
	row.Name = "ActionRow"
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -8, 0, 96)
	row.Active = false
	row.Parent = parent

	local titleLabel =
		makeLabel(row, "Title", UDim2.fromOffset(8, 6), UDim2.new(1, -196, 0, 32), 26, Enum.TextXAlignment.Left)
	titleLabel.Text = title
	local detailLabel =
		makeLabel(row, "Detail", UDim2.fromOffset(8, 40), UDim2.new(1, -196, 0, 48), 20, Enum.TextXAlignment.Left)
	detailLabel.Text = detail
	detailLabel.TextColor3 = textMuted

	local button = PopButton.create({
		name = "RowAction",
		parent = row,
		size = UDim2.fromOffset(168, 52),
		position = UDim2.new(1, -8, 0.5, 0),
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

local function setMilestoneText(activeSets: { [number]: number }): string
	local ids: { number } = {}
	for setId, count in activeSets do
		if count >= 2 then
			table.insert(ids, setId)
		end
	end
	table.sort(ids)
	local parts: { string } = {}
	for _, setId in ids do
		local entry = catalog.armorSetsById[setId]
		local count = activeSets[setId]
		if entry ~= nil and count ~= nil then
			local key = if count >= 4 then LocalizationKeys.Equip_Set_Full else LocalizationKeys.Equip_Set_Pair
			table.insert(parts, tr(key, { name = itemName(entry.nameKey) }))
		end
	end
	if #parts == 0 then
		return tr(LocalizationKeys.Equip_Stat_NoSets)
	end
	return table.concat(parts, "  ")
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

local function buildGear(snapshot: Snapshot)
	local summary = EquipmentUiRules.formatContinuousSummary(snapshot.totalStats :: any, critRateCap)
	atkChip.Text = tr(LocalizationKeys.Equip_Stat_Summary, {
		name = statName("AttackPower"),
		value = summary.attackText,
	})
	critChip.Text = tr(LocalizationKeys.Equip_Stat_CritSummary, {
		name = statName("CritRate"),
		pct = summary.critRatePctText,
	})
	critChip.TextColor3 = if summary.critCapped then accentEmerald else textPrimary
	hpChip.Text = tr(LocalizationKeys.Equip_Stat_Summary, {
		name = statName("MaxHP"),
		value = summary.maxHpText,
	})
	defChip.Text = tr(LocalizationKeys.Equip_Stat_DefenseDr, {
		name = statName("Defense"),
		value = summary.defenseText,
		dr = summary.defenseDrPctText,
	})
	inspectorToggle:setVariant(if centerView == "Inspector" then "Primary" else "Neutral")
	allStatsToggle:setVariant(if centerView == "AllStats" then "Primary" else "Neutral")
	inspectorHost.Visible = centerView == "Inspector"
	allStatsHost.Visible = centerView == "AllStats"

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

	local function armorSetId(templateId: number): number?
		local entry = catalog.armorsById[templateId]
		return if entry ~= nil then entry.setId else nil
	end

	local function setCode(setId: number): string
		local entry = catalog.armorSetsById[setId]
		if entry == nil then
			return ""
		end
		if string.find(entry.nameKey, "BoneHunter", 1, true) ~= nil then
			return "BH"
		end
		if string.find(entry.nameKey, "AshWyvern", 1, true) ~= nil then
			return "AW"
		end
		return ""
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
			setId = if category == "Armor" then armorSetId(templateId) else nil,
			affixes = affixes :: any,
		}
	end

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

	local function attackSum(affixes: { AffixView }): number
		local total = 0
		for _, entry in affixes do
			if entry.statKey == "AttackPower" then
				total += entry.value
			end
		end
		return total
	end

	local function squareConstraint(parent: Instance)
		local ratio = Instance.new("UIAspectRatioConstraint")
		ratio.AspectRatio = 1
		ratio.Parent = parent
	end

	local function paintIcon(parent: Instance, templateId: number?)
		local image = Instance.new("ImageLabel")
		image.Name = "Icon"
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromScale(0.5, 0.5)
		image.Size = UDim2.fromScale(0.78, 0.78)
		image.BackgroundTransparency = 1
		image.BorderSizePixel = 0
		image.ScaleType = Enum.ScaleType.Fit
		image.Active = false
		image.ZIndex = 4
		image.Parent = parent
		squareConstraint(image)
		local applied = EquipIconUtil.apply(image, templateId)
		if not applied then
			image.Image = ""
			image.BackgroundColor3 = insetColor
			image.BackgroundTransparency = 0.15
		end
	end

	local function gradeBorder(gui: GuiObject, gradeId: number?, highlighted: boolean, selected: boolean)
		if selected then
			local ring = Instance.new("UIStroke")
			ring.Name = "SelectRing"
			ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			ring.Color = Color3.new(1, 1, 1)
			ring.Thickness = 3
			ring.Parent = gui
		end
		local color = strokeColor
		local thickness = 1
		if gradeId ~= nil then
			color = UITheme.color(UIThemeTokens.getGradeStyle(gradeId).borderHex)
			thickness = UIThemeTokens.STROKES.gradeBorder
		end
		if highlighted then
			color = affixGold
			thickness = math.max(thickness, 3)
		end
		local stroke = UITheme.applyStroke(gui, color, thickness, 0)
		if highlighted then
			local pulse = TweenService:Create(
				stroke,
				TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Transparency = 0.45 }
			)
			pulse:Play()
			table.insert(pulseTweens, pulse)
		end
	end

	local function cornerBadge(parent: Instance, name: string, text: string, xAlign: Enum.TextXAlignment, color: Color3)
		local badge = makeLabel(parent, name, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.28), 16, xAlign)
		badge.Text = text
		badge.TextColor3 = color
		badge.ZIndex = 6
	end

	local function bindPress(button: TextButton, callback: () -> ())
		trackDynamic(button.Activated:Connect(callback))
	end

	local weaponButton = Instance.new("TextButton")
	weaponButton.Name = "WeaponSlot"
	weaponButton.BackgroundTransparency = 1
	weaponButton.BorderSizePixel = 0
	weaponButton.Text = ""
	weaponButton.AutoButtonColor = false
	weaponButton.Size = UDim2.fromScale(1, 1)
	weaponButton.Parent = weaponHost
	local weaponIcon = Instance.new("Frame")
	weaponIcon.Name = "WeaponIcon"
	weaponIcon.Position = UDim2.fromOffset(12, 18)
	weaponIcon.Size = UDim2.fromOffset(120, 120)
	weaponIcon.BackgroundColor3 = insetColor
	weaponIcon.BorderSizePixel = 0
	weaponIcon.Parent = weaponButton
	squareConstraint(weaponIcon)
	UITheme.applyCorner(weaponIcon, UIThemeTokens.CORNERS.inset)
	paintIcon(weaponIcon, if equippedWeapon ~= nil then equippedWeapon.templateId else nil)
	local weaponSelected = selectedGear ~= nil
		and selectedGear.category == "Weapon"
		and equippedWeapon ~= nil
		and selectedGear.uid == equippedWeapon.uid
	gradeBorder(weaponIcon, if equippedWeapon ~= nil then equippedWeapon.gradeId else nil, false, weaponSelected)
	local weaponName = makeLabel(
		weaponButton,
		"Name",
		UDim2.fromOffset(148, 16),
		UDim2.new(1, -164, 0, 36),
		26,
		Enum.TextXAlignment.Left
	)
	local weaponMeta = makeLabel(
		weaponButton,
		"Meta",
		UDim2.fromOffset(148, 54),
		UDim2.new(1, -164, 0, 28),
		20,
		Enum.TextXAlignment.Left
	)
	local weaponAtk = makeLabel(
		weaponButton,
		"Attack",
		UDim2.fromOffset(148, 86),
		UDim2.new(1, -164, 0, 28),
		22,
		Enum.TextXAlignment.Left
	)
	local weaponMastery = makeLabel(
		weaponButton,
		"Mastery",
		UDim2.fromOffset(148, 114),
		UDim2.new(1, -164, 0, 28),
		20,
		Enum.TextXAlignment.Left
	)
	weaponMeta.TextColor3 = textMuted
	weaponMastery.TextColor3 = accentAmber
	if equippedWeapon == nil then
		weaponName.Text = tr(LocalizationKeys.Equip_Section_Weapon)
		weaponMeta.Text = tr(LocalizationKeys.Equip_Empty_Slot)
		weaponAtk.Text = ""
		weaponMastery.Text = ""
	else
		local weaponUid = equippedWeapon.uid
		local template = catalog.weaponsById[equippedWeapon.templateId]
		local weaponType = if template ~= nil then template.weaponType else activeWeaponType
		local points = masteryByWeapon[weaponType] or 0
		weaponName.Text = weaponTitle(equippedWeapon.templateId)
		weaponName.TextColor3 = UITheme.color(UIThemeTokens.getGradeStyle(equippedWeapon.gradeId).textHex)
		weaponMeta.Text = gradeLabel(equippedWeapon.gradeId)
		local attackValue = attackSum(equippedWeapon.affixes)
		if attackValue <= 0 and template ~= nil then
			attackValue = template.baseDamage
		end
		weaponAtk.Text = tr(LocalizationKeys.Equip_Stat_Summary, {
			name = statName("AttackPower"),
			value = BigNumberRules.format(math.max(attackValue, 0)),
		})
		weaponMastery.Text = tr(LocalizationKeys.Hud_Mastery, {
			pct = formatPct(points * masteryPctPerPoint),
		})
		if equippedWeapon.locked then
			cornerBadge(weaponIcon, "Lock", "🔒", Enum.TextXAlignment.Right, accentAmber)
		end
		bindPress(weaponButton, function()
			chooseGear("Weapon", weaponUid)
		end)
	end

	for index, slot in ARMOR_SLOTS do
		local armor = findArmor(snapshot, snapshot.equippedArmor[slot])
		local button = Instance.new("TextButton")
		button.Name = slot
		button.LayoutOrder = index
		button.Text = ""
		button.AutoButtonColor = false
		button.BackgroundColor3 = insetColor
		button.BorderSizePixel = 0
		button.Size = UDim2.fromOffset(96, 96)
		button.Parent = armorHost
		squareConstraint(button)
		UITheme.applyCorner(button, UIThemeTokens.CORNERS.inset)
		local setId = if armor ~= nil then armorSetId(armor.templateId) else nil
		local highlighted = setId ~= nil and highlightedSetId == setId
		local selected = armor ~= nil and selectedGear ~= nil and selectedGear.uid == armor.uid
		gradeBorder(button, if armor ~= nil then armor.gradeId else nil, highlighted, selected)
		paintIcon(button, if armor ~= nil then armor.templateId else nil)
		if setId ~= nil then
			local code = setCode(setId)
			if code ~= "" then
				cornerBadge(button, "SetCode", code, Enum.TextXAlignment.Left, affixGold)
			end
		end
		if armor ~= nil and armor.locked then
			cornerBadge(button, "Lock", "🔒", Enum.TextXAlignment.Right, accentAmber)
		end
		if armor ~= nil then
			local armorUid = armor.uid
			bindPress(button, function()
				chooseGear("Armor", armorUid)
			end)
		end
	end

	local setIds: { number } = {}
	for setId in catalog.armorSetsById do
		table.insert(setIds, setId)
	end
	table.sort(setIds)
	for index, setId in setIds do
		local entry = catalog.armorSetsById[setId]
		local count = snapshot.totalStats.activeSets[setId] or 0
		local code = setCode(setId)
		local labelText = if code ~= ""
			then code .. " " .. tostring(count) .. "/4"
			else tr(LocalizationKeys.Equip_Stat_SetCount, {
				name = if entry ~= nil then itemName(entry.nameKey) else "",
				count = count,
			})
		local pickedId = setId
		local chip = PopButton.create({
			name = "Set" .. tostring(setId),
			parent = setHost,
			size = UDim2.fromOffset(150, 40),
			layoutOrder = index,
			variant = if highlightedSetId == setId then "Reward" else "Neutral",
			text = labelText,
			maxTextSize = 18,
			minTextSize = 8,
			onActivated = function()
				highlightedSetId = if highlightedSetId == pickedId then nil else pickedId
				SoundManager.playCue("UiClick")
				queueRefresh()
			end,
		})
		rememberButton(chip)
	end

	for index, slot in ACCESSORY_EQUIP_SLOTS do
		local accessory = findAccessory(snapshot, snapshot.equippedAccessories[slot])
		local button = Instance.new("TextButton")
		button.Name = slot
		button.LayoutOrder = index
		button.Text = ""
		button.AutoButtonColor = false
		button.BackgroundColor3 = insetColor
		button.BorderSizePixel = 0
		button.Size = UDim2.fromOffset(96, 96)
		button.Parent = accessoryHost
		squareConstraint(button)
		UITheme.applyCorner(button, UIThemeTokens.CORNERS.inset)
		local selected = accessory ~= nil and selectedGear ~= nil and selectedGear.uid == accessory.uid
		gradeBorder(button, if accessory ~= nil then accessory.gradeId else nil, false, selected)
		paintIcon(button, if accessory ~= nil then accessory.templateId else nil)
		if accessory ~= nil and accessory.locked then
			cornerBadge(button, "Lock", "🔒", Enum.TextXAlignment.Right, accentAmber)
		end
		if slot == "Charm" and accessory == nil then
			local hint = makeLabel(
				button,
				"CharmHint",
				UDim2.fromScale(0, 0.62),
				UDim2.fromScale(1, 0.38),
				14,
				Enum.TextXAlignment.Center
			)
			hint.Text = tr(LocalizationKeys.Equip_Label_CharmShopOnly)
			hint.TextColor3 = accentAmber
			hint.ZIndex = 6
		end
		if accessory ~= nil then
			local accessoryUid = accessory.uid
			bindPress(button, function()
				chooseGear("Accessory", accessoryUid)
			end)
		end
	end

	local inspected = resolveInspect(snapshot)
	if centerView == "Inspector" then
		local header = Instance.new("Frame")
		header.Name = "InspectHeader"
		header.BackgroundTransparency = 1
		header.BorderSizePixel = 0
		header.Size = UDim2.new(1, 0, 0, 132)
		header.Parent = inspectorHost
		if inspected == nil then
			local hint = makeLabel(
				header,
				"Hint",
				UDim2.fromOffset(12, 12),
				UDim2.new(1, -24, 1, -24),
				22,
				Enum.TextXAlignment.Left
			)
			hint.Text = tr(LocalizationKeys.Equip_Detail_SelectHint)
			hint.TextColor3 = textMuted
		else
			local icon = Instance.new("Frame")
			icon.Position = UDim2.fromOffset(12, 12)
			icon.Size = UDim2.fromOffset(96, 96)
			icon.BackgroundColor3 = insetColor
			icon.BorderSizePixel = 0
			icon.Parent = header
			squareConstraint(icon)
			UITheme.applyCorner(icon, UIThemeTokens.CORNERS.inset)
			paintIcon(icon, inspected.templateId)
			gradeBorder(icon, inspected.gradeId, false, true)
			local title = makeLabel(
				header,
				"Title",
				UDim2.fromOffset(120, 8),
				UDim2.new(1, -132, 0, 32),
				24,
				Enum.TextXAlignment.Left
			)
			title.Text = inspected.title
			title.TextColor3 = UITheme.color(UIThemeTokens.getGradeStyle(inspected.gradeId).textHex)
			local tier = catalogTier(inspected.category, inspected.templateId)
			local lockText = if inspected.locked
				then tr(LocalizationKeys.Equip_Badge_Locked)
				else tr(LocalizationKeys.Equip_Detail_Unlocked)
			local meta = makeLabel(
				header,
				"Meta",
				UDim2.fromOffset(120, 40),
				UDim2.new(1, -132, 0, 48),
				18,
				Enum.TextXAlignment.Left
			)
			meta.TextColor3 = textMuted
			meta.Text = tr(LocalizationKeys.Equip_Detail_Meta, {
				grade = gradeLabel(inspected.gradeId),
				slot = inspectSlotText(snapshot, inspected) .. if tier ~= nil then " " .. tostring(tier) else "",
				lock = lockText,
			})
			local equippedNow = itemEquipped(snapshot, inspected)
			local showRingPick = inspected.slot == "Ring" and not equippedNow
			if showRingPick then
				local ringRow = Instance.new("Frame")
				ringRow.BackgroundTransparency = 1
				ringRow.Position = UDim2.fromOffset(120, 88)
				ringRow.Size = UDim2.fromOffset(280, 36)
				ringRow.Parent = header
				local ringLayout = Instance.new("UIListLayout")
				ringLayout.FillDirection = Enum.FillDirection.Horizontal
				ringLayout.Padding = UDim.new(0, 6)
				ringLayout.Parent = ringRow
				for ringIndex, choice in
					{ "RingL" :: EquipmentUiRules.RingSlotChoice, "RingR" :: EquipmentUiRules.RingSlotChoice }
				do
					local ringChoice = choice
					local ringButton = PopButton.create({
						name = choice,
						parent = ringRow,
						size = UDim2.fromOffset(132, 34),
						layoutOrder = ringIndex,
						variant = if preferredRing == choice then "Action" else "Neutral",
						text = tr(
							if choice == "RingL"
								then LocalizationKeys.Equip_Compare_VsRingL
								else LocalizationKeys.Equip_Compare_VsRingR
						),
						maxTextSize = 16,
						minTextSize = 8,
						onActivated = function()
							preferredRing = ringChoice
							SoundManager.playCue("UiClick")
							queueRefresh()
						end,
					})
					rememberButton(ringButton)
				end
			end
			local candidate = summaryItem(
				inspected.category,
				inspected.uid,
				inspected.templateId,
				inspected.slot,
				inspected.gradeId,
				inspected.affixes
			)
			local diff = EquipmentUiRules.computeInlineDiff(
				candidate,
				equippedMap,
				snapshot.totalStats.stages :: any,
				snapshot.totalStats.activeSets,
				preferredRing
			)
			local diffScroll = makeScroll(inspectorHost, "Diff", UDim2.fromOffset(8, 136), UDim2.new(1, -16, 1, -196))
			addList(diffScroll, 4)
			addPadding(diffScroll, 6)
			if diff.compareEquippedUid == nil then
				local emptyTarget = makeLabel(
					diffScroll,
					"EmptyTarget",
					UDim2.fromOffset(0, 0),
					UDim2.new(1, -8, 0, 28),
					18,
					Enum.TextXAlignment.Left
				)
				emptyTarget.LayoutOrder = 0
				emptyTarget.Text = tr(LocalizationKeys.Equip_Compare_NoEquipped)
				emptyTarget.TextColor3 = textMuted
			end
			for rowIndex, row in diff.rows do
				local line = makeLabel(
					diffScroll,
					"Diff",
					UDim2.fromOffset(0, 0),
					UDim2.new(1, -8, 0, 28),
					18,
					Enum.TextXAlignment.Left
				)
				line.LayoutOrder = rowIndex
				local name = statName(row.statKey)
				if row.isStaged then
					local beforeLv = math.floor(row.stageBeforeLv or 0)
					local afterLv = math.floor(row.stageAfterLv or 0)
					local maxLv = math.floor(row.stageMaxLv or 0)
					local beforeText = tr(LocalizationKeys.Equip_Stage_Level, { level = beforeLv, max = maxLv })
					local afterText = tr(LocalizationKeys.Equip_Stage_Level, { level = afterLv, max = maxLv })
					local extra = ""
					if (row.stageAfterExcess or 0) > 0 then
						extra = " "
							.. tr(LocalizationKeys.Equip_Stage_Excess, { n = math.floor(row.stageAfterExcess or 0) })
						line.TextColor3 = accentCrimson
					elseif afterLv >= maxLv and maxLv > 0 then
						extra = " " .. tr(LocalizationKeys.Equip_Stage_MaxPerk)
						line.TextColor3 = affixGold
					else
						line.TextColor3 = if row.direction == "Down"
							then accentCrimson
							elseif row.direction == "Up" then accentEmerald
							else textPrimary
					end
					line.Text = name .. " " .. beforeText .. " -> " .. afterText .. extra
				else
					local valueText = if row.isPercent
						then string.format("%.1f%%", math.clamp(row.candidateValue * 100, 0, 100))
						else BigNumberRules.format(math.max(row.candidateValue, 0))
					local arrow = if row.direction == "Up" then " ▲" elseif row.direction == "Down" then " ▼" else ""
					line.TextColor3 = if row.isFixed
						then affixGold
						elseif row.direction == "Up" then accentEmerald
						elseif row.direction == "Down" then accentCrimson
						else textMuted
					if row.isFixed then
						line.Text = tr(LocalizationKeys.Equip_Affix_FixedLine, {
							tag = tr(LocalizationKeys.Equip_Affix_FixedTag),
							name = name,
							value = valueText .. arrow,
						})
					else
						line.Text = tr(LocalizationKeys.Equip_Affix_Line, {
							name = name,
							value = valueText .. arrow,
						})
					end
				end
			end
			for changeIndex, change in diff.setChanges do
				local entry = catalog.armorSetsById[change.setId]
				local line = makeLabel(
					diffScroll,
					"SetChange",
					UDim2.fromOffset(0, 0),
					UDim2.new(1, -8, 0, 28),
					18,
					Enum.TextXAlignment.Left
				)
				line.LayoutOrder = 100 + changeIndex
				line.Text = tr(LocalizationKeys.Equip_Compare_SetChange, {
					name = if entry ~= nil then itemName(entry.nameKey) else "",
					before = change.beforeCount,
					after = change.afterCount,
				})
				line.TextColor3 = if change.tierChange == "Gain4" or change.tierChange == "Gain2"
					then accentEmerald
					elseif change.tierChange == "Lose4" or change.tierChange == "Lose2" then accentCrimson
					else textMuted
			end
		end
		local actionRow = Instance.new("Frame")
		actionRow.Name = "DetailActions"
		actionRow.AnchorPoint = Vector2.new(0, 1)
		actionRow.Position = UDim2.fromScale(0, 1)
		actionRow.Size = UDim2.new(1, 0, 0, 56)
		actionRow.BackgroundTransparency = 1
		actionRow.Parent = inspectorHost
		local actionLayout = Instance.new("UIListLayout")
		actionLayout.FillDirection = Enum.FillDirection.Horizontal
		actionLayout.Padding = UDim.new(0, 8)
		actionLayout.Parent = actionRow
		local detail = inspected
		local equippedNow = detail ~= nil and itemEquipped(snapshot, detail)
		local equipButton = PopButton.create({
			name = "EquipToggle",
			parent = actionRow,
			size = UDim2.fromOffset(140, 44),
			layoutOrder = 1,
			variant = "Primary",
			text = tr(if equippedNow then LocalizationKeys.Equip_Btn_Unequip else LocalizationKeys.Equip_Btn_Equip),
			maxTextSize = 20,
			minTextSize = 8,
			onActivated = function()
				if detail ~= nil then
					toggleEquip(detail)
				end
			end,
		})
		equipButton:setEnabled(detail ~= nil)
		rememberButton(equipButton)
		local lockButton = PopButton.create({
			name = "LockToggle",
			parent = actionRow,
			size = UDim2.fromOffset(120, 44),
			layoutOrder = 2,
			variant = "Neutral",
			text = tr(
				if detail ~= nil and detail.locked
					then LocalizationKeys.Equip_Btn_Unlock
					else LocalizationKeys.Equip_Btn_Lock
			),
			maxTextSize = 20,
			minTextSize = 8,
			onActivated = function()
				if detail == nil then
					return
				end
				SoundManager.playCue("UiClick")
				fireAction("SetGearLocked", {
					category = detail.category,
					uid = detail.uid,
					locked = not detail.locked,
				})
			end,
		})
		lockButton:setEnabled(detail ~= nil)
		rememberButton(lockButton)
		local dismantleButton = PopButton.create({
			name = "DismantleOne",
			parent = actionRow,
			size = UDim2.fromOffset(150, 44),
			layoutOrder = 3,
			variant = "Danger",
			text = tr(LocalizationKeys.Equip_Btn_Dismantle),
			maxTextSize = 20,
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
	else
		local header = makeLabel(
			allStatsHost,
			"StagedHeader",
			UDim2.fromOffset(12, 8),
			UDim2.new(0.62, 0, 0, 32),
			shellLayout.stagedTitleSize,
			Enum.TextXAlignment.Left
		)
		header.Text = tr(LocalizationKeys.Equip_Label_StagedSkills)
		local perk = makeLabel(
			allStatsHost,
			"MaxPerk",
			UDim2.new(0.62, 0, 0, 8),
			UDim2.new(0.38, -12, 0, 32),
			18,
			Enum.TextXAlignment.Right
		)
		perk.Text = tr(LocalizationKeys.Equip_Label_MaxPerk)
		perk.TextColor3 = affixGold
		local stageScroll = makeScroll(allStatsHost, "Stages", UDim2.fromOffset(8, 44), UDim2.new(1, -16, 1, -92))
		addList(stageScroll, 6)
		addPadding(stageScroll, 4)
		local stageRows = EquipmentUiRules.buildStageRows(snapshot.totalStats.stages :: any)
		for index, stage in stageRows do
			local rowFrame = Instance.new("Frame")
			rowFrame.Name = stage.statKey
			rowFrame.LayoutOrder = index
			rowFrame.BackgroundTransparency = 1
			rowFrame.Size = UDim2.new(1, -8, 0, shellLayout.stagedRowHeight)
			rowFrame.Parent = stageScroll
			local title = makeLabel(
				rowFrame,
				"Title",
				UDim2.fromOffset(0, 0),
				UDim2.new(0.62, 0, 0, math.floor(shellLayout.stagedRowHeight * 0.42)),
				shellLayout.stagedTitleSize,
				Enum.TextXAlignment.Left
			)
			title.Text = statName(stage.statKey)
			local level = makeLabel(
				rowFrame,
				"Level",
				UDim2.new(0.62, 0, 0, 0),
				UDim2.new(0.38, -4, 0, math.floor(shellLayout.stagedRowHeight * 0.42)),
				shellLayout.stagedTitleSize,
				Enum.TextXAlignment.Right
			)
			level.Text = tr(LocalizationKeys.Equip_Stage_Level, {
				level = math.floor(stage.effectiveLevel),
				max = math.floor(stage.maxLevel),
			})
			local pips = makeLabel(
				rowFrame,
				"Pips",
				UDim2.fromOffset(0, math.floor(shellLayout.stagedRowHeight * 0.46)),
				UDim2.new(0.55, 0, 0, math.floor(shellLayout.stagedRowHeight * 0.48)),
				shellLayout.stagedDescSize,
				Enum.TextXAlignment.Left
			)
			pips.Text = stage.pipsText
			pips.TextColor3 = if stage.status == "Excess"
				then accentCrimson
				elseif stage.status == "Max" then accentEmerald
				elseif stage.status == "Inactive" then textMuted
				else textPrimary
			local effect = ""
			if stage.statKey == "MythicDropDouble" and stage.effectiveLevel >= 1 then
				effect = tr(LocalizationKeys.Stat_MythicDropDouble_Desc)
			elseif stage.effectValue > 0 then
				effect = string.format("+%.0f%%", stage.effectValue * 100)
			end
			if stage.status == "Excess" then
				effect = tr(LocalizationKeys.Equip_Stage_Excess, { n = math.floor(stage.excessPoints) })
					.. " "
					.. effect
			elseif stage.maxPerkActive then
				effect = tr(LocalizationKeys.Equip_Stage_MaxPerk) .. " " .. effect
			end
			local desc = makeLabel(
				rowFrame,
				"Desc",
				UDim2.new(0.55, 0, 0, math.floor(shellLayout.stagedRowHeight * 0.46)),
				UDim2.new(0.45, -4, 0, math.floor(shellLayout.stagedRowHeight * 0.48)),
				shellLayout.stagedDescSize,
				Enum.TextXAlignment.Right
			)
			desc.Text = effect
			desc.TextColor3 = if stage.status == "Excess"
				then accentCrimson
				elseif stage.maxPerkActive then affixGold
				else textMuted
		end
		local setsBar = makeLabel(
			allStatsHost,
			"Sets",
			UDim2.new(0, 12, 1, -40),
			UDim2.new(1, -24, 0, 32),
			18,
			Enum.TextXAlignment.Left
		)
		setsBar.Text = setMilestoneText(snapshot.totalStats.activeSets)
		setsBar.TextColor3 = textMuted
	end

	local filters: { { id: GearFilter, key: string } } = {
		{ id = "All", key = LocalizationKeys.Equip_Filter_All },
		{ id = "Weapon", key = LocalizationKeys.Equip_Filter_Weapon },
		{ id = "Armor", key = LocalizationKeys.Equip_Filter_Armor },
		{ id = "Accessory", key = LocalizationKeys.Equip_Filter_Accessory },
	}
	for index, filter in filters do
		local filterId = filter.id
		local chip = PopButton.create({
			name = "Filter" .. filterId,
			parent = filterHost,
			size = UDim2.fromOffset(108, 40),
			layoutOrder = index,
			variant = if gearFilter == filterId then "Action" else "Neutral",
			text = tr(filter.key),
			maxTextSize = 18,
			minTextSize = 8,
			onActivated = function()
				if gearFilter ~= filterId then
					gearFilter = filterId
					SoundManager.playCue("UiClick")
					queueRefresh()
				end
			end,
		})
		rememberButton(chip)
	end
	local sortChip = PopButton.create({
		name = "GradeSort",
		parent = filterHost,
		size = UDim2.fromOffset(120, 40),
		layoutOrder = 5,
		variant = "Reward",
		text = tr(LocalizationKeys.Equip_Sort_Grade) .. if gradeSortDesc then " ↓" else " ↑",
		maxTextSize = 18,
		minTextSize = 8,
		onActivated = function()
			gradeSortDesc = not gradeSortDesc
			SoundManager.playCue("UiClick")
			queueRefresh()
		end,
	})
	rememberButton(sortChip)

	type BagEntry = {
		category: GearCategory,
		uid: string,
		gradeId: number,
		templateId: number,
		locked: boolean,
		equipped: boolean,
		setId: number?,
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
			templateId = weapon.templateId,
			locked = weapon.locked,
			equipped = snapshot.equippedWeaponUid == weapon.uid,
			setId = nil,
		})
	end
	for _, armor in snapshot.armors do
		pushEntry({
			category = "Armor",
			uid = armor.uid,
			gradeId = armor.gradeId,
			templateId = armor.templateId,
			locked = armor.locked,
			equipped = snapshot.equippedArmor[armor.slot] == armor.uid,
			setId = armorSetId(armor.templateId),
		})
	end
	for _, accessory in snapshot.accessories do
		pushEntry({
			category = "Accessory",
			uid = accessory.uid,
			gradeId = accessory.gradeId,
			templateId = accessory.templateId,
			locked = accessory.locked,
			equipped = slotHolding(snapshot.equippedAccessories, accessory.uid) ~= nil,
			setId = nil,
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
		local button = Instance.new("TextButton")
		button.Name = "BagTile"
		button.LayoutOrder = index
		button.Text = ""
		button.AutoButtonColor = false
		button.BackgroundColor3 = insetColor
		button.Size = UDim2.fromOffset(shellLayout.bagTileSize, shellLayout.bagTileSize)
		button.Parent = bagScroll
		squareConstraint(button)
		UITheme.applyCorner(button, UIThemeTokens.CORNERS.inset)
		local selected = selectedGear ~= nil and selectedGear.uid == entry.uid
		gradeBorder(button, entry.gradeId, false, selected)
		paintIcon(button, entry.templateId)
		if entry.setId ~= nil then
			local code = setCode(entry.setId)
			if code ~= "" then
				cornerBadge(button, "SetCode", code, Enum.TextXAlignment.Left, affixGold)
			end
		end
		if entry.locked then
			cornerBadge(button, "Lock", "🔒", Enum.TextXAlignment.Right, accentAmber)
		elseif entry.equipped then
			cornerBadge(button, "Equipped", "E", Enum.TextXAlignment.Right, accentEmerald)
		end
		local category = entry.category
		local uid = entry.uid
		bindPress(button, function()
			chooseGear(category, uid)
		end)
	end
	emptyLabel.Visible = #entries == 0
	emptyLabel.Text = tr(LocalizationKeys.Equip_Empty_Inventory)

	local function ownedWeapons(): { EquipmentUiRules.GearSummaryItem }
		local list = {}
		for _, weapon in snapshot.weapons do
			table.insert(
				list,
				summaryItem("Weapon", weapon.uid, weapon.templateId, "Weapon", weapon.gradeId, weapon.affixes)
			)
		end
		return list
	end
	local function ownedArmors(): { EquipmentUiRules.GearSummaryItem }
		local list = {}
		for _, armor in snapshot.armors do
			table.insert(
				list,
				summaryItem("Armor", armor.uid, armor.templateId, armor.slot, armor.gradeId, armor.affixes)
			)
		end
		return list
	end
	local function ownedAccessories(): { EquipmentUiRules.GearSummaryItem }
		local list = {}
		for _, accessory in snapshot.accessories do
			table.insert(
				list,
				summaryItem(
					"Accessory",
					accessory.uid,
					accessory.templateId,
					accessory.slot,
					accessory.gradeId,
					accessory.affixes
				)
			)
		end
		return list
	end
	local autoBest = PopButton.create({
		name = "AutoBest",
		parent = utilityHost,
		size = UDim2.fromOffset(180, 48),
		layoutOrder = 1,
		variant = "Reward",
		text = tr(LocalizationKeys.Equip_Btn_AutoBest),
		maxTextSize = 20,
		minTextSize = 8,
		onActivated = function()
			local best = EquipmentUiRules.pickBestLoadoutUids(ownedWeapons(), ownedArmors(), ownedAccessories())
			if best.weaponUid ~= nil and best.weaponUid ~= snapshot.equippedWeaponUid then
				fireWeapon(best.weaponUid)
			end
			for _, slot in ARMOR_SLOTS do
				local uid = best.armorBySlot[slot]
				if uid ~= nil and snapshot.equippedArmor[slot] ~= uid then
					fireArmor(slot, uid)
				end
			end
			for _, slot in ACCESSORY_EQUIP_SLOTS do
				local uid = best.accessoryBySlot[slot]
				if uid ~= nil and snapshot.equippedAccessories[slot] ~= uid then
					fireAccessory(slot, uid)
				end
			end
		end,
	})
	rememberButton(autoBest)
	local batchCategory: GearCategory? = if gearFilter ~= "All"
		then gearFilter
		elseif selectedGear ~= nil then selectedGear.category
		else nil
	local batch = PopButton.create({
		name = "BatchDismantle",
		parent = utilityHost,
		size = UDim2.fromOffset(200, 48),
		layoutOrder = 2,
		variant = "Danger",
		text = tr(LocalizationKeys.Equip_Btn_BatchDismantle),
		maxTextSize = 20,
		minTextSize = 8,
		onActivated = function()
			local category = if gearFilter ~= "All"
				then gearFilter
				elseif selectedGear ~= nil then selectedGear.category
				else nil
			if category == nil then
				return
			end
			SoundManager.playCue("UiClick")
			fireAction("DismantleGearByGrade", {
				category = category,
				maxGradeId = 2,
			})
		end,
	})
	batch:setEnabled(batchCategory ~= nil)
	rememberButton(batch)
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

local function buildSkills(snapshot: Snapshot)
	local ranks = numericMap(snapshot.skillRanks)
	local state: SkillTreeRules.SkillTreeState = {
		hunterLevel = snapshot.hunterLevel,
		skillPoints = snapshot.skillPoints,
		gold = snapshot.gold,
		ranks = ranks,
	}
	local grouped: { [EquipmentUiRules.SkillBranchId]: { EquipmentTableLoader.SkillNodeCatalogEntry } } = {
		Skill1 = {},
		Skill2 = {},
		Utility = {},
	}
	for _, node in catalog.skillNodeList do
		local branch = EquipmentUiRules.classifySkillBranch(node.statType)
		table.insert(grouped[branch], node)
	end
	local sections: { { id: EquipmentUiRules.SkillBranchId, key: string } } = {
		{ id = "Skill1", key = LocalizationKeys.Equip_SkillBranch_Skill1 },
		{ id = "Skill2", key = LocalizationKeys.Equip_SkillBranch_Skill2 },
		{ id = "Utility", key = LocalizationKeys.Equip_SkillBranch_Utility },
	}
	local order = 1
	for _, section in sections do
		addSection(skillScroll, order, section.key)
		order += 1
		for _, node in grouped[section.id] do
			local nodeId = node.id
			local rank = ranks[nodeId] or 0
			local maxed = rank >= node.maxRank
			local allowed = SkillTreeRules.canUpgrade(state, skillNodes, nodeId)
			local cost = SkillTreeRules.getUpgradeCost(node, rank)
			local costText: string
			if node.costType == "SkillPoint" then
				costText = tr(LocalizationKeys.Equip_Cost_SkillPoint, { amount = math.floor(cost) })
			else
				costText = tr(LocalizationKeys.Equip_Cost_Gold, { amount = BigNumberRules.format(cost) })
			end
			local parts: { string } = {}
			local unlockLv = node.unlockHunterLv
			if unlockLv ~= nil and snapshot.hunterLevel < unlockLv then
				table.insert(parts, tr(LocalizationKeys.Equip_Skill_HunterReq, { level = math.floor(unlockLv) }))
			end
			table.insert(parts, skillEffect(node, rank))
			table.insert(parts, tr(LocalizationKeys.Equip_Rank_Label, { rank = rank, max = node.maxRank }))
			table.insert(parts, costText)
			local buttonText = if maxed
				then tr(LocalizationKeys.Equip_Btn_Maxed)
				else tr(LocalizationKeys.Equip_Btn_Upgrade)
			addActionRow(
				skillScroll,
				order,
				itemName(node.nameKey),
				joinDot(parts),
				buttonText,
				allowed == true and not maxed,
				function()
					if rank >= node.maxRank then
						return
					end
					fireAction("UpgradeSkillNode", { nodeId = nodeId })
				end
			)
			order += 1
		end
	end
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
		showToast(tr(messageKey), accentCrimson)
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
			accentEmerald
		)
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
local gearTab: PopButton.PopButtonHandle
local craftTab: PopButton.PopButtonHandle
local skillTab: PopButton.PopButtonHandle

local function render()
	local snapshot = latest
	modal:setTitle(tr(LocalizationKeys.Equip_Modal_Title))
	modal:setBadge(tr(LocalizationKeys.Equip_HunterBadge, {
		level = snapshot.hunterLevel,
		sp = snapshot.skillPoints,
	}))
	gearMenu:setText(tr(LocalizationKeys.Menu_Equipment_Btn))
	craftMenu:setText(tr(LocalizationKeys.Menu_Craft_Btn))
	skillMenu:setText(tr(LocalizationKeys.Menu_Skills_Btn))
	gearTab:setText(tr(LocalizationKeys.Equip_Tab_Gear))
	craftTab:setText(tr(LocalizationKeys.Equip_Tab_Craft))
	skillTab:setText(tr(LocalizationKeys.Equip_Tab_Skills))
	gearTab:setVariant("Primary")
	craftTab:setVariant("Action")
	skillTab:setVariant("Reward")
	inspectorToggle:setText(tr(LocalizationKeys.Equip_Tab_Inspector))
	allStatsToggle:setText(tr(LocalizationKeys.Equip_Tab_AllStats))
	goldLabel.Text = BigNumberRules.format(snapshot.gold)
	local ownedCount = #snapshot.weapons + #snapshot.armors + #snapshot.accessories
	capacityLabel.Text = tr(LocalizationKeys.Equip_Bag_Capacity, {
		count = ownedCount,
		max = inventoryMaxTotal,
	})
	capacityLabel.TextColor3 = if ownedCount >= inventoryMaxTotal
		then accentCrimson
		elseif ownedCount >= math.floor(inventoryMaxTotal * 0.9) then accentAmber
		else textPrimary

	clearDynamic()
	wipe(weaponHost)
	wipe(armorHost)
	wipe(setHost)
	wipe(accessoryHost)
	wipe(inspectorHost)
	wipe(allStatsHost)
	wipe(filterHost)
	wipe(bagScroll)
	wipe(utilityHost)
	wipe(craftScroll)
	wipe(skillScroll)
	emptyLabel.Visible = false
	gearPage.Visible = activeTab == "Gear"
	craftPage.Visible = activeTab == "Craft"
	skillPage.Visible = activeTab == "Skills"
	if activeTab == "Gear" then
		buildGear(snapshot)
	elseif activeTab == "Craft" then
		buildCraft(snapshot)
	else
		buildSkills(snapshot)
	end
end

refreshGear = render

local function openMenu(tab: TabId)
	if modal:isOpen() and activeTab == tab then
		modal:close()
		return
	end
	activeTab = tab
	render()
	if not modal:isOpen() then
		modal:open()
		SoundManager.playCue("UiOpen")
	end
end

local function selectTab(tab: TabId)
	SoundManager.playCue("UiClick")
	activeTab = tab
	render()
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
skillMenu = PopButton.create({
	name = "SkillMenu",
	parent = rail,
	size = menuSize,
	layoutOrder = 3,
	variant = "Reward",
	maxTextSize = 26,
	minTextSize = 8,
	onActivated = function()
		openMenu("Skills")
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
	player:SetAttribute(FULL_SAFE_ATTR, false)
	closeButton:destroy()
	inspectorToggle:destroy()
	allStatsToggle:destroy()
	gearMenu:destroy()
	craftMenu:destroy()
	skillMenu:destroy()
	gearTab:destroy()
	craftTab:destroy()
	skillTab:destroy()
	modal:destroy()
	canvas.destroy()
end

track(stateRemote.OnClientEvent:Connect(function(payload: unknown)
	local view = readSync(payload)
	if view == nil then
		return
	end
	latest = view.snapshot
	presentToast(view)
	render()
end))
stopLocale = Localization.onChanged(function()
	render()
end)
track(script.Destroying:Connect(cleanup))
track(canvas.onResized(function()
	applyShellLayout()
	if modalOpen and not cleaned then
		render()
	end
end))
stopInputMode = InputMode.onChanged(function()
	applyShellLayout()
	if modalOpen and not cleaned then
		render()
	end
end)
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
track(player.CharacterAdded:Connect(function()
	if modalOpen then
		modal:close()
	else
		player:SetAttribute(FULL_SAFE_ATTR, false)
	end
end))
local idleRemote = if remotes ~= nil then remotes:FindFirstChild(RemoteNames.IdleStateSync) else nil
if idleRemote ~= nil and idleRemote:IsA("RemoteEvent") then
	track(idleRemote.OnClientEvent:Connect(function(payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local mastery = (payload :: any).masteryByWeapon
		if type(mastery) == "table" then
			local nextMap: { [string]: number } = {}
			for weaponType, points in mastery :: { [string]: any } do
				if type(weaponType) == "string" and type(points) == "number" then
					nextMap[weaponType] = points
				end
			end
			masteryByWeapon = nextMap
		end
		local weaponType = (payload :: any).activeWeaponType
		if type(weaponType) == "string" then
			activeWeaponType = weaponType
		end
		if modalOpen and activeTab == "Gear" and not cleaned then
			render()
		end
	end))
end

player:SetAttribute(FULL_SAFE_ATTR, false)
applyShellLayout()
render()
actionRemote:FireServer("RequestSync")
