--!strict
-- Studio-only F7 developer cheat panel (scrollable list: description, 2 parameter inputs, Run button).
-- All player-facing strings come from LocalizationKeys. Visuals use Style 1 UITheme on ResponsiveCanvas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

if not RunService:IsStudio() then
	return
end

local player = Players.LocalPlayer
if player == nil then
	return
end

local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local CheatRules = require(ReplicatedStorage.Shared.Rules.CheatRules)
local UITheme = require(script.Parent.UI.UITheme)
local ModalShell = require(script.Parent.UI.Components.ModalShell)
local PopButton = require(script.Parent.UI.Components.PopButton)
local SoundManager = require(script.Parent.Systems.SoundManager)

local CARD_HEIGHT = 152
local ROW_GAP = 10

local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
if remotes == nil then
	return
end
local actionRemote = remotes:WaitForChild(RemoteNames.CheatAction, 30) :: RemoteEvent?
local resultRemote = remotes:WaitForChild(RemoteNames.CheatResult, 30) :: RemoteEvent?
if actionRemote == nil or resultRemote == nil then
	return
end

local canvas = ResponsiveCanvas.create(playerGui, "WildHunterCheatHud", {
	displayOrder = 45,
	resetOnSpawn = false,
	replaceExisting = true,
})
local root = canvas.root

local textPrimary = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
local textMuted = UITheme.color(UIThemeTokens.COLORS.TextMuted)
local strokeColor = UITheme.color(UIThemeTokens.COLORS.StrokeDark)
local cardColor = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
local insetColor = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
local emeraldColor = UITheme.color(UIThemeTokens.COLORS.SemanticSuccess)
local crimsonColor = UITheme.color(UIThemeTokens.COLORS.SemanticDanger)

local cleaned = false
local connections: { RBXScriptConnection } = {}
local liveButtons: { PopButton.PopButtonHandle } = {}

local function tr(key: string, args: Localization.TextArgs?): string
	return Localization.getText(key, nil, args)
end

local modal = ModalShell.create({
	name = "CheatModal",
	parent = root,
	width = 960,
	height = 860,
	title = tr(LocalizationKeys.Cheat_Panel_Title),
	badgeText = "F7",
	onClose = function()
		SoundManager.playCue("UiClose")
	end,
})

local hintLabel = Instance.new("TextLabel")
hintLabel.Name = "Hint"
hintLabel.BackgroundTransparency = 1
hintLabel.Position = UDim2.fromOffset(4, 0)
hintLabel.Size = UDim2.new(0.45, -8, 0, 28)
hintLabel.Font = Enum.Font.GothamBold
hintLabel.TextXAlignment = Enum.TextXAlignment.Left
hintLabel.TextYAlignment = Enum.TextYAlignment.Center
hintLabel.TextColor3 = textMuted
hintLabel.Text = ""
hintLabel.AutoLocalize = false
hintLabel.ZIndex = 3
ResponsiveCanvas.fitText(hintLabel, 18, 14)
UITheme.applyStroke(hintLabel, strokeColor, UIThemeTokens.STROKES.text, 0)
hintLabel.Parent = modal.content

local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "Status"
statusLabel.BackgroundTransparency = 1
statusLabel.Position = UDim2.new(0.45, 4, 0, 0)
statusLabel.Size = UDim2.new(0.55, -8, 0, 28)
statusLabel.Font = Enum.Font.GothamBold
statusLabel.TextXAlignment = Enum.TextXAlignment.Right
statusLabel.TextYAlignment = Enum.TextYAlignment.Center
statusLabel.TextColor3 = emeraldColor
statusLabel.Text = ""
statusLabel.AutoLocalize = false
statusLabel.ZIndex = 3
ResponsiveCanvas.fitText(statusLabel, 18, 14)
UITheme.applyStroke(statusLabel, strokeColor, UIThemeTokens.STROKES.text, 0)
statusLabel.Parent = modal.content

local scroll = Instance.new("ScrollingFrame")
scroll.Name = "CheatList"
scroll.BackgroundColor3 = insetColor
scroll.BorderSizePixel = 0
scroll.Position = UDim2.fromOffset(0, 34)
scroll.Size = UDim2.new(1, 0, 1, -34)
scroll.CanvasSize = UDim2.new()
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.ScrollBarThickness = 8
scroll.ScrollingDirection = Enum.ScrollingDirection.Y
scroll.ZIndex = 3
UITheme.applyCorner(scroll, UIThemeTokens.CORNERS.inset)
scroll.Parent = modal.content

local listLayout = Instance.new("UIListLayout")
listLayout.FillDirection = Enum.FillDirection.Vertical
listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Padding = UDim.new(0, ROW_GAP)
listLayout.Parent = scroll

