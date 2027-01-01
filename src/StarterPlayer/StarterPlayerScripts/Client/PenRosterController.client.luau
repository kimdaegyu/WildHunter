--!strict
-- Mid-right Beasts button and the full-safe Beasts / Cages modal.
-- UI widgets live in PenModalView so this script stays under Luau's 200 local-register limit.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local TableData = require(ReplicatedStorage.Core.TableData)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local BigNumberRules = require(ReplicatedStorage.Shared.Rules.BigNumberRules)
local CageCarryRules = require(ReplicatedStorage.Shared.Rules.CageCarryRules)
local DismantleRules = require(ReplicatedStorage.Shared.Rules.DismantleRules)
local PenIdleRules = require(ReplicatedStorage.Shared.Rules.PenIdleRules)
local PenUiRules = require(ReplicatedStorage.Shared.Rules.PenUiRules)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local WeightedRollRules = require(ReplicatedStorage.Shared.Rules.WeightedRollRules)
local UITheme = require(script.Parent.UI.UITheme)
local PenModalView = require(script.Parent.UI.PenModalView)
local PopButton = require(script.Parent.UI.Components.PopButton)
local SoundManager = require(script.Parent.Systems.SoundManager)

local OPEN_ATTR = "FullSafeModalOpen"
local OWNER_ATTR = "FullSafeModalOwner"
local OWNER_PEN = "Pen"

type Beast = PenIdleRules.MonsterInstance
type Cage = CageCarryRules.StoredCage
type Egg = PenIdleRules.IncubatingEgg
type TextArgs = { [string]: string | number }
type PenSnapshot = {
	penLevel: number,
	penSlotsMax: number,
	goldPerSec: number,
	maxEggQueue: number,
	cageInventoryMaxSlots: number,
	monsterInventoryMaxSlots: number,
	serverNow: number,
	deployedMonsters: { Beast },
	inventoryMonsters: { Beast },
	eggs: { Egg },
	cageInventory: { Cage },
	lastAction: string?,
	actionOk: boolean?,
	actionReason: string?,
	actionChanged: boolean?,
	goldGained: number?,
	dismantledCount: number?,
}
type GradeInfo = { nameKey: string, colorHex: string, mult: number }
type EggInfo = { nameKey: string, gradeId: number, hatchSeconds: number, weights: { WeightedRollRules.WeightedEntry } }

local player = Players.LocalPlayer
if player == nil then
	return
end

Localization.preloadAsync()

local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
if remotes == nil then
	warn("[PenRoster] Remotes folder missing")
	return
end
local actionInstance = remotes:WaitForChild(RemoteNames.IdleAction, 30)
local stateInstance = remotes:WaitForChild(RemoteNames.IdleStateSync, 30)
if
	actionInstance == nil
	or not actionInstance:IsA("RemoteEvent")
	or stateInstance == nil
	or not stateInstance:IsA("RemoteEvent")
then
	warn("[PenRoster] Idle remotes missing")
	return
end
local actionRemote = actionInstance :: RemoteEvent
local stateRemote = stateInstance :: RemoteEvent

local playerGui = player:WaitForChild("PlayerGui")
local canvas = ResponsiveCanvas.create(playerGui, "WildHunterPenRosterHud", {
	displayOrder = 25,
	resetOnSpawn = false,
	replaceExisting = true,
})
local root = canvas.root
local hud = ResponsiveUiRules.PEN_ROSTER_HUD

local monsterNames: { [number]: string } = {}
local grades: { [number]: GradeInfo } = {}
local eggInfo: { [number]: EggInfo } = {}
local eggGradeFallback: { [number]: number } = {}
local penConfig: PenIdleRules.PenConfig
local dismantleGoldSec = 120
local cageSellGoldSec = 60

local function sheetNumber(row: { [string]: string }, key: string): number?
	local parsed = tonumber(row[key])
	if parsed == nil or parsed ~= parsed or parsed >= math.huge or parsed <= -math.huge then
		return nil
	end
	return parsed
end

local function sheetId(row: { [string]: string }, key: string): number?
	local parsed = sheetNumber(row, key)
	if parsed == nil or parsed ~= math.floor(parsed) or parsed <= 0 then
		return nil
	end
	return parsed
end

local function readConst(key: string, fallback: number): number
	for _, row in TableData.rows("ConstDataSheet") do
		if row.Key == key then
			local parsed = tonumber(row.Value)
			if parsed ~= nil and parsed == parsed and parsed > -math.huge and parsed < math.huge then
				return parsed
			end
		end
	end
	return fallback
end

local function buildConfig()
	local gradeRows: { [number]: { penGoldMult: number, defaultRollWeight: number } } = {}
	local monsters: { [number]: { penGoldPerSec: number } } = {}
	local eggs: {
		[number]: {
			hatchSeconds: number,
			monsterWeights: { WeightedRollRules.WeightedEntry },
			gradeWeights: { WeightedRollRules.WeightedEntry },
			gradeId: number?,
		},
	} =
		{}
	local penLevels: {
		[number]: {
			upgradeGoldCost: number,
			penSlots: number,
			penGoldMult: number,
			penHatchSpeedMult: number,
		},
	} =
		{}
	for _, row in TableData.rows("GradeDataSheet") do
		local id = sheetId(row, "Id")
		local mult = if id ~= nil then sheetNumber(row, "PenGoldMult") else nil
		if id ~= nil and mult ~= nil then
			local weight = sheetNumber(row, "DefaultRollWeight")
			gradeRows[id] = { penGoldMult = mult, defaultRollWeight = if weight ~= nil then weight else 0 }
			local hex = row.ColorHex
			if type(hex) ~= "string" or string.sub(hex, 1, 1) ~= "#" then
				hex = "#B8C0CC"
			end
			grades[id] = { nameKey = row.NameKey, colorHex = hex, mult = mult }
		end
	end
	for _, row in TableData.rows("MonsterDataSheet") do
		local id = sheetId(row, "Id")
		local rate = if id ~= nil then sheetNumber(row, "PenGoldPerSec") else nil
		if id ~= nil and rate ~= nil then
			monsters[id] = { penGoldPerSec = rate }
			if row.NameKey ~= "" then
				monsterNames[id] = row.NameKey
			end
		end
	end
	for _, row in TableData.rows("EggDataSheet") do
		local id = sheetId(row, "Id")
		local hatch = if id ~= nil then sheetNumber(row, "HatchSeconds") else nil
		local gradeId = if id ~= nil then sheetId(row, "GradeId") else nil
		if id ~= nil and hatch ~= nil then
			local weights =
				WeightedRollRules.parseWeightList(if row.MonsterWeights ~= nil then row.MonsterWeights else "")
			eggs[id] = { hatchSeconds = hatch, monsterWeights = weights, gradeWeights = {}, gradeId = gradeId }
			eggInfo[id] = {
				nameKey = row.NameKey,
				gradeId = if gradeId ~= nil then gradeId else 1,
				hatchSeconds = hatch,
				weights = weights,
			}
			if gradeId ~= nil then
				eggGradeFallback[id] = gradeId
			end
		end
	end
	for _, row in TableData.rows("FacilityUpgradeDataSheet") do
		if row.FacilityType == "Pen" then
			local level = sheetId(row, "Level")
			local cost = if level ~= nil then sheetNumber(row, "UpgradeGoldCost") else nil
			local slots = if level ~= nil then sheetNumber(row, "PenSlots") else nil
			local goldMult = if level ~= nil then sheetNumber(row, "PenGoldMult") else nil
			local hatchMult = if level ~= nil then sheetNumber(row, "PenHatchSpeedMult") else nil
			if level ~= nil and cost ~= nil and slots ~= nil and goldMult ~= nil and hatchMult ~= nil then
				penLevels[level] = {
					upgradeGoldCost = cost,
					penSlots = slots,
					penGoldMult = goldMult,
					penHatchSpeedMult = hatchMult,
				}
			end
		end
	end
	dismantleGoldSec = readConst("MonsterDismantleGoldSec", 120)
	cageSellGoldSec = readConst("CageSellGoldSec", 60)
	penConfig = {
		maxEggQueue = readConst("PenEggMaxQueue", 8),
		offlineCapSeconds = 0,
		grades = gradeRows,
		monsters = monsters,
		eggs = eggs,
		penLevels = penLevels,
	}
