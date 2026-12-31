--!strict
-- Clickable 3D upgrade signboards + Training Dummy 5-stud auto-train loop.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local AnimationDriver = require(ReplicatedStorage.Core.AnimationDriver)
local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local TableData = require(ReplicatedStorage.Core.TableData)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local BigNumberRules = require(ReplicatedStorage.Shared.Rules.BigNumberRules)
local CurrencyFeedbackRules = require(ReplicatedStorage.Shared.Rules.CurrencyFeedbackRules)
local EquipmentAffixRules = require(ReplicatedStorage.Shared.Rules.EquipmentAffixRules)
local DummyAutoTrainRules = require(ReplicatedStorage.Shared.Rules.DummyAutoTrainRules)
local DummyReactionRules = require(ReplicatedStorage.Shared.Rules.DummyReactionRules)
local SignboardUiRules = require(ReplicatedStorage.Shared.Rules.SignboardUiRules)
local InputMode = require(ReplicatedStorage.Core.InputMode)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local UITheme = require(script.Parent.UI.UITheme)
local PopButton = require(script.Parent.UI.Components.PopButton)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local SoundManager = require(script.Parent.Systems.SoundManager)

local LOBBY_NAME = "WildHunterLobby"
local POPUP_LIFE = 0.85
local EXP_POPUP_COLOR = Color3.fromRGB(232, 121, 249)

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
	dummyExpPerHit: number?,
}

local RING_IDLE_COLOR = Color3.fromRGB(6, 182, 212)
local RING_ACTIVE_COLOR = Color3.fromRGB(251, 191, 36)
local RING_IDLE_TRANSPARENCY = 0.72
local RING_ACTIVE_TRANSPARENCY = 0.55

local snapshot: IdleSnapshot? = nil
local ownedPlot: Model? = nil
local dummyAutoConfig = DummyAutoTrainRules.defaultConfig()
local autoState = DummyAutoTrainRules.createState()
local lastReportedAutoTrain = false

local function reportDummyAutoTrain(active: boolean)
	if lastReportedAutoTrain == active then
		return
	end
	lastReportedAutoTrain = active
	actionEvent:FireServer("SetDummyAutoTrain", { active = active })
end
local connections: { RBXScriptConnection } = {}
local cleaned = false
local savedWalkSpeed: number? = nil
local reactionState = DummyReactionRules.createState()
local reactionSerialSeen = 0
local reactionUsesClip = false
local reactionVisual: Model? = nil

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
dummyAutoConfig.orbitSpeedDegPerSec = readConstNumber("DummyAutoOrbitSpeedDegPerSec", 45)
dummyAutoConfig.orbitRadiusStuds = readConstNumber("DummyAutoOrbitRadiusStuds", 4.5)
dummyAutoConfig.masteryTickSec = readConstNumber("DummyAutoMasteryTickSec", 1)
dummyAutoConfig.lockPositionWhileTraining = true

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

local ensureVisitor: (Model) -> ()
local refreshVisitor: (Model) -> ()
local destroyVisitor: (Model) -> ()
local stylePortalBillboard: (BillboardGui) -> ()
local stylePortalIn: (Instance) -> ()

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
	ensureVisitor(child)
	if child:GetAttribute("OwnerUserId") == player.UserId then
		setOwnedPlot(child)
	end
	local function onPlotChanged()
		if child:GetAttribute("OwnerUserId") == player.UserId then
			setOwnedPlot(child)
		elseif ownedPlot == child then
			setOwnedPlot(findOwnedPlot())
		end
		refreshVisitor(child)
	end
	track(child:GetAttributeChangedSignal("OwnerUserId"):Connect(onPlotChanged))
	track(child:GetAttributeChangedSignal("PenLevel"):Connect(onPlotChanged))
	track(child:GetAttributeChangedSignal("DummyLevel"):Connect(onPlotChanged))
	track(child.DescendantAdded:Connect(function(descendant: Instance)
		refreshVisitor(child)
		if ownedPlot == child and descendant.Name == "DummyUpgradeSign" then
			attachSignboards()
		end
	end))
end

local function bindLobby(lobby: Instance)
	setOwnedPlot(findOwnedPlot())
	stylePortalIn(lobby)
	stylePortalIn(Workspace)
	track(lobby.ChildAdded:Connect(watchPlotInstance))
	track(lobby.DescendantAdded:Connect(function(descendant)
		if descendant.Name == "PortalName" and descendant:IsA("BillboardGui") then
			stylePortalBillboard(descendant)
		end
	end))
	track(lobby.ChildRemoved:Connect(function(child)
		if child:IsA("Model") then
			destroyVisitor(child)
			if ownedPlot == child then
				setOwnedPlot(findOwnedPlot())
			end
		end
	end))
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

type SignBorderRig = {
	outerStroke: UIStroke,
	outerGradient: UIGradient,
	innerRim: Frame,
	innerStroke: UIStroke,
	corners: { Frame },
	shimmerSpeed: number,
}

local animatedBorders: { SignBorderRig } = {}

local function rgb3(color: SignboardUiRules.RgbColor): Color3
	return Color3.fromRGB(color.r, color.g, color.b)
end

local function buildSignBorderRig(panel: Frame): SignBorderRig
	panel.Size = UDim2.new(1, -20, 1, -20)
	panel.Position = UDim2.fromOffset(10, 10)
	UITheme.applyPanelStyle(panel, {
		corner = UIThemeTokens.CORNERS.panel,
		rimColor = UITheme.color(UIThemeTokens.COLORS.StrokeRim),
	})

	local outerStroke = panel:FindFirstChild("ThemeStroke") :: UIStroke
	outerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outerStroke.BorderStrokePosition = Enum.BorderStrokePosition.Outer

	local outerGradient = Instance.new("UIGradient")
	outerGradient.Name = "BorderTierGradient"
	outerGradient.Enabled = false
	outerGradient.Parent = outerStroke

	local existingRim = panel:FindFirstChild("Rim")
	local innerRim: Frame
	if existingRim ~= nil and existingRim:IsA("Frame") then
		innerRim = existingRim
	else
		innerRim = Instance.new("Frame")
		innerRim.Name = "Rim"
		innerRim.BackgroundTransparency = 1
		innerRim.BorderSizePixel = 0
		innerRim.Parent = panel
	end
	innerRim.Size = UDim2.new(1, -12, 1, -12)
	innerRim.Position = UDim2.fromOffset(6, 6)
	innerRim.ZIndex = 1
	local innerStroke = innerRim:FindFirstChild("ThemeStroke")
	if innerStroke == nil or not innerStroke:IsA("UIStroke") then
		innerStroke = UITheme.applyStroke(innerRim, Color3.fromRGB(148, 163, 184), 2, 0.15)
	end
	(innerStroke :: UIStroke).ApplyStrokeMode = Enum.ApplyStrokeMode.Border

	local corners: { Frame } = {}
	local cornerSpecs = {
		{ name = "CornerTL", pos = UDim2.new(0, 8, 0, 8), anchor = Vector2.new(0, 0) },
		{ name = "CornerTR", pos = UDim2.new(1, -8, 0, 8), anchor = Vector2.new(1, 0) },
		{ name = "CornerBL", pos = UDim2.new(0, 8, 1, -8), anchor = Vector2.new(0, 1) },
		{ name = "CornerBR", pos = UDim2.new(1, -8, 1, -8), anchor = Vector2.new(1, 1) },
	}
	for _, spec in cornerSpecs do
		local badge = Instance.new("Frame")
		badge.Name = spec.name
		badge.AnchorPoint = spec.anchor
		badge.Position = spec.pos
		badge.Size = UDim2.fromOffset(14, 14)
		badge.Rotation = 45
		badge.BorderSizePixel = 0
		badge.ZIndex = 3
		badge.Visible = false
		badge.Parent = panel
		UITheme.applyCorner(badge, 7)
		UITheme.applyStroke(badge, UITheme.color(UIThemeTokens.COLORS.StrokeDark), 2, 0)
		table.insert(corners, badge)
	end

	local rig: SignBorderRig = {
		outerStroke = outerStroke,
		outerGradient = outerGradient,
		innerRim = innerRim,
		innerStroke = innerStroke :: UIStroke,
		corners = corners,
		shimmerSpeed = 0,
	}
	table.insert(animatedBorders, rig)
	return rig
