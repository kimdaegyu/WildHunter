--!strict
-- 1F idle HUD built on ResponsiveCanvas (1920x1080 virtual design coordinates).
-- Every player-facing string comes from LocalizationKeys. Visuals use Style 1 UITheme.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local InputMode = require(ReplicatedStorage.Core.InputMode)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local TableData = require(ReplicatedStorage.Core.TableData)
local TelegraphVfxAssets = require(ReplicatedStorage.Core.TelegraphVfxAssets)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local AudioZoneRules = require(ReplicatedStorage.Shared.Rules.AudioZoneRules)
local BigNumberRules = require(ReplicatedStorage.Shared.Rules.BigNumberRules)
local CageCarryRules = require(ReplicatedStorage.Shared.Rules.CageCarryRules)
local CurrencyFeedbackRules = require(ReplicatedStorage.Shared.Rules.CurrencyFeedbackRules)
local DiabloHudRules = require(ReplicatedStorage.Shared.Rules.DiabloHudRules)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local SettingsRules = require(ReplicatedStorage.Shared.Rules.SettingsRules)
local UITheme = require(script.Parent.UI.UITheme)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local GradeCard = require(script.Parent.UI.Components.GradeCard)
local LootToastStack = require(script.Parent.UI.Components.LootToastStack)
local ModalShell = require(script.Parent.UI.Components.ModalShell)
local PopButton = require(script.Parent.UI.Components.PopButton)
local SoundManager = require(script.Parent.Systems.SoundManager)
local VfxManager = require(script.Parent.Systems.VfxManager)

local LOBBY_NAME = "WildHunterLobby"
local LAYOUT = ResponsiveUiRules.LOBBY_HUD

local CARRY_FAILURE_KEYS: { [string]: string } = {
	CarryingCage = LocalizationKeys.EntryBlock_CarryingCage,
	CageInventoryFull = LocalizationKeys.EntryBlock_CageInventoryFull,
	EggQueueFull = LocalizationKeys.Carry_Err_PenQueueFull,
	MustBeInsidePen = LocalizationKeys.Carry_Err_MustBeInsidePen,
	MonsterInventoryFull = LocalizationKeys.Pen_Err_StorageFull,
}

type StoredCage = {
	uid: string,
	eggId: number,
	acquiredAt: number,
	locked: boolean?,
	rolledGradeId: number?,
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
	carryingCage: { uid: string, eggId: number, acquiredAt: number, sourceFloor: number, rolledGradeId: number? }?,
	cageInventory: { StoredCage }?,
	cageInventoryMaxSlots: number?,
	entryBlockReason: string?,
	lastAction: string?,
	actionOk: boolean?,
	actionReason: string?,
}

local textPrimary = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
local textMuted = UITheme.color(UIThemeTokens.COLORS.TextMuted)
local accentGold = UITheme.color(UIThemeTokens.COLORS.AccentGold)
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

local cageNameKeys: { [number]: string } = {}
local eggGradeById: { [number]: number } = {}
local gradeNameKeys: { [number]: string } = {}
local monsterNameKeys: { [number]: string } = {}
local monsterGoldPerSec: { [number]: number } = {}
for _, row in TableData.rows("EggDataSheet") do
	local id = tonumber(row.Id)
	if id ~= nil and row.NameKey ~= nil and row.NameKey ~= "" then
		cageNameKeys[id] = row.NameKey
	end
	local gradeId = tonumber(row.GradeId)
	if id ~= nil and gradeId ~= nil then
		eggGradeById[id] = gradeId
	end
end
for _, row in TableData.rows("GradeDataSheet") do
	local id = tonumber(row.Id)
	if id ~= nil and row.NameKey ~= nil and row.NameKey ~= "" then
		gradeNameKeys[id] = row.NameKey
	end
end
for _, row in TableData.rows("MonsterDataSheet") do
	local id = tonumber(row.Id)
	if id ~= nil and row.NameKey ~= nil and row.NameKey ~= "" then
		monsterNameKeys[id] = row.NameKey
	end
	local rate = tonumber(row.PenGoldPerSec)
	if id ~= nil and rate ~= nil then
		monsterGoldPerSec[id] = rate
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

-- Top-center stays empty except transient banners. Offline toast sits on LOBBY_HUD.topMargin (y = 14).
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
	UDim2.new(1, -372, 1, 0),
	22,
	6,
	textPrimary,
	Enum.Font.GothamBold,
	Enum.TextXAlignment.Left
)
carryLabel.Position = UDim2.fromOffset(64, 0)
carryLabel.Size = UDim2.new(1, -476, 1, 0)
carryLabel.TextWrapped = false
local carrySlot = GradeCard.createSlot({
	name = "CarryGrade",
	parent = carryBody,
	size = UDim2.fromOffset(44, 44),
	gradeId = 1,
})
carrySlot.root.Position = UDim2.fromOffset(10, 9)
carrySlot.root.ZIndex = 4

local carryInsideOwnPen = false

local function sendCageAction(action: string, payload: { cageUid: string }?)
	SoundManager.playCue("UiClick")
	actionEvent:FireServer(action, payload)
end

local function makeCarryButton(
	name: string,
	rightOffset: number,
	variant: UIThemeTokens.ButtonVariant,
	action: string,
	allowOutsidePen: boolean?
): PopButton.PopButtonHandle
	return PopButton.create({
		name = name,
		parent = carryBody,
		anchorPoint = Vector2.new(1, 0),
		position = UDim2.new(1, rightOffset, 0, 7),
		size = UDim2.fromOffset(126, 44),
		variant = variant,
		maxTextSize = 20,
		minTextSize = 6,
		onActivated = function()
			if not carryInsideOwnPen and allowOutsidePen ~= true then
				return
			end
			sendCageAction(action)
		end,
	})
end

local carryPlaceButton = makeCarryButton("PlaceInPen", -272, "Primary", "PlaceCarriedCage", false)
local carryStoreButton = makeCarryButton("StoreInBag", -140, "Action", "StoreCarriedCage", false)
local carrySellButton = makeCarryButton("SellCarried", -8, "Danger", "SellCarriedCage", true)
carryPlaceButton:setEnabled(false)
carryStoreButton:setEnabled(false)
carrySellButton:setEnabled(false)

-- 3. Borderless bottom-left icon + number stack. Position comes from computeBottomLeftStatsRect.
local STAT_ROW = 54
local STAT_ICON = 52
local friendSky = Color3.fromRGB(103, 232, 249)
local masteryAccent = Color3.fromRGB(232, 121, 249)
local friendGreen = UITheme.color(UIThemeTokens.COLORS.AccentEmerald)