local listPadding = Instance.new("UIPadding")
listPadding.PaddingTop = UDim.new(0, 10)
listPadding.PaddingBottom = UDim.new(0, 10)
listPadding.PaddingLeft = UDim.new(0, 10)
listPadding.PaddingRight = UDim.new(0, 14)
listPadding.Parent = scroll

type CardBinding = {
	def: CheatRules.CheatDef,
	titleLabel: TextLabel,
	descLabel: TextLabel,
	p1Label: TextLabel,
	p2Label: TextLabel,
	runBtn: PopButton.PopButtonHandle,
}

local cards: { CardBinding } = {}

local function makeField(
	parent: Frame,
	name: string,
	xOffset: number,
	width: number,
	defaultValue: string
): (TextLabel, TextBox)
	local label = Instance.new("TextLabel")
	label.Name = name .. "Label"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(xOffset, 72)
	label.Size = UDim2.fromOffset(width, 22)
	label.Font = Enum.Font.GothamBold
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = textMuted
	label.Text = ""
	label.AutoLocalize = false
	label.ZIndex = 4
	ResponsiveCanvas.fitText(label, 15, 12)
	UITheme.applyStroke(label, strokeColor, UIThemeTokens.STROKES.text, 0)
	label.Parent = parent

	local box = Instance.new("TextBox")
	box.Name = name .. "Input"
	box.Position = UDim2.fromOffset(xOffset, 96)
	box.Size = UDim2.fromOffset(width, 40)
	box.BackgroundColor3 = insetColor
	box.BorderSizePixel = 0
	box.ClearTextOnFocus = false
	box.Font = Enum.Font.GothamBold
	box.TextSize = 18
	box.TextColor3 = textPrimary
	box.PlaceholderColor3 = textMuted
	box.Text = defaultValue
	box.ZIndex = 4
	UITheme.applyCorner(box, UIThemeTokens.CORNERS.inset)
	UITheme.applyStroke(box, strokeColor, UIThemeTokens.STROKES.outer, 0)
	box.Parent = parent

	return label, box
end

for order, def in CheatRules.catalog() do
	local card = Instance.new("Frame")
	card.Name = "Cheat_" .. def.id
	card.BackgroundColor3 = cardColor
	card.BorderSizePixel = 0
	card.Size = UDim2.new(1, 0, 0, CARD_HEIGHT)
	card.LayoutOrder = order
	card.Active = false
	card.ZIndex = 3
	UITheme.applyCorner(card, UIThemeTokens.CORNERS.card)
	UITheme.applyStroke(card, strokeColor, UIThemeTokens.STROKES.outer, 0)
	card.Parent = scroll

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromOffset(14, 8)
	titleLabel.Size = UDim2.new(1, -28, 0, 26)
	titleLabel.Font = Enum.Font.GothamBlack
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextYAlignment = Enum.TextYAlignment.Center
	titleLabel.TextColor3 = textPrimary
	titleLabel.Text = ""
	titleLabel.AutoLocalize = false
	titleLabel.ZIndex = 4
	ResponsiveCanvas.fitText(titleLabel, 22, 16)
	UITheme.applyStroke(titleLabel, strokeColor, UIThemeTokens.STROKES.text, 0)
	titleLabel.Parent = card

	local descLabel = Instance.new("TextLabel")
	descLabel.Name = "Desc"
	descLabel.BackgroundTransparency = 1
	descLabel.Position = UDim2.fromOffset(14, 34)
	descLabel.Size = UDim2.new(1, -28, 0, 34)
	descLabel.Font = Enum.Font.Gotham
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.TextYAlignment = Enum.TextYAlignment.Top
	descLabel.TextColor3 = textMuted
	descLabel.TextWrapped = true
	descLabel.Text = ""
	descLabel.AutoLocalize = false
	descLabel.ZIndex = 4
	ResponsiveCanvas.fitText(descLabel, 15, 12)
	descLabel.Parent = card

	local p1Label, p1Box = makeField(card, "Param1", 14, 340, def.param1Default)
	local p2Label, p2Box = makeField(card, "Param2", 368, 340, def.param2Default)

	local runBtn = PopButton.create({
		name = "Run",
		parent = card,
		anchorPoint = Vector2.new(1, 0),
		position = UDim2.new(1, -14, 0, 92),
		size = UDim2.fromOffset(144, 46),
		variant = "Action",
		text = "",
		maxTextSize = 22,
		minTextSize = 16,
		onActivated = function()
			SoundManager.playCue("UiClick")
			actionRemote:FireServer(def.id, p1Box.Text, p2Box.Text)
		end,
	})
	runBtn.button.AutoLocalize = false
	runBtn.root.ZIndex = 4
	table.insert(liveButtons, runBtn)

	table.insert(cards, {
		def = def,
		titleLabel = titleLabel,
		descLabel = descLabel,
		p1Label = p1Label,
		p2Label = p2Label,
		runBtn = runBtn,
	})