end

local function applySignBorderStyle(rig: SignBorderRig, level: number)
	local style = SignboardUiRules.resolveBorderStyle(level, ClientSettingsStore.get().reducedVfx)
	local outer = rgb3(style.outerColor)
	local inner = rgb3(style.innerColor)
	local accent = rgb3(style.gradientAccentColor)

	rig.outerStroke.Thickness = style.outerThickness
	rig.outerStroke.Transparency = 0
	if style.hasGradient then
		rig.outerStroke.Color = Color3.fromRGB(255, 255, 255)
		rig.outerGradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, outer),
			ColorSequenceKeypoint.new(0.5, inner),
			ColorSequenceKeypoint.new(1, accent),
		})
		rig.outerGradient.Enabled = true
	else
		rig.outerStroke.Color = outer
		rig.outerGradient.Enabled = false
	end

	rig.innerRim.Visible = true
	rig.innerStroke.Color = inner:Lerp(Color3.fromRGB(255, 255, 255), 0.38)
	rig.innerStroke.Thickness = math.max(style.innerThickness, 2.4)
	rig.innerStroke.Transparency = if style.hasDoubleRim then 0 else 0.22

	local badgeSize = if style.tier >= 9 then 18 elseif style.tier >= 7 then 16 else 13
	for _, badge in rig.corners do
		badge.Visible = style.hasCornerAccents
		badge.Size = UDim2.fromOffset(badgeSize, badgeSize)
		badge.BackgroundColor3 = if style.tier >= 7 then inner else outer
	end

	rig.shimmerSpeed = style.shimmerSpeedDegPerSec
end

local function applyWorldGradient(
	label: TextLabel | TextButton,
	preset: UIThemeTokens.TextGradientKey,
	thickness: number
)
	if label:GetAttribute("WorldTextPreset") == preset and label:FindFirstChild("ThemeGradient") ~= nil then
		label.Font = UITheme.resolveFont("display")
		return
	end
	label:SetAttribute("WorldTextPreset", preset)
	label.Font = UITheme.resolveFont("display")
	label.TextStrokeTransparency = 1
	UITheme.applyGradientText(label, preset, thickness)
end

local function ensureGloss(parent: GuiObject, radius: number)
	if parent:FindFirstChild("Gloss") ~= nil then
		return
	end
	UITheme.applyGlossOverlay(parent, radius, 0.62)
end

local function styleSignboardCopy(title: TextLabel, levelLabel: TextLabel, titlePreset: UIThemeTokens.TextGradientKey)
	applyWorldGradient(title, titlePreset, 3.5)
	levelLabel.Font = UITheme.resolveFont("display")
	levelLabel.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
	levelLabel.TextStrokeTransparency = 1
	local stroke = levelLabel:FindFirstChild("ThemeStroke")
	if stroke ~= nil and stroke:IsA("UIStroke") then
		stroke.Thickness = 3
		stroke.Transparency = 0
	end
end

local function styleUpgradeButton(button: TextButton)
	button.Font = UITheme.resolveFont("display")
	ensureGloss(button, UIThemeTokens.CORNERS.button)
	local costLabel = button:FindFirstChild("CostLabel")
	if costLabel == nil or not costLabel:IsA("TextLabel") then
		local created = Instance.new("TextLabel")
		created.Name = "CostLabel"
		created.BackgroundTransparency = 1
		created.BorderSizePixel = 0
		created.Size = UDim2.fromScale(1, 1)
		created.TextScaled = true
		created.AutoLocalize = false
		created.ZIndex = button.ZIndex + 2
		created.Parent = button
		local constraint = Instance.new("UITextSizeConstraint")
		constraint.MaxTextSize = 36
		constraint.MinTextSize = 12
		constraint.Parent = created
		costLabel = created
	end
	local label = costLabel :: TextLabel
	label.Text = button.Text
	button.Text = ""
	applyWorldGradient(label, "Gold", 3.5)
end

local function setUpgradeCostText(button: TextButton, text: string)
	local costLabel = button:FindFirstChild("CostLabel")
	if costLabel ~= nil and costLabel:IsA("TextLabel") then
		costLabel.Text = text
		applyWorldGradient(costLabel, "Gold", 3.5)
	else
		button.Text = text
	end
end

stylePortalBillboard = function(gui: BillboardGui)
	-- Keep stud-based Size and MaxDistance; restyle children only.
	local label = gui:FindFirstChild("Label")
	if label == nil or not label:IsA("TextLabel") then
		return
	end
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 0.72)
	label.Position = UDim2.fromScale(0, 0)
	applyWorldGradient(label, "Gold", 3.5)
	local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
	if constraint ~= nil then
		constraint.MaxTextSize = 42
	end

	local badge = gui:FindFirstChild("SubtitleBadge")
	if badge == nil or not badge:IsA("Frame") then
		local created = Instance.new("Frame")
		created.Name = "SubtitleBadge"
		created.AnchorPoint = Vector2.new(0.5, 1)
		created.Position = UDim2.fromScale(0.5, 0.98)
		created.Size = UDim2.fromScale(0.72, 0.16)
		created.BackgroundColor3 = Color3.fromRGB(34, 211, 238)
		created.BackgroundTransparency = 0.12
		created.BorderSizePixel = 0
		created.Parent = gui
		UITheme.applyCorner(created, 8)
		UITheme.applyStroke(created, Color3.fromRGB(255, 196, 64), 2.2, 0)
		badge = created
	end
	(badge :: Frame).Visible = true
end

local function findPortalBillboard(root: Instance): BillboardGui?
	local gui = root:FindFirstChild("PortalName", true)
	if gui ~= nil and gui:IsA("BillboardGui") then
		return gui
	end
	return nil
end

stylePortalIn = function(root: Instance)
	local gui = findPortalBillboard(root)
	if gui ~= nil then
		stylePortalBillboard(gui)
	end
end

local function removeAnimatedBorder(rig: SignBorderRig)
	for i = #animatedBorders, 1, -1 do
		if animatedBorders[i] == rig then
			table.remove(animatedBorders, i)
		end
	end
end

