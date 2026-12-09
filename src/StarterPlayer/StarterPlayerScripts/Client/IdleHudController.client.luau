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
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local SettingsRules = require(ReplicatedStorage.Shared.Rules.SettingsRules)
local UITheme = require(script.Parent.UI.UITheme)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local PopButton = require(script.Parent.UI.Components.PopButton)
local SoundManager = require(script.Parent.Systems.SoundManager)

local GOLD_ITEM_ID = 1
local LOBBY_NAME = "WildHunterLobby"
local LAYOUT = ResponsiveUiRules.LOBBY_HUD

local WEAPON_NAME_KEYS: { [string]: string } = {
	Greatsword = LocalizationKeys.Weapon_IronGreatsword_Name,
	Hammer = LocalizationKeys.Weapon_IronHammer_Name,
	DualBlades = LocalizationKeys.Weapon_TwinIronDaggers_Name,
	Staff = LocalizationKeys.Weapon_OakStaff_Name,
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
	12,
	textPrimary,
	Enum.Font.GothamBold,
	Enum.TextXAlignment.Center
)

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
	name: string,
	order: number,
	variant: UIThemeTokens.ButtonVariant,
	actionName: string
): PopButton.PopButtonHandle
	return PopButton.create({
		name = name,
		parent = actionBar,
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

local placeButton = makeAction("PlaceEgg", 1, "Primary", "PlaceStarterEgg")
local hatchButton = makeAction("HatchEgg", 2, "Reward", "HatchEgg")
local penButton = makeAction("UpgradePen", 3, "Action", "UpgradePen")
local dummyButton = makeAction("UpgradeDummy", 4, "Action", "UpgradeDummy")
local hitButton = makeAction("HitDummy", 5, "Primary", "HitDummy")
local pvpButton = makeAction("TogglePvp", 6, "Neutral", "TogglePvp")

local actionHandles: { PopButton.PopButtonHandle } = {
	placeButton,
	hatchButton,
	penButton,
	dummyButton,
	hitButton,
	pvpButton,
}

local snapshot: IdleSnapshot? = nil
local prevIdleAudio: AudioZoneRules.IdleAudioSnapshot? = nil
local toastAmount = 0
local toastToken = 0
local toastLatched = false
local connections: { RBXScriptConnection } = {}

local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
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
	local nextPenCost = if current ~= nil then current.nextPenCost else nil
	local nextDummyCost = if current ~= nil then current.nextDummyCost else nil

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
	if type(nextPenCost) == "number" then
		penButton:setText(Localization.getText(LocalizationKeys.Hud_UpgradePen_Btn, nil, {
			cost = BigNumberRules.format(nextPenCost),
		}))
	else
		penButton:setText(Localization.getText(LocalizationKeys.Hud_MaxLevel))
	end
	if type(nextDummyCost) == "number" then
		dummyButton:setText(Localization.getText(LocalizationKeys.Hud_UpgradeDummy_Btn, nil, {
			cost = BigNumberRules.format(nextDummyCost),
		}))
	else
		dummyButton:setText(Localization.getText(LocalizationKeys.Hud_MaxLevel))
	end
	hitButton:setText(Localization.getText(LocalizationKeys.Hud_HitDummy_Btn))
	local pvpKey = if pvpEnabled then LocalizationKeys.Lobby_PvpOn_Label else LocalizationKeys.Lobby_PvpOff_Label
	pvpButton:setText(Localization.getText(pvpKey))
	pvpButton:setVariant(if pvpEnabled then "Danger" else "Neutral")

	if banner.Visible and toastAmount > 0 then
		bannerText.Text = Localization.getText(LocalizationKeys.Common_OfflineReward, nil, {
			amount = BigNumberRules.format(toastAmount),
		})
	end
end

local function showOffline(amount: number)
	if amount <= 0 or toastLatched then
		return
	end
	toastLatched = true
	toastAmount = amount
	toastToken += 1
	local token = toastToken
	banner.Visible = true
	bannerText.Text = Localization.getText(LocalizationKeys.Common_OfflineReward, nil, {
		amount = BigNumberRules.format(amount),
	})
	task.delay(5, function()
		if token ~= toastToken then
			return
		end
		if banner.Parent ~= nil then
			banner.Visible = false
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
	local earned = finite(earnedRaw, 0)
	if earned > 0 then
		showOffline(earned)
	end
	render()
end

track(stateEvent.OnClientEvent:Connect(acceptSnapshot))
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
end)

local cleaned = false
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
	canvas.destroy()
end

script.Destroying:Connect(cleanup)
render()