local statsRoot = Instance.new("Frame")
statsRoot.Name = "BottomLeftStats"
statsRoot.BackgroundTransparency = 1
statsRoot.BorderSizePixel = 0
statsRoot.Active = false
statsRoot.AnchorPoint = Vector2.new(0, 0)
statsRoot.Parent = root

local statsLayout = Instance.new("UIListLayout")
statsLayout.FillDirection = Enum.FillDirection.Vertical
statsLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
statsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
statsLayout.Padding = UDim.new(0, 6)
statsLayout.SortOrder = Enum.SortOrder.LayoutOrder
statsLayout.Parent = statsRoot

local function addDot(parent: Instance, name: string, position: UDim2, size: UDim2, color: Color3)
	local dot = Instance.new("Frame")
	dot.Name = name
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = position
	dot.Size = size
	dot.BackgroundColor3 = color
	dot.BorderSizePixel = 0
	dot.Active = false
	dot.ZIndex = 3
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = dot
	dot.Parent = parent
end

local function makeStatRow(
	name: string,
	order: number,
	valueColor: Color3,
	maxTextSize: number
): (Frame, Frame, TextLabel)
	local row = Instance.new("Frame")
	row.Name = name
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Size = UDim2.new(1, 0, 0, STAT_ROW)
	row.LayoutOrder = order
	row.Active = false
	row.ZIndex = 2
	row.Parent = statsRoot

	local icon = Instance.new("Frame")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromOffset(STAT_ICON * 0.5, STAT_ROW * 0.5)
	icon.Size = UDim2.fromOffset(STAT_ICON, STAT_ICON)
	icon.Active = false
	icon.Parent = row

	local value = makeFitLabel(
		"Value",
		row,
		UDim2.new(1, -(STAT_ICON + 8), 1, 0),
		maxTextSize,
		20,
		valueColor,
		Enum.Font.GothamBlack,
		Enum.TextXAlignment.Left
	)
	value.Position = UDim2.fromOffset(STAT_ICON + 8, 0)
	return row, icon, value
end

local friendRow, friendIcon, friendReadout = makeStatRow("FriendBonusRow", 1, friendSky, 32)
friendRow.Visible = false
friendReadout.Font = UITheme.resolveFont("display")
UITheme.applyGradientText(friendReadout, "Friend", 3)
addDot(friendIcon, "HeadA", UDim2.fromScale(0.34, 0.32), UDim2.fromOffset(14, 14), friendGreen)
addDot(friendIcon, "BodyA", UDim2.fromScale(0.32, 0.72), UDim2.fromOffset(18, 16), friendGreen)
addDot(friendIcon, "HeadB", UDim2.fromScale(0.68, 0.30), UDim2.fromOffset(14, 14), friendSky)
addDot(friendIcon, "BodyB", UDim2.fromScale(0.70, 0.72), UDim2.fromOffset(18, 16), friendSky)

local expRow, expIcon, expReadout = makeStatRow("HunterExpRow", 2, masteryAccent, 32)
-- The EXP number always fills the row; the dummy EXP/s rate is shown only on the world signboard.
expReadout.Size = UDim2.new(1, -(STAT_ICON + 8), 1, 0)
expReadout.AutoLocalize = false
expReadout.RichText = true
expReadout.Font = UITheme.resolveFont("display")
UITheme.applyGradientText(expReadout, "Exp", 3.5)
expRow.Visible = true

local expIconScale = Instance.new("UIScale")
expIconScale.Scale = 1
expIconScale.Parent = expIcon

local expReadoutScale = Instance.new("UIScale")
expReadoutScale.Scale = 1
expReadoutScale.Parent = expReadout

local function mountStatHudIcon(host: Frame, iconId: number)
	local icon = Instance.new("ImageLabel")
	icon.Name = "HudIcon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromOffset(52, 52)
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Active = false
	icon.ZIndex = 4
	icon.Parent = host
	local applied = HudIconUtil.applyIcon(icon, iconId)
	icon.Visible = applied
	if not applied then
		return
	end
	for _, child in host:GetChildren() do
		if child ~= icon and child:IsA("GuiObject") then
			child.Visible = false
		end
	end
end

mountStatHudIcon(friendIcon, HudIconUtil.Ids.FriendBonus)
mountStatHudIcon(expIcon, HudIconUtil.Ids.Mastery)

local goldRow, goldIconHost, goldAmount = makeStatRow("GoldRow", 3, rewardGold, 38)
goldRow.Visible = true
goldAmount.AutoLocalize = false
goldAmount.Font = UITheme.resolveFont("display")
UITheme.applyGradientText(goldAmount, "Gold", 3.5)

local goldIconScale = Instance.new("UIScale")
goldIconScale.Scale = 1
goldIconScale.Parent = goldIconHost

local goldAmountScale = Instance.new("UIScale")
goldAmountScale.Scale = 1
goldAmountScale.Parent = goldAmount

local coinFxLayer = Instance.new("Frame")
coinFxLayer.Name = "GoldFlightFxLayer"
coinFxLayer.Size = UDim2.fromScale(1, 1)
coinFxLayer.BackgroundTransparency = 1
coinFxLayer.BorderSizePixel = 0
coinFxLayer.Active = false
coinFxLayer.ClipsDescendants = false
coinFxLayer.ZIndex = 55
coinFxLayer.Parent = root

local goldIcon = Instance.new("ImageLabel")
goldIcon.Name = "GoldIcon"
goldIcon.AnchorPoint = Vector2.new(0.5, 0.5)
goldIcon.Position = UDim2.fromScale(0.5, 0.5)
goldIcon.BackgroundTransparency = 1
goldIcon.BorderSizePixel = 0
goldIcon.Size = UDim2.fromOffset(52, 52)
goldIcon.ScaleType = Enum.ScaleType.Fit
goldIcon.Active = false
goldIcon.ZIndex = 4
goldIcon.Parent = goldIconHost