local function makeSurfaceSignboard(
	signName: string,
	titleKey: string,
	actionName: string
): (SurfaceGui, TextLabel, TextLabel, TextButton, SignBorderRig)
	local gui = Instance.new("SurfaceGui")
	gui.Name = signName .. "Gui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(480, 300)
	gui.MaxDistance = 200
	gui.LightInfluence = 0
	gui.Active = true
	gui.ResetOnSpawn = false
	gui.Enabled = false

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.BorderSizePixel = 0
	panel.Parent = gui
	local borderRig = buildSignBorderRig(panel)
	applySignBorderStyle(borderRig, 1)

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
	title.Size = UDim2.new(1, 0, 0, 52)
	title.BackgroundTransparency = 1
	title.Font = UITheme.resolveFont("display")
	title.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
	title.TextSize = 44
	title.TextScaled = true
	title.AutoLocalize = false
	title.Text = Localization.getText(titleKey)
	title.Parent = body

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 44
	titleConstraint.MinTextSize = 14
	titleConstraint.Parent = title

	UITheme.applyStroke(title, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)

	local levelLabel = Instance.new("TextLabel")
	levelLabel.Name = "LevelLabel"
	levelLabel.LayoutOrder = 2
	levelLabel.Size = UDim2.new(1, 0, 0, 46)
	levelLabel.BackgroundTransparency = 1
	levelLabel.Font = UITheme.resolveFont("display")
	levelLabel.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextMuted)
	levelLabel.TextSize = 38
	levelLabel.TextScaled = true
	levelLabel.AutoLocalize = false
	levelLabel.Text = ""
	levelLabel.Parent = body

	local levelConstraint = Instance.new("UITextSizeConstraint")
	levelConstraint.MaxTextSize = 38
	levelConstraint.MinTextSize = 12
	levelConstraint.Parent = levelLabel

	UITheme.applyStroke(levelLabel, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)

	local button = Instance.new("TextButton")
	button.Name = "UpgradeButton"
	button.LayoutOrder = 3
	button.Size = UDim2.new(1, 0, 0, 80)
	button.BorderSizePixel = 0
	button.Font = UITheme.resolveFont("display")
	button.TextSize = 36
	button.TextScaled = true
	button.AutoLocalize = false
	button.Text = ""
	button.Active = true
	button.Parent = body

	local buttonConstraint = Instance.new("UITextSizeConstraint")
	buttonConstraint.MaxTextSize = 36
	buttonConstraint.MinTextSize = 12
	buttonConstraint.Parent = button

	UITheme.applyCorner(button, UIThemeTokens.CORNERS.button)
	UITheme.applyStroke(button, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.outer, 0)
	ensureGloss(panel, UIThemeTokens.CORNERS.panel)
	body.ZIndex = 3
	styleSignboardCopy(title, levelLabel, if signName == "PenUpgrade" then "Gold" else "Exp")
	styleUpgradeButton(button)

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

	return gui, title, levelLabel, button, borderRig
end

local penGui, penTitleLabel, penLevelLabel, penButton, penBorderRig =
	makeSurfaceSignboard("PenUpgrade", LocalizationKeys.Sign_PenUpgrade_Title, "UpgradePen")
local dummyGui, dummyTitleLabel, dummyLevelLabel, dummyButton, dummyBorderRig =
	makeSurfaceSignboard("DummyUpgrade", LocalizationKeys.Sign_DummyUpgrade_Title, "UpgradeDummy")

penGui.Parent = playerGui
dummyGui.Parent = playerGui

-- Base (pre-multiplier) Training Dummy EXP per hit, keyed by dummy level.
local baseDummyExpPerHitByLevel: { [number]: number } = {}
do
	local ok, rows = pcall(function()
		return TableData.rows("FacilityUpgradeDataSheet")
	end)
	if ok and type(rows) == "table" then
		for _, row in rows do
			if type(row) == "table" and row.FacilityType == "Dummy" then
				local level = finite(tonumber(row.Level), 0)
				local expPerHit = finite(tonumber(row.DummyExpPerHit), 0)
				if level >= 1 and expPerHit > 0 then
					baseDummyExpPerHitByLevel[math.floor(level)] = expPerHit
				end
			end
		end
	end
end

-- Text-only overhead badge showing the dummy's base EXP/s above DummyUpgradeSign.
local function makeBaseExpBillboard(name: string): (BillboardGui, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = UDim2.fromScale(6.2, 1.35)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.05, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 200
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false

	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.fromScale(0.5, 0.5)
	-- Slight inset keeps the outer stroke inside the billboard bounds.
	badge.Size = UDim2.fromScale(0.96, 0.86)
	badge.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfacePanel)
	badge.BackgroundTransparency = 0.08
	badge.BorderSizePixel = 0
	badge.ZIndex = 1
	badge.Parent = gui
	UITheme.applyVerticalGradient(badge, UIThemeTokens.COLORS.SurfacePanelTop, nil, UIThemeTokens.COLORS.SurfaceInset)
	local corner = UITheme.applyCorner(badge, UIThemeTokens.CORNERS.inset)
	corner.CornerRadius = UDim.new(0.3, 0)
	UITheme.applyStroke(badge, UITheme.color(UIThemeTokens.COLORS.StrokeRim), UIThemeTokens.STROKES.outer, 0)

	local gloss = UITheme.applyGlossOverlay(badge, UIThemeTokens.CORNERS.inset, 0.86)
	gloss.AnchorPoint = Vector2.new(0.5, 0)
	gloss.Position = UDim2.fromScale(0.5, 0.06)
	gloss.Size = UDim2.fromScale(0.96, 0.42)
	local glossCorner = gloss:FindFirstChildOfClass("UICorner")
	if glossCorner ~= nil then
		glossCorner.CornerRadius = UDim.new(0.5, 0)
	end

	local label = Instance.new("TextLabel")
	label.Name = "BaseExpRate"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.9, 0.8)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = UITheme.resolveFont("display")
	label.Text = ""
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextStrokeTransparency = 1
	label.AutoLocalize = false
	label.ZIndex = 3
	label.Parent = badge
	UITheme.applyGradientText(label, "Exp", 3.0)

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MinTextSize = 12
	constraint.MaxTextSize = 40
	constraint.Parent = label

	gui.Parent = playerGui
	return gui, label
end

local function syncBaseExpBillboard(gui: BillboardGui, label: TextLabel, adornee: BasePart?, rawLevel: any)
	local level = math.floor(finite(rawLevel, 0))
	local tickSec = DummyAutoTrainRules.resolveMasteryTickSec(dummyAutoConfig)
	local baseRate = SignboardUiRules.computeBaseDummyExpPerSec(baseDummyExpPerHitByLevel[level], tickSec)
	if adornee == nil or baseRate <= 0 then
		gui.Enabled = false
		gui.Adornee = nil
		return
	end
	label.Text = Localization.getText(LocalizationKeys.Hud_HunterExpRate, nil, {
		amount = BigNumberRules.format(baseRate),
	})
	gui.Adornee = adornee
	gui.Enabled = true
end

local ownedBaseExpGui, ownedBaseExpLabel = makeBaseExpBillboard("DummyBaseExpBillboard")

type VisitorBoard = {
	penGui: SurfaceGui,
	penTitle: TextLabel,
	penLevel: TextLabel,
	penBorder: SignBorderRig,
	dummyGui: SurfaceGui,
	dummyTitle: TextLabel,
	dummyLevel: TextLabel,
	dummyBorder: SignBorderRig,
	baseExpGui: BillboardGui,
	baseExpLabel: TextLabel,
}

