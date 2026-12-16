--!strict
-- 1F idle HUD built on ResponsiveCanvas (1920x1080 virtual design coordinates).
-- Every player-facing string comes from LocalizationKeys. Visuals use Style 1 UITheme.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ItemIconUtil = require(ReplicatedStorage.Core.ItemIconUtil)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local TableData = require(ReplicatedStorage.Core.TableData)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local AudioZoneRules = require(ReplicatedStorage.Shared.Rules.AudioZoneRules)
local BigNumberRules = require(ReplicatedStorage.Shared.Rules.BigNumberRules)
local CageCarryRules = require(ReplicatedStorage.Shared.Rules.CageCarryRules)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local SettingsRules = require(ReplicatedStorage.Shared.Rules.SettingsRules)
local UITheme = require(script.Parent.UI.UITheme)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local ModalShell = require(script.Parent.UI.Components.ModalShell)
local PopButton = require(script.Parent.UI.Components.PopButton)
local SoundManager = require(script.Parent.Systems.SoundManager)
local VfxManager = require(script.Parent.Systems.VfxManager)

local GOLD_ITEM_ID = 1
local LOBBY_NAME = "WildHunterLobby"
local LAYOUT = ResponsiveUiRules.LOBBY_HUD

local CARRY_FAILURE_KEYS: { [string]: string } = {
	CarryingCage = LocalizationKeys.EntryBlock_CarryingCage,
	CageInventoryFull = LocalizationKeys.EntryBlock_CageInventoryFull,
	EggQueueFull = LocalizationKeys.Carry_Err_PenQueueFull,
}

local WEAPON_NAME_KEYS: { [string]: string } = {
	Greatsword = LocalizationKeys.Weapon_IronGreatsword_Name,
	Hammer = LocalizationKeys.Weapon_IronHammer_Name,
	DualBlades = LocalizationKeys.Weapon_TwinIronDaggers_Name,
	Staff = LocalizationKeys.Weapon_OakStaff_Name,
}

type StoredCage = {
	uid: string,
	eggId: number,
	acquiredAt: number,
	locked: boolean?,
}

type IdleSnapshot = {
	gold: number,
	goldPerSec: number,
	penLevel: number,
	dummyLevel: number,
	penSlotsMax: number,
	maxEggQueue: number,
	nextPenCost: number?,
	nextDummyCost: number?,
	masteryByWeapon: { [string]: number }?,
	activeWeaponType: string?,
	eggs: { any }?,
	deployedMonsters: { any }?,
	inventoryMonsters: { any }?,
	pvpEnabled: boolean?,
	offlineEarned: number?,
	offlineElapsedSec: number?,
	carryingCage: { uid: string, eggId: number, acquiredAt: number, sourceFloor: number }?,
	cageInventory: { StoredCage }?,
	cageInventoryMaxSlots: number?,
	entryBlockReason: string?,
	lastAction: string?,
	actionOk: boolean?,
	actionReason: string?,
}

type BagRow = {
	host: Frame,
	label: TextLabel,
	place: PopButton.PopButtonHandle,
}

local textPrimary = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
local textMuted = UITheme.color(UIThemeTokens.COLORS.TextMuted)
local accentGold = UITheme.color(UIThemeTokens.COLORS.AccentGold)
local accentCyan = UITheme.color(UIThemeTokens.COLORS.AccentCyan)
local strokeDark = UITheme.color(UIThemeTokens.COLORS.StrokeDark)
local strokeRim = UITheme.color(UIThemeTokens.COLORS.StrokeRim)
local rewardGold = UITheme.color(UIThemeTokens.BUTTONS.Reward.top)
local reward = UIThemeTokens.BUTTONS.Reward

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local function finite(value: any, fallback: number): number
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return fallback
end

local function readMasteryPercent(): number
	local ok, rows = pcall(function()
		return TableData.rows("ConstDataSheet")
	end)
	if not ok or type(rows) ~= "table" then
		return 1
	end
	for _, row in rows do
		if type(row) == "table" and row.Key == "MasteryDamagePctPerPoint" then
			local value = tonumber(row.Value)
			if value ~= nil and value == value and value > 0 and value < math.huge then
				return value
			end
		end
	end
	return 1
end

local function formatPct(value: number): string
	if value >= 1000 then
		return BigNumberRules.format(value)
	end
	local rounded = math.floor(value * 10 + 0.5) / 10
	if rounded == math.floor(rounded) then
		return tostring(math.floor(rounded))
	end
	return string.format("%.1f", rounded)
end

local masteryPercentPerPoint = readMasteryPercent()

local cageNameKeys: { [number]: string } = {}
for _, row in TableData.rows("EggDataSheet") do
	local id = tonumber(row.Id)
	if id ~= nil and row.NameKey ~= nil and row.NameKey ~= "" then
		cageNameKeys[id] = row.NameKey
	end
end

local function cageName(eggId: number): string
	return Localization.getText(cageNameKeys[eggId] or LocalizationKeys.Carry_Cage_Name)
end

Localization.preloadAsync()

local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
if remotes == nil then
	warn("[IdleHud] Remotes folder missing")
	return