local coinEmblem = Instance.new("Frame")
coinEmblem.Name = "CoinEmblem"
coinEmblem.AnchorPoint = Vector2.new(0.5, 0.5)
coinEmblem.Position = UDim2.fromScale(0.5, 0.5)
coinEmblem.Size = UDim2.fromOffset(36, 36)
coinEmblem.BorderSizePixel = 0
coinEmblem.Active = false
coinEmblem.Visible = false
coinEmblem.ZIndex = 2
coinEmblem.Parent = goldIconHost
local goldAtlas = HudIconUtil.applyIcon(goldIcon, HudIconUtil.Ids.Gold)
goldIcon.Visible = goldAtlas
coinEmblem.Visible = not goldAtlas
UITheme.applyVerticalGradient(coinEmblem, reward.top, reward.mid, reward.bottom)
local coinCorner = Instance.new("UICorner")
coinCorner.CornerRadius = UDim.new(1, 0)
coinCorner.Parent = coinEmblem
UITheme.applyStroke(coinEmblem, strokeDark, UIThemeTokens.STROKES.rim, 0)

local actionHandles: { PopButton.PopButtonHandle } = {
	carryPlaceButton,
	carryStoreButton,
	offlineConfirm,
}

local snapshot: IdleSnapshot? = nil
local prevIdleAudio: AudioZoneRules.IdleAudioSnapshot? = nil
local syncLootToasts: (IdleSnapshot) -> () = function(_current: IdleSnapshot) end
local lootToastStack: LootToastStack.LootToastStackHandle? = nil
local wasCarryingCage = false
local cleaned = false

-- Bottom-left HUD scale punch, 1/5s EXP interpolation, and offline gold curved flight + rolling counter state.
type ActiveCoinFlight = {
	image: ImageLabel,
	scale: UIScale,
	spec: CurrencyFeedbackRules.CoinFlightSpec,
	arrived: boolean,
}

type GoldRollState = {
	fromGold: number,
	toGold: number,
	startAt: number,
	durationSec: number,
}

local expPunchElapsed = 10
local expPunchPeak = CurrencyFeedbackRules.HUD_PUNCH_PEAK_SCALE
local expPunchUpSec = CurrencyFeedbackRules.HUD_PUNCH_UP_SEC
local expPunchDownSec = CurrencyFeedbackRules.HUD_PUNCH_DOWN_SEC
local goldPunchElapsed = 10
local goldPunchPeak = CurrencyFeedbackRules.HUD_PUNCH_PEAK_SCALE

local lastActualExp = -1
local lastActualLevel = -1
local displayedHunterExp = 0
local lastActualGold = -1
local displayedGold = 0

local activeCoinFlights: { ActiveCoinFlight } = {}
local coinFlightStartedAt = 0
local lastCoinCueAt = -math.huge
-- The server zeroes PendingOfflineElapsedSec before confirming a claim, so keep the last positive value.
local lastPendingOfflineElapsedSec = finite(player:GetAttribute("PendingOfflineElapsedSec"), 0)
local goldRoll: GoldRollState? = nil

local function triggerExpPunch(peak: number?, upSec: number?, downSec: number?)
	expPunchElapsed = 0
	expPunchPeak = if type(peak) == "number" and peak >= 1 then peak else CurrencyFeedbackRules.HUD_PUNCH_PEAK_SCALE
	expPunchUpSec = if type(upSec) == "number" and upSec > 0 then upSec else CurrencyFeedbackRules.HUD_PUNCH_UP_SEC
	expPunchDownSec = if type(downSec) == "number" and downSec > 0
		then downSec
		else CurrencyFeedbackRules.HUD_PUNCH_DOWN_SEC
end

local function triggerGoldPunch(peak: number?)
	goldPunchElapsed = 0
	goldPunchPeak = if type(peak) == "number" and peak >= 1 then peak else CurrencyFeedbackRules.HUD_PUNCH_PEAK_SCALE
end

local function clearCoinFlights()
	for _, entry in ipairs(activeCoinFlights) do
		if entry.image.Parent ~= nil then
			entry.image:Destroy()
		end
	end
	table.clear(activeCoinFlights)
end

local function resolveActiveExpMultiplier(): number
	local serverTotal = finite(player:GetAttribute("TotalExpMultiplier"), 0)
	if serverTotal > 0 then
		return serverTotal
	end
	local tier = finite(player:GetAttribute("ExpPassTier"), 0)
	local expiresAt = finite(player:GetAttribute("MonthlyBoostExpiresAt"), 0)
	return CurrencyFeedbackRules.computeDisplayedExpMultiplier(tier, expiresAt, os.time(), nil)
end

local function formatExpHudRichText(expValue: number): string
	local baseText = BigNumberRules.format(expValue)
	local badge = CurrencyFeedbackRules.formatExpMultiplierBadge(resolveActiveExpMultiplier())
	if badge == nil then
		return baseText
	end
	return string.format('%s <font color="#4ADE80">%s</font>', baseText, badge)
end

local function resolveGoldTargetCanvasPos(): (number, number)
	local metrics = canvas.getMetrics()
	local scale = if metrics.scale > 0 then metrics.scale else 1
	local rootPos = root.AbsolutePosition
	local iconPos = goldIconHost.AbsolutePosition
	local iconSize = goldIconHost.AbsoluteSize
	if iconSize.X > 1 and iconSize.Y > 1 then
		local cx = (iconPos.X + iconSize.X * 0.5 - rootPos.X) / scale
		local cy = (iconPos.Y + iconSize.Y * 0.5 - rootPos.Y) / scale
		return cx, cy
	end
	local rect = ResponsiveUiRules.computeBottomLeftStatsRect(metrics, InputMode.get() == "Touch")
	return rect.x + STAT_ICON * 0.5, rect.y + rect.h - STAT_ROW * 0.5
end

local function resolveOfflineClaimStartCanvasPos(): (number, number)
	local metrics = canvas.getMetrics()
	local scale = if metrics.scale > 0 then metrics.scale else 1
	local originAttr = player:GetAttribute("OfflineClaimOrigin")
	local worldPos: Vector3? = nil
	if typeof(originAttr) == "Vector3" then
		worldPos = originAttr
	else
		local character = player.Character
		local rootPart = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if rootPart ~= nil and rootPart:IsA("BasePart") then
			worldPos = rootPart.Position + Vector3.new(0, 2, 0)
		end
	end
	local camera = Workspace.CurrentCamera
	if worldPos ~= nil and camera ~= nil then
		local screenPt, onScreen = camera:WorldToViewportPoint(worldPos)
		if onScreen and screenPt.Z > 0 then
			local rootPos = root.AbsolutePosition
			local vx = (screenPt.X - rootPos.X) / scale
			local vy = (screenPt.Y - rootPos.Y) / scale
			if vx == vx and vy == vy then
				return math.clamp(vx, 80, metrics.virtualWidth - 80), math.clamp(vy, 80, metrics.virtualHeight - 80)
			end
		end
	end
	return metrics.virtualWidth * 0.52, metrics.virtualHeight * 0.45