local visitorByPlot: { [Model]: VisitorBoard } = {}

local function makeVisitorSign(signName: string, titleKey: string): (SurfaceGui, TextLabel, TextLabel, SignBorderRig)
	local gui = Instance.new("SurfaceGui")
	gui.Name = signName .. "VisitorGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(480, 300)
	gui.MaxDistance = 200
	gui.LightInfluence = 0
	gui.Active = false
	gui.ResetOnSpawn = false
	gui.Enabled = false

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.BorderSizePixel = 0
	panel.Parent = gui
	local borderRig = buildSignBorderRig(panel)
	applySignBorderStyle(borderRig, 1)

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.fromScale(1, 1)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.ZIndex = 2
	body.Parent = panel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 28)
	padding.PaddingBottom = UDim.new(0, 28)
	padding.PaddingLeft = UDim.new(0, 24)
	padding.PaddingRight = UDim.new(0, 24)
	padding.Parent = body

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 16)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = body

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.LayoutOrder = 1
	title.Size = UDim2.new(1, 0, 0, 64)
	title.BackgroundTransparency = 1
	title.Font = UITheme.resolveFont("display")
	title.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
	title.TextSize = 44
	title.TextScaled = true
	title.AutoLocalize = false
	title.Text = Localization.getText(titleKey)
	title.Parent = body

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 44
	titleConstraint.MinTextSize = 16
	titleConstraint.Parent = title
	UITheme.applyStroke(title, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)

	local levelLabel = Instance.new("TextLabel")
	levelLabel.Name = "LevelLabel"
	levelLabel.LayoutOrder = 2
	levelLabel.Size = UDim2.new(1, 0, 0, 52)
	levelLabel.BackgroundTransparency = 1
	levelLabel.Font = UITheme.resolveFont("display")
	levelLabel.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextMuted)
	levelLabel.TextSize = 38
	levelLabel.TextScaled = true
	levelLabel.AutoLocalize = false
	levelLabel.Text = ""
	levelLabel.Parent = body

	local levelConstraint = Instance.new("UITextSizeConstraint")
	levelConstraint.MaxTextSize = 38
	levelConstraint.MinTextSize = 14
	levelConstraint.Parent = levelLabel
	UITheme.applyStroke(levelLabel, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)
	ensureGloss(panel, UIThemeTokens.CORNERS.panel)
	body.ZIndex = 3
	styleSignboardCopy(title, levelLabel, if signName == "PenUpgrade" then "Gold" else "Exp")

	return gui, title, levelLabel, borderRig
end

local function findDummyUpgradeAdornee(plot: Model): BasePart?
	local sign = plot:FindFirstChild("DummyUpgradeSign", true)
	if sign ~= nil and sign:IsA("BasePart") then
		return sign
	end
	for _, descendant in plot:GetDescendants() do
		if descendant.Name == "DummyUpgradeSign" and descendant:IsA("BasePart") then
			return descendant
		end
	end
	return nil
end

refreshVisitor = function(plot: Model)
	local board = visitorByPlot[plot]
	if board == nil then
		return
	end
	local ownerId = plot:GetAttribute("OwnerUserId")
	local show = typeof(ownerId) == "number" and ownerId ~= 0 and ownerId ~= player.UserId
	if not show then
		board.penGui.Enabled = false
		board.dummyGui.Enabled = false
		board.penGui.Adornee = nil
		board.dummyGui.Adornee = nil
		syncBaseExpBillboard(board.baseExpGui, board.baseExpLabel, nil, nil)
		return
	end
	local penLevel = math.floor(finite(plot:GetAttribute("PenLevel"), 1))
	local dummyLevel = math.floor(finite(plot:GetAttribute("DummyLevel"), 1))
	board.penTitle.Text = Localization.getText(LocalizationKeys.Sign_PenUpgrade_Title)
	board.dummyTitle.Text = Localization.getText(LocalizationKeys.Sign_DummyUpgrade_Title)
	styleSignboardCopy(board.penTitle, board.penLevel, "Gold")
	styleSignboardCopy(board.dummyTitle, board.dummyLevel, "Exp")
	board.penLevel.Text = Localization.getText(LocalizationKeys.Sign_OtherLevel, nil, {
		level = penLevel,
	})
	board.dummyLevel.Text = Localization.getText(LocalizationKeys.Sign_OtherLevel, nil, {
		level = dummyLevel,
	})
	applySignBorderStyle(board.penBorder, penLevel)
	applySignBorderStyle(board.dummyBorder, dummyLevel)
	local penSign = plot:FindFirstChild("PenUpgradeSign", true)
	local dummyAdornee = findDummyUpgradeAdornee(plot)
	if penSign ~= nil and penSign:IsA("BasePart") then
		board.penGui.Adornee = penSign
		board.penGui.Enabled = true
	else
		board.penGui.Enabled = false
		board.penGui.Adornee = nil
	end
	if dummyAdornee ~= nil then
		board.dummyGui.Adornee = dummyAdornee
		board.dummyGui.Enabled = true
	else
		board.dummyGui.Enabled = false
		board.dummyGui.Adornee = nil
	end
	syncBaseExpBillboard(board.baseExpGui, board.baseExpLabel, dummyAdornee, plot:GetAttribute("DummyLevel"))
end

local function refreshAllVisitors()
	for plot in visitorByPlot do
		refreshVisitor(plot)
	end
end

ensureVisitor = function(plot: Model)
	if visitorByPlot[plot] ~= nil then
		refreshVisitor(plot)
		return
	end
	local penVisitor, penTitle, penLevel, penBorder =
		makeVisitorSign("PenUpgrade", LocalizationKeys.Sign_PenUpgrade_Title)
	local dummyVisitor, dummyTitle, dummyLevel, dummyBorder =
		makeVisitorSign("DummyUpgrade", LocalizationKeys.Sign_DummyUpgrade_Title)
	penVisitor.Parent = playerGui
	dummyVisitor.Parent = playerGui
	local baseExpGui, baseExpLabel = makeBaseExpBillboard("DummyBaseExpBillboardVisitor")
	visitorByPlot[plot] = {
		penGui = penVisitor,
		penTitle = penTitle,
		penLevel = penLevel,
		penBorder = penBorder,
		dummyGui = dummyVisitor,
		dummyTitle = dummyTitle,
		dummyLevel = dummyLevel,
		dummyBorder = dummyBorder,
		baseExpGui = baseExpGui,
		baseExpLabel = baseExpLabel,
	}
	refreshVisitor(plot)
end

destroyVisitor = function(plot: Model)
	local board = visitorByPlot[plot]
	if board == nil then
		return
	end
	removeAnimatedBorder(board.penBorder)
	removeAnimatedBorder(board.dummyBorder)
	board.penGui:Destroy()
	board.dummyGui:Destroy()
	board.baseExpGui:Destroy()
	visitorByPlot[plot] = nil
end