end
local idleAction = remotes:WaitForChild(RemoteNames.IdleAction, 30)
local idleState = remotes:WaitForChild(RemoteNames.IdleStateSync, 30)
if idleAction == nil or not idleAction:IsA("RemoteEvent") or idleState == nil or not idleState:IsA("RemoteEvent") then
	warn("[IdleHud] Idle remotes missing")
	return
end
local actionEvent = idleAction :: RemoteEvent
local stateEvent = idleState :: RemoteEvent

local canvas = ResponsiveCanvas.create(playerGui, "WildHunterHud", {
	displayOrder = 20,
	resetOnSpawn = false,
	replaceExisting = true,
})
local root = canvas.root

local function makeFitLabel(
	name: string,
	parent: Instance,
	size: UDim2,
	maxTextSize: number,
	minTextSize: number,
	color: Color3,
	font: Enum.Font,
	alignX: Enum.TextXAlignment
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Size = size
	label.Font = font
	label.TextXAlignment = alignX
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = color
	label.Text = ""
	ResponsiveCanvas.fitText(label, maxTextSize, minTextSize)
	UITheme.applyStroke(label, strokeDark, UIThemeTokens.STROKES.text, 0)
	label.Parent = parent
	return label
end

local function addBody(parent: Frame): Frame
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.Size = UDim2.fromScale(1, 1)
	body.Active = false
	body.ZIndex = 2
	body.Parent = parent
	return body
end

-- 1. Top-Center Compact Status Strip (leaves center 3D view wide open on Mobile & PC)
local topCard = Instance.new("Frame")
topCard.Name = "TopStatusStrip"
topCard.AnchorPoint = Vector2.new(0.5, 0)
topCard.Position = UDim2.new(0.5, 0, 0, LAYOUT.topMargin)
topCard.Size = UDim2.fromOffset(LAYOUT.topStatusWidth, LAYOUT.topStatusHeight)
topCard.Active = false
topCard.Parent = root
UITheme.applyPanelStyle(topCard, {
	corner = UIThemeTokens.CORNERS.panel,
	rimColor = strokeRim,
})

local topBody = addBody(topCard)

local topPadding = Instance.new("UIPadding")
topPadding.PaddingTop = UDim.new(0, 8)
topPadding.PaddingBottom = UDim.new(0, 8)
topPadding.PaddingLeft = UDim.new(0, 18)
topPadding.PaddingRight = UDim.new(0, 18)
topPadding.Parent = topBody

local topGrid = Instance.new("UIGridLayout")
topGrid.CellSize = UDim2.new(0.333, -8, 0.5, -2)
topGrid.CellPadding = UDim2.fromOffset(10, 4)
topGrid.FillDirection = Enum.FillDirection.Horizontal
topGrid.HorizontalAlignment = Enum.HorizontalAlignment.Center
topGrid.VerticalAlignment = Enum.VerticalAlignment.Center
topGrid.SortOrder = Enum.SortOrder.LayoutOrder
topGrid.Parent = topBody

local function makeStatChip(name: string, order: number, color: Color3): TextLabel
	local label = makeFitLabel(
		name,
		topBody,
		UDim2.fromScale(1, 1),
		24,
		10,
		color,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	label.LayoutOrder = order
	return label
end

local penLabel = makeStatChip("PenLevel", 1, textPrimary)
local dummyLabel = makeStatChip("DummyLevel", 2, textPrimary)
local masteryLabel = makeStatChip("Mastery", 3, accentGold)
local eggLabel = makeStatChip("EggQueue", 4, accentCyan)
local slotLabel = makeStatChip("PenSlots", 5, textMuted)

-- 2. Top-Center Offline Reward Toast Banner (Hunter Gold ribbon)
local banner = Instance.new("Frame")
banner.Name = "OfflineReward"
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.Position = UDim2.new(0.5, 0, 0, LAYOUT.topMargin + LAYOUT.topStatusHeight + LAYOUT.offlineBannerGap)
banner.Size = UDim2.fromOffset(LAYOUT.offlineBannerWidth, LAYOUT.offlineBannerHeight)
banner.BorderSizePixel = 0
banner.Visible = false
banner.Active = false
banner.ZIndex = 41
banner.Parent = root
UITheme.applyVerticalGradient(banner, reward.top, reward.mid, reward.bottom)
UITheme.applyCorner(banner, UIThemeTokens.CORNERS.panel)
UITheme.applyStroke(banner, strokeDark, UIThemeTokens.STROKES.outer, 0)

local bannerPadding = Instance.new("UIPadding")
bannerPadding.PaddingLeft = UDim.new(0, 16)
bannerPadding.PaddingRight = UDim.new(0, 16)
bannerPadding.Parent = banner

local bannerText = makeFitLabel(
	"OfflineRewardText",
	banner,
	UDim2.fromScale(1, 1),
	28,
	20,
	textPrimary,
	Enum.Font.GothamBold,
	Enum.TextXAlignment.Center
)
bannerText.TextWrapped = true

local function formatOfflineDuration(seconds: number): string
	local total = math.max(0, math.floor(finite(seconds, 0) + 0.5))
	local hours = math.floor(total / 3600)
	local minutes = math.floor((total % 3600) / 60)
	local secs = total % 60
	if hours > 0 then
		return string.format("%dh %dm", hours, minutes)
	end
	if minutes > 0 then
		return string.format("%dm %ds", minutes, secs)
	end
	return string.format("%ds", secs)
end

local offlineModal = ModalShell.create({
	name = "OfflineRewardModal",
	parent = root,
	width = 560,
	height = 380,
	title = "",
})
offlineModal.backdrop.ZIndex = 60

local offlineElapsedLabel = makeFitLabel(
	"Elapsed",
	offlineModal.content,
	UDim2.new(1, 0, 0, 44),
	28,
	20,
	textPrimary,
	Enum.Font.GothamBold,
	Enum.TextXAlignment.Center
)
offlineElapsedLabel.Position = UDim2.fromOffset(0, 12)

local offlineGoldLabel = makeFitLabel(
	"GoldEarned",
	offlineModal.content,
	UDim2.new(1, 0, 0, 84),
	42,
	24,
	accentGold,
	Enum.Font.GothamBlack,
	Enum.TextXAlignment.Center
)
offlineGoldLabel.Position = UDim2.fromOffset(0, 68)

local offlineRateLabel = makeFitLabel(
	"RateNote",
	offlineModal.content,
	UDim2.new(1, 0, 0, 40),
	24,
	20,
	textMuted,
	Enum.Font.GothamBold,
	Enum.TextXAlignment.Center
)
offlineRateLabel.Position = UDim2.fromOffset(0, 160)

local offlineConfirm = PopButton.create({
	name = "ConfirmOffline",
	parent = offlineModal.content,
	anchorPoint = Vector2.new(0.5, 1),
	position = UDim2.new(0.5, 0, 1, -8),
	size = UDim2.fromOffset(240, 56),
	variant = "Primary",
	maxTextSize = 28,
	minTextSize = 20,
	onActivated = function()
		SoundManager.playCue("UiClick")
		actionEvent:FireServer("AckOfflineReward")
		offlineModal:close()
	end,
})

local carryBar = Instance.new("Frame")
carryBar.Name = "CarryCageBar"
carryBar.AnchorPoint = Vector2.new(0.5, 0)
carryBar.Position = UDim2.new(
	0.5,
	0,
	0,
	LAYOUT.topMargin
		+ LAYOUT.topStatusHeight
		+ LAYOUT.offlineBannerGap
		+ LAYOUT.offlineBannerHeight
		+ LAYOUT.dummyAutoBannerGap
)
carryBar.Size = UDim2.fromOffset(LAYOUT.carryBarWidth, LAYOUT.carryBarHeight)
carryBar.Active = false
carryBar.Visible = false
carryBar.Parent = root
UITheme.applyPanelStyle(carryBar, { corner = UIThemeTokens.CORNERS.panel, rimColor = strokeRim })

local carryBody = addBody(carryBar)
local carryLabel = makeFitLabel(
	"CarriedCage",
	carryBody,
	UDim2.new(1, -348, 1, 0),
	24,
	20,
	textPrimary,
	Enum.Font.GothamBold,
	Enum.TextXAlignment.Left
)
carryLabel.Position = UDim2.fromOffset(14, 0)
carryLabel.TextWrapped = true

local function sendCageAction(action: string, payload: { cageUid: string }?)
	SoundManager.playCue("UiClick")
	actionEvent:FireServer(action, payload)
end

local function makeCarryButton(
	name: string,
	rightOffset: number,
	variant: UIThemeTokens.ButtonVariant,
	action: string
): PopButton.PopButtonHandle
	return PopButton.create({
		name = name,
		parent = carryBody,
		anchorPoint = Vector2.new(1, 0),
		position = UDim2.new(1, rightOffset, 0, 7),
		size = UDim2.fromOffset(152, 43),
		variant = variant,
		maxTextSize = 24,
		minTextSize = 20,
		onActivated = function()
			sendCageAction(action)
		end,
	})
end

local carryPlaceButton = makeCarryButton("PlaceInPen", -170, "Primary", "PlaceCarriedCage")
local carryStoreButton = makeCarryButton("StoreInBag", -10, "Action", "StoreCarriedCage")

-- 3. Bottom-Left Currency Card
local goldCard = Instance.new("Frame")
goldCard.Name = "BottomLeftGold"
goldCard.AnchorPoint = Vector2.new(0, 1)
goldCard.Position = UDim2.new(0, LAYOUT.edgeMargin, 1, -LAYOUT.bottomMargin)
goldCard.Size = UDim2.fromOffset(LAYOUT.goldCardWidth, LAYOUT.goldCardHeight)
goldCard.Active = false
goldCard.Parent = root
UITheme.applyPanelStyle(goldCard, {
	corner = UIThemeTokens.CORNERS.panel,
	rimColor = strokeRim,
})

local goldBody = addBody(goldCard)

local goldPadding = Instance.new("UIPadding")
goldPadding.PaddingTop = UDim.new(0, 10)
goldPadding.PaddingBottom = UDim.new(0, 10)
goldPadding.PaddingLeft = UDim.new(0, 12)
goldPadding.PaddingRight = UDim.new(0, 16)
goldPadding.Parent = goldBody

local goldLayout = Instance.new("UIListLayout")
goldLayout.FillDirection = Enum.FillDirection.Horizontal
goldLayout.VerticalAlignment = Enum.VerticalAlignment.Center
goldLayout.Padding = UDim.new(0, 14)
goldLayout.SortOrder = Enum.SortOrder.LayoutOrder
goldLayout.Parent = goldBody

local iconFrame = Instance.new("Frame")
iconFrame.Name = "GoldIconFrame"
iconFrame.LayoutOrder = 1
iconFrame.Size = UDim2.fromOffset(70, 70)
iconFrame.BorderSizePixel = 0
iconFrame.Active = false
iconFrame.Parent = goldBody
UITheme.applyVerticalGradient(iconFrame, reward.top, reward.mid, reward.bottom)
UITheme.applyCorner(iconFrame, UIThemeTokens.CORNERS.inset)
UITheme.applyStroke(iconFrame, strokeDark, UIThemeTokens.STROKES.outer, 0)

local goldIcon = Instance.new("ImageLabel")
goldIcon.Name = "GoldIcon"
goldIcon.BackgroundTransparency = 1
goldIcon.Size = UDim2.fromScale(1, 1)
goldIcon.ScaleType = Enum.ScaleType.Fit
goldIcon.Parent = iconFrame
UITheme.applyCorner(goldIcon, UIThemeTokens.CORNERS.inset)

local goldBadge = Instance.new("TextLabel")
goldBadge.Name = "GoldBadge"
goldBadge.BackgroundTransparency = 1
goldBadge.Size = UDim2.fromScale(1, 1)
goldBadge.Font = Enum.Font.GothamBlack
goldBadge.TextColor3 = strokeDark
goldBadge.Text = ""
goldBadge.Visible = false
ResponsiveCanvas.fitText(goldBadge, 24, 10)
goldBadge.Parent = iconFrame

local goldTextFrame = Instance.new("Frame")
goldTextFrame.Name = "GoldText"
goldTextFrame.LayoutOrder = 2
goldTextFrame.Size = UDim2.new(1, -84, 1, 0)
goldTextFrame.BackgroundTransparency = 1
goldTextFrame.Active = false
goldTextFrame.Parent = goldBody

local goldTextLayout = Instance.new("UIListLayout")
goldTextLayout.FillDirection = Enum.FillDirection.Vertical
goldTextLayout.VerticalAlignment = Enum.VerticalAlignment.Center
goldTextLayout.Padding = UDim.new(0, 2)
goldTextLayout.SortOrder = Enum.SortOrder.LayoutOrder
goldTextLayout.Parent = goldTextFrame

local goldAmount = makeFitLabel(
	"GoldAmount",
	goldTextFrame,
	UDim2.new(1, 0, 0, 44),
	38,
	14,
	rewardGold,
	Enum.Font.GothamBlack,
	Enum.TextXAlignment.Left
)
goldAmount.LayoutOrder = 1

local goldRate = makeFitLabel(
	"GoldRate",
	goldTextFrame,
	UDim2.new(1, 0, 0, 26),
	24,
	10,
	textMuted,
	Enum.Font.GothamBold,
	Enum.TextXAlignment.Left
)
goldRate.LayoutOrder = 2

-- 4. Right-Middle Action Rail (stays above Bottom-Right Mobile Jump/Combat Touch zone)
local actionBar = Instance.new("Frame")
actionBar.Name = "RightActionRail"
actionBar.AnchorPoint = Vector2.new(1, 0.5)
actionBar.Position = UDim2.new(1, -LAYOUT.edgeMargin, LAYOUT.actionRailAnchorY, 0)
actionBar.Size = UDim2.fromOffset(LAYOUT.actionRailWidth, LAYOUT.actionRailHeight)
actionBar.BackgroundTransparency = 1
actionBar.Active = false
actionBar.Parent = root

local actionLayout = Instance.new("UIListLayout")
actionLayout.FillDirection = Enum.FillDirection.Vertical
actionLayout.VerticalAlignment = Enum.VerticalAlignment.Center
actionLayout.Padding = UDim.new(0, LAYOUT.actionButtonGap)
actionLayout.SortOrder = Enum.SortOrder.LayoutOrder
actionLayout.Parent = actionBar

local buttonSize = UDim2.new(1, 0, 0, LAYOUT.actionButtonHeight)

local function makeAction(
	parent: Instance,
	name: string,
	order: number,
	variant: UIThemeTokens.ButtonVariant,
	actionName: string
): PopButton.PopButtonHandle
	return PopButton.create({
		name = name,
		parent = parent,
		size = buttonSize,
		layoutOrder = order,
		variant = variant,
		maxTextSize = 24,
		minTextSize = 11,
		onActivated = function()
			SoundManager.playCue("UiClick")
			actionEvent:FireServer(actionName)
		end,
	})
end

local bagModal = ModalShell.create({
	name = "CageBag",
	parent = root,
	width = 760,
	height = 560,
	title = "",
	onClose = function()
		SoundManager.playCue("UiClose")
	end,
})

local bagScroll = Instance.new("ScrollingFrame")
bagScroll.Name = "StoredCages"
bagScroll.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
bagScroll.BorderSizePixel = 0
bagScroll.Size = UDim2.fromScale(1, 1)
bagScroll.CanvasSize = UDim2.new()
bagScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
bagScroll.ScrollBarThickness = 8
bagScroll.ScrollingDirection = Enum.ScrollingDirection.Y
bagScroll.ZIndex = 3
UITheme.applyCorner(bagScroll, UIThemeTokens.CORNERS.inset)
bagScroll.Parent = bagModal.content

local bagPadding = Instance.new("UIPadding")
bagPadding.PaddingTop = UDim.new(0, 8)
bagPadding.PaddingBottom = UDim.new(0, 8)
bagPadding.PaddingLeft = UDim.new(0, 8)
bagPadding.PaddingRight = UDim.new(0, 16)
bagPadding.Parent = bagScroll

local bagList = Instance.new("UIListLayout")
bagList.Padding = UDim.new(0, 8)
bagList.SortOrder = Enum.SortOrder.LayoutOrder
bagList.Parent = bagScroll

local bagRows: { [string]: BagRow } = {}

local function removeBagRow(uid: string, row: BagRow)
	row.place:destroy()
	row.host:Destroy()
	bagRows[uid] = nil
end

local function makeBagRow(uid: string): BagRow
	local host = Instance.new("Frame")
	host.Name = "StoredCage"
	host.Size = UDim2.new(1, 0, 0, 68)
	host.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
	host.BorderSizePixel = 0
	host.ZIndex = 3
	UITheme.applyCorner(host, UIThemeTokens.CORNERS.card)
	UITheme.applyStroke(host, strokeDark, UIThemeTokens.STROKES.outer, 0)
	host.Parent = bagScroll

	local label = makeFitLabel(
		"CageName",
		host,
		UDim2.new(1, -206, 1, 0),
		26,
		20,
		textPrimary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	label.Position = UDim2.fromOffset(14, 0)
	label.TextWrapped = true

	local place = PopButton.create({
		name = "PlaceStoredCage",
		parent = host,
		anchorPoint = Vector2.new(1, 0),
		position = UDim2.new(1, -8, 0, 8),
		size = UDim2.fromOffset(176, 46),
		variant = "Primary",
		maxTextSize = 24,
		minTextSize = 20,
		onActivated = function()
			sendCageAction("PlaceStoredCage", { cageUid = uid })
		end,
	})
	return { host = host, label = label, place = place }
end

-- Share the existing Place Cage rail slot; there is no new persistent HUD zone.
local placeActions = Instance.new("Frame")
placeActions.Name = "PlaceCageActions"
placeActions.LayoutOrder = 1
placeActions.Size = buttonSize
placeActions.BackgroundTransparency = 1
placeActions.Parent = actionBar

local placeButton = makeAction(placeActions, "PlaceEgg", 1, "Primary", "PlaceStarterEgg")
placeButton.button.TextWrapped = true
local bagButton = PopButton.create({
	name = "OpenCageBag",
	parent = placeActions,
	anchorPoint = Vector2.new(1, 0),
	position = UDim2.fromScale(1, 0),
	size = UDim2.new(0.5, -4, 1, 0),
	variant = "Action",
	maxTextSize = 24,
	minTextSize = 20,
	onActivated = function()
		if not bagModal:isOpen() then
			bagModal:open()
			SoundManager.playCue("UiOpen")
		end
	end,
})
bagButton.button.TextWrapped = true
bagButton.root.Visible = false
local hatchButton = makeAction(actionBar, "HatchEgg", 2, "Reward", "HatchEgg")
local pvpButton = makeAction(actionBar, "TogglePvp", 3, "Neutral", "TogglePvp")

local actionHandles: { PopButton.PopButtonHandle } = {
	placeButton,
	bagButton,
	hatchButton,
	pvpButton,
	carryPlaceButton,
	carryStoreButton,
	offlineConfirm,
}

local snapshot: IdleSnapshot? = nil
local prevIdleAudio: AudioZoneRules.IdleAudioSnapshot? = nil
local wasCarryingCage = false

local function playVfxAtPlayerRoot(vfxName: string)
	local character = player.Character
	local rootPart = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if rootPart ~= nil and rootPart:IsA("BasePart") then
		VfxManager.playAt(vfxName, rootPart.CFrame)
	end
end
local offlineModalShown = false
local feedbackKey: string? = nil
local toastToken = 0
local toastLatched = false
local connections: { RBXScriptConnection } = {}
local cleaned = false

local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local function renderOfflineModal(current: IdleSnapshot?)
	local elapsed = if current ~= nil then finite(current.offlineElapsedSec, 0) else 0
	local earned = if current ~= nil then finite(current.offlineEarned, 0) else 0
	local rate = if current ~= nil then finite(current.goldPerSec, 0) else 0
	offlineModal:setTitle(Localization.getText(LocalizationKeys.Offline_Modal_Title))
	offlineElapsedLabel.Text = Localization.getText(LocalizationKeys.Offline_Modal_Elapsed, nil, {
		duration = formatOfflineDuration(elapsed),
	})
	offlineGoldLabel.Text = Localization.getText(LocalizationKeys.Offline_Modal_GoldEarned, nil, {
		amount = BigNumberRules.format(earned),
	})
	offlineRateLabel.Text = Localization.getText(LocalizationKeys.Offline_Modal_RateNote, nil, {
		rate = BigNumberRules.format(rate),
	})
	offlineConfirm:setText(Localization.getText(LocalizationKeys.Offline_Modal_Confirm))
end

local function renderBanner()
	local key = feedbackKey
	banner.Visible = key ~= nil
	if key ~= nil then
		bannerText.Text = Localization.getText(key)
	end
end

local function renderCageBag(current: IdleSnapshot?)
	local inventory = if current ~= nil and type(current.cageInventory) == "table" then current.cageInventory else {}
	local present: { [string]: boolean } = {}
	local placeText = Localization.getText(LocalizationKeys.Carry_Btn_PlacePen)
	local count = 0
	for _, cage in inventory do
		if
			type(cage) == "table"
			and type(cage.uid) == "string"
			and cage.uid ~= ""
			and finite(cage.eggId, 0) > 0
			and not present[cage.uid]
		then
			local uid = cage.uid
			present[uid] = true
			count += 1
			local row = bagRows[uid]
			if row == nil then
				row = makeBagRow(uid)
				bagRows[uid] = row
			end
			row.host.LayoutOrder = count
			row.label.Text = cageName(cage.eggId)
			row.place:setText(placeText)
		end
	end
	for uid, row in bagRows do
		if not present[uid] then
			removeBagRow(uid, row)
		end
	end
	local hasStoredCage = count > 0
	local title = Localization.getText(LocalizationKeys.Carry_Bag_Title)
	placeButton.root.Size = if hasStoredCage then UDim2.new(0.5, -4, 1, 0) else UDim2.fromScale(1, 1)
	bagButton.root.Visible = hasStoredCage
	bagButton:setText(title)
	bagModal:setTitle(title)
	bagModal:setBadge(Localization.getText(LocalizationKeys.Hud_EggQueue, nil, {
		count = count,
		max = if current ~= nil then finite(current.cageInventoryMaxSlots, count) else count,
	}))
	if not hasStoredCage and bagModal:isOpen() then
		bagModal:close()
	end
end

local function render()
	local iconApplied = ItemIconUtil.apply(goldIcon, GOLD_ITEM_ID)
	goldBadge.Visible = not iconApplied
	goldBadge.Text = Localization.getText(LocalizationKeys.Item_Gold_Name)

	local current = snapshot
	local gold = if current ~= nil then finite(current.gold, 0) else 0
	local perSec = if current ~= nil then finite(current.goldPerSec, 0) else 0
	local penLevel = if current ~= nil then finite(current.penLevel, 1) else 1
	local dummyLevel = if current ~= nil then finite(current.dummyLevel, 1) else 1
	local eggCount = if current ~= nil and type(current.eggs) == "table" then #current.eggs else 0
	local eggMax = if current ~= nil then finite(current.maxEggQueue, 0) else 0
	local slotCount = if current ~= nil and type(current.deployedMonsters) == "table"
		then #current.deployedMonsters
		else 0
	local slotMax = if current ~= nil then finite(current.penSlotsMax, 0) else 0
	local weaponType = if current ~= nil and type(current.activeWeaponType) == "string"
		then current.activeWeaponType
		else "Greatsword"
	local masteryMap = if current ~= nil and type(current.masteryByWeapon) == "table"
		then current.masteryByWeapon
		else nil
	local masteryValue = if masteryMap ~= nil then finite(masteryMap[weaponType], 0) else 0
	local pvpEnabled = current ~= nil and current.pvpEnabled == true

	goldAmount.Text = Localization.getText(LocalizationKeys.Common_GoldAmount, nil, {
		amount = BigNumberRules.format(gold),
	})
	goldRate.Text = Localization.getText(LocalizationKeys.Hud_GoldPerSec, nil, {
		amount = BigNumberRules.format(perSec),
	})
	penLabel.Text = Localization.getText(LocalizationKeys.Hud_PenLevel, nil, {
		level = math.floor(penLevel),
	})
	dummyLabel.Text = Localization.getText(LocalizationKeys.Hud_DummyLevel, nil, {
		level = math.floor(dummyLevel),
	})
	local weaponKey = WEAPON_NAME_KEYS[weaponType]
	local weaponText = if weaponKey ~= nil then Localization.getText(weaponKey) else ""
	local masteryText = Localization.getText(LocalizationKeys.Hud_Mastery, nil, {
		pct = formatPct(masteryValue * masteryPercentPerPoint),
	})
	masteryLabel.Text = if weaponText ~= "" then weaponText .. " " .. masteryText else masteryText
	eggLabel.Text = Localization.getText(LocalizationKeys.Hud_EggQueue, nil, {
		count = eggCount,
		max = math.floor(eggMax),
	})
	slotLabel.Text = Localization.getText(LocalizationKeys.Hud_PenSlots, nil, {
		count = slotCount,
		max = math.floor(slotMax),
	})
	placeButton:setText(Localization.getText(LocalizationKeys.Hud_PlaceEgg_Btn))
	hatchButton:setText(Localization.getText(LocalizationKeys.Hud_HatchEgg_Btn))
	local function isInDungeon(): boolean
		local floor = player:GetAttribute("ActiveDungeonFloor")
		if type(floor) ~= "number" then
			floor = player:GetAttribute("ActiveFloor")
		end
		return type(floor) == "number" and floor == floor and floor > 0 and floor < math.huge
	end

	local pvpKey = if pvpEnabled then LocalizationKeys.Lobby_PvpOn_Label else LocalizationKeys.Lobby_PvpOff_Label
	pvpButton:setText(Localization.getText(pvpKey))
	local pvpLocked = current ~= nil and current.entryBlockReason ~= nil
	-- Leave the button clickable while blocked so the server can explain why.
	pvpButton:setVariant(if pvpEnabled then "Danger" elseif pvpLocked or current == nil then "Neutral" else "Action")
	pvpButton.root.Visible = not isInDungeon()

	local carried = if current ~= nil and type(current.carryingCage) == "table" then current.carryingCage else nil
	carryBar.Visible = CageCarryRules.shouldShowCarryActionBar(carried, isInDungeon())
	if carried ~= nil then
		carryLabel.Text = Localization.getText(LocalizationKeys.Carry_Banner_Label, nil, {
			name = cageName(finite(carried.eggId, 0)),
		})
		carryPlaceButton:setText(Localization.getText(LocalizationKeys.Carry_Btn_PlacePen))
		carryStoreButton:setText(Localization.getText(LocalizationKeys.Carry_Btn_StoreBag))
	end
	renderCageBag(current)
	renderBanner()
	if offlineModal:isOpen() then
		renderOfflineModal(current)
	end
end

local function showOfflineModal(current: IdleSnapshot)
	local earned = finite(current.offlineEarned, 0)
	if earned <= 0 or offlineModalShown then
		return
	end
	offlineModalShown = true
	toastLatched = true
	renderOfflineModal(current)
	offlineModal:open()
end

local function showCageFeedback(current: IdleSnapshot)
	local action = current.lastAction
	local reason = current.actionReason
	local cageAction = action == "PlaceCarriedCage" or action == "StoreCarriedCage" or action == "PlaceStoredCage"
	local key: string? = nil
	if current.actionOk == false then
		if action == "PlaceStoredCage" and reason == "EggQueueFull" then
			key = LocalizationKeys.Carry_Err_StoredPenQueueFull
		elseif reason ~= nil then
			key = CARRY_FAILURE_KEYS[reason]
		end
		if key == nil and cageAction then
			key = LocalizationKeys.Carry_Err_ActionFailed
		end
	elseif current.actionOk == true and cageAction then
		key = if action == "StoreCarriedCage"
			then LocalizationKeys.Carry_Toast_Stored
			else LocalizationKeys.Carry_Toast_Placed
	end
	if key == nil then
		return
	end
	feedbackKey = key
	toastToken += 1
	local token = toastToken
	task.delay(3, function()
		if not cleaned and token == toastToken then
			feedbackKey = nil
			renderBanner()
		end
	end)
end

local function listCount(value: { any }?): number
	if type(value) == "table" then
		return #value
	end
	return 0
end

local function acceptSnapshot(value: unknown)
	if type(value) ~= "table" then
		return
	end
	snapshot = value :: IdleSnapshot
	local current = snapshot :: IdleSnapshot
	local earnedRaw = (value :: any).offlineEarned
	local nextIdleAudio: AudioZoneRules.IdleAudioSnapshot = {
		penLevel = finite(current.penLevel, 1),
		dummyLevel = finite(current.dummyLevel, 1),
		eggCount = listCount(current.eggs),
		totalMonsterCount = listCount(current.deployedMonsters) + listCount(current.inventoryMonsters),
		offlineEarned = if type(earnedRaw) == "number" then earnedRaw else nil,
	}
	local cues = AudioZoneRules.detectIdleTransitionCues(prevIdleAudio, nextIdleAudio, toastLatched)
	for _, cue in cues do
		SoundManager.playCue(cue)
	end
	prevIdleAudio = nextIdleAudio
	local isCarryingCage = type(current.carryingCage) == "table"
	if wasCarryingCage and not isCarryingCage and current.lastAction == nil then
		-- Carry ended without a player action: the dungeon auto-return sent the cage home.
		playVfxAtPlayerRoot("VFX_CarryCage_AutoReturn")
	end
	wasCarryingCage = isCarryingCage
	local earned = finite(earnedRaw, 0)
	if earned > 0 then
		showOfflineModal(current)
	end
	showCageFeedback(current)
	render()
end

track(stateEvent.OnClientEvent:Connect(acceptSnapshot))
track(player:GetAttributeChangedSignal("ActiveDungeonFloor"):Connect(function()
	render()
end))
track(player:GetAttributeChangedSignal("ActiveFloor"):Connect(function()
	render()
end))
track(ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt)
	local ownerId = prompt:GetAttribute("OwnerUserId")
	if typeof(ownerId) == "number" and ownerId ~= player.UserId then
		prompt.Enabled = false
	end
end))

local stopLocale = Localization.onChanged(function()
	render()
end)

local workspaceWatch: RBXScriptConnection? = nil
local cageWatch: RBXScriptConnection? = nil
local stopVfxSettings: (() -> ())? = nil

local function isUnderCaptureCage(inst: Instance): boolean
	local current: Instance? = inst.Parent
	while current ~= nil and current.Name ~= LOBBY_NAME do
		if current.Name == "CaptureCage" then
			return true
		end
		current = current.Parent
	end
	return false
end

local function applyEmitterQuality(emitter: ParticleEmitter, reducedVfx: boolean)
	local stored = emitter:GetAttribute("BaseRate")
	local baseRate = emitter.Rate
	if type(stored) == "number" and stored == stored and stored > -math.huge and stored < math.huge then
		baseRate = stored
	elseif stored == nil then
		emitter:SetAttribute("BaseRate", emitter.Rate)
		baseRate = emitter.Rate
	end
	emitter.Rate = SettingsRules.effectiveVfxRate(baseRate, reducedVfx)
end

local function applyLobbyVfxQuality(reducedVfx: boolean)
	local lobby = Workspace:FindFirstChild(LOBBY_NAME)
	if lobby == nil then
		return
	end
	for _, descendant in lobby:GetDescendants() do
		if descendant:IsA("ParticleEmitter") and isUnderCaptureCage(descendant) then
			applyEmitterQuality(descendant, reducedVfx)
		end
	end
end

local function watchLobby(lobby: Instance)
	if cageWatch ~= nil then
		cageWatch:Disconnect()
		cageWatch = nil
	end
	applyLobbyVfxQuality(ClientSettingsStore.get().reducedVfx)
	cageWatch = lobby.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("ParticleEmitter") and isUnderCaptureCage(descendant) then
			applyEmitterQuality(descendant, ClientSettingsStore.get().reducedVfx)
		end
	end)