end

local function consumeOfflineClaimPile(): (number?, number?)
	local rawCount = finite(player:GetAttribute("OfflineClaimDumbbellCount"), 0)
	local rawRatio = finite(player:GetAttribute("OfflineClaimFillRatio"), 0)
	player:SetAttribute("OfflineClaimDumbbellCount", nil)
	player:SetAttribute("OfflineClaimFillRatio", nil)
	local dumbbellCount: number? = if rawCount > 0 then rawCount else nil
	local fillRatio: number? = if rawRatio > 0 then rawRatio else nil

	local liveElapsed = finite(player:GetAttribute("PendingOfflineElapsedSec"), 0)
	local elapsedSec = if liveElapsed > 0 then liveElapsed else lastPendingOfflineElapsedSec
	lastPendingOfflineElapsedSec = math.max(0, liveElapsed)
	if fillRatio == nil and dumbbellCount == nil then
		local capSec = finite(player:GetAttribute("OfflineGoldCapSec"), 0)
		if elapsedSec > 0 and capSec > 0 then
			fillRatio = math.clamp(elapsedSec / capSec, 0, 1)
		end
	end
	return fillRatio, dumbbellCount
end

local function startOfflineGoldFlight(fromGold: number, toGold: number, gainedGold: number)
	if gainedGold <= 0 or cleaned then
		return
	end
	clearCoinFlights()
	local reducedVfx = ClientSettingsStore.get().reducedVfx
	local fillRatio, dumbbellCount = consumeOfflineClaimPile()
	local count = CurrencyFeedbackRules.computeCoinFlightCount(gainedGold, reducedVfx, fillRatio, dumbbellCount)
	if count <= 0 then
		displayedGold = toGold
		goldAmount.Text = BigNumberRules.format(toGold)
		triggerGoldPunch(1.26)
		return
	end

	local startX, startY = resolveOfflineClaimStartCanvasPos()
	local targetX, targetY = resolveGoldTargetCanvasPos()
	local specs =
		CurrencyFeedbackRules.computeCoinFlightSpecs(startX, startY, targetX, targetY, count, math.random, fillRatio)
	local now = os.clock()
	coinFlightStartedAt = now

	local earliestArrival = math.huge
	local latestArrival = 0
	for _, spec in ipairs(specs) do
		local arrival = spec.delaySec + spec.durationSec
		if arrival < earliestArrival then
			earliestArrival = arrival
		end
		if arrival > latestArrival then
			latestArrival = arrival
		end

		local img = Instance.new("ImageLabel")
		img.Name = "FlyingGold_" .. tostring(spec.index)
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromOffset(spec.startX, spec.startY)
		local iconSize = CurrencyFeedbackRules.COIN_FLIGHT_ICON_SIZE
		img.Size = UDim2.fromOffset(iconSize, iconSize)
		img.BackgroundTransparency = 1
		img.BorderSizePixel = 0
		img.ScaleType = Enum.ScaleType.Fit
		img.Active = false
		img.Visible = false
		img.ZIndex = 56
		local applied = HudIconUtil.applyIcon(img, HudIconUtil.Ids.Gold)
		if not applied then
			img.BackgroundTransparency = 0
			img.BackgroundColor3 = rewardGold
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(1, 0)
			corner.Parent = img
			UITheme.applyStroke(img, strokeDark, 2, 0)
		end
		local sc = Instance.new("UIScale")
		sc.Scale = spec.startScale
		sc.Parent = img
		img.Parent = coinFxLayer

		table.insert(activeCoinFlights, {
			image = img,
			scale = sc,
			spec = spec,
			arrived = false,
		})
	end

	local rollStartDelay = if earliestArrival < math.huge then earliestArrival * 0.85 else 0.35
	local rollDuration = math.max(0.45, (latestArrival - rollStartDelay) + 0.14)
	displayedGold = fromGold
	goldAmount.Text = BigNumberRules.format(displayedGold)
	goldRoll = {
		fromGold = fromGold,
		toGold = toGold,
		startAt = now + rollStartDelay,
		durationSec = rollDuration,
	}
end

local function stepCurrencyFeedback(dt: number)
	if cleaned then
		return
	end
	-- 1. Bottom-left EXP & Gold fast scale punch tweens
	local punchTotal = CurrencyFeedbackRules.HUD_PUNCH_UP_SEC + CurrencyFeedbackRules.HUD_PUNCH_DOWN_SEC
	if expPunchElapsed < expPunchUpSec + expPunchDownSec then
		expPunchElapsed += dt
		local s = CurrencyFeedbackRules.computePunchScale(expPunchElapsed, expPunchPeak, expPunchUpSec, expPunchDownSec)
		expReadoutScale.Scale = s
		expIconScale.Scale = 1 + (s - 1) * 0.72
	else
		if expReadoutScale.Scale ~= 1 then
			expReadoutScale.Scale = 1
			expIconScale.Scale = 1
		end
	end

	if goldPunchElapsed < punchTotal then
		goldPunchElapsed += dt
		local s = CurrencyFeedbackRules.computePunchScale(goldPunchElapsed, goldPunchPeak)
		goldAmountScale.Scale = s
		goldIconScale.Scale = 1 + (s - 1) * 0.85
	else
		if goldAmountScale.Scale ~= 1 then
			goldAmountScale.Scale = 1
			goldIconScale.Scale = 1
		end
	end

	-- 2. Curved Bezier flying gold icons (Offline Gold claim)
	local now = os.clock()
	if #activeCoinFlights > 0 then
		local elapsed = now - coinFlightStartedAt
		local remaining = 0
		for _, entry in ipairs(activeCoinFlights) do
			if not entry.arrived then
				local spec = entry.spec
				if elapsed < spec.delaySec then
					entry.image.Visible = false
					remaining += 1
				else
					local alpha = (elapsed - spec.delaySec) / math.max(0.05, spec.durationSec)
					if alpha >= 1 then
						entry.arrived = true
						entry.image.Visible = false
						entry.image:Destroy()
						triggerGoldPunch(1.24)
						-- Throttle arrivals so a full 48-coin shower doesn't saturate audio channels.
						if now - lastCoinCueAt >= 0.045 then
							lastCoinCueAt = now
							SoundManager.playCue("UiClick")
						end
					else
						local x, y = CurrencyFeedbackRules.sampleQuadraticBezier(
							spec.startX,
							spec.startY,
							spec.ctrlX,
							spec.ctrlY,
							spec.targetX,
							spec.targetY,
							alpha
						)
						entry.image.Visible = true
						entry.image.Position = UDim2.fromOffset(x, y)
						entry.image.Rotation = spec.spinDeg * alpha
						entry.scale.Scale = spec.startScale + (spec.endScale - spec.startScale) * alpha
						remaining += 1
					end
				end
			end
		end
		if remaining == 0 then
			table.clear(activeCoinFlights)
		end
	end

	-- 3. Rolling count-up ("따라라라") for bottom-left gold readout
	local roll = goldRoll
	if roll ~= nil then
		if now >= roll.startAt then
			local progress = (now - roll.startAt) / math.max(0.05, roll.durationSec)
			if progress >= 1 then
				displayedGold = roll.toGold
				goldAmount.Text = BigNumberRules.format(displayedGold)
				goldRoll = nil
				triggerGoldPunch(1.30)
				SoundManager.playCue("Reward")
			else
				displayedGold = CurrencyFeedbackRules.computeGoldRollValue(roll.fromGold, roll.toGold, progress)
				goldAmount.Text = BigNumberRules.format(displayedGold)
			end
		end
	end