end

local function buildCageSellConfig(): DismantleRules.CageSellConfig
	local gradesMap: { [number]: { penGoldMult: number } } = {}
	for gradeId, cfg in penConfig.grades do
		gradesMap[gradeId] = { penGoldMult = cfg.penGoldMult }
	end
	local monstersMap: { [number]: { penGoldPerSec: number } } = {}
	for monsterId, cfg in penConfig.monsters do
		monstersMap[monsterId] = { penGoldPerSec = cfg.penGoldPerSec }
	end
	local eggsMap: { [number]: { gradeId: number?, monsterWeights: { { id: number, weight: number } } } } = {}
	for eggId, info in eggInfo do
		eggsMap[eggId] = {
			gradeId = info.gradeId,
			monsterWeights = info.weights,
		}
	end
	return {
		cageSellGoldSec = cageSellGoldSec,
		grades = gradesMap,
		monsters = monstersMap,
		eggs = eggsMap,
	}
end

buildConfig()

local function tr(key: string, args: TextArgs?): string
	return Localization.getText(key, player, args)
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

local function readBeast(value: unknown): Beast?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	local uid = row.uid
	local monsterId = readInt(row.monsterId)
	local gradeId = readInt(row.gradeId)
	if type(uid) ~= "string" or uid == "" or monsterId == nil or gradeId == nil then
		return nil
	end
	local beast: Beast = { uid = uid, monsterId = monsterId, gradeId = gradeId }
	if type(row.locked) == "boolean" then
		beast.locked = row.locked
	end
	return beast
end

local function readBeasts(value: unknown): { Beast }
	local list: { Beast } = {}
	if type(value) ~= "table" then
		return list
	end
	for _, entry in value :: { any } do
		local beast = readBeast(entry)
		if beast ~= nil then
			table.insert(list, beast)
		end
	end
	return list
end

local function readEgg(value: unknown): Egg?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	local uid = row.uid
	local eggId = readInt(row.eggId)
	local placedAt = readFinite(row.placedAt)
	local hatchReadyAt = readFinite(row.hatchReadyAt)
	if type(uid) ~= "string" or uid == "" or eggId == nil or placedAt == nil or hatchReadyAt == nil then
		return nil
	end
	local egg: Egg = { uid = uid, eggId = eggId, placedAt = placedAt, hatchReadyAt = hatchReadyAt }
	local slotIndex = readInt(row.slotIndex)
	if slotIndex ~= nil then
		egg.slotIndex = slotIndex
	end
	local rolled = readInt(row.rolledGradeId)
	if rolled ~= nil then
		egg.rolledGradeId = rolled
	end
	return egg
end

local function readEggs(value: unknown): { Egg }
	local list: { Egg } = {}
	if type(value) ~= "table" then
		return list
	end
	for _, entry in value :: { any } do
		local egg = readEgg(entry)
		if egg ~= nil then
			table.insert(list, egg)
		end
	end
	return list
end

local function readCage(value: unknown): Cage?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	local uid = row.uid
	local eggId = readInt(row.eggId)
	local acquiredAt = readFinite(row.acquiredAt)
	if type(uid) ~= "string" or uid == "" or eggId == nil then
		return nil
	end
	local cage: Cage = { uid = uid, eggId = eggId, acquiredAt = if acquiredAt ~= nil then acquiredAt else 0 }
	if type(row.locked) == "boolean" then
		cage.locked = row.locked
	end
	local rolled = readInt(row.rolledGradeId)
	if rolled ~= nil then
		cage.rolledGradeId = rolled
	end
	return cage
end

local function readCages(value: unknown): { Cage }
	local list: { Cage } = {}
	if type(value) ~= "table" then
		return list
	end
	for _, entry in value :: { any } do
		local cage = readCage(entry)
		if cage ~= nil then
			table.insert(list, cage)
		end
	end
	return list
end

local function readSnapshot(value: unknown): PenSnapshot?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	local penLevel = readFinite(row.penLevel)
	local penSlotsMax = readFinite(row.penSlotsMax)
	local goldPerSec = readFinite(row.goldPerSec)
	if penLevel == nil or penSlotsMax == nil or goldPerSec == nil then
		return nil
	end
	local queue = readFinite(row.maxEggQueue)
	local bagMax = readFinite(row.cageInventoryMaxSlots)
	local storageMax = readFinite(row.monsterInventoryMaxSlots)
	local now = readFinite(row.serverNow)
	return {
		penLevel = math.max(1, math.floor(penLevel)),
		penSlotsMax = math.max(0, math.floor(penSlotsMax)),
		goldPerSec = goldPerSec,
		maxEggQueue = if queue ~= nil then math.max(0, math.floor(queue)) else math.floor(penConfig.maxEggQueue),
		cageInventoryMaxSlots = if bagMax ~= nil
			then math.max(0, math.floor(bagMax))
			else readConst("CageInventoryMaxSlots", 100),
		monsterInventoryMaxSlots = math.max(
			1,
			math.floor(if storageMax ~= nil then storageMax else readConst("MonsterInventoryMaxSlots", 200))
		),
		serverNow = if now ~= nil then now else 0,
		deployedMonsters = readBeasts(row.deployedMonsters),
		inventoryMonsters = readBeasts(row.inventoryMonsters),
		eggs = readEggs(row.eggs),
		cageInventory = readCages(row.cageInventory),
		lastAction = if type(row.lastAction) == "string" then row.lastAction else nil,
		actionOk = if type(row.actionOk) == "boolean" then row.actionOk else nil,
		actionReason = if type(row.actionReason) == "string" then row.actionReason else nil,
		actionChanged = if type(row.actionChanged) == "boolean" then row.actionChanged else nil,
		goldGained = readFinite(row.goldGained),
		dismantledCount = readFinite(row.dismantledCount),
	}
end

