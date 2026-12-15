--!strict
-- Left-middle equipment rail and the Gear / Craft / Skill Tree modal.
-- Every player-facing string comes from LocalizationKeys. Visuals use Style 1 UITheme.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemIconUtil = require(ReplicatedStorage.Core.ItemIconUtil)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local TableData = require(ReplicatedStorage.Core.TableData)
local EquipmentTableLoader = require(ReplicatedStorage.Shared.Config.EquipmentTableLoader)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local BigNumberRules = require(ReplicatedStorage.Shared.Rules.BigNumberRules)
local CraftingRules = require(ReplicatedStorage.Shared.Rules.CraftingRules)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local SkillTreeRules = require(ReplicatedStorage.Shared.Rules.SkillTreeRules)
local UITheme = require(script.Parent.UI.UITheme)
local GradeCard = require(script.Parent.UI.Components.GradeCard)
local ModalShell = require(script.Parent.UI.Components.ModalShell)
local PopButton = require(script.Parent.UI.Components.PopButton)
local SoundManager = require(script.Parent.Systems.SoundManager)

local TOAST_SECONDS = 2.5
local CARD_SIZE = UDim2.fromOffset(188, 220)
local ARMOR_SLOTS = { "Head", "Shoulder", "Torso", "Bracers", "Hands", "Belt", "Legs", "Feet" }
local ACCESSORY_EQUIP_SLOTS = { "RingL", "RingR", "Earring", "Charm", "Necklace" }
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

type OwnedWeapon = {
	uid: string,
	templateId: number,
	gradeId: number,
}

type OwnedArmor = {
	uid: string,
	templateId: number,
	slot: string,
	gradeId: number,
}

type OwnedAccessory = {
	uid: string,
	templateId: number,
	slot: string,
	gradeId: number,
	damage: number,
	hp: number,
	criRate: number,
}