local function syncOwnedBaseExp()
	if cleaned then
		return
	end
	local plot = ownedPlot
	local current = snapshot
	if plot == nil or current == nil then
		syncBaseExpBillboard(ownedBaseExpGui, ownedBaseExpLabel, nil, nil)
		return
	end
	syncBaseExpBillboard(ownedBaseExpGui, ownedBaseExpLabel, findDummyUpgradeAdornee(plot), current.dummyLevel)
end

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
	syncOwnedBaseExp()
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
		setUpgradeCostText(
			penButton,
			Localization.getText(LocalizationKeys.Common_GoldAmount, nil, {
				amount = BigNumberRules.format(penView.cost),
			})
		)
	else
		setUpgradeCostText(penButton, Localization.getText(LocalizationKeys.Hud_MaxLevel))
	end

	if dummyView.cost ~= nil then
		setUpgradeCostText(
			dummyButton,
			Localization.getText(LocalizationKeys.Common_GoldAmount, nil, {
				amount = BigNumberRules.format(dummyView.cost),
			})
		)
	else
		setUpgradeCostText(dummyButton, Localization.getText(LocalizationKeys.Hud_MaxLevel))
	end

	applyButtonVariant(penButton, penView.buttonVariant)
	applyButtonVariant(dummyButton, dummyView.buttonVariant)
	styleSignboardCopy(penTitleLabel, penLevelLabel, "Gold")
	styleSignboardCopy(dummyTitleLabel, dummyLevelLabel, "Exp")
	applySignBorderStyle(penBorderRig, penLevel)
	applySignBorderStyle(dummyBorderRig, dummyLevel)
	refreshAllVisitors()
end

attachSignboards = function()
	syncOwnedBaseExp()
	local plot = ownedPlot
	if plot == nil then
		penGui.Enabled = false
		dummyGui.Enabled = false
		penGui.Adornee = nil
		dummyGui.Adornee = nil
		return
	end

	local penSign = plot:FindFirstChild("PenUpgradeSign", true)
	local dummyAdornee = findDummyUpgradeAdornee(plot)

	if penSign ~= nil and penSign:IsA("BasePart") then
		penGui.Adornee = penSign
		penGui.Enabled = true
	else
		penGui.Enabled = false
		penGui.Adornee = nil
	end

	if dummyAdornee ~= nil then
		dummyGui.Adornee = dummyAdornee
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

local dummyExit: {
	canvas: ResponsiveCanvas.CanvasHandle?,
	button: PopButton.PopButtonHandle?,
	nextClickAt: number,
	stopResize: (() -> ())?,
	stopInput: (() -> ())?,
} =
	{
		canvas = nil,
		button = nil,
		nextClickAt = 0,
		stopResize = nil,
		stopInput = nil,
	}

local function layoutDummyExitButton()
	local canvas = dummyExit.canvas
	local handle = dummyExit.button
	if canvas == nil or handle == nil then
		return
	end
	local rect = ResponsiveUiRules.computeDummyExitButtonRect(canvas.getMetrics(), InputMode.get() == "Touch")
	handle.root.Position = UDim2.fromOffset(rect.x, rect.y)
	handle.root.Size = UDim2.fromOffset(rect.w, rect.h)
end

local function syncDummyExitButton(_dummyRoot: BasePart?)
	local handle = dummyExit.button
	if handle == nil then
		return
	end
	handle.root.Visible = autoState.isTraining == true and player:GetAttribute("FullSafeModalOpen") ~= true
end

local stopLocale = Localization.onChanged(function()
	updateSignboards()
	stylePortalIn(Workspace)
	local exitButton = dummyExit.button
	if exitButton ~= nil then
		exitButton:setText(Localization.getText(LocalizationKeys.Dummy_Auto_ExitBtn))
	end
end)

watchForPlot()
task.defer(attachSignboards)

-- Dummy Auto-Train Loop
type Popup = {
	part: Part,
	gui: BillboardGui,
	icon: ImageLabel,
	label: TextLabel,
	stroke: UIStroke,
	scale: UIScale,
	born: number,
	base: Vector3,
	driftX: number,
	driftZ: number,
	active: boolean,
}

local popups: { Popup } = {}
local visualExpTimer = 0
local visualPopupSeq = 0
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
	gui.Size = UDim2.fromScale(5.0, 1.45)
	gui.StudsOffset = Vector3.new(0, 0.35, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 65
	gui.Parent = part

	local container = Instance.new("Frame")
	container.Name = "Content"
	container.AnchorPoint = Vector2.new(0.5, 0.5)
	container.Position = UDim2.fromScale(0.5, 0.5)
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Parent = gui

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = container

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0.03, 0)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = container

	local icon = Instance.new("ImageLabel")
	icon.Name = "ExpIcon"
	icon.LayoutOrder = 1
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.Size = UDim2.fromScale(0.26, 0.84)
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Parent = container
	local applied = HudIconUtil.applyIcon(icon, HudIconUtil.Ids.Mastery)
	icon.Visible = applied

	local label = Instance.new("TextLabel")
	label.Name = "Amount"
	label.LayoutOrder = 2
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(if applied then 0.56 else 0.77, 0.80)
	label.Font = UITheme.resolveFont("display")
	label.Text = ""
	label.TextScaled = true
	label.TextXAlignment = if applied then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	label.TextColor3 = EXP_POPUP_COLOR
	label.TextStrokeTransparency = 1
	label.AutoLocalize = false
	label.Parent = container

	UITheme.applyGradientText(label, "Exp", 2.6)
	local strokeChild = label:FindFirstChild("ThemeStroke")
	local stroke = if strokeChild ~= nil and strokeChild:IsA("UIStroke")
		then strokeChild
		else UITheme.applyStroke(label, UITheme.color(UIThemeTokens.COLORS.StrokeDark), 2.6, 0)

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 29
	constraint.MinTextSize = 13
	constraint.Parent = label

	return {
		part = part,
		gui = gui,
		icon = icon,
		label = label,
		stroke = stroke,
		scale = scale,
		born = 0,
		base = Vector3.zero,
		driftX = 0,
		driftZ = 0,
		active = false,
	}
end

for _ = 1, 32 do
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

local function showMasteryPopup(position: Vector3, amount: number, driftX: number, driftZ: number)
	local settings = ClientSettingsStore.get()
	if not settings.showDamageText then
		return
	end
	if settings.reducedVfx and visualPopupSeq > 0 and visualPopupSeq % 2 ~= 0 then
		return
	end
	local popup = acquirePopup()
	popup.active = true
	popup.born = os.clock()
	popup.base = position
	popup.driftX = driftX
	popup.driftZ = driftZ
	popup.part.Position = position
	popup.label.Text = "+" .. formatRate(math.max(0, amount))
	popup.label.TextTransparency = 0
	popup.stroke.Transparency = 0
	popup.icon.ImageTransparency = 0
	popup.scale.Scale = 0.55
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
				local rise = 1.9 * (1 - (1 - alpha) * (1 - alpha))
				popup.part.Position = popup.base + Vector3.new(popup.driftX * alpha, rise, popup.driftZ * alpha)
				-- Snappy pop-in scale (0.55 -> 1.18 -> 1.0) matching treadmill stat popups.
				local s: number
				if alpha < 0.14 then
					s = 0.55 + (1.18 - 0.55) * (alpha / 0.14)
				elseif alpha < 0.30 then
					s = 1.18 - (1.18 - 1.0) * ((alpha - 0.14) / 0.16)
				else
					s = 1.0 - 0.12 * ((alpha - 0.30) / 0.70)
				end
				popup.scale.Scale = s
				local fade = math.clamp((alpha - 0.55) / 0.45, 0, 1)
				popup.label.TextTransparency = fade
				popup.stroke.Transparency = fade
				popup.icon.ImageTransparency = fade
			end
		end
	end