local state = {
	open = false,
	tab = "Beasts" :: PenUiRules.PenTabId,
	beastSort = "GoldDesc" :: PenUiRules.BeastSortMode,
	cageSort = "GradeDesc" :: PenUiRules.CageSortMode,
	selectedBeast = nil :: string?,
	selectedCage = nil :: string?,
	swapUid = nil :: string?,
	batchOpen = false,
	batchMode = "Beasts" :: "Beasts" | "Cages",
	latest = nil :: PenSnapshot?,
	clockOs = os.clock(),
	clockServer = 0,
	cleaned = false,
}

local connections: { RBXScriptConnection } = {}
local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local function serverNow(): number
	return state.clockServer + (os.clock() - state.clockOs)
end

local function anchorClock(snapshot: PenSnapshot)
	state.clockServer = snapshot.serverNow
	state.clockOs = os.clock()
end

local function formatMult(value: number): string
	if value >= 10 then
		return string.format("%.1f", value)
	end
	return string.format("%.2f", value)
end

local function clockText(seconds: number): string
	local total = math.max(0, math.floor(seconds + 0.5))
	return string.format("%d:%02d", math.floor(total / 60), total % 60)
end

local function durationText(seconds: number): string
	local total = math.max(0, math.floor(seconds + 0.5))
	return string.format("%dm %02ds", math.floor(total / 60), total % 60)
end

local function monsterTitle(beast: Beast): string
	local key = monsterNames[beast.monsterId]
	if key == nil or key == "" then
		return ""
	end
	return tr(key)
end

local function gradeTitle(gradeId: number): string
	local info = grades[gradeId]
	if info == nil or info.nameKey == "" then
		return ""
	end
	return tr(info.nameKey)
end

local function gradeHex(gradeId: number): string
	local info = grades[gradeId]
	if info == nil then
		return "#B8C0CC"
	end
	return info.colorHex
end

local function goldOf(beast: Beast, penLevel: number): number
	return PenIdleRules.getMonsterGoldPerSec(beast, penConfig, penLevel)
end

local function goldText(beast: Beast, penLevel: number): string
	return tr(LocalizationKeys.Hud_GoldPerSec, { amount = BigNumberRules.format(goldOf(beast, penLevel)) })
end

local function findBeast(list: { Beast }, uid: string?): Beast?
	if uid == nil then
		return nil
	end
	for _, beast in list do
		if beast.uid == uid then
			return beast
		end
	end
	return nil
end

local function deployedMap(list: { Beast }): { [string]: boolean }
	local map: { [string]: boolean } = {}
	for _, beast in list do
		map[beast.uid] = true
	end
	return map
end

local function hatchSpeed(penLevel: number): number
	local level = penConfig.penLevels[penLevel]
	if level == nil or type(level.penHatchSpeedMult) ~= "number" then
		return 1
	end
	return level.penHatchSpeedMult
end

local function penGoldMult(penLevel: number): number
	local level = penConfig.penLevels[penLevel]
	if level == nil or type(level.penGoldMult) ~= "number" then
		return 1
	end
	return level.penGoldMult
end

local function readyCount(snapshot: PenSnapshot): number
	local now = serverNow()
	local ready = 0
	for _, egg in snapshot.eggs do
		if egg.hatchReadyAt <= now then
			ready += 1
		end
	end
	return ready
end

local menuButton = PopButton.create({
	name = "OpenBeasts",
	parent = root,
	anchorPoint = Vector2.new(1, 0.5),
	position = UDim2.new(1, -hud.edgeMargin, hud.anchorScaleY, 0),
	size = UDim2.fromOffset(hud.buttonSize, hud.buttonSize),
	variant = "Reward",
	text = "",
	maxTextSize = 20,
	minTextSize = 8,
	onActivated = function()
		-- Wired after setOpen exists.
	end,
})
menuButton.button.AutoLocalize = false
local beastsIcon = Instance.new("ImageLabel")
beastsIcon.Name = "Icon"
beastsIcon.BackgroundTransparency = 1
beastsIcon.AnchorPoint = Vector2.new(0.5, 0.5)
beastsIcon.Position = UDim2.fromScale(0.5, 0.5)
beastsIcon.Size = UDim2.fromOffset(52, 52)
beastsIcon.ScaleType = Enum.ScaleType.Fit
beastsIcon.ZIndex = 6
beastsIcon.Parent = menuButton.button
HudIconUtil.applyIcon(beastsIcon, HudIconUtil.Ids.Beasts)

local countPill = Instance.new("Frame")
countPill.Name = "CageCount"
countPill.AnchorPoint = Vector2.new(1, 0)
countPill.Position = UDim2.new(1, 6, 0, -4)
countPill.AutomaticSize = Enum.AutomaticSize.X
countPill.Size = UDim2.fromOffset(22, 22)
countPill.BackgroundColor3 = UITheme.color("#22D3EE")
countPill.BorderSizePixel = 0
countPill.Visible = false
countPill.ZIndex = 8
countPill.Parent = menuButton.root
UITheme.applyCorner(countPill, 11)
local countPad = Instance.new("UIPadding")
countPad.PaddingLeft = UDim.new(0, 5)
countPad.PaddingRight = UDim.new(0, 5)
countPad.Parent = countPill
local countLabel = Instance.new("TextLabel")
countLabel.Name = "Value"
countLabel.BackgroundTransparency = 1
countLabel.Size = UDim2.new(0, 12, 1, 0)
countLabel.AutomaticSize = Enum.AutomaticSize.X
countLabel.Font = Enum.Font.GothamBold
countLabel.TextSize = 14
countLabel.TextColor3 = Color3.new(1, 1, 1)
countLabel.Text = ""
countLabel.AutoLocalize = false
countLabel.ZIndex = 9
countLabel.Parent = countPill
local readyDot = Instance.new("Frame")
readyDot.Name = "Ready"
readyDot.AnchorPoint = Vector2.new(1, 0)
readyDot.Position = UDim2.new(1, 4, 0, -2)
readyDot.Size = UDim2.fromOffset(16, 16)
readyDot.BackgroundColor3 = UITheme.color("#22C55E")
readyDot.BorderSizePixel = 0
readyDot.Visible = false
readyDot.ZIndex = 8
readyDot.Parent = menuButton.root
UITheme.applyCorner(readyDot, 8)
local readyStroke = Instance.new("UIStroke")
readyStroke.Color = UITheme.color("#090D16")
readyStroke.Thickness = 2
readyStroke.Parent = readyDot

local function syncButton()
	local modalOpen = player:GetAttribute(OPEN_ATTR) == true
	menuButton.root.Visible = not modalOpen
end

local function syncBadge()
	local snapshot = state.latest
	local stored = if snapshot ~= nil then #snapshot.cageInventory else 0
	local cap = if snapshot ~= nil then snapshot.cageInventoryMaxSlots else 0
	local ready = if snapshot ~= nil then readyCount(snapshot) else 0
	local badge = PenUiRules.computeHudBadge(stored, cap, ready)
	countPill.Visible = badge.kind == "CageCount" or badge.kind == "CageFull"
	readyDot.Visible = badge.kind == "ReadyDot"
	if badge.kind == "CageFull" then
		countPill.BackgroundColor3 = UITheme.color("#EF4444")
	else
		countPill.BackgroundColor3 = UITheme.color("#22D3EE")
	end
	countLabel.Text = tostring(badge.count)