end

local function playVfxAtPlayerRoot(vfxName: string)
	local character = player.Character
	local rootPart = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if rootPart ~= nil and rootPart:IsA("BasePart") then
		VfxManager.playAt(vfxName, rootPart.CFrame)
	end
end
local feedbackKey: string? = nil
local toastToken = 0
local toastLatched = false
local connections: { RBXScriptConnection } = {}

local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local function playerInDungeon(): boolean
	local floor = player:GetAttribute("ActiveDungeonFloor")
	if type(floor) ~= "number" then
		floor = player:GetAttribute("ActiveFloor")
	end
	return type(floor) == "number" and floor == floor and floor > 0 and floor < math.huge
end

type OwnPenBounds = {
	plot: Model,
	ground: BasePart,
	minX: number,
	minZ: number,
	maxX: number,
	maxZ: number,
	topY: number,
}

local function resolveOwnPenBounds(): OwnPenBounds?
	local lobby = Workspace:FindFirstChild(LOBBY_NAME)
	if lobby == nil then
		return nil
	end
	local plot: Model? = nil
	for _, child in lobby:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == player.UserId then
			plot = child
			break
		end
	end
	if plot == nil then
		return nil
	end
	local groundInst = plot:FindFirstChild("PlotGround")
	if groundInst == nil or not groundInst:IsA("BasePart") then
		return nil
	end
	local minAtt = groundInst:FindFirstChild("PenBoundsMin")
	local maxAtt = groundInst:FindFirstChild("PenBoundsMax")
	if minAtt == nil or maxAtt == nil or not minAtt:IsA("Attachment") or not maxAtt:IsA("Attachment") then
		return nil
	end
	local pivot = plot:GetPivot()
	local minLocal = pivot:PointToObjectSpace(minAtt.WorldPosition)
	local maxLocal = pivot:PointToObjectSpace(maxAtt.WorldPosition)
	return {
		plot = plot,
		ground = groundInst,
		minX = minLocal.X,
		minZ = minLocal.Z,
		maxX = maxLocal.X,
		maxZ = maxLocal.Z,
		topY = minAtt.WorldPosition.Y,
	}
end

local function playerRootAndHumanoid(): (BasePart?, Humanoid?)
	local character = player.Character
	if character == nil then
		return nil, nil
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if rootPart == nil or not rootPart:IsA("BasePart") then
		return nil, humanoid
	end
	return rootPart, humanoid
end

local function computeInsideOwnPen(bounds: OwnPenBounds?): boolean
	if bounds == nil then
		return false
	end
	local rootPart = playerRootAndHumanoid()
	if rootPart == nil then
		return false
	end
	local localPos = bounds.plot:GetPivot():PointToObjectSpace(rootPart.Position)
	return CageCarryRules.isPointInsidePenBounds(
		localPos.X,
		localPos.Z,
		bounds.minX,
		bounds.minZ,
		bounds.maxX,
		bounds.maxZ,
		1.5
	)
end

local carryGuide = {
	part = nil :: Part?,
	beam = nil :: Beam?,
	startAtt = nil :: Attachment?,
	endAtt = nil :: Attachment?,
}

local function hideCarryGuide()
	local beam = carryGuide.beam
	if beam ~= nil then
		beam.Enabled = false
	end
	local part = carryGuide.part
	if part ~= nil then
		part.Parent = nil
	end
end

local function destroyCarryGuide()
	hideCarryGuide()
	local part = carryGuide.part
	if part ~= nil then
		part:Destroy()
	end
	carryGuide.part = nil
	carryGuide.beam = nil
	carryGuide.startAtt = nil
	carryGuide.endAtt = nil
end

local function ensureCarryGuide(): (Part, Beam, Attachment, Attachment)
	local part = carryGuide.part
	local beam = carryGuide.beam
	local startAtt = carryGuide.startAtt
	local endAtt = carryGuide.endAtt
	if part ~= nil and beam ~= nil and startAtt ~= nil and endAtt ~= nil then
		return part, beam, startAtt, endAtt
	end
	part = Instance.new("Part")
	part.Name = "PenCarryGuide"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Massless = true
	startAtt = Instance.new("Attachment")
	startAtt.Name = "GuideStart"
	startAtt.Parent = part
	endAtt = Instance.new("Attachment")
	endAtt.Name = "GuideEnd"
	endAtt.Parent = part
	beam = Instance.new("Beam")
	beam.Name = "PenCarryChevron"
	-- LineChevron texture points toward V=0 (Attachment0), so bind Attachment0 to the Pen target (endAtt)
	-- and Attachment1 to the player (startAtt) with negative TextureSpeed so chevrons flow player -> Pen.
	beam.Attachment0 = endAtt
	beam.Attachment1 = startAtt
	local textureUrl = TelegraphVfxAssets.getTextureUrl("LineChevron")
	beam.Texture = textureUrl
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureLength = 5
	beam.TextureSpeed = -2.4
	beam.FaceCamera = false
	beam.Width0 = 2.2
	beam.Width1 = 2.2
	beam.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(52, 211, 153)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(245, 197, 66)),
	})
	beam.LightEmission = 0.85
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(0.12, 0.12),
		NumberSequenceKeypoint.new(0.88, 0.12),
		NumberSequenceKeypoint.new(1, 0.55),
	})
	beam.Parent = part
	carryGuide.part = part
	carryGuide.beam = beam
	carryGuide.startAtt = startAtt
	carryGuide.endAtt = endAtt
	return part, beam, startAtt, endAtt