end

local function isCarryingCage(): boolean
	return player:GetAttribute("CarryingCage") == true
end

local function setTrainingRing(active: boolean)
	local plot = ownedPlot
	if plot == nil then
		return
	end
	local ring = plot:FindFirstChild("DummyAutoRing")
	if ring == nil or not ring:IsA("BasePart") then
		return
	end
	if active then
		ring.Color = RING_ACTIVE_COLOR
		ring.Transparency = RING_ACTIVE_TRANSPARENCY
	else
		ring.Color = RING_IDLE_COLOR
		ring.Transparency = RING_IDLE_TRANSPARENCY
	end
end

local function lockTrainingMovement(humanoid: Humanoid)
	if savedWalkSpeed == nil then
		local current = humanoid.WalkSpeed
		savedWalkSpeed = if current > 0 then current else EquipmentAffixRules.BASE_WALK_SPEED
	end
	humanoid.WalkSpeed = 0
	humanoid.AutoRotate = false
end

local function restoreTrainingMovement(humanoid: Humanoid?)
	if savedWalkSpeed == nil then
		return
	end
	local speed = savedWalkSpeed
	savedWalkSpeed = nil
	if humanoid ~= nil then
		humanoid.WalkSpeed = speed
		humanoid.AutoRotate = true
	end
end

local cameraFocusedOnDummy = false

local function focusCameraOnDummy(dummy: Model)
	local dummyRoot = dummy.PrimaryPart or dummy:FindFirstChild("HumanoidRootPart")
	if dummyRoot == nil or not dummyRoot:IsA("BasePart") then
		return
	end
	local camera = Workspace.CurrentCamera
	if camera == nil or camera.CameraSubject == dummyRoot then
		return
	end
	camera.CameraType = Enum.CameraType.Custom
	camera.CameraSubject = dummyRoot
	cameraFocusedOnDummy = true
end

local function restoreCameraToPlayer()
	if not cameraFocusedOnDummy then
		return
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		cameraFocusedOnDummy = false
		return
	end
	local character = player.Character
	local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid ~= nil and humanoid.Health > 0 then
		camera.CameraSubject = humanoid
		cameraFocusedOnDummy = false
	end
end

local function stopAutoTrain()
	if autoState.isTraining then
		autoState = DummyAutoTrainRules.createState()
		player:SetAttribute("DummyAutoTraining", false)
	end
	visualExpTimer = 0
	reportDummyAutoTrain(false)
	local character = player.Character
	local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
	restoreCameraToPlayer()
	restoreTrainingMovement(humanoid)
	setTrainingRing(false)
	syncDummyExitButton(nil)
end

local function findOwnedDummy(): Model?
	local plot = ownedPlot
	if plot == nil then
		return nil
	end
	local dummy = plot:FindFirstChild("TrainingDummy", true)
	if dummy ~= nil and dummy:IsA("Model") then
		return dummy
	end
	return nil
end

local function resolveDummyAnimTarget(dummy: Model): Model
	local prefabVisual = dummy:FindFirstChild("DummyPrefabVisual")
	if prefabVisual ~= nil and prefabVisual:IsA("Model") then
		return prefabVisual
	end
	return dummy
end

type DummyMotorEntry = {
	motor: Motor6D,
	baseC0: CFrame,
}

type DummyMotorCache = {
	motors: { [string]: DummyMotorEntry },
	matched: number,
	basePivot: CFrame,
	pivoted: boolean,
	-- Stationary base of an unrigged prefab; held at postBase while the body spins.
	post: BasePart?,
	postBase: CFrame,
	-- Where the last PivotTo left Post, so the next pivot stays consistent even if Post is PrimaryPart.
	postPivoted: CFrame,
}

local dummyMotorCache: DummyMotorCache? = nil
local dummyMotorTarget: Model? = nil

local function isDummySpinJoint(name: string): boolean
	return name == "Root" or name == "Waist" or name == "Neck" or name == "LeftShoulder" or name == "RightShoulder"
end

local function eulerForJoint(
	pose: DummyReactionRules.DummyPoseSample,
	jointName: string
): DummyReactionRules.JointEulerDeg
	if jointName == "Root" then
		return pose.lowerTorso
	elseif jointName == "Waist" then
		return pose.upperTorso
	elseif jointName == "Neck" then
		return pose.head
	elseif jointName == "LeftShoulder" then
		return pose.leftUpperArm
	end
	return pose.rightUpperArm
end

local function pivotDummyBody(cache: DummyMotorCache, animTarget: Model, target: CFrame)
	local post = cache.post
	if post == nil then
		local found = animTarget:FindFirstChild("Post", true)
		if found ~= nil and found:IsA("BasePart") then
			post = found
			cache.post = found
			cache.postBase = found.CFrame
			cache.postPivoted = found.CFrame
		end
	end
	if post == nil or post.Parent == nil then
		animTarget:PivotTo(target)
		return
	end
	post.CFrame = cache.postPivoted
	animTarget:PivotTo(target)
	cache.postPivoted = post.CFrame
	post.CFrame = cache.postBase
end

local function releaseDummyMotorPose(cache: DummyMotorCache, animTarget: Model)
	for _, entry in cache.motors do
		if entry.motor.Parent ~= nil then
			entry.motor.C0 = entry.baseC0
		end
	end
	if cache.pivoted and animTarget.Parent ~= nil then
		pivotDummyBody(cache, animTarget, cache.basePivot)
		cache.pivoted = false
	end
end

local function restoreDummyMotors()
	local cache = dummyMotorCache
	local target = dummyMotorTarget
	dummyMotorCache = nil
	dummyMotorTarget = nil
	if cache ~= nil and target ~= nil then
		releaseDummyMotorPose(cache, target)
	end
end

local function ensureDummyMotors(animTarget: Model): DummyMotorCache
	local existing = dummyMotorCache
	if existing ~= nil and dummyMotorTarget == animTarget then
		return existing
	end
	restoreDummyMotors()
	local motors: { [string]: DummyMotorEntry } = {}
	local matched = 0
	for _, desc in animTarget:GetDescendants() do
		if desc:IsA("Motor6D") and isDummySpinJoint(desc.Name) and motors[desc.Name] == nil then
			motors[desc.Name] = {
				motor = desc,
				baseC0 = desc.C0,
			}
			matched += 1
		end
	end
	local created: DummyMotorCache = {
		motors = motors,
		matched = matched,
		basePivot = animTarget:GetPivot(),
		pivoted = false,
		post = nil,
		postBase = CFrame.identity,
		postPivoted = CFrame.identity,
	}
	dummyMotorCache = created
	dummyMotorTarget = animTarget
	return created
end

