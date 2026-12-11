--!strict
-- Clickable 3D upgrade signboards + Training Dummy 5-stud auto-train loop.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local InputMode = require(ReplicatedStorage.Core.InputMode)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local TableData = require(ReplicatedStorage.Core.TableData)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local BigNumberRules = require(ReplicatedStorage.Shared.Rules.BigNumberRules)
local DummyAutoTrainRules = require(ReplicatedStorage.Shared.Rules.DummyAutoTrainRules)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local SignboardUiRules = require(ReplicatedStorage.Shared.Rules.SignboardUiRules)
local UITheme = require(script.Parent.UI.UITheme)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local SoundManager = require(script.Parent.Systems.SoundManager)

local LOBBY_NAME = "WildHunterLobby"
local POPUP_LIFE = 0.7

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

Localization.preloadAsync()

local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
if remotes == nil then
	warn("[LobbySignboard] Remotes folder missing")
	return
end
local idleAction = remotes:WaitForChild(RemoteNames.IdleAction, 30)
local idleState = remotes:WaitForChild(RemoteNames.IdleStateSync, 30)
if idleAction == nil or not idleAction:IsA("RemoteEvent") or idleState == nil or not idleState:IsA("RemoteEvent") then
	warn("[LobbySignboard] Idle remotes missing")
	return
end
local actionEvent = idleAction :: RemoteEvent
local stateEvent = idleState :: RemoteEvent

type IdleSnapshot = {
	gold: number,
	penLevel: number,
	dummyLevel: number,
	nextPenCost: number?,
	nextDummyCost: number?,
	masteryByWeapon: { [string]: number }?,
	activeWeaponType: string?,
	dummyMasteryPerSec: number?,
}

local snapshot: IdleSnapshot? = nil
local ownedPlot: Model? = nil
local dummyAutoConfig = DummyAutoTrainRules.defaultConfig()
local autoState = DummyAutoTrainRules.createState()
local autoSwingSerial = 0
local connections: { RBXScriptConnection } = {}
local cleaned = false

local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local function readConstNumber(key: string, fallback: number): number
	local ok, rows = pcall(function()
		return TableData.rows("ConstDataSheet")
	end)
	if not ok or type(rows) ~= "table" then
		return fallback
	end
	for _, row in rows do
		if type(row) == "table" and row.Key == key then
			local value = tonumber(row.Value)
			if value ~= nil and value == value and value > -math.huge and value < math.huge then
				return value
			end
		end
	end
	return fallback
end

local function finite(value: any, fallback: number): number
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return fallback
end

dummyAutoConfig.autoRadiusStuds = readConstNumber("DummyAutoRadiusStuds", 5)
dummyAutoConfig.exitOffsetRightStuds = readConstNumber("DummyExitOffsetRightStuds", 5)
dummyAutoConfig.attackIntervalSec = readConstNumber("DummyAutoAttackIntervalSec", 0.85)

local function findOwnedPlot(): Model?
	local lobby = Workspace:FindFirstChild(LOBBY_NAME)
	if lobby == nil then
		return nil
	end
	for _, child in lobby:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == player.UserId then
			return child
		end
	end
	return nil
end

local attachSignboards: () -> ()

local function setOwnedPlot(nextPlot: Model?)
	if ownedPlot == nextPlot then
		return
	end
	ownedPlot = nextPlot
	if attachSignboards ~= nil then
		attachSignboards()
	end
end

local function watchPlotInstance(child: Instance)
	if not child:IsA("Model") then
		return
	end
	if child:GetAttribute("OwnerUserId") == player.UserId then
		setOwnedPlot(child)
	end
	track(child:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
		if child:GetAttribute("OwnerUserId") == player.UserId then
			setOwnedPlot(child)
		elseif ownedPlot == child then
			setOwnedPlot(findOwnedPlot())
		end
	end))
end

local function bindLobby(lobby: Instance)
	setOwnedPlot(findOwnedPlot())
	track(lobby.ChildAdded:Connect(watchPlotInstance))
	for _, child in lobby:GetChildren() do
		watchPlotInstance(child)
	end