type TotalView = {
	damage: number,
	hp: number,
	criRate: number,
	activeSets: { [number]: number },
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

type SyncView = {
	snapshot: Snapshot,
	lastAction: string,
	ok: boolean,
	reason: string?,
	crafted: CraftedView?,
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
	local activeSets: { [number]: number } = {}
	if type(value) == "table" then
		local row = value :: { [string]: any }
		damage = readNonNegative(row.damage, 0)
		hp = readNonNegative(row.hp, 0)
		criRate = readNonNegative(row.criRate, 0)
		activeSets = readActiveSets(row.activeSets)
	end
	return {
		damage = damage,
		hp = hp,
		criRate = criRate,
		activeSets = activeSets,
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
	if reason == "HunterLevelTooLow" then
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

local function setSummary(activeSets: { [number]: number }): string
	local ids: { number } = {}
	for setId, count in activeSets do
		if count > 0 then
			table.insert(ids, setId)
		end
	end
	table.sort(ids)
	local parts: { string } = {}
	for _, setId in ids do
		local entry = catalog.armorSetsById[setId]
		local count = activeSets[setId]
		if entry ~= nil and count ~= nil then
			table.insert(
				parts,
				tr(LocalizationKeys.Equip_Stat_SetCount, {
					name = itemName(entry.nameKey),
					count = count,
				})
			)
		end
	end
	if #parts == 0 then
		return tr(LocalizationKeys.Equip_Stat_NoSets)
	end
	return table.concat(parts, "  ")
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
local toastToken = 0
local activeTab: TabId = "Gear"
local latest = readSnapshot(nil)
local connections: { RBXScriptConnection } = {}
local dynamicConnections: { RBXScriptConnection } = {}
local liveCards: { GradeCard.GradeCardHandle } = {}
local liveButtons: { PopButton.PopButtonHandle } = {}
local stopLocale: (() -> ())? = nil

local textPrimary = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
local textMuted = UITheme.color(UIThemeTokens.COLORS.TextMuted)
local strokeColor = UITheme.color(UIThemeTokens.COLORS.StrokeDark)
local cardColor = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
local insetColor = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)

local modal = ModalShell.create({
	name = "EquipmentModal",
	parent = canvas.root,
	width = hud.modalWidth,
	height = hud.modalHeight,
	title = "",
	onClose = function()
		SoundManager.playCue("UiClose")
	end,
})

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
	ResponsiveCanvas.fitText(label, maxSize, 20)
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
	scroll.ScrollBarThickness = 8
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

local topBar = Instance.new("Frame")
topBar.Name = "TopBar"
topBar.BackgroundTransparency = 1
topBar.BorderSizePixel = 0
topBar.Size = UDim2.new(1, 0, 0, 68)
topBar.Active = false
topBar.Parent = modal.content

local tabHost = Instance.new("Frame")
tabHost.Name = "Tabs"
tabHost.BackgroundTransparency = 1
tabHost.BorderSizePixel = 0
tabHost.Size = UDim2.fromOffset(560, 56)
tabHost.Active = false
tabHost.Parent = topBar

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 8)
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Parent = tabHost

local statHost = Instance.new("Frame")
statHost.Name = "Stats"
statHost.AnchorPoint = Vector2.new(1, 0)
statHost.Position = UDim2.new(1, 0, 0, 0)
statHost.Size = UDim2.new(1, -576, 1, 0)
statHost.BackgroundTransparency = 1
statHost.BorderSizePixel = 0
statHost.Active = false
statHost.Parent = topBar

local damageLabel =
	makeLabel(statHost, "Damage", UDim2.fromScale(0, 0), UDim2.new(0.34, -4, 0, 30), 26, Enum.TextXAlignment.Left)
local hpLabel =
	makeLabel(statHost, "Hp", UDim2.fromScale(0.34, 0), UDim2.new(0.33, -4, 0, 30), 26, Enum.TextXAlignment.Left)
local critLabel =
	makeLabel(statHost, "Crit", UDim2.fromScale(0.67, 0), UDim2.new(0.33, 0, 0, 30), 26, Enum.TextXAlignment.Left)
local setLabel =
	makeLabel(statHost, "Sets", UDim2.fromOffset(0, 32), UDim2.new(1, 0, 0, 30), 22, Enum.TextXAlignment.Left)

local toastLabel =
	makeLabel(modal.content, "Toast", UDim2.fromOffset(0, 70), UDim2.new(1, 0, 0, 32), 24, Enum.TextXAlignment.Left)
toastLabel.Visible = false

local pages = Instance.new("Frame")
pages.Name = "Pages"
pages.BackgroundTransparency = 1
pages.BorderSizePixel = 0
pages.Position = UDim2.fromOffset(0, 106)
pages.Size = UDim2.new(1, 0, 1, -106)
pages.Active = false
pages.Parent = modal.content

local gearPage = Instance.new("Frame")
gearPage.Name = "GearPage"
gearPage.BackgroundTransparency = 1
gearPage.BorderSizePixel = 0
gearPage.Size = UDim2.fromScale(1, 1)
gearPage.Active = false
gearPage.Parent = pages

local equippedScroll = makeScroll(gearPage, "Equipped", UDim2.fromOffset(0, 0), UDim2.new(0, 420, 1, 0))
addList(equippedScroll, 6)
addPadding(equippedScroll, 8)

local inventoryScroll = makeScroll(gearPage, "Inventory", UDim2.fromOffset(432, 0), UDim2.new(1, -432, 1, 0))
local inventoryGrid = Instance.new("UIGridLayout")
inventoryGrid.CellSize = CARD_SIZE
inventoryGrid.CellPadding = UDim2.fromOffset(8, 8)
inventoryGrid.SortOrder = Enum.SortOrder.LayoutOrder
inventoryGrid.Parent = inventoryScroll
addPadding(inventoryScroll, 8)

local emptyLabel = makeLabel(
	gearPage,
	"EmptyInventory",
	UDim2.fromOffset(448, 16),
	UDim2.new(1, -464, 0, 64),
	22,
	Enum.TextXAlignment.Left
)
emptyLabel.Visible = false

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
	for _, card in liveCards do
		card:destroy()
	end
	table.clear(liveCards)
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

local function paintRow(gui: GuiObject)
	gui.BackgroundColor3 = cardColor
	gui.BorderSizePixel = 0
	UITheme.applyCorner(gui, UIThemeTokens.CORNERS.inset)
end

local function addSection(parent: Instance, order: number, key: string)
	local label =
		makeLabel(parent, "Section", UDim2.fromOffset(0, 0), UDim2.new(1, -8, 0, 34), 32, Enum.TextXAlignment.Left)
	label.LayoutOrder = order
	label.Text = tr(key)
end

local function addSlotRow(
	parent: Instance,
	order: number,
	slotName: string,
	itemText: string,
	gradeId: number?,
	onActivated: (() -> ())?
)
	local row: GuiObject
	if onActivated ~= nil then
		local button = Instance.new("TextButton")
		button.AutoButtonColor = false
		button.Text = ""
		button.Font = Enum.Font.GothamBold
		button.Active = true
		row = button
		trackDynamic(button.Activated:Connect(onActivated))
	else
		local label = Instance.new("Frame")
		label.Active = false
		row = label
	end
	row.Name = "SlotRow"
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -8, 0, 46)
	row.ZIndex = 4
	paintRow(row)
	row.Parent = parent

	local slotText =
		makeLabel(row, "Slot", UDim2.fromOffset(10, 0), UDim2.new(0.34, -10, 1, 0), 22, Enum.TextXAlignment.Left)
	slotText.Text = slotName
	slotText.TextColor3 = textMuted

	local nameText =
		makeLabel(row, "Item", UDim2.new(0.34, 0, 0, 0), UDim2.new(0.66, -10, 1, 0), 22, Enum.TextXAlignment.Right)
	nameText.Text = itemText
	if gradeId ~= nil then
		nameText.TextColor3 = UITheme.color(UIThemeTokens.getGradeStyle(gradeId).textHex)
	else
		nameText.TextColor3 = textMuted
	end