end

local function orientGuideAttachment(attachment: Attachment, position: Vector3, direction: Vector3)
	local basis = CageCarryRules.computeGuideBeamBasis(direction.X, direction.Z)
	local axis = Vector3.new(basis.axisX, basis.axisY, basis.axisZ)
	local secondary = Vector3.new(basis.secondaryAxisX, basis.secondaryAxisY, basis.secondaryAxisZ)
	-- FaceCamera = false ground Beam: WorldSecondaryAxis (+Y) is the ribbon's Width direction (horizontal),
	-- so axis x secondary = (0, 1, 0) faces skyward and the chevron ribbon lies flat on the floor.
	attachment.WorldCFrame = CFrame.fromMatrix(position, axis, secondary)
end

local function refreshCarryActionGate()
	local current = snapshot
	local carried = if current ~= nil and type(current.carryingCage) == "table" then current.carryingCage else nil
	local bounds = resolveOwnPenBounds()
	carryInsideOwnPen = computeInsideOwnPen(bounds)
	local inDungeon = playerInDungeon()
	local canActivate = CageCarryRules.canActivateCarryActionMenu(carried :: any, inDungeon, carryInsideOwnPen)
	local penEggCount = if current ~= nil and type(current.eggs) == "table" then #current.eggs else 0
	local maxEggQueue = if current ~= nil then finite(current.maxEggQueue, 0) else 0
	local cageInventory = if current ~= nil and type(current.cageInventory) == "table"
		then current.cageInventory
		else {}
	local cageMaxSlots = if current ~= nil then finite(current.cageInventoryMaxSlots, 0) else 0
	local showSell = CageCarryRules.shouldShowCarrySellButton(
		carried :: any,
		inDungeon,
		penEggCount,
		maxEggQueue,
		cageInventory :: any,
		cageMaxSlots
	)
	carryPlaceButton:setEnabled(canActivate)
	carryStoreButton:setEnabled(canActivate)
	carrySellButton.root.Visible = showSell
	carrySellButton:setEnabled(showSell)
	if showSell then
		carryPlaceButton.root.Position = UDim2.new(1, -272, 0, 7)
		carryStoreButton.root.Position = UDim2.new(1, -140, 0, 7)
		carryLabel.Size = UDim2.new(1, -476, 1, 0)
	else
		carryPlaceButton.root.Position = UDim2.new(1, -140, 0, 7)
		carryStoreButton.root.Position = UDim2.new(1, -8, 0, 7)
		carryLabel.Size = UDim2.new(1, -344, 1, 0)
	end
	if carried ~= nil then
		local eggId = finite(carried.eggId, 0)
		local rolled = if type(carried.rolledGradeId) == "number" then carried.rolledGradeId else nil
		local visual = CageCarryRules.resolveCageVisualGrade(rolled, eggGradeById[eggId])
		local gradeKey = gradeNameKeys[visual]
		local carryBanner = Localization.getText(LocalizationKeys.Carry_Banner_LabelGraded, nil, {
			grade = if gradeKey ~= nil then Localization.getText(gradeKey) else "",
			name = cageName(eggId),
		})
		if carryBar.Visible and not carryInsideOwnPen then
			carryLabel.TextWrapped = true
			carryLabel.Text = carryBanner .. "\n" .. Localization.getText(LocalizationKeys.Carry_Hint_MoveToPen)
		else
			carryLabel.TextWrapped = false
			carryLabel.Text = carryBanner
		end
	end
end

local function updateCarryGuide()
	if cleaned then
		return
	end
	refreshCarryActionGate()
	if player:GetAttribute("FullSafeModalOpen") == true then
		hideCarryGuide()
		return
	end
	local current = snapshot
	local carried = if current ~= nil and type(current.carryingCage) == "table" then current.carryingCage else nil
	if not CageCarryRules.shouldShowCarryActionBar(carried :: any, playerInDungeon()) then
		hideCarryGuide()
		return
	end
	local bounds = resolveOwnPenBounds()
	local rootPart, humanoid = playerRootAndHumanoid()
	if bounds == nil or rootPart == nil or humanoid == nil then
		hideCarryGuide()
		return
	end
	local localPos = bounds.plot:GetPivot():PointToObjectSpace(rootPart.Position)
	local guide = CageCarryRules.computePenGuideTarget(
		carried :: any,
		playerInDungeon(),
		localPos.X,
		localPos.Z,
		bounds.minX,
		bounds.minZ,
		bounds.maxX,
		bounds.maxZ
	)
	if guide.active ~= true then
		hideCarryGuide()
		return
	end
	local groundY = rootPart.Position.Y - humanoid.HipHeight - rootPart.Size.Y * 0.5
	local startPos = Vector3.new(rootPart.Position.X, groundY + 0.25, rootPart.Position.Z)
	local pivot = bounds.plot:GetPivot()
	local localY = pivot:PointToObjectSpace(Vector3.new(rootPart.Position.X, bounds.topY, rootPart.Position.Z)).Y
	local worldTarget = pivot:PointToWorldSpace(Vector3.new(guide.targetX, localY, guide.targetZ))
	local endPos = Vector3.new(worldTarget.X, bounds.topY + 0.25, worldTarget.Z)
	local direction = endPos - startPos
	if direction.Magnitude < 0.05 then
		hideCarryGuide()
		return
	end
	local part, beam, startAtt, endAtt = ensureCarryGuide()
	part.CFrame = CFrame.new(startPos)
	part.Parent = Workspace
	orientGuideAttachment(startAtt, startPos, direction)
	orientGuideAttachment(endAtt, endPos, direction)
	beam.Enabled = true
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