end

local function fire(action: string, payload: { [string]: any }?)
	SoundManager.playCue("UiClick")
	if payload ~= nil then
		actionRemote:FireServer(action, payload)
	else
		actionRemote:FireServer(action)
	end
end

local setOpen: (boolean) -> ()
local refresh: () -> ()

local function buildSlots(snapshot: PenSnapshot?): { PenModalView.EggSlotModel }
	local queue = if snapshot ~= nil then snapshot.maxEggQueue else math.floor(penConfig.maxEggQueue)
	local slots: { PenModalView.EggSlotModel } = table.create(queue)
	local byIndex: { [number]: Egg } = {}
	local overflow: { Egg } = {}
	if snapshot ~= nil then
		for _, egg in snapshot.eggs do
			local index = egg.slotIndex
			if index ~= nil and index >= 1 and index <= queue and byIndex[index] == nil then
				byIndex[index] = egg
			else
				table.insert(overflow, egg)
			end
		end
	end
	local now = serverNow()
	local spare = 1
	for index = 1, queue do
		local egg = byIndex[index]
		if egg == nil then
			egg = overflow[spare]
			spare += 1
		end
		if egg == nil then
			slots[index] = { occupied = false, countdown = "", ready = false, progress = 0 }
		else
			local remaining = math.max(0, egg.hatchReadyAt - now)
			local span = math.max(0, egg.hatchReadyAt - egg.placedAt)
			local progress = if span <= 0 then 1 else math.clamp(1 - remaining / span, 0, 1)
			local ready = remaining <= 0
			local info = eggInfo[egg.eggId]
			local fallback = if info ~= nil then info.gradeId else eggGradeFallback[egg.eggId]
			slots[index] = {
				occupied = true,
				gradeId = CageCarryRules.resolveCageVisualGrade(egg.rolledGradeId, fallback),
				countdown = if ready then tr(LocalizationKeys.Pen_Cages_Btn_Claim) else clockText(remaining),
				ready = ready,
				progress = progress,
				uid = egg.uid,
			}
		end
	end
	return slots
end

local function shellLayout(): (ResponsiveUiRules.FullSafeModalLayout, PenUiRules.PenModalColumns)
	local metrics = canvas.getMetrics()
	local scale = if metrics.scale > 0 then metrics.scale else 1
	local topInset = GuiService:GetGuiInset().Y / scale
	local shell = ResponsiveUiRules.computeFullSafeModalLayout(
		metrics.virtualWidth,
		metrics.virtualHeight,
		metrics.isCompact == true,
		topInset
	)
	local columns = PenUiRules.computeModalColumns(shell.modalWidth, shell.modalHeight, metrics.isCompact == true)
	return shell, columns
end

local function emptyBeastInspector()
	return {
		empty = true,
		emptyText = tr(LocalizationKeys.Pen_Inspector_EmptyPrompt),
		monsterId = 0,
		gradeId = 0,
		name = "",
		gradeText = "",
		gradeColor = "#B8C0CC",
		statusText = "",
		deployed = false,
		locked = false,
		incomeTitle = "",
		rows = {},
		showCompare = false,
		compareLabel = "",
		compareValue = "",
		compareColor = "#94A3B8",
		leftText = "",
		leftVariant = "Neutral",
		leftAction = "",
		leftEnabled = false,
		rightText = "",
		rightVariant = "Neutral",
		rightAction = "",
		rightEnabled = false,
	}
end

local function emptyCageInspector()
	return {
		empty = true,
		emptyText = tr(LocalizationKeys.Pen_Cages_Inspector_EmptyPrompt),
		gradeId = 0,
		name = "",
		gradeText = "",
		gradeColor = "#B8C0CC",
		insideText = "",
		detailsTitle = "",
		guaranteedLabel = "",
		guaranteedValue = "",
		tameLabel = "",
		tameValue = "",
		possibleTitle = "",
		possible = {},
		locked = false,
		placeText = "",
		placeEnabled = false,
		sellText = "",
		sellEnabled = false,
		slotsNote = "",
	}
end

local function beastTiles(list: { Beast }, penLevel: number, selected: string?): { PenModalView.BeastTileModel }
	local tiles: { PenModalView.BeastTileModel } = {}
	for _, beast in list do
		table.insert(tiles, {
			uid = beast.uid,
			monsterId = beast.monsterId,
			gradeId = beast.gradeId,
			name = monsterTitle(beast),
			goldText = goldText(beast, penLevel),
			gradeColor = gradeHex(beast.gradeId),
			locked = beast.locked == true,
			selected = beast.uid == selected,
		})
	end
	return tiles
end