end

local function addCard(
	order: number,
	gradeId: number,
	title: string,
	statText: string,
	templateId: number,
	onActivated: () -> ()
)
	local card = GradeCard.create({
		name = "GearCard",
		parent = inventoryScroll,
		size = CARD_SIZE,
		layoutOrder = order,
		gradeId = gradeId,
		gradeLabel = gradeLabel(gradeId),
		title = title,
		statText = statText,
		onActivated = onActivated,
	})
	ItemIconUtil.apply(card.iconImage, templateId)
	table.insert(liveCards, card)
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

local function buildGear(snapshot: Snapshot)
	local order = 1
	addSection(equippedScroll, order, LocalizationKeys.Equip_Section_Weapon)
	order += 1
	local equippedWeapon = findWeapon(snapshot, snapshot.equippedWeaponUid)
	if equippedWeapon == nil then
		addSlotRow(
			equippedScroll,
			order,
			tr(LocalizationKeys.Equip_Section_Weapon),
			tr(LocalizationKeys.Equip_Empty_Slot),
			nil,
			nil
		)
	else
		addSlotRow(
			equippedScroll,
			order,
			tr(LocalizationKeys.Equip_Section_Weapon),
			weaponTitle(equippedWeapon.templateId),
			equippedWeapon.gradeId,
			function()
				fireWeapon(nil)
			end
		)
	end

	order += 1
	addSection(equippedScroll, order, LocalizationKeys.Equip_Section_Armor)
	for _, slot in ARMOR_SLOTS do
		order += 1
		local equippedUid = snapshot.equippedArmor[slot]
		local armor = findArmor(snapshot, equippedUid)
		local slotName = slotLabel(slot)
		if armor == nil then
			addSlotRow(equippedScroll, order, slotName, tr(LocalizationKeys.Equip_Empty_Slot), nil, nil)
		else
			local armorSlot = armor.slot
			addSlotRow(equippedScroll, order, slotName, armorTitle(armor.templateId), armor.gradeId, function()
				fireArmor(armorSlot, nil)
			end)
		end
	end

	order += 1
	addSection(equippedScroll, order, LocalizationKeys.Equip_Section_Accessories)
	for _, slot in ACCESSORY_EQUIP_SLOTS do
		order += 1
		local equippedUid = snapshot.equippedAccessories[slot]
		local accessory = findAccessory(snapshot, equippedUid)
		local slotName = slotLabel(slot)
		if accessory == nil then
			addSlotRow(equippedScroll, order, slotName, tr(LocalizationKeys.Equip_Empty_Slot), nil, nil)
		else
			local equipSlot = slot
			addSlotRow(
				equippedScroll,
				order,
				slotName,
				accessoryTitle(accessory.templateId),
				accessory.gradeId,
				function()
					fireAccessory(equipSlot, nil)
				end
			)
		end
	end

	local cardOrder = 1
	local ownedCount = #snapshot.weapons + #snapshot.armors + #snapshot.accessories
	emptyLabel.Visible = ownedCount == 0
	emptyLabel.Text = tr(LocalizationKeys.Equip_Empty_Inventory)
	for _, weapon in snapshot.weapons do
		local uid = weapon.uid
		local equipped = snapshot.equippedWeaponUid == uid
		local statText = if equipped then tr(LocalizationKeys.Equip_Btn_Equipped) else weaponStat(weapon.templateId)
		addCard(cardOrder, weapon.gradeId, weaponTitle(weapon.templateId), statText, weapon.templateId, function()
			if snapshot.equippedWeaponUid == uid then
				fireWeapon(nil)
			else
				fireWeapon(uid)
			end
		end)
		cardOrder += 1
	end
	for _, armor in snapshot.armors do
		local uid = armor.uid
		local armorSlot = armor.slot
		local equipped = snapshot.equippedArmor[armorSlot] == uid
		local statText = if equipped then tr(LocalizationKeys.Equip_Btn_Equipped) else armorStat(armor.templateId)
		addCard(cardOrder, armor.gradeId, armorTitle(armor.templateId), statText, armor.templateId, function()
			if latest.equippedArmor[armorSlot] == uid then
				fireArmor(armorSlot, nil)
			else
				fireArmor(armorSlot, uid)
			end
		end)
		cardOrder += 1
	end
	for _, accessory in snapshot.accessories do
		local uid = accessory.uid
		local kind = accessory.slot
		local equipped = slotHolding(snapshot.equippedAccessories, uid) ~= nil
		local statText = if equipped then tr(LocalizationKeys.Equip_Btn_Equipped) else accessoryStat(accessory)
		addCard(
			cardOrder,
			accessory.gradeId,
			accessoryTitle(accessory.templateId),
			statText,
			accessory.templateId,
			function()
				local held = slotHolding(latest.equippedAccessories, uid)
				if held ~= nil then
					fireAccessory(held, nil)
				else
					fireAccessory(accessoryTarget(kind, latest.equippedAccessories), uid)
				end
			end
		)
		cardOrder += 1
	end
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
	local order = 1
	for _, node in catalog.skillNodeList do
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
		local detail = joinDot({
			skillEffect(node, rank),
			tr(LocalizationKeys.Equip_Rank_Label, { rank = rank, max = node.maxRank }),
			costText,
		})
		local buttonText = if maxed
			then tr(LocalizationKeys.Equip_Btn_Maxed)
			else tr(LocalizationKeys.Equip_Btn_Upgrade)
		addActionRow(
			skillScroll,
			order,
			itemName(node.nameKey),
			detail,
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
	if not view.ok then
		SoundManager.playCue("UiError")
		showToast(tr(errorKey(view.reason)), UITheme.color(UIThemeTokens.COLORS.AccentCrimson))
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
	gearTab:setVariant(if activeTab == "Gear" then "Action" else "Neutral")
	craftTab:setVariant(if activeTab == "Craft" then "Action" else "Neutral")
	skillTab:setVariant(if activeTab == "Skills" then "Action" else "Neutral")

	local stats = snapshot.totalStats
	damageLabel.Text = tr(LocalizationKeys.Equip_Stat_Damage, {
		value = BigNumberRules.format(stats.damage),
	})
	hpLabel.Text = tr(LocalizationKeys.Equip_Stat_HP, {
		value = BigNumberRules.format(stats.hp),
	})
	critLabel.Text = tr(LocalizationKeys.Equip_Stat_Crit, {
		pct = formatPct(stats.criRate),
	})
	setLabel.Text = setSummary(stats.activeSets)

	clearDynamic()
	wipe(equippedScroll)
	wipe(inventoryScroll)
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
	minTextSize = 20,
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
	minTextSize = 20,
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
	minTextSize = 20,
	onActivated = function()
		openMenu("Skills")
	end,
})

local tabSize = UDim2.fromOffset(176, 52)
gearTab = PopButton.create({
	name = "GearTab",
	parent = tabHost,
	size = tabSize,
	layoutOrder = 1,
	variant = "Neutral",
	maxTextSize = 26,
	minTextSize = 20,
	onActivated = function()
		selectTab("Gear")
	end,
})
craftTab = PopButton.create({
	name = "CraftTab",
	parent = tabHost,
	size = tabSize,
	layoutOrder = 2,
	variant = "Neutral",
	maxTextSize = 26,
	minTextSize = 20,
	onActivated = function()
		selectTab("Craft")
	end,
})
skillTab = PopButton.create({
	name = "SkillTab",
	parent = tabHost,
	size = tabSize,
	layoutOrder = 3,
	variant = "Neutral",
	maxTextSize = 26,
	minTextSize = 20,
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
	clearDynamic()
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

render()
actionRemote:FireServer("RequestSync")