end

local function watchForPlot()
	local lobby = Workspace:FindFirstChild(LOBBY_NAME)
	if lobby ~= nil then
		bindLobby(lobby)
		return
	end
	track(Workspace.ChildAdded:Connect(function(child)
		if child.Name == LOBBY_NAME then
			bindLobby(child)
		end
	end))
end

local function makeSurfaceSignboard(
	signName: string,
	titleKey: string,
	actionName: string
): (SurfaceGui, TextLabel, TextLabel, TextButton)
	local gui = Instance.new("SurfaceGui")
	gui.Name = signName .. "Gui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(420, 260)
	gui.MaxDistance = 45
	gui.LightInfluence = 0
	gui.Active = true
	gui.ResetOnSpawn = false
	gui.Enabled = false

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BorderSizePixel = 0
	panel.Parent = gui
	UITheme.applyPanelStyle(panel, {
		corner = UIThemeTokens.CORNERS.panel,
		rimColor = UITheme.color(UIThemeTokens.COLORS.StrokeRim),
	})

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.fromScale(1, 1)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.ZIndex = 2
	body.Parent = panel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 20)
	padding.PaddingBottom = UDim.new(0, 20)
	padding.PaddingLeft = UDim.new(0, 24)
	padding.PaddingRight = UDim.new(0, 24)
	padding.Parent = body

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = body

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.LayoutOrder = 1
	title.Size = UDim2.new(1, 0, 0, 36)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
	title.TextScaled = true
	title.AutoLocalize = false
	title.Text = Localization.getText(titleKey)
	title.Parent = body

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 32
	titleConstraint.MinTextSize = 14
	titleConstraint.Parent = title

	UITheme.applyStroke(title, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)

	local levelLabel = Instance.new("TextLabel")
	levelLabel.Name = "LevelLabel"
	levelLabel.LayoutOrder = 2
	levelLabel.Size = UDim2.new(1, 0, 0, 32)
	levelLabel.BackgroundTransparency = 1
	levelLabel.Font = Enum.Font.GothamBold
	levelLabel.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextMuted)
	levelLabel.TextScaled = true
	levelLabel.AutoLocalize = false
	levelLabel.Text = ""
	levelLabel.Parent = body

	local levelConstraint = Instance.new("UITextSizeConstraint")
	levelConstraint.MaxTextSize = 28
	levelConstraint.MinTextSize = 12
	levelConstraint.Parent = levelLabel

	UITheme.applyStroke(levelLabel, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)

	local button = Instance.new("TextButton")
	button.Name = "UpgradeButton"
	button.LayoutOrder = 3
	button.Size = UDim2.new(1, 0, 0, 68)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBlack
	button.TextScaled = true
	button.AutoLocalize = false
	button.Text = ""
	button.Active = true
	button.Parent = body

	local buttonConstraint = Instance.new("UITextSizeConstraint")
	buttonConstraint.MaxTextSize = 28
	buttonConstraint.MinTextSize = 12
	buttonConstraint.Parent = button

	UITheme.applyCorner(button, UIThemeTokens.CORNERS.button)
	UITheme.applyStroke(button, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.outer, 0)

	local lastClick = 0
	button.Activated:Connect(function()
		local now = os.clock()
		if now - lastClick < 0.2 then
			return
		end
		lastClick = now
		local current = snapshot
		if current == nil then
			return
		end
		local level = if signName == "PenUpgrade" then finite(current.penLevel, 1) else finite(current.dummyLevel, 1)
		local cost = if signName == "PenUpgrade" then current.nextPenCost else current.nextDummyCost
		local view = SignboardUiRules.evaluateUpgrade(level, finite(current.gold, 0), cost)
		if not view.canClick then
			return
		end
		SoundManager.playCue("UiClick")
		actionEvent:FireServer(actionName)
	end)

	return gui, title, levelLabel, button
end

local penGui, penTitleLabel, penLevelLabel, penButton =
	makeSurfaceSignboard("PenUpgrade", LocalizationKeys.Sign_PenUpgrade_Title, "UpgradePen")