local function applyDummyPose(dummy: Model, pose: DummyReactionRules.DummyPoseSample)
	local animTarget = resolveDummyAnimTarget(dummy)
	if animTarget.Parent == nil then
		restoreDummyMotors()
		return
	end
	if animTarget:GetAttribute("UpgradeAnimating") == true then
		if dummyMotorTarget == animTarget then
			dummyMotorCache = nil
			dummyMotorTarget = nil
		end
		return
	end
	local cache = ensureDummyMotors(animTarget)
	if reactionUsesClip then
		releaseDummyMotorPose(cache, animTarget)
		return
	end
	if cache.matched == 0 and animTarget.Name == "DummyPrefabVisual" then
		pivotDummyBody(cache, animTarget, cache.basePivot * CFrame.Angles(0, math.rad(pose.upperTorso.yaw), 0))
		cache.pivoted = true
		return
	end
	for name, entry in cache.motors do
		if entry.motor.Parent ~= nil then
			local euler = eulerForJoint(pose, name)
			entry.motor.C0 = entry.baseC0
				* CFrame.Angles(math.rad(euler.pitch), math.rad(euler.yaw), math.rad(euler.roll))
		end
	end
end

local function readReactSerial(): number
	local serial = player:GetAttribute("DummyHitReactSerial")
	if type(serial) == "number" and serial == serial and serial > -math.huge and serial < math.huge then
		return serial
	end
	return reactionSerialSeen
end

local function stepDummyReaction(dt: number)
	local serial = readReactSerial()
	local dummy = findOwnedDummy()
	local animTarget = if dummy ~= nil then resolveDummyAnimTarget(dummy) else nil
	if animTarget ~= reactionVisual then
		reactionUsesClip = false
		reactionVisual = animTarget
	end
	if serial > reactionSerialSeen then
		local count = math.min(math.floor(serial - reactionSerialSeen), 3)
		reactionSerialSeen = serial
		if count < 1 then
			count = 1
		end
		for _ = 1, count do
			reactionState = DummyReactionRules.triggerHit(reactionState)
		end
		reactionUsesClip = false
		local stage = reactionState.activeStage
		if animTarget ~= nil and stage ~= nil then
			reactionUsesClip = AnimationDriver.playClip(animTarget, string.format("Dummy_HitSpin_%02d", stage), {
				looped = false,
				fadeTime = 0.05,
				restart = true,
				priority = Enum.AnimationPriority.Action,
			})
		end
	end
	local pose: DummyReactionRules.DummyPoseSample
	reactionState, pose = DummyReactionRules.step(reactionState, dt)
	if dummy == nil or animTarget == nil or animTarget.Parent == nil then
		restoreDummyMotors()
		return
	end
	if reactionUsesClip then
		applyDummyPose(dummy, pose)
		if reactionState.activeStage == nil then
			AnimationDriver.stop(animTarget, 0.05)
			reactionUsesClip = false
			applyDummyPose(dummy, pose)
		end
		return
	end
	applyDummyPose(dummy, pose)
end

track(player:GetAttributeChangedSignal("CarryingCage"):Connect(function()
	if isCarryingCage() then
		stopAutoTrain()
	end
end))

track(player:GetAttributeChangedSignal("FullSafeModalOpen"):Connect(function()
	local rootPart: BasePart? = nil
	local plot = ownedPlot
	if plot ~= nil then
		local dummy = plot:FindFirstChild("TrainingDummy", true)
		local part = if dummy ~= nil then (dummy.PrimaryPart or dummy:FindFirstChild("Body")) else nil
		if part ~= nil and part:IsA("BasePart") then
			rootPart = part
		end
	end
	syncDummyExitButton(rootPart)
end))

local function triggerExit()
	if isCarryingCage() or not autoState.isTraining then
		syncDummyExitButton(nil)
		return
	end
	local plot = ownedPlot
	if plot == nil then
		syncDummyExitButton(nil)
		return
	end
	local dummy = plot:FindFirstChild("TrainingDummy", true)
	if dummy == nil then
		syncDummyExitButton(nil)
		return
	end
	local dummyRoot = dummy.PrimaryPart or dummy:FindFirstChild("Body")
	if dummyRoot == nil or not dummyRoot:IsA("BasePart") then
		syncDummyExitButton(nil)
		return
	end
	local dummyPos = { x = dummyRoot.Position.X, y = dummyRoot.Position.Y, z = dummyRoot.Position.Z }
	local plotPivot = plot:GetPivot()
	local dummyFacing = { x = plotPivot.LookVector.X, z = plotPivot.LookVector.Z }

	local exitResult = DummyAutoTrainRules.exitByJump(autoState, dummyPos, dummyFacing, os.clock(), dummyAutoConfig)
	if not exitResult.exited or exitResult.exitPosition == nil then
		syncDummyExitButton(dummyRoot)
		return
	end

	autoState = exitResult.state
	reportDummyAutoTrain(false)
	player:SetAttribute("DummyAutoTraining", false)
	setTrainingRing(false)
	restoreCameraToPlayer()
	syncDummyExitButton(dummyRoot)

	local character = player.Character
	local exitHumanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
	restoreTrainingMovement(exitHumanoid)
	if exitHumanoid ~= nil then
		exitHumanoid:Move(Vector3.zero)
	end
	if character == nil then
		return
	end
	local charRoot = character:FindFirstChild("HumanoidRootPart")
	if charRoot == nil or not charRoot:IsA("BasePart") then
		return
	end
	local pos = exitResult.exitPosition
	local depthAttr = plot:GetAttribute("PlotDepth")
	local depth = 0
	if type(depthAttr) == "number" and depthAttr == depthAttr and depthAttr > -math.huge and depthAttr < math.huge then
		depth = depthAttr
	end
	local gate = plotPivot.Position + plotPivot.LookVector * (depth * 0.5)
	local origin = Vector3.new(pos.x, charRoot.Position.Y, pos.z)
	local look = Vector3.new(gate.X, origin.Y, gate.Z)
	if (look - origin).Magnitude < 1e-3 then
		charRoot.CFrame = CFrame.new(origin)
	else
		charRoot.CFrame = CFrame.lookAt(origin, look)
	end
	charRoot.AssemblyLinearVelocity = Vector3.new(0, charRoot.AssemblyLinearVelocity.Y, 0)
	actionEvent:FireServer("ExitDummyTrain")
end

local function mountDummyExitGui()
	if dummyExit.canvas ~= nil then
		return
	end
	local exitCanvas = ResponsiveCanvas.create(playerGui, "DummyAutoExitHud", {
		displayOrder = 25,
		resetOnSpawn = false,
		replaceExisting = true,
	})
	local handle = PopButton.create({
		name = "DummyAutoExitButton",
		parent = exitCanvas.root,
		size = UDim2.fromOffset(236, 68),
		position = UDim2.fromOffset(0, 0),
		variant = "Danger",
		text = Localization.getText(LocalizationKeys.Dummy_Auto_ExitBtn),
		maxTextSize = 32,
		minTextSize = 14,
		onActivated = function()
			local now = os.clock()
			if now < dummyExit.nextClickAt then
				return
			end
			dummyExit.nextClickAt = now + 0.2
			if autoState.isTraining then
				SoundManager.playCue("UiClick")
				triggerExit()
			end
		end,
	})
	handle.root.Visible = false
	dummyExit.canvas = exitCanvas
	dummyExit.button = handle
	dummyExit.stopResize = exitCanvas.onResized(function()
		layoutDummyExitButton()
	end)
	dummyExit.stopInput = InputMode.onChanged(function()
		layoutDummyExitButton()
	end)
	layoutDummyExitButton()