end

local RESULT_KEYS: { [string]: string } = {
	ResetDone = LocalizationKeys.Cheat_Result_ResetDone,
	ZeroState = LocalizationKeys.Cheat_Result_ZeroState,
	GoldSet = LocalizationKeys.Cheat_Result_GoldSet,
	CageGranted = LocalizationKeys.Cheat_Result_CageGranted,
	UnknownDungeon = LocalizationKeys.Cheat_Result_UnknownDungeon,
	NoCageDrop = LocalizationKeys.Cheat_Result_NoCageDrop,
	AlreadyCarrying = LocalizationKeys.Cheat_Result_AlreadyCarrying,
	HunterLevelSet = LocalizationKeys.Cheat_Result_HunterLevelSet,
	UnknownLevel = LocalizationKeys.Cheat_Result_UnknownLevel,
	DamageMultSet = LocalizationKeys.Cheat_Result_DamageMultSet,
	DebugTelegraphSet = LocalizationKeys.Cheat_Result_DebugTelegraphSet,
	GymComedyTriggered = LocalizationKeys.Cheat_Result_GymComedyTriggered,
	NotInBossFight = LocalizationKeys.Cheat_Result_NotInBossFight,
	NoPlacement = LocalizationKeys.Cheat_Result_NoPlacement,
	BossDead = LocalizationKeys.Cheat_Result_BossDead,
	InvalidParam = LocalizationKeys.Cheat_Result_InvalidParam,
	NotAllowed = LocalizationKeys.Cheat_Result_NotAllowed,
	Failed = LocalizationKeys.Cheat_Result_Failed,
	Busy = LocalizationKeys.Cheat_Result_Busy,
}

local function refreshText()
	if cleaned then
		return
	end
	modal:setTitle(tr(LocalizationKeys.Cheat_Panel_Title))
	hintLabel.Text = tr(LocalizationKeys.Cheat_Panel_Hint)
	local runText = tr(LocalizationKeys.Cheat_Run_Btn)
	for _, card in cards do
		card.titleLabel.Text = tr(card.def.nameKey)
		card.descLabel.Text = tr(card.def.descKey)
		card.p1Label.Text = tr(card.def.param1LabelKey)
		card.p2Label.Text = tr(card.def.param2LabelKey)
		card.runBtn:setText(runText)
	end
end

table.insert(
	connections,
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if cleaned or UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		if input.KeyCode == Enum.KeyCode.F7 then
			if modal:isOpen() then
				modal:close()
			else
				modal:open()
				SoundManager.playCue("UiOpen")
			end
		end
	end)
)

table.insert(
	connections,
	resultRemote.OnClientEvent:Connect(function(payload: unknown)
		if cleaned or type(payload) ~= "table" then
			return
		end
		local data = payload :: { [string]: any }
		local code = if type(data.code) == "string" then data.code else "Failed"
		local key = RESULT_KEYS[code] or LocalizationKeys.Cheat_Result_Failed
		local args: Localization.TextArgs? = nil
		if code == "ZeroState" then
			args = {
				deal = if type(data.deal) == "number" then data.deal else 0,
				take = if type(data.take) == "number" then data.take else 0,
			}
		elseif code == "GoldSet" then
			args = {
				gold = if type(data.gold) == "number" then data.gold else 0,
			}
		elseif code == "CageGranted" then
			args = {
				floor = if type(data.floor) == "number" then data.floor else 0,
				egg = if type(data.eggId) == "number" then data.eggId else 0,
			}
		elseif code == "HunterLevelSet" then
			args = {
				level = if type(data.level) == "number" then data.level else 0,
			}
		elseif code == "DamageMultSet" then
			args = {
				mult = if type(data.mult) == "number" then data.mult else 1,
			}
		elseif code == "DebugTelegraphSet" then
			args = {
				enabled = if type(data.enabled) == "number" then data.enabled else 0,
				timing = if type(data.timing) == "number" then data.timing else 0,
			}
		elseif code == "GymComedyTriggered" then
			args = {
				pattern = if type(data.patternId) == "string" then data.patternId else "",
			}
		end
		statusLabel.TextColor3 = if data.ok == true then emeraldColor else crimsonColor
		statusLabel.Text = tr(key, args)
	end)
)

local stopLocale = Localization.onChanged(function()
	refreshText()
end)
refreshText()

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	stopLocale()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	for _, handle in liveButtons do
		handle:destroy()
	end
	table.clear(liveButtons)
	modal:destroy()
	canvas.destroy()
end

script.Destroying:Connect(cleanup)