local dummyGui, dummyTitleLabel, dummyLevelLabel, dummyButton =
	makeSurfaceSignboard("DummyUpgrade", LocalizationKeys.Sign_DummyUpgrade_Title, "UpgradeDummy")

penGui.Parent = playerGui
dummyGui.Parent = playerGui

local function applyButtonVariant(button: TextButton, variant: SignboardUiRules.UpgradeButtonVariant)
	if variant == "Primary" then
		local tokens = UIThemeTokens.BUTTONS.Primary
		UITheme.applyVerticalGradient(button, tokens.top, tokens.mid, tokens.bottom)
		button.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
	elseif variant == "Danger" then
		local tokens = UIThemeTokens.BUTTONS.Danger
		UITheme.applyVerticalGradient(button, tokens.top, tokens.mid, tokens.bottom)
		button.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
	else
		local tokens = UIThemeTokens.BUTTONS.Neutral
		UITheme.applyVerticalGradient(button, tokens.top, tokens.mid, tokens.bottom)
		button.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextMuted)
	end
end

local function updateSignboards()
	penTitleLabel.Text = Localization.getText(LocalizationKeys.Sign_PenUpgrade_Title)
	dummyTitleLabel.Text = Localization.getText(LocalizationKeys.Sign_DummyUpgrade_Title)
	local current = snapshot
	if current == nil then
		return
	end

	local penLevel = finite(current.penLevel, 1)
	local dummyLevel = finite(current.dummyLevel, 1)
	local gold = finite(current.gold, 0)

	local penView = SignboardUiRules.evaluateUpgrade(penLevel, gold, current.nextPenCost)
	local dummyView = SignboardUiRules.evaluateUpgrade(dummyLevel, gold, current.nextDummyCost)

	if penView.nextLevel ~= nil then
		penLevelLabel.Text = Localization.getText(LocalizationKeys.Sign_LevelArrow, nil, {
			current = penView.currentLevel,
			next = penView.nextLevel,
		})
	else
		penLevelLabel.Text = Localization.getText(LocalizationKeys.Sign_MaxLevel)
	end

	if dummyView.nextLevel ~= nil then
		dummyLevelLabel.Text = Localization.getText(LocalizationKeys.Sign_LevelArrow, nil, {
			current = dummyView.currentLevel,
			next = dummyView.nextLevel,
		})
	else
		dummyLevelLabel.Text = Localization.getText(LocalizationKeys.Sign_MaxLevel)
	end

	if penView.cost ~= nil then
		penButton.Text = Localization.getText(LocalizationKeys.Common_GoldAmount, nil, {
			amount = BigNumberRules.format(penView.cost),
		})
	else
		penButton.Text = Localization.getText(LocalizationKeys.Hud_MaxLevel)
	end

	if dummyView.cost ~= nil then
		dummyButton.Text = Localization.getText(LocalizationKeys.Common_GoldAmount, nil, {
			amount = BigNumberRules.format(dummyView.cost),
		})
	else
		dummyButton.Text = Localization.getText(LocalizationKeys.Hud_MaxLevel)
	end

	applyButtonVariant(penButton, penView.buttonVariant)
	applyButtonVariant(dummyButton, dummyView.buttonVariant)
end

attachSignboards = function()
	local plot = ownedPlot
	if plot == nil then
		penGui.Enabled = false
		dummyGui.Enabled = false
		penGui.Adornee = nil
		dummyGui.Adornee = nil
		return
	end

	local penSign = plot:FindFirstChild("PenUpgradeSign", true)
	local dummySign = plot:FindFirstChild("DummyUpgradeSign", true)

	if penSign ~= nil and penSign:IsA("BasePart") then
		penGui.Adornee = penSign
		penGui.Enabled = true
	else
		penGui.Enabled = false
		penGui.Adornee = nil
	end

	if dummySign ~= nil and dummySign:IsA("BasePart") then
		dummyGui.Adornee = dummySign
		dummyGui.Enabled = true
	else
		dummyGui.Enabled = false
		dummyGui.Adornee = nil
	end

	updateSignboards()
end