local function buildBeastInspector(snapshot: PenSnapshot, beast: Beast?, deployed: boolean)
	if beast == nil then
		return emptyBeastInspector()
	end
	local level = snapshot.penLevel
	local base = 0
	local monsterCfg = penConfig.monsters[beast.monsterId]
	if monsterCfg ~= nil then
		base = monsterCfg.penGoldPerSec
	end
	local gradeMult = 1
	local gradeCfg = penConfig.grades[beast.gradeId]
	if gradeCfg ~= nil then
		gradeMult = gradeCfg.penGoldMult
	end
	local penMult = penGoldMult(level)
	local income = goldOf(beast, level)
	local full = #snapshot.deployedMonsters >= snapshot.penSlotsMax and snapshot.penSlotsMax > 0
	local lowest = PenUiRules.findLowestDeployed(snapshot.deployedMonsters, penConfig, level)
	local showCompare = not deployed and full and lowest ~= nil
	local compareLabel = ""
	local compareValue = ""
	local compareColor = "#94A3B8"
	if showCompare and lowest ~= nil then
		local diff = income - goldOf(lowest, level)
		local absText = BigNumberRules.format(math.abs(diff))
		compareValue = if diff > 0 then "+" .. absText else if diff < 0 then "-" .. absText else absText
		compareColor = if diff > 0 then "#22C55E" else if diff < 0 then "#EF4444" else "#94A3B8"
		compareLabel = tr(LocalizationKeys.Pen_Inspector_CompareLowest, { name = monsterTitle(lowest) })
	end
	local locked = beast.locked == true
	local leftText = tr(LocalizationKeys.Pen_Btn_Deploy)
	local leftVariant = "Primary"
	local leftAction = "Deploy"
	if deployed then
		leftText = tr(LocalizationKeys.Pen_Btn_Recall)
		leftVariant = "Neutral"
		leftAction = "Recall"
	elseif state.swapUid ~= nil then
		leftText = tr(LocalizationKeys.Pen_Btn_Swap)
		leftVariant = "Action"
		leftAction = "Swap"
	elseif full then
		leftText = tr(LocalizationKeys.Pen_Btn_Swap)
		leftVariant = "Action"
		leftAction = "SwapLowest"
	end
	local refundCount, refundGold = PenUiRules.computeDismantlePreview(
		{ beast },
		{},
		beast.gradeId,
		penConfig,
		dismantleGoldSec
	)
	local rightText = tr(LocalizationKeys.Pen_Btn_Swap)
	local rightVariant = "Action"
	local rightAction = "SwapEnter"
	local rightEnabled = true
	if not deployed then
		rightText = if locked
			then tr(LocalizationKeys.Pen_Btn_Dismantle)
			else tr(LocalizationKeys.Pen_Btn_DismantleGold, { amount = BigNumberRules.format(refundGold) })
		rightVariant = "Danger"
		rightAction = "Dismantle"
		rightEnabled = not locked and refundCount > 0
	end
	return {
		empty = false,
		emptyText = tr(LocalizationKeys.Pen_Inspector_EmptyPrompt),
		uid = beast.uid,
		monsterId = beast.monsterId,
		gradeId = beast.gradeId,
		name = monsterTitle(beast),
		gradeText = gradeTitle(beast.gradeId),
		gradeColor = gradeHex(beast.gradeId),
		statusText = if deployed
			then tr(LocalizationKeys.Pen_Status_Deployed)
			else tr(LocalizationKeys.Pen_Status_Storage),
		deployed = deployed,
		locked = locked,
		incomeTitle = tr(LocalizationKeys.Pen_Inspector_IncomeBreakdown),
		rows = {
			{
				label = tr(LocalizationKeys.Pen_Inspector_PenIncome),
				value = tr(LocalizationKeys.Hud_GoldPerSec, { amount = BigNumberRules.format(income) }),
				valueColor = "#F5C451",
				iconId = HudIconUtil.Ids.Gold,
			},
			{
				label = tr(LocalizationKeys.Pen_Inspector_BaseRate),
				value = BigNumberRules.format(base) .. "/s",
				valueColor = "#E8EEF7",
				iconId = HudIconUtil.Ids.StatEnclosureGoldRate,
			},
			{
				label = tr(LocalizationKeys.Pen_Inspector_GradeMult),
				value = "×" .. formatMult(gradeMult) .. " (" .. gradeTitle(beast.gradeId) .. ")",
				valueColor = gradeHex(beast.gradeId),
				iconId = 0,
			},
			{
				label = tr(LocalizationKeys.Pen_Inspector_PenBonus),
				value = tr(LocalizationKeys.Pen_Header_PenLevelPill, { level = level, mult = formatMult(penMult) }),
				valueColor = "#22C55E",
				iconId = 0,
			},
		},
		showCompare = showCompare,
		compareLabel = compareLabel,
		compareValue = compareValue,
		compareColor = compareColor,
		leftText = leftText,
		leftVariant = leftVariant,
		leftAction = leftAction,
		leftEnabled = true,
		rightText = rightText,
		rightVariant = rightVariant,
		rightAction = rightAction,
		rightEnabled = rightEnabled,
	}
end

local function buildCageInspector(snapshot: PenSnapshot, cage: Cage?)
	if cage == nil then
		return emptyCageInspector()
	end
	local info = eggInfo[cage.eggId]
	local fallback = if info ~= nil then info.gradeId else eggGradeFallback[cage.eggId]
	local visual = CageCarryRules.resolveCageVisualGrade(cage.rolledGradeId, fallback)
	local speed = hatchSpeed(snapshot.penLevel)
	local baseHatch = if info ~= nil then info.hatchSeconds else 0
	local tame = PenUiRules.computeEffectiveTameSeconds(baseHatch, speed)
	local possible: { PenModalView.PossibleBeastModel } = {}
	local weights = if info ~= nil then info.weights else {}
	for _, entry in PenUiRules.computePossibleBeasts(weights) do
		local key = monsterNames[entry.monsterId]
		local pctText = if math.abs(entry.probabilityPct - math.floor(entry.probabilityPct + 0.5)) < 0.05
			then string.format("%d%%", math.floor(entry.probabilityPct + 0.5))
			else string.format("%.1f%%", entry.probabilityPct)
		table.insert(possible, {
			monsterId = entry.monsterId,
			name = if key ~= nil and key ~= "" then tr(key) else "",
			pctText = pctText,
		})
	end
	local gradeName = gradeTitle(visual)
	local gradeMult = if grades[visual] ~= nil then grades[visual].mult else 1
	local queueFull = #snapshot.eggs >= snapshot.maxEggQueue
	local locked = cage.locked == true
	local sellGold = DismantleRules.computeCageSellGold(cage.eggId, cage.rolledGradeId, buildCageSellConfig())
	return {
		empty = false,
		emptyText = tr(LocalizationKeys.Pen_Cages_Inspector_EmptyPrompt),
		uid = cage.uid,
		gradeId = visual,
		name = if info ~= nil and info.nameKey ~= "" then tr(info.nameKey) else "",
		gradeText = gradeName,
		gradeColor = gradeHex(visual),
		insideText = tr(LocalizationKeys.Pen_Cages_Inspector_GradeInside, { grade = gradeName }),
		detailsTitle = tr(LocalizationKeys.Pen_Cages_Inspector_Title),
		guaranteedLabel = tr(LocalizationKeys.Pen_Cages_Inspector_GuaranteedGrade),
		guaranteedValue = tr(LocalizationKeys.Pen_Cages_Inspector_GradeMult, {
			grade = gradeName,
			mult = formatMult(gradeMult),
		}),
		tameLabel = tr(LocalizationKeys.Pen_Cages_Inspector_TameTime),
		tameValue = tr(LocalizationKeys.Pen_Cages_Inspector_TameTimeValue, {
			duration = durationText(tame),
			speed = formatMult(speed),
		}),
		possibleTitle = tr(LocalizationKeys.Pen_Cages_Inspector_PossibleBeasts),
		possible = possible,
		locked = locked,
		placeText = tr(LocalizationKeys.Carry_Btn_PlacePen),
		placeEnabled = not queueFull,
		sellText = if locked
			then tr(LocalizationKeys.Pen_Cages_Btn_Sell)
			else tr(LocalizationKeys.Pen_Cages_Btn_SellGold, { amount = BigNumberRules.format(sellGold) }),
		sellEnabled = not locked,
		slotsNote = tr(LocalizationKeys.Pen_Cages_Inspector_SlotsNote, {
			count = #snapshot.eggs,
			max = snapshot.maxEggQueue,
		}),
	}
end