local function render()
	local current = snapshot
	local gold = if current ~= nil then finite(current.gold, 0) else 0
	local rawFriendCount = player:GetAttribute("FriendCountInServer")
	local friendBonus =
		DiabloHudRules.computeFriendBonus(if type(rawFriendCount) == "number" then rawFriendCount else nil)
	friendRow.Visible = friendBonus.visible
	if friendBonus.visible then
		friendReadout.Text = friendBonus.text
	end
	local hunterExp = finite(player:GetAttribute("HunterExp"), 0)
	local hunterLevel = finite(player:GetAttribute("HunterLevel"), 1)
	local isAutoTraining = player:GetAttribute("DummyAutoTraining") == true
	if lastActualExp < 0 or hunterLevel ~= lastActualLevel then
		displayedHunterExp = hunterExp
		if lastActualLevel >= 0 and hunterLevel ~= lastActualLevel then
			triggerExpPunch(1.28)
		end
	elseif hunterExp ~= lastActualExp then
		if not isAutoTraining then
			if hunterExp > lastActualExp then
				triggerExpPunch(CurrencyFeedbackRules.HUD_PUNCH_PEAK_SCALE)
			end
			displayedHunterExp = hunterExp
		else
			-- During 1/5s dummy visual ticks, smoothly reconcile displayed EXP to server authority without double-punching.
			displayedHunterExp = hunterExp
		end
	end
	lastActualExp = hunterExp
	lastActualLevel = hunterLevel
	expReadout.Text = formatExpHudRichText(displayedHunterExp)
	if goldRoll ~= nil then
		goldRoll.toGold = gold
		goldAmount.Text = BigNumberRules.format(displayedGold)
	else
		if lastActualGold >= 0 and gold > lastActualGold then
			triggerGoldPunch(1.16)
		end
		displayedGold = gold
		goldAmount.Text = BigNumberRules.format(displayedGold)
	end
	lastActualGold = gold

	local carried = if current ~= nil and type(current.carryingCage) == "table" then current.carryingCage else nil
	carryBar.Visible = CageCarryRules.shouldShowCarryActionBar(carried, playerInDungeon())
	if carried ~= nil then
		local eggId = finite(carried.eggId, 0)
		local rolled = if type(carried.rolledGradeId) == "number" then carried.rolledGradeId else nil
		local visual = CageCarryRules.resolveCageVisualGrade(rolled, eggGradeById[eggId])
		UITheme.applySkin(carrySlot.root, UITheme.gradeSkinKey(visual))
		local iconId = HudIconUtil.CageIconByGrade[visual]
		if iconId ~= nil then
			HudIconUtil.applyIcon(carrySlot.iconImage, iconId)
		end
		local gradeKey = gradeNameKeys[visual]
		carryLabel.Text = Localization.getText(LocalizationKeys.Carry_Banner_LabelGraded, nil, {
			grade = if gradeKey ~= nil then Localization.getText(gradeKey) else "",
			name = cageName(eggId),
		})
		carryPlaceButton:setText(Localization.getText(LocalizationKeys.Carry_Btn_PlacePen))
		carryStoreButton:setText(Localization.getText(LocalizationKeys.Carry_Btn_StoreBag))
		carrySellButton:setText(Localization.getText(LocalizationKeys.Pen_Cages_Btn_Sell))
	end
	refreshCarryActionGate()
	renderBanner()
	if offlineModal:isOpen() then
		renderOfflineModal(current)
	end
	statsRoot.Visible = true
	if player:GetAttribute("FullSafeModalOpen") == true then
		statsRoot.Visible = false
		carryBar.Visible = false
		banner.Visible = false
		friendRow.Visible = false
		hideCarryGuide()
	end
end

local function showCageFeedback(current: IdleSnapshot)
	local action = current.lastAction
	local reason = current.actionReason
	if action == "ClaimOfflineGold" and current.actionOk == true then
		local gained = finite((current :: any).goldGained, 0)
		if gained > 0 then
			local targetGold = finite(current.gold, 0)
			local startGold = if lastActualGold >= 0
				then math.min(lastActualGold, math.max(0, targetGold - gained))
				else math.max(0, targetGold - gained)
			startOfflineGoldFlight(startGold, targetGold, gained)
			feedbackKey = nil
			banner.Visible = true
			bannerText.Text = Localization.getText(LocalizationKeys.Offline_Dumbbell_ToastClaimed, nil, {
				amount = BigNumberRules.format(gained),
			})
			toastToken += 1
			local token = toastToken
			task.delay(3.5, function()
				if not cleaned and token == toastToken then
					banner.Visible = false
				end
			end)
			SoundManager.playCue("UiSuccess")
		end
		return
	end
	if action == "SellCarriedCage" and current.actionOk == true then
		local gained = finite((current :: any).goldGained, 0)
		feedbackKey = nil
		banner.Visible = true
		bannerText.Text = Localization.getText(LocalizationKeys.Pen_Cages_Toast_Sold, nil, {
			count = 1,
			amount = BigNumberRules.format(gained),
		})
		toastToken += 1
		local token = toastToken
		task.delay(3, function()
			if not cleaned and token == toastToken then
				banner.Visible = false
			end
		end)
		return
	end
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
	-- Offline gold is now collected via touching the Gym Offline Gold Dumbbell Pile (no popup modal).
	showCageFeedback(current)
	syncLootToasts(current)
	render()
end