track(stateEvent.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	snapshot = payload :: IdleSnapshot
	updateSignboards()
end))

local stopLocale = Localization.onChanged(function()
	updateSignboards()
end)

watchForPlot()
task.defer(attachSignboards)

-- Dummy Auto-Train Loop
local canvas = ResponsiveCanvas.create(playerGui, "WildHunterDummyAutoHud", {
	displayOrder = 21,
	resetOnSpawn = false,
	replaceExisting = true,
})
local root = canvas.root

local dummyBanner = Instance.new("Frame")
dummyBanner.Name = "DummyAutoBanner"
local layout = ResponsiveUiRules.computeLobbyHudLayout(ResponsiveUiRules.computeCanvas(1920, 1080))
local bannerRect = layout.dummyAutoBanner
dummyBanner.AnchorPoint = Vector2.new(0.5, 0)
dummyBanner.Position = UDim2.new(0.5, 0, 0, bannerRect.y)
dummyBanner.Size = UDim2.fromOffset(bannerRect.w, bannerRect.h)
dummyBanner.BorderSizePixel = 0
dummyBanner.Active = false
dummyBanner.Visible = false
dummyBanner.Parent = root
UITheme.applyPanelStyle(dummyBanner, {
	corner = UIThemeTokens.CORNERS.panel,
	rimColor = UITheme.color(UIThemeTokens.COLORS.AccentCyan),
})

local bannerBody = Instance.new("Frame")
bannerBody.Name = "Body"
bannerBody.Size = UDim2.fromScale(1, 1)
bannerBody.BackgroundTransparency = 1
bannerBody.BorderSizePixel = 0
bannerBody.Active = false
bannerBody.ZIndex = 2
bannerBody.Parent = dummyBanner

local bannerPadding = Instance.new("UIPadding")
bannerPadding.PaddingLeft = UDim.new(0, 16)
bannerPadding.PaddingRight = UDim.new(0, 16)
bannerPadding.Parent = bannerBody

local bannerText = Instance.new("TextLabel")
bannerText.Name = "BannerText"
bannerText.Size = UDim2.fromScale(1, 1)
bannerText.BackgroundTransparency = 1
bannerText.Font = Enum.Font.GothamBlack
bannerText.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
bannerText.Text = ""
bannerText.Parent = bannerBody

ResponsiveCanvas.fitText(bannerText, 24, 12)
UITheme.applyStroke(bannerText, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)

type Popup = {
	part: Part,
	gui: BillboardGui,
	label: TextLabel,
	born: number,
	base: Vector3,
	active: boolean,
}

local popups: { Popup } = {}
local fxFolder = Instance.new("Folder")
fxFolder.Name = "DummyAutoFx"
fxFolder.Parent = Workspace