local function buildModel(): PenModalView.PenModalModel
	local snapshot = state.latest
	local shell, columns = shellLayout()
	local deployed = if snapshot ~= nil then snapshot.deployedMonsters else {}
	local storageSource = if snapshot ~= nil then snapshot.inventoryMonsters else {}
	local cages = if snapshot ~= nil then snapshot.cageInventory else {}
	local penLevel = if snapshot ~= nil then snapshot.penLevel else 1
	local sortedStorage = PenUiRules.sortBeasts(storageSource, penConfig, penLevel, state.beastSort)
	local sortedCages = PenUiRules.sortStoredCages(cages, eggGradeFallback, state.cageSort)
	local selectedBeast = findBeast(deployed, state.selectedBeast) or findBeast(sortedStorage, state.selectedBeast)
	if selectedBeast == nil then
		selectedBeast = deployed[1] or sortedStorage[1]
	end
	state.selectedBeast = if selectedBeast ~= nil then selectedBeast.uid else nil
	local selectedCage: Cage? = nil
	for _, cage in sortedCages do
		if cage.uid == state.selectedCage then
			selectedCage = cage
			break
		end
	end
	if selectedCage == nil then
		selectedCage = sortedCages[1]
	end
	state.selectedCage = if selectedCage ~= nil then selectedCage.uid else nil
	local slotMax = if snapshot ~= nil then snapshot.penSlotsMax else 0
	local queueMax = if snapshot ~= nil then snapshot.maxEggQueue else math.floor(penConfig.maxEggQueue)
	local bagMax = if snapshot ~= nil then snapshot.cageInventoryMaxSlots else readConst("CageInventoryMaxSlots", 100)
	local storageMax = if snapshot ~= nil
		then snapshot.monsterInventoryMaxSlots
		else math.max(1, math.floor(readConst("MonsterInventoryMaxSlots", 200)))
	local beastCols = math.max(1, columns.beastColumns)
	local storageCells = if #sortedStorage > 0
		then math.max(beastCols, math.ceil(#sortedStorage / beastCols) * beastCols)
		else 0
	local cageCols = math.max(1, columns.cageColumns)
	local bagCells = 0
	if #sortedCages > 0 then
		bagCells = math.min(bagMax, math.max(2, math.ceil(#sortedCages / cageCols)) * cageCols)
	end
	local swapBeast = findBeast(deployed, state.swapUid)
	local swapText = if swapBeast ~= nil
		then tr(LocalizationKeys.Pen_SwapBanner_Label, { name = monsterTitle(swapBeast) })
		else nil
	local stored = #cages
	local badge = PenUiRules.computeHudBadge(stored, bagMax, 0)
	local choices: { PenModalView.ChoiceModel } = {}
	if state.batchMode == "Cages" then
		local sellCfg = buildCageSellConfig()
		for gradeId = 1, 4 do
			local ok, res = DismantleRules.sellCagesByMaxGrade(cages, gradeId, sellCfg)
			local count = if ok then #res.soldUids else 0
			local gold = if ok then res.goldGained else 0
			table.insert(choices, {
				gradeId = gradeId,
				text = tr(LocalizationKeys.Pen_Popup_BatchUpTo, {
					grade = gradeTitle(gradeId),
					count = count,
					amount = BigNumberRules.format(gold),
				}),
				enabled = count > 0,
			})
		end
	else
		for gradeId = 1, 4 do
			local count, gold = PenUiRules.computeDismantlePreview(
				storageSource,
				deployedMap(deployed),
				gradeId,
				penConfig,
				dismantleGoldSec
			)
			table.insert(choices, {
				gradeId = gradeId,
				text = tr(LocalizationKeys.Pen_Popup_BatchUpTo, {
					grade = gradeTitle(gradeId),
					count = count,
					amount = BigNumberRules.format(gold),
				}),
				enabled = count > 0,
			})
		end
	end
	local inspectingDeployed = findBeast(deployed, state.selectedBeast) ~= nil
	local levelMult = penGoldMult(penLevel)
	return {
		open = state.open,
		tab = state.tab,
		layout = {
			modalTop = shell.modalTop,
			modalWidth = shell.modalWidth,
			modalHeight = shell.modalHeight,
			leftWidth = columns.leftWidth,
			rightWidth = columns.rightWidth,
			gap = columns.gap,
			beastTile = columns.beastTileSize,
			beastColumns = columns.beastColumns,
			cageTile = columns.cageTileSize,
			cageColumns = columns.cageColumns,
			incubatingSlot = columns.incubatingSlotSize,
		},
		header = {
			beastsText = tr(LocalizationKeys.Pen_Tab_Beasts),
			cagesText = tr(LocalizationKeys.Pen_Tab_Cages),
			cageBadge = if stored > 0 then tostring(stored) else nil,
			cageBadgeFull = badge.kind == "CageFull",
			goldText = tr(LocalizationKeys.Hud_GoldPerSec, {
				amount = BigNumberRules.format(if snapshot ~= nil then snapshot.goldPerSec else 0),
			}),
			deployedText = tr(LocalizationKeys.Pen_Header_DeployedPill, {
				deployed = #deployed,
				max = slotMax,
			}),
			penCagesText = tr(LocalizationKeys.Pen_Header_PenCagesPill, {
				count = if snapshot ~= nil then #snapshot.eggs else 0,
				max = queueMax,
			}),
			bagText = tr(LocalizationKeys.Pen_Header_BagPill, { count = stored, max = bagMax }),
		},
		beasts = {
			deployedTitle = tr(LocalizationKeys.Pen_Section_Deployed, { count = #deployed, max = slotMax }),
			penLevelText = tr(
				LocalizationKeys.Pen_Header_PenLevelPill,
				{ level = penLevel, mult = formatMult(levelMult) }
			),
			autoBestText = tr(LocalizationKeys.Pen_Btn_AutoBest),
			storageTitle = tr(LocalizationKeys.Pen_Section_Inventory, { count = #sortedStorage, max = storageMax }),
			sortText = if state.beastSort == "GradeDesc"
				then tr(LocalizationKeys.Pen_Sort_GradeDesc)
				else tr(LocalizationKeys.Pen_Sort_GoldDesc),
			batchText = tr(LocalizationKeys.Pen_Btn_BatchDismantle),
			emptyStorage = tr(LocalizationKeys.Pen_Empty_Inventory),
			swapText = swapText,
			cancelSwapText = tr(LocalizationKeys.Pen_Btn_CancelSwap),
			deployed = beastTiles(deployed, penLevel, state.selectedBeast),
			slotCount = slotMax,
			storage = beastTiles(sortedStorage, penLevel, state.selectedBeast),
			storageCells = storageCells,
		},
		cages = {
			incubatingTitle = tr(LocalizationKeys.Pen_Cages_Section_Incubating, {
				count = if snapshot ~= nil then #snapshot.eggs else 0,
				max = queueMax,
			}),
			bagTitle = tr(LocalizationKeys.Pen_Cages_Section_Bag, { count = stored, max = bagMax }),
			sortText = if state.cageSort == "NewestDesc"
				then tr(LocalizationKeys.Pen_Sort_NewestDesc)
				else tr(LocalizationKeys.Pen_Sort_GradeDesc),
			batchSellText = tr(LocalizationKeys.Pen_Cages_Btn_BatchSell),
			sortNewest = state.cageSort == "NewestDesc",
			emptyBag = tr(LocalizationKeys.Pen_Cages_Empty_Bag),
			slots = buildSlots(snapshot),
			bag = (function(): { PenModalView.CageTileModel }
				local tiles: { PenModalView.CageTileModel } = {}
				for _, cage in sortedCages do
					local info = eggInfo[cage.eggId]
					local fallback = if info ~= nil then info.gradeId else eggGradeFallback[cage.eggId]
					local visual = CageCarryRules.resolveCageVisualGrade(cage.rolledGradeId, fallback)
					table.insert(tiles, {
						uid = cage.uid,
						gradeId = visual,
						gradeText = gradeTitle(visual),
						gradeColor = gradeHex(visual),
						locked = cage.locked == true,
						selected = cage.uid == state.selectedCage,
					})
				end
				return tiles
			end)(),
			bagCells = bagCells,
		},
		beastInspector = buildBeastInspector(snapshot or {
			penLevel = penLevel,
			penSlotsMax = slotMax,
			goldPerSec = 0,
			maxEggQueue = queueMax,
			cageInventoryMaxSlots = bagMax,
			monsterInventoryMaxSlots = storageMax,
			serverNow = 0,
			deployedMonsters = deployed,
			inventoryMonsters = storageSource,
			eggs = {},
			cageInventory = cages,
		}, selectedBeast, inspectingDeployed),
		cageInspector = if snapshot ~= nil then buildCageInspector(snapshot, selectedCage) else emptyCageInspector(),
		batch = {
			open = state.batchOpen,
			title = if state.batchMode == "Cages"
				then tr(LocalizationKeys.Pen_Cages_Popup_BatchTitle)
				else tr(LocalizationKeys.Pen_Popup_BatchTitle),
			body = if state.batchMode == "Cages"
				then tr(LocalizationKeys.Pen_Cages_Popup_BatchBody)
				else tr(LocalizationKeys.Pen_Popup_BatchBody),
			choices = choices,
		},
	}
end

local view: PenModalView.PenModalHandle

local function presentToast(snapshot: PenSnapshot)
	local action = snapshot.lastAction
	if action == nil then
		return
	end
	if snapshot.actionOk ~= true then
		SoundManager.playCue("UiError")
	end
	local ok = snapshot.actionOk == true
	local message: string? = nil
	local color = "#E8EEF7"
	if action == "DeployMonster" and ok then
		message = tr(LocalizationKeys.Pen_Toast_Deployed)
		color = "#22C55E"
	elseif action == "DeployMonster" and snapshot.actionReason == "PenFull" then
		message = tr(LocalizationKeys.Pen_Err_PenFull)
		color = "#EF4444"
	elseif action == "RecallMonster" and ok then
		message = tr(LocalizationKeys.Pen_Toast_Recalled)
		color = "#22C55E"
	elseif action == "SwapMonster" and ok then
		state.swapUid = nil
		message = tr(LocalizationKeys.Pen_Toast_Swapped)
		color = "#22C55E"
	elseif action == "AutoDeployBest" and ok and snapshot.actionChanged == true then
		message = tr(LocalizationKeys.Pen_Toast_AutoBestApplied)
		color = "#22C55E"
	elseif action == "AutoDeployBest" and ok then
		message = tr(LocalizationKeys.Pen_Toast_AutoBestNoChange)
		color = "#F59E0B"
	elseif action == "SetMonsterLocked" and ok then
		local beast = findBeast(snapshot.deployedMonsters, state.selectedBeast)
			or findBeast(snapshot.inventoryMonsters, state.selectedBeast)
		local locked = beast ~= nil and beast.locked == true
		message = if locked then tr(LocalizationKeys.Pen_Toast_Locked) else tr(LocalizationKeys.Pen_Toast_Unlocked)
		color = "#E8EEF7"
	elseif (action == "DismantleMonsters" or action == "DismantleMonstersByGrade") and ok then
		state.batchOpen = false
		message = tr(LocalizationKeys.Pen_Toast_Dismantled, {
			count = math.floor(snapshot.dismantledCount or 0),
			amount = BigNumberRules.format(snapshot.goldGained or 0),
		})
		color = "#22C55E"
	elseif action == "SetCageLocked" and ok then
		local foundLocked = false
		for _, cage in snapshot.cageInventory do
			if cage.uid == state.selectedCage then
				foundLocked = cage.locked == true
				break
			end
		end
		message = if foundLocked
			then tr(LocalizationKeys.Pen_Cages_Toast_Locked)
			else tr(LocalizationKeys.Pen_Cages_Toast_Unlocked)
		color = "#E8EEF7"
	elseif (action == "SellCages" or action == "SellCagesByGrade") and ok then
		state.batchOpen = false
		message = tr(LocalizationKeys.Pen_Cages_Toast_Sold, {
			count = math.floor(snapshot.dismantledCount or 0),
			amount = BigNumberRules.format(snapshot.goldGained or 0),
		})
		color = "#22C55E"
	elseif snapshot.actionReason == "NothingToSell" then
		message = tr(LocalizationKeys.Pen_Cages_Err_NothingToSell)
		color = "#F59E0B"
	elseif snapshot.actionReason == "LockedBeast" then
		message = tr(LocalizationKeys.Pen_Err_LockedBeast)
		color = "#EF4444"
	elseif snapshot.actionReason == "NothingToDismantle" then
		message = tr(LocalizationKeys.Pen_Err_NothingToDismantle)
		color = "#F59E0B"
	elseif snapshot.actionReason == "MonsterInventoryFull" then
		message = tr(LocalizationKeys.Pen_Err_StorageFull)
		color = "#EF4444"
	elseif action == "PlaceStoredCage" and ok then
		message = tr(LocalizationKeys.Carry_Toast_Placed)
		color = "#22C55E"
	elseif action == "PlaceStoredCage" and snapshot.actionReason == "EggQueueFull" then
		message = tr(LocalizationKeys.Carry_Err_StoredPenQueueFull)
		color = "#F59E0B"
	elseif not ok then
		message = tr(LocalizationKeys.Pen_Err_ActionFailed)
		color = "#EF4444"
	end
	if message ~= nil and state.open then
		view:showToast(message, color)
	end
end

local function onAction(action: string, uid: string)
	local snapshot = state.latest
	if action == "CancelSwap" then
		state.swapUid = nil
		SoundManager.playCue("UiClick")
		refresh()
		return
	end
	if action == "Recall" then
		fire("RecallMonster", { monsterUid = uid })
	elseif action == "Deploy" then
		fire("DeployMonster", { monsterUid = uid })
	elseif action == "SwapEnter" or (action == "Swap" and state.swapUid == nil) then
		state.swapUid = uid
		SoundManager.playCue("UiClick")
		refresh()
	elseif action == "Swap" and state.swapUid ~= nil then
		fire("SwapMonster", { deployedUid = state.swapUid, inventoryUid = uid })
	elseif action == "SwapLowest" and snapshot ~= nil then
		local lowest = PenUiRules.findLowestDeployed(snapshot.deployedMonsters, penConfig, snapshot.penLevel)
		if lowest ~= nil then
			fire("SwapMonster", { deployedUid = lowest.uid, inventoryUid = uid })
		end
	elseif action == "Dismantle" then
		local beast = if snapshot ~= nil
			then findBeast(snapshot.inventoryMonsters, uid) or findBeast(snapshot.deployedMonsters, uid)
			else nil
		if beast ~= nil and beast.locked == true then
			SoundManager.playCue("UiError")
			view:showToast(tr(LocalizationKeys.Pen_Err_LockedBeast), "#EF4444")
			return
		end
		fire("DismantleMonsters", { monsterUids = { uid } })
	elseif action == "Place" then
		fire("PlaceStoredCage", { cageUid = uid })
	elseif action == "SellCage" then
		if snapshot ~= nil then
			for _, cage in snapshot.cageInventory do
				if cage.uid == uid and cage.locked == true then
					SoundManager.playCue("UiError")
					view:showToast(tr(LocalizationKeys.Pen_Cages_Err_LockedCage), "#EF4444")
					return
				end
			end
		end
		fire("SellCages", { cageUids = { uid } })
	end
end

view = PenModalView.create(root, {
	onClose = function()
		setOpen(false)
	end,
	onTab = function(tab: PenModalView.PenTabId)
		state.tab = tab
		SoundManager.playCue("UiClick")
		refresh()
	end,
	onBeastSort = function()
		state.beastSort = if state.beastSort == "GoldDesc" then "GradeDesc" else "GoldDesc"
		SoundManager.playCue("UiClick")
		refresh()
	end,
	onCageSort = function()
		state.cageSort = if state.cageSort == "GradeDesc" then "NewestDesc" else "GradeDesc"
		SoundManager.playCue("UiClick")
		refresh()
	end,
	onAutoBest = function()
		fire("AutoDeployBest")
	end,
	onBatchOpen = function()
		state.batchMode = "Beasts"
		state.batchOpen = true
		SoundManager.playCue("UiClick")
		refresh()
	end,
	onCageBatchOpen = function()
		state.batchMode = "Cages"
		state.batchOpen = true
		SoundManager.playCue("UiClick")
		refresh()
	end,
	onBatchClose = function()
		state.batchOpen = false
		SoundManager.playCue("UiClick")
		refresh()
	end,
	onBatchGrade = function(gradeId: number)
		local snapshot = state.latest
		if snapshot == nil then
			return
		end
		if state.batchMode == "Cages" then
			local ok, res = DismantleRules.sellCagesByMaxGrade(snapshot.cageInventory, gradeId, buildCageSellConfig())
			if not ok or #res.soldUids <= 0 then
				SoundManager.playCue("UiError")
				view:showToast(tr(LocalizationKeys.Pen_Cages_Err_NothingToSell), "#F59E0B")
				return
			end
			fire("SellCagesByGrade", { maxGradeId = gradeId })
			return
		end
		local count = PenUiRules.computeDismantlePreview(
			snapshot.inventoryMonsters,
			deployedMap(snapshot.deployedMonsters),
			gradeId,
			penConfig,
			dismantleGoldSec
		)
		if count <= 0 then
			SoundManager.playCue("UiError")
			view:showToast(tr(LocalizationKeys.Pen_Err_NothingToDismantle), "#F59E0B")
			return
		end
		fire("DismantleMonstersByGrade", { maxGradeId = gradeId })
	end,
	onSelectBeast = function(uid: string)
		state.selectedBeast = uid
		SoundManager.playCue("UiClick")
		refresh()
	end,
	onSelectCage = function(uid: string)
		state.selectedCage = uid
		SoundManager.playCue("UiClick")
		refresh()
	end,
	onClaimEgg = function(uid: string)
		local snapshot = state.latest
		if snapshot == nil then
			return
		end
		local now = serverNow()
		local target: Egg? = nil
		for _, egg in snapshot.eggs do
			if egg.uid == uid then
				target = egg
				break
			end
		end
		if target == nil or target.hatchReadyAt > now then
			return
		end
		-- Keep the modal open so several ready cages can be claimed in a row.
		player:SetAttribute("NoCameraHatchUntil", os.clock() + 5)
		fire("HatchEgg", { eggUid = uid })
	end,
	onAction = onAction,
	onToggleLock = function(uid: string, locked: boolean)
		fire("SetMonsterLocked", { monsterUid = uid, locked = locked })
	end,
	onToggleCageLock = function(uid: string, locked: boolean)
		fire("SetCageLocked", { cageUid = uid, locked = locked })
	end,
})

function setOpen(open: boolean)
	if state.cleaned then
		return
	end
	if open then
		if state.open then
			return
		end
		local snapshot = state.latest
		state.tab = PenUiRules.resolveDefaultTab(
			if snapshot ~= nil then #snapshot.deployedMonsters else 0,
			if snapshot ~= nil then #snapshot.inventoryMonsters else 0,
			if snapshot ~= nil then #snapshot.cageInventory else 0
		)
		state.open = true
		state.batchOpen = false
		player:SetAttribute(OWNER_ATTR, OWNER_PEN)
		player:SetAttribute(OPEN_ATTR, true)
		syncButton()
		view:apply(buildModel())
		SoundManager.playCue("UiOpen")
		return
	end
	state.open = false
	state.batchOpen = false
	state.swapUid = nil
	view:apply(buildModel())
	if player:GetAttribute(OWNER_ATTR) == OWNER_PEN then
		player:SetAttribute(OWNER_ATTR, nil)
		player:SetAttribute(OPEN_ATTR, false)
	end
	syncButton()
	SoundManager.playCue("UiClose")
end

function refresh()
	if state.cleaned or not state.open then
		syncBadge()
		syncButton()
		return
	end
	view:apply(buildModel())
	syncBadge()
end

menuButton.button.Activated:Connect(function()
	if not state.open then
		setOpen(true)
	end
end)

local function hideForOtherOwner()
	local owner = player:GetAttribute(OWNER_ATTR)
	if owner ~= OWNER_PEN and state.open then
		state.open = false
		state.batchOpen = false
		state.swapUid = nil
		view:apply(buildModel())
		syncButton()
	end
end

local function cleanup()
	if state.cleaned then
		return
	end
	state.cleaned = true
	if player:GetAttribute(OWNER_ATTR) == OWNER_PEN then
		player:SetAttribute(OWNER_ATTR, nil)
		player:SetAttribute(OPEN_ATTR, false)
	end
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	view:destroy()
	menuButton:destroy()
	canvas.destroy()
end

track(stateRemote.OnClientEvent:Connect(function(payload: unknown)
	local snapshot = readSnapshot(payload)
	if snapshot == nil or state.cleaned then
		return
	end
	state.latest = snapshot
	anchorClock(snapshot)
	if state.swapUid ~= nil and findBeast(snapshot.deployedMonsters, state.swapUid) == nil then
		state.swapUid = nil
	end
	syncBadge()
	if snapshot.lastAction ~= nil and state.open then
		presentToast(snapshot)
	end
	if state.open then
		view:apply(buildModel())
	end
end))
track(player:GetAttributeChangedSignal(OWNER_ATTR):Connect(hideForOtherOwner))
track(player:GetAttributeChangedSignal(OPEN_ATTR):Connect(syncButton))
track(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
	if processed or not state.open then
		return
	end
	if input.KeyCode == Enum.KeyCode.Escape then
		if state.batchOpen then
			state.batchOpen = false
			refresh()
		else
			setOpen(false)
		end
	end
end))
track(canvas.onResized(function()
	if state.open then
		refresh()
	end
end))
local stopLocale = Localization.onChanged(function()
	if state.open then
		refresh()
	end
	syncBadge()
end)
track(script.Destroying:Connect(function()
	local stop = stopLocale
	stopLocale = nil
	if stop ~= nil then
		stop()
	end
	cleanup()
end))

task.spawn(function()
	while not state.cleaned do
		task.wait(0.25)
		if state.cleaned then
			break
		end
		syncBadge()
		if state.open then
			view:setCountdowns(buildSlots(state.latest))
		end
	end
end)

syncBadge()
syncButton()