end

local existingLobby = Workspace:FindFirstChild(LOBBY_NAME)
if existingLobby ~= nil then
	watchLobby(existingLobby)
end
workspaceWatch = Workspace.ChildAdded:Connect(function(child)
	if child.Name == LOBBY_NAME then
		watchLobby(child)
	end
end)
stopVfxSettings = ClientSettingsStore.onChanged(function(nextSettings)
	applyLobbyVfxQuality(nextSettings.reducedVfx)
	VfxManager.refreshSettings()
end)

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	stopLocale()
	if stopVfxSettings ~= nil then
		stopVfxSettings()
		stopVfxSettings = nil
	end
	if workspaceWatch ~= nil then
		workspaceWatch:Disconnect()
		workspaceWatch = nil
	end
	if cageWatch ~= nil then
		cageWatch:Disconnect()
		cageWatch = nil
	end
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for _, handle in actionHandles do
		handle:destroy()
	end
	for uid, row in bagRows do
		removeBagRow(uid, row)
	end
	bagModal:destroy()
	offlineModal:destroy()
	canvas.destroy()
end

local cameraSnapped = false
local cameraSnapSeq = 0
local function snapLobbyCamera(): boolean
	if cameraSnapped or cleaned then
		return true
	end
	local floor = player:GetAttribute("ActiveDungeonFloor")
	if type(floor) ~= "number" then
		floor = player:GetAttribute("ActiveFloor")
	end
	if type(floor) == "number" and floor > 0 then
		return false
	end
	local character = player.Character
	if character == nil then
		return false
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart == nil or not rootPart:IsA("BasePart") then
		return false
	end
	-- Wait until the server finishes moving the character out of the central plaza (0, 0, 0).
	if Vector3.new(rootPart.Position.X, 0, rootPart.Position.Z).Magnitude < 40 then
		return false
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return false
	end
	local look = rootPart.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then
		return false
	end
	flat = flat.Unit
	local focus = rootPart.Position + Vector3.new(0, 2.5, 0)
	camera.CFrame = CFrame.lookAt(focus - flat * 14 + Vector3.new(0, 6, 0), focus + flat * 16)
	cameraSnapped = true
	return true
end

local function scheduleLobbyCameraSnap()
	cameraSnapSeq += 1
	local seq = cameraSnapSeq
	task.spawn(function()
		for _ = 1, 20 do
			task.wait(0.15)
			if cleaned or cameraSnapped or cameraSnapSeq ~= seq then
				return
			end
			if snapLobbyCamera() then
				return
			end
		end
	end)
end

track(player.CharacterAdded:Connect(function()
	scheduleLobbyCameraSnap()
end))
if player.Character ~= nil then
	scheduleLobbyCameraSnap()
end

script.Destroying:Connect(cleanup)
render()