local function makePopup(): Popup
	local part = Instance.new("Part")
	part.Name = "MasteryPopup"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)

	local gui = Instance.new("BillboardGui")
	gui.Name = "MasteryBillboard"
	gui.Size = UDim2.fromScale(4.5, 1.3)
	gui.StudsOffset = Vector3.new(0, 0.5, 0)
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = 50
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "Amount"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = ""
	label.TextScaled = true
	label.TextColor3 = UITheme.color(UIThemeTokens.COLORS.AccentGold)
	label.TextStrokeTransparency = 1
	label.AutoLocalize = false
	label.Parent = gui

	UITheme.applyStroke(label, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 32
	constraint.MinTextSize = 18
	constraint.Parent = label

	return {
		part = part,
		gui = gui,
		label = label,
		born = 0,
		base = Vector3.zero,
		active = false,
	}
end

for _ = 1, 8 do
	table.insert(popups, makePopup())
end

local function acquirePopup(): Popup
	local oldest = popups[1]
	for _, popup in popups do
		if not popup.active then
			return popup
		end
		if popup.born < oldest.born then
			oldest = popup
		end
	end
	return oldest
end

local function formatRate(rate: number): string
	if rate >= 1000 then
		return BigNumberRules.format(rate)
	end
	local rounded = math.floor(rate * 10 + 0.5) / 10
	if rounded == math.floor(rounded) then
		return tostring(math.floor(rounded))
	end
	return string.format("%.1f", rounded)
end

local function showMasteryPopup(position: Vector3, amount: number)
	local settings = ClientSettingsStore.get()
	if not settings.showDamageText then
		return
	end
	if settings.reducedVfx and autoState.hitsTriggered > 0 and autoState.hitsTriggered % 3 ~= 0 then
		return
	end
	local popup = acquirePopup()
	popup.active = true
	popup.born = os.clock()
	popup.base = position
	popup.part.Position = position
	popup.label.Text = "+" .. formatRate(math.max(0, amount))
	popup.label.TextTransparency = 0
	popup.part.Parent = fxFolder
end

local function updatePopups(now: number)
	for _, popup in popups do
		if popup.active then
			local alpha = (now - popup.born) / POPUP_LIFE
			if alpha >= 1 then
				popup.active = false
				popup.part.Parent = nil
			else
				popup.part.Position = popup.base + Vector3.new(0, alpha * 2, 0)
				popup.label.TextTransparency = math.clamp((alpha - 0.5) / 0.5, 0, 1)
			end
		end
	end
end

local function isCarryingCage(): boolean
	return player:GetAttribute("CarryingCage") == true
end

track(player:GetAttributeChangedSignal("CarryingCage"):Connect(function()
	if isCarryingCage() then
		autoState = DummyAutoTrainRules.createState()
		player:SetAttribute("DummyAutoTraining", false)
		dummyBanner.Visible = false
	end
end))

local function triggerExit()
	if isCarryingCage() or not autoState.isTraining then
		return
	end
	local plot = ownedPlot
	if plot == nil then
		return
	end
	local dummy = plot:FindFirstChild("TrainingDummy", true)
	if dummy == nil then
		return
	end
	local dummyRoot = dummy.PrimaryPart or dummy:FindFirstChild("Body")
	if dummyRoot == nil or not dummyRoot:IsA("BasePart") then
		return
	end
	local dummyPos = { x = dummyRoot.Position.X, y = dummyRoot.Position.Y, z = dummyRoot.Position.Z }
	local plotPivot = plot:GetPivot()
	local dummyFacing = { x = plotPivot.LookVector.X, z = plotPivot.LookVector.Z }

	local exitResult = DummyAutoTrainRules.exitByJump(autoState, dummyPos, dummyFacing, os.clock(), dummyAutoConfig)
	if not exitResult.exited or exitResult.exitPosition == nil then
		return
	end

	autoState = exitResult.state
	player:SetAttribute("DummyAutoTraining", false)
	dummyBanner.Visible = false

	local character = player.Character
	if character == nil then
		return
	end
	local charRoot = character:FindFirstChild("HumanoidRootPart")
	if charRoot == nil or not charRoot:IsA("BasePart") then
		return
	end
	local pos = exitResult.exitPosition
	charRoot.CFrame = CFrame.new(pos.x, charRoot.Position.Y, pos.z)
	charRoot.AssemblyLinearVelocity = Vector3.new(0, charRoot.AssemblyLinearVelocity.Y, 0)
	actionEvent:FireServer("ExitDummyTrain")
end

ContextActionService:BindActionAtPriority(
	"WildHunterDummyAutoExit",
	function(_actionName: string, state: Enum.UserInputState, _input: InputObject)
		if isCarryingCage() or UserInputService:GetFocusedTextBox() ~= nil or not autoState.isTraining then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			triggerExit()
		end
		return Enum.ContextActionResult.Sink
	end,
	false,
	Enum.ContextActionPriority.High.Value + 10,
	Enum.KeyCode.Space
)

track(UserInputService.JumpRequest:Connect(function()
	if autoState.isTraining then
		triggerExit()
	end
end))

track(RunService.Heartbeat:Connect(function(dt: number)
	if isCarryingCage() then
		updatePopups(os.clock())
		return
	end
	if dt ~= dt or dt < 0 then
		dt = 0
	elseif dt > 0.25 then
		dt = 0.25
	end

	local character = player.Character
	if character == nil then
		if autoState.isTraining then
			autoState = DummyAutoTrainRules.createState()
			player:SetAttribute("DummyAutoTraining", false)
			dummyBanner.Visible = false
		end
		updatePopups(os.clock())
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local charRoot = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or charRoot == nil or not charRoot:IsA("BasePart") then
		if autoState.isTraining then
			autoState = DummyAutoTrainRules.createState()
			player:SetAttribute("DummyAutoTraining", false)
			dummyBanner.Visible = false
		end
		updatePopups(os.clock())
		return
	end

	local plot = ownedPlot
	if plot == nil then
		if autoState.isTraining then
			autoState = DummyAutoTrainRules.createState()
			player:SetAttribute("DummyAutoTraining", false)
			dummyBanner.Visible = false
		end
		updatePopups(os.clock())
		return
	end

	local dummy = plot:FindFirstChild("TrainingDummy", true)
	if dummy == nil then
		if autoState.isTraining then
			autoState = DummyAutoTrainRules.createState()
			player:SetAttribute("DummyAutoTraining", false)
			dummyBanner.Visible = false
		end
		updatePopups(os.clock())
		return
	end

	local dummyRoot = dummy.PrimaryPart or dummy:FindFirstChild("Body")
	if dummyRoot == nil or not dummyRoot:IsA("BasePart") then
		if autoState.isTraining then
			autoState = DummyAutoTrainRules.createState()
			player:SetAttribute("DummyAutoTraining", false)
			dummyBanner.Visible = false
		end
		updatePopups(os.clock())
		return
	end

	local playerPos = { x = charRoot.Position.X, y = charRoot.Position.Y, z = charRoot.Position.Z }
	local dummyPos = { x = dummyRoot.Position.X, y = dummyRoot.Position.Y, z = dummyRoot.Position.Z }

	local result = DummyAutoTrainRules.step(autoState, playerPos, dummyPos, dt, os.clock(), dummyAutoConfig)
	autoState = result.state

	player:SetAttribute("DummyAutoTraining", autoState.isTraining)
	dummyBanner.Visible = autoState.isTraining

	if autoState.isTraining then
		-- Face dummy
		local dx = dummyPos.x - playerPos.x
		local dz = dummyPos.z - playerPos.z
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist > 0.5 then
			local facing = Vector3.new(dx / dist, 0, dz / dist)
			charRoot.CFrame = CFrame.lookAt(charRoot.Position, charRoot.Position + facing)
		end

		-- Update banner text
		local current = snapshot
		local weaponType = if current ~= nil and type(current.activeWeaponType) == "string"
			then current.activeWeaponType
			else "Greatsword"
		local masteryPerSec = if current ~= nil then finite(current.dummyMasteryPerSec, 0) else 0
		local masteryPerHit = masteryPerSec * dummyAutoConfig.attackIntervalSec

		local mode = InputMode.get()
		local key = if mode == "Touch"
			then LocalizationKeys.Hud_DummyAutoTrain_TouchBanner
			else LocalizationKeys.Hud_DummyAutoTrain_Banner
		bannerText.Text = Localization.getText(key, nil, {
			rate = formatRate(masteryPerSec),
		})

		-- Fire hits
		for _ = 1, result.hitCount do
			actionEvent:FireServer("HitDummy", { weaponType = weaponType, autoTrain = true })
			-- CombatController listens to this serial to play the Player_<Weapon>_DummyAuto swing clip.
			autoSwingSerial += 1
			player:SetAttribute("DummyAutoSwingSerial", autoSwingSerial)
			SoundManager.playCue("HitLight")
			showMasteryPopup(dummyRoot.Position + Vector3.new(0, 2.5, 0), masteryPerHit)
		end
	end

	updatePopups(os.clock())
end))

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	stopLocale()
	ContextActionService:UnbindAction("WildHunterDummyAutoExit")
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	penGui:Destroy()
	dummyGui:Destroy()
	canvas.destroy()
	if fxFolder.Parent ~= nil then
		fxFolder:Destroy()
	end
	player:SetAttribute("DummyAutoTraining", false)
end

script.Destroying:Connect(cleanup)
attachSignboards()