track(stateEvent.OnClientEvent:Connect(acceptSnapshot))
track(player:GetAttributeChangedSignal("ActiveDungeonFloor"):Connect(function()
	render()
end))
track(player:GetAttributeChangedSignal("ActiveFloor"):Connect(function()
	render()
end))
track(player:GetAttributeChangedSignal("FriendCountInServer"):Connect(function()
	render()
end))
track(player:GetAttributeChangedSignal("HunterExp"):Connect(function()
	render()
end))
track(player:GetAttributeChangedSignal("PendingOfflineElapsedSec"):Connect(function()
	local elapsedSec = finite(player:GetAttribute("PendingOfflineElapsedSec"), 0)
	if elapsedSec > 0 then
		lastPendingOfflineElapsedSec = elapsedSec
	end
end))
track(player:GetAttributeChangedSignal("HunterLevel"):Connect(function()
	render()
end))
track(player:GetAttributeChangedSignal("TotalExpMultiplier"):Connect(function()
	render()
end))
track(player:GetAttributeChangedSignal("ExpPassTier"):Connect(function()
	render()
end))
track(player:GetAttributeChangedSignal("MonthlyBoostExpiresAt"):Connect(function()
	render()
end))
track(player:GetAttributeChangedSignal("DummyExpVisualTickSerial"):Connect(function()
	if cleaned then
		return
	end
	local subExp = finite(player:GetAttribute("DummyExpVisualTickAmount"), 0)
	if subExp > 0 then
		displayedHunterExp = BigNumberRules.add(displayedHunterExp, subExp)
		expReadout.Text = formatExpHudRichText(displayedHunterExp)
		triggerExpPunch(
			CurrencyFeedbackRules.DUMMY_EXP_PUNCH_PEAK_SCALE,
			CurrencyFeedbackRules.DUMMY_EXP_PUNCH_UP_SEC,
			CurrencyFeedbackRules.DUMMY_EXP_PUNCH_DOWN_SEC
		)
	end
end))
track(player:GetAttributeChangedSignal("FullSafeModalOpen"):Connect(function()
	if player:GetAttribute("FullSafeModalOpen") == true then
		if offlineModal:isOpen() then
			offlineModal:close()
		end
	end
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

local stopStatsResize: (() -> ())? = nil
local stopInputMode: (() -> ())? = nil

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	if stopStatsResize ~= nil then
		stopStatsResize()
		stopStatsResize = nil
	end
	if stopInputMode ~= nil then
		stopInputMode()
		stopInputMode = nil
	end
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
	clearCoinFlights()
	goldRoll = nil
	destroyCarryGuide()
	carrySlot:destroy()
	offlineModal:destroy()
	local stack = lootToastStack
	lootToastStack = nil
	if stack ~= nil then
		stack:destroy()
	end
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

local function placeBottomLeftStats(touch: boolean)
	if cleaned then
		return
	end
	local rect = ResponsiveUiRules.computeBottomLeftStatsRect(canvas.getMetrics(), touch)
	statsRoot.Position = UDim2.fromOffset(rect.x, rect.y)
	statsRoot.Size = UDim2.fromOffset(rect.w, rect.h)
end

stopStatsResize = canvas.onResized(function()
	placeBottomLeftStats(InputMode.get() == "Touch")
end)
stopInputMode = InputMode.onChanged(function(mode: InputMode.Mode)
	placeBottomLeftStats(mode == "Touch")
end)
placeBottomLeftStats(InputMode.get() == "Touch")

lootToastStack = LootToastStack.create(root)
local knownCageUids: { [string]: boolean }? = nil
local knownBeastUids: { [string]: boolean }? = nil

local function readUid(value: any): string?
	if type(value) == "table" and type(value.uid) == "string" and value.uid ~= "" then
		return value.uid
	end
	return nil
end

local function collectCageUids(current: IdleSnapshot): { [string]: boolean }
	local set: { [string]: boolean } = {}
	if type(current.cageInventory) == "table" then
		for _, cage in current.cageInventory do
			local uid = readUid(cage)
			if uid ~= nil then
				set[uid] = true
			end
		end
	end
	return set
end

local function collectBeastUids(current: IdleSnapshot): { [string]: boolean }
	local set: { [string]: boolean } = {}
	local function addList(list: { any }?)
		if type(list) ~= "table" then
			return
		end
		for _, beast in list do
			local uid = readUid(beast)
			if uid ~= nil then
				set[uid] = true
			end
		end
	end
	addList(current.inventoryMonsters)
	addList(current.deployedMonsters)
	return set
end

local function gradeName(gradeId: number): string
	local key = gradeNameKeys[gradeId]
	if key == nil then
		return ""
	end
	return Localization.getText(key)
end

local function pushLootBurst(entries: { { gradeId: number, push: () -> () } })
	table.sort(entries, function(a, b)
		return a.gradeId > b.gradeId
	end)
	local cap = math.min(3, #entries)
	for index = 1, cap do
		entries[index].push()
	end
end

syncLootToasts = function(current: IdleSnapshot)
	local nextCages = collectCageUids(current)
	local nextBeasts = collectBeastUids(current)
	local prevCages = knownCageUids
	local prevBeasts = knownBeastUids
	if prevCages == nil or prevBeasts == nil then
		knownCageUids = nextCages
		knownBeastUids = nextBeasts
		return
	end
	local burst: { { gradeId: number, push: () -> () } } = {}
	if type(current.cageInventory) == "table" then
		for _, cage in current.cageInventory do
			local uid = readUid(cage)
			if uid ~= nil and prevCages[uid] ~= true then
				local eggId = finite(cage.eggId, 0)
				local rolled = if type(cage.rolledGradeId) == "number" then cage.rolledGradeId else nil
				local gradeId = CageCarryRules.resolveCageVisualGrade(rolled, eggGradeById[eggId])
				local title = cageName(eggId)
				local subtitle = gradeName(gradeId)
				table.insert(burst, {
					gradeId = gradeId,
					push = function()
						local stack = lootToastStack
						if stack ~= nil then
							stack:push({
								kind = "Cage",
								title = title,
								subtitle = subtitle,
								gradeId = gradeId,
								iconKind = "Hud",
								iconId = HudIconUtil.CageIconByGrade[gradeId] or HudIconUtil.Ids.UiCageTab,
							})
						end
					end,
				})
			end
		end
	end
	local function considerBeasts(list: { any }?)
		if type(list) ~= "table" then
			return
		end
		for _, beast in list do
			local uid = readUid(beast)
			if uid ~= nil and prevBeasts[uid] ~= true then
				local monsterId = finite(beast.monsterId, 0)
				local gradeId = finite(beast.gradeId, 1)
				local nameKey = monsterNameKeys[monsterId]
				local title = if nameKey ~= nil then Localization.getText(nameKey) else ""
				if title ~= "" then
					local rate = monsterGoldPerSec[monsterId]
					local subtitle = gradeName(gradeId)
					if rate ~= nil then
						subtitle = Localization.getText(LocalizationKeys.Hud_GoldPerSec, nil, {
							amount = BigNumberRules.format(rate),
						})
					end
					table.insert(burst, {
						gradeId = gradeId,
						push = function()
							local stack = lootToastStack
							if stack ~= nil then
								stack:push({
									kind = "Beast",
									title = title,
									subtitle = subtitle,
									gradeId = gradeId,
									iconKind = "Monster",
									iconId = monsterId,
								})
							end
						end,
					})
				end
			end
		end
	end
	considerBeasts(current.inventoryMonsters)
	considerBeasts(current.deployedMonsters)
	pushLootBurst(burst)
	knownCageUids = nextCages
	knownBeastUids = nextBeasts
end

track(RunService.RenderStepped:Connect(function(dt: number)
	if dt ~= dt or dt < 0 then
		dt = 0
	elseif dt > 0.25 then
		dt = 0.25
	end
	updateCarryGuide()
	stepCurrencyFeedback(dt)
end))
track(Players.PlayerRemoving:Connect(function(leaving: Player)
	if leaving == player then
		destroyCarryGuide()
	end
end))

script.Destroying:Connect(cleanup)
render()