end

mountDummyExitGui()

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

track(player:GetAttributeChangedSignal("DummyAutoExitRequestSerial"):Connect(function()
	if autoState.isTraining then
		triggerExit()
	end
end))

track(player.CharacterAdded:Connect(function()
	task.defer(restoreCameraToPlayer)
end))

track(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	if autoState.isTraining then
		local focused = findOwnedDummy()
		if focused ~= nil then
			focusCameraOnDummy(focused)
		end
	else
		restoreCameraToPlayer()
	end
end))

track(RunService.Heartbeat:Connect(function(dt: number)
	if isCarryingCage() then
		stopAutoTrain()
		syncDummyExitButton(nil)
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
		stopAutoTrain()
		syncDummyExitButton(nil)
		updatePopups(os.clock())
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local charRoot = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or charRoot == nil or not charRoot:IsA("BasePart") then
		stopAutoTrain()
		syncDummyExitButton(nil)
		updatePopups(os.clock())
		return
	end

	local plot = ownedPlot
	if plot == nil then
		stopAutoTrain()
		syncDummyExitButton(nil)
		updatePopups(os.clock())
		return
	end

	local dummy = plot:FindFirstChild("TrainingDummy", true)
	if dummy == nil then
		stopAutoTrain()
		syncDummyExitButton(nil)
		updatePopups(os.clock())
		return
	end

	local dummyRoot = dummy.PrimaryPart or dummy:FindFirstChild("Body")
	if dummyRoot == nil or not dummyRoot:IsA("BasePart") then
		stopAutoTrain()
		syncDummyExitButton(nil)
		updatePopups(os.clock())
		return
	end

	local playerPos = { x = charRoot.Position.X, y = charRoot.Position.Y, z = charRoot.Position.Z }
	local dummyPos = { x = dummyRoot.Position.X, y = dummyRoot.Position.Y, z = dummyRoot.Position.Z }

	local result = DummyAutoTrainRules.step(autoState, playerPos, dummyPos, dt, os.clock(), dummyAutoConfig)
	autoState = result.state
	reportDummyAutoTrain(autoState.isTraining)

	player:SetAttribute("DummyAutoTraining", autoState.isTraining)
	setTrainingRing(autoState.isTraining)

	if autoState.isTraining then
		lockTrainingMovement(humanoid)
		if dummy:IsA("Model") then
			focusCameraOnDummy(dummy)
		end
		local orbitRadius = DummyAutoTrainRules.resolveOrbitRadius(dummyAutoConfig)
		local orbit = DummyAutoTrainRules.computeOrbitPosition(dummyPos, autoState.orbitAngleRad, orbitRadius)
		local stand = Vector3.new(orbit.x, charRoot.Position.Y, orbit.z)
		local focus = Vector3.new(dummyPos.x, stand.Y, dummyPos.z)
		if (focus - stand).Magnitude > 0.05 then
			charRoot.CFrame = CFrame.lookAt(stand, focus)
		else
			charRoot.CFrame = CFrame.new(stand)
		end
		charRoot.AssemblyLinearVelocity = Vector3.new(0, charRoot.AssemblyLinearVelocity.Y, 0)

		local current = snapshot
		local weaponType = if current ~= nil and type(current.activeWeaponType) == "string"
			then current.activeWeaponType
			else "Greatsword"
		local tickSec = DummyAutoTrainRules.resolveMasteryTickSec(dummyAutoConfig)
		local attrRate = finite(player:GetAttribute("HunterExpRate"), 0)
		local expPerSec: number
		if attrRate > 0 then
			expPerSec = attrRate
		elseif current ~= nil and type(current.dummyExpPerHit) == "number" and tickSec > 0 then
			expPerSec = finite(current.dummyExpPerHit, 0) / tickSec
		else
			expPerSec = 0
		end

		for _ = 1, result.hitCount do
			actionEvent:FireServer("HitDummy", { weaponType = weaponType, autoTrain = true })
		end

		-- Client 1/10s visual sub-tick: spawn random popups around the character & pulse bottom-left EXP HUD.
		local subTickSec = CurrencyFeedbackRules.DUMMY_VISUAL_TICK_SEC
		local maxSubTicks = CurrencyFeedbackRules.DUMMY_SUB_TICK_COUNT
		visualExpTimer += dt
		local subTicks = 0
		while visualExpTimer >= subTickSec and subTicks < maxSubTicks do
			visualExpTimer -= subTickSec
			subTicks += 1
			local subExp = CurrencyFeedbackRules.computeDummySubTickExp(expPerSec, maxSubTicks)
			if subExp > 0 then
				visualPopupSeq += 1
				local offset = CurrencyFeedbackRules.computeFloatingPopupOffset(visualPopupSeq, math.random)
				local spawnPos = charRoot.Position + Vector3.new(offset.x, offset.y, offset.z)
				showMasteryPopup(spawnPos, subExp, offset.x * 0.18, offset.z * 0.18)
				player:SetAttribute("DummyExpVisualTickAmount", subExp)
				player:SetAttribute("DummyExpVisualTickSerial", visualPopupSeq)
			end
		end
	else
		visualExpTimer = 0
		restoreTrainingMovement(humanoid)
		restoreCameraToPlayer()
	end

	syncDummyExitButton(dummyRoot)
	updatePopups(os.clock())
end))

do
	local serial = player:GetAttribute("DummyHitReactSerial")
	if type(serial) == "number" and serial == serial and serial > -math.huge and serial < math.huge then
		reactionSerialSeen = serial
	end
end

track(RunService.RenderStepped:Connect(function(dt: number)
	if dt ~= dt or dt < 0 then
		dt = 0
	elseif dt > 0.25 then
		dt = 0.25
	end
	stepDummyReaction(dt)
	for _, rig in animatedBorders do
		if rig.shimmerSpeed > 0 and rig.outerGradient.Enabled then
			rig.outerGradient.Rotation = (rig.outerGradient.Rotation + rig.shimmerSpeed * dt) % 360
		end
	end
end))

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	stopLocale()
	stopAutoTrain()
	reportDummyAutoTrain(false)
	restoreDummyMotors()
	ContextActionService:UnbindAction("WildHunterDummyAutoExit")
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	local stopResize = dummyExit.stopResize
	local stopInput = dummyExit.stopInput
	dummyExit.stopResize = nil
	dummyExit.stopInput = nil
	if stopResize ~= nil then
		stopResize()
	end
	if stopInput ~= nil then
		stopInput()
	end
	local exitButton = dummyExit.button
	local exitCanvas = dummyExit.canvas
	dummyExit.button = nil
	dummyExit.canvas = nil
	if exitButton ~= nil then
		exitButton:destroy()
	end
	if exitCanvas ~= nil then
		exitCanvas.destroy()
	end
	penGui:Destroy()
	dummyGui:Destroy()
	ownedBaseExpGui:Destroy()
	for plot in visitorByPlot do
		destroyVisitor(plot)
	end
	if fxFolder.Parent ~= nil then
		fxFolder:Destroy()
	end
	player:SetAttribute("DummyAutoTraining", false)
end

script.Destroying:Connect(cleanup)
attachSignboards()
