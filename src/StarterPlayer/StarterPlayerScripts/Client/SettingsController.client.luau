--!strict
-- TopBar gear button and the centered game-settings modal.
-- Every player-facing string comes from LocalizationKeys. Visuals use Style 1 UITheme.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local SettingsRules = require(ReplicatedStorage.Shared.Rules.SettingsRules)
local UITheme = require(script.Parent.UI.UITheme)
local ModalShell = require(script.Parent.UI.Components.ModalShell)
local PopButton = require(script.Parent.UI.Components.PopButton)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local SoundManager = require(script.Parent.Systems.SoundManager)

local ROW_HEIGHT = 72
local RESET_HEIGHT = 56
local ROW_GAP = 8

local player = Players.LocalPlayer
if player == nil then
	return
end

local playerGui = player:WaitForChild("PlayerGui")
local canvas = ResponsiveCanvas.create(playerGui, "WildHunterSettingsHud", {
	displayOrder = 26,
	resetOnSpawn = false,
	replaceExisting = true,
})
local root = canvas.root
local hud = ResponsiveUiRules.SETTINGS_HUD

local textPrimary = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
local strokeColor = UITheme.color(UIThemeTokens.COLORS.StrokeDark)
local cardColor = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
local insetColor = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)

local liveButtons: { PopButton.PopButtonHandle } = {}
local cleaned = false

local function own(handle: PopButton.PopButtonHandle): PopButton.PopButtonHandle
	handle.button.AutoLocalize = false
	table.insert(liveButtons, handle)
	return handle
end

local function tr(key: string): string
	return Localization.getText(key)
end

local modal: ModalShell.ModalShellHandle

local existingTopbar = playerGui:FindFirstChild("WildHunterSettingsTopbar")
if existingTopbar ~= nil then
	existingTopbar:Destroy()
end

local topbarGui = Instance.new("ScreenGui")
topbarGui.Name = "WildHunterSettingsTopbar"
topbarGui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
topbarGui.ResetOnSpawn = false
topbarGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
topbarGui.DisplayOrder = 26
topbarGui.Parent = playerGui

local gearButton = Instance.new("TextButton")
gearButton.Name = "SettingsGear"
gearButton.AnchorPoint = Vector2.new(0, 1)
gearButton.Position = UDim2.new(0, 8, 1, -2)
gearButton.Size = UDim2.fromOffset(44, 44)
gearButton.BackgroundColor3 = Color3.fromRGB(15, 20, 30)
gearButton.BackgroundTransparency = 0.15
gearButton.BorderSizePixel = 0
gearButton.AutoButtonColor = false
gearButton.AutoLocalize = false
gearButton.Text = ""
gearButton.ZIndex = 2
gearButton.Parent = topbarGui

local gearCorner = Instance.new("UICorner")
gearCorner.CornerRadius = UDim.new(1, 0)
gearCorner.Parent = gearButton
UITheme.applyStroke(gearButton, strokeColor, 1.5, 0.35)

local gearHost = Instance.new("Frame")
gearHost.Name = "GearEmblem"
gearHost.AnchorPoint = Vector2.new(0.5, 0.5)
gearHost.Position = UDim2.fromScale(0.5, 0.5)
gearHost.Size = UDim2.fromOffset(22, 22)
gearHost.BackgroundTransparency = 1
gearHost.BorderSizePixel = 0
gearHost.Active = false
gearHost.ZIndex = 3
gearHost.Parent = gearButton

for toothIndex = 0, 7 do
	local tooth = Instance.new("Frame")
	tooth.Name = "Tooth"
	tooth.AnchorPoint = Vector2.new(0.5, 0.5)
	tooth.Position = UDim2.fromScale(0.5, 0.5)
	tooth.Size = UDim2.fromOffset(4, 22)
	tooth.Rotation = toothIndex * 45
	tooth.BackgroundColor3 = Color3.new(1, 1, 1)
	tooth.BorderSizePixel = 0
	tooth.Active = false
	tooth.ZIndex = 3
	local toothCorner = Instance.new("UICorner")
	toothCorner.CornerRadius = UDim.new(1, 0)
	toothCorner.Parent = tooth
	tooth.Parent = gearHost
end

local gearDisc = Instance.new("Frame")
gearDisc.Name = "Disc"
gearDisc.AnchorPoint = Vector2.new(0.5, 0.5)
gearDisc.Position = UDim2.fromScale(0.5, 0.5)
gearDisc.Size = UDim2.fromOffset(14, 14)
gearDisc.BackgroundColor3 = Color3.new(1, 1, 1)
gearDisc.BorderSizePixel = 0
gearDisc.Active = false
gearDisc.ZIndex = 4
local discCorner = Instance.new("UICorner")
discCorner.CornerRadius = UDim.new(1, 0)
discCorner.Parent = gearDisc
gearDisc.Parent = gearHost

local gearHole = Instance.new("Frame")
gearHole.Name = "Hole"
gearHole.AnchorPoint = Vector2.new(0.5, 0.5)
gearHole.Position = UDim2.fromScale(0.5, 0.5)
gearHole.Size = UDim2.fromOffset(7, 7)
gearHole.BackgroundColor3 = Color3.fromRGB(15, 20, 30)
gearHole.BackgroundTransparency = 0.15
gearHole.BorderSizePixel = 0
gearHole.Active = false
gearHole.ZIndex = 5
local holeCorner = Instance.new("UICorner")
holeCorner.CornerRadius = UDim.new(1, 0)
holeCorner.Parent = gearHole
gearHole.Parent = gearHost

local gearIcon = Instance.new("ImageLabel")
gearIcon.Name = "SettingsIcon"
gearIcon.AnchorPoint = Vector2.new(0.5, 0.5)
gearIcon.Position = UDim2.fromScale(0.5, 0.5)
gearIcon.Size = UDim2.fromOffset(30, 30)
gearIcon.BackgroundTransparency = 1
gearIcon.BorderSizePixel = 0
gearIcon.ScaleType = Enum.ScaleType.Fit
gearIcon.Active = false
gearIcon.ZIndex = 6
gearIcon.Parent = gearButton
local gearAtlas = HudIconUtil.applyIcon(gearIcon, HudIconUtil.Ids.Settings)
gearIcon.Visible = gearAtlas
gearHost.Visible = not gearAtlas

local gearPressed = false
local gearHovered = false
local topbarConnections: { RBXScriptConnection } = {}

local function paintGear()
	local transparency = if gearPressed then 0.35 elseif gearHovered then 0 else 0.15
	gearButton.BackgroundTransparency = transparency
	gearHole.BackgroundTransparency = transparency
end

local function trackTopbar(connection: RBXScriptConnection)
	table.insert(topbarConnections, connection)
end

local function syncCutsceneChrome()
	local hide = player:GetAttribute("FullSafeModalOwner") == "Cutscene"
	topbarGui.Enabled = not hide
	gearButton.Visible = not hide
	canvas.screenGui.Enabled = not hide
end

local function layoutGear()
	local height = topbarGui.AbsoluteSize.Y
	if height > 96 then
		local inset = GuiService.TopbarInset
		local bottomY = if inset.Max.Y >= 44 then inset.Max.Y else 58
		gearButton.AnchorPoint = Vector2.new(0, 0)
		gearButton.Position = UDim2.fromOffset(math.max(inset.Min.X, 168) + 8, bottomY - 44 - 2)
		return
	end
	gearButton.AnchorPoint = Vector2.new(0, 1)
	gearButton.Position = UDim2.new(0, 8, 1, -2)
end

trackTopbar(topbarGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutGear))
trackTopbar(GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(layoutGear))
layoutGear()

local function toggleSettings()
	if modal:isOpen() then
		modal:close()
	else
		modal:open()
		SoundManager.playCue("UiOpen")
	end
end

trackTopbar(gearButton.MouseEnter:Connect(function()
	gearHovered = true
	if not gearPressed then
		paintGear()
	end
end))
trackTopbar(gearButton.MouseLeave:Connect(function()
	gearHovered = false
	gearPressed = false
	paintGear()
end))
trackTopbar(gearButton.MouseButton1Down:Connect(function()
	gearPressed = true
	paintGear()
end))
trackTopbar(gearButton.MouseButton1Up:Connect(function()
	gearPressed = false
	paintGear()
end))
trackTopbar(gearButton.Activated:Connect(toggleSettings))

modal = ModalShell.create({
	name = "SettingsModal",
	parent = root,
	width = hud.modalWidth,
	height = hud.modalHeight,
	title = "",
	themeKey = "Settings",
	headerIconId = HudIconUtil.Ids.Settings,
	onClose = function()
		SoundManager.playCue("UiClose")
	end,
})

local list = Instance.new("UIListLayout")
list.FillDirection = Enum.FillDirection.Vertical
list.HorizontalAlignment = Enum.HorizontalAlignment.Center
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Padding = UDim.new(0, ROW_GAP)
list.Parent = modal.content

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 8)
padding.PaddingBottom = UDim.new(0, 14)
padding.PaddingLeft = UDim.new(0, 4)
padding.PaddingRight = UDim.new(0, 4)
padding.Parent = modal.content

local function makeRow(name: string, order: number): Frame
	local row = Instance.new("Frame")
	row.Name = name
	row.BackgroundColor3 = cardColor
	row.BorderSizePixel = 0
	row.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	row.LayoutOrder = order
	row.Active = false
	row.ZIndex = 3
	UITheme.applyCorner(row, UIThemeTokens.CORNERS.card)
	UITheme.applyStroke(row, strokeColor, UIThemeTokens.STROKES.outer, 0)
	row.Parent = modal.content
	return row
end

local function makeCaption(parent: Frame, name: string, rightReserve: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(16, 0)
	label.Size = UDim2.new(1, -rightReserve, 1, 0)
	label.Font = Enum.Font.GothamBold
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = textPrimary
	label.Text = ""
	label.AutoLocalize = false
	label.ZIndex = 4
	ResponsiveCanvas.fitText(label, 24, 20)
	UITheme.applyStroke(label, strokeColor, UIThemeTokens.STROKES.text, 0)
	label.Parent = parent
	return label
end

local function makeSideButton(
	name: string,
	parent: Frame,
	rightEdge: number,
	width: number,
	variant: UIThemeTokens.ButtonVariant,
	text: string,
	onActivated: () -> ()
): PopButton.PopButtonHandle
	local handle = own(PopButton.create({
		name = name,
		parent = parent,
		anchorPoint = Vector2.new(1, 0.5),
		position = UDim2.new(1, -rightEdge, 0.5, 0),
		size = UDim2.fromOffset(width, 48),
		variant = variant,
		text = text,
		maxTextSize = 24,
		minTextSize = 20,
		onActivated = onActivated,
	}))
	handle.root.ZIndex = 4
	return handle
end

local function withClick(apply: () -> ())
	SoundManager.playCue("UiClick")
	apply()
end

local function stepVolume(field: "sfxVolume" | "bgmVolume", deltaPercent: number)
	withClick(function()
		local current = ClientSettingsStore.get()
		local base = if field == "sfxVolume" then current.sfxVolume else current.bgmVolume
		local volume = SettingsRules.percentToVolume(SettingsRules.volumeToPercent(base) + deltaPercent)
		if field == "sfxVolume" then
			ClientSettingsStore.patch({ sfxVolume = volume })
		else
			ClientSettingsStore.patch({ bgmVolume = volume })
		end
	end)
end

local sfxRow = makeRow("SfxVolume", 1)
local sfxLabel = makeCaption(sfxRow, "Label", 292)
makeSideButton("Down", sfxRow, 196, 72, "Neutral", "-", function()
	stepVolume("sfxVolume", -10)
end)
makeSideButton("Up", sfxRow, 12, 72, "Neutral", "+", function()
	stepVolume("sfxVolume", 10)
end)
local sfxReadout = Instance.new("TextLabel")
sfxReadout.Name = "Percent"
sfxReadout.AnchorPoint = Vector2.new(1, 0.5)
sfxReadout.Position = UDim2.new(1, -92, 0.5, 0)
sfxReadout.Size = UDim2.fromOffset(96, 44)
sfxReadout.BackgroundColor3 = insetColor
sfxReadout.BorderSizePixel = 0
sfxReadout.Font = Enum.Font.GothamBold
sfxReadout.TextXAlignment = Enum.TextXAlignment.Center
sfxReadout.TextYAlignment = Enum.TextYAlignment.Center
sfxReadout.TextColor3 = textPrimary
sfxReadout.Text = ""
sfxReadout.AutoLocalize = false
sfxReadout.Active = false
sfxReadout.ZIndex = 4
ResponsiveCanvas.fitText(sfxReadout, 24, 20)
UITheme.applyCorner(sfxReadout, UIThemeTokens.CORNERS.inset)
UITheme.applyStroke(sfxReadout, strokeColor, UIThemeTokens.STROKES.text, 0)
sfxReadout.Parent = sfxRow

local bgmRow = makeRow("BgmVolume", 2)
local bgmLabel = makeCaption(bgmRow, "Label", 292)
makeSideButton("Down", bgmRow, 196, 72, "Neutral", "-", function()
	stepVolume("bgmVolume", -10)
end)
makeSideButton("Up", bgmRow, 12, 72, "Neutral", "+", function()
	stepVolume("bgmVolume", 10)
end)
local bgmReadout = Instance.new("TextLabel")
bgmReadout.Name = "Percent"
bgmReadout.AnchorPoint = Vector2.new(1, 0.5)
bgmReadout.Position = UDim2.new(1, -92, 0.5, 0)
bgmReadout.Size = UDim2.fromOffset(96, 44)
bgmReadout.BackgroundColor3 = insetColor
bgmReadout.BorderSizePixel = 0
bgmReadout.Font = Enum.Font.GothamBold
bgmReadout.TextXAlignment = Enum.TextXAlignment.Center
bgmReadout.TextYAlignment = Enum.TextYAlignment.Center
bgmReadout.TextColor3 = textPrimary
bgmReadout.Text = ""
bgmReadout.AutoLocalize = false
bgmReadout.Active = false
bgmReadout.ZIndex = 4
ResponsiveCanvas.fitText(bgmReadout, 24, 20)
UITheme.applyCorner(bgmReadout, UIThemeTokens.CORNERS.inset)
UITheme.applyStroke(bgmReadout, strokeColor, UIThemeTokens.STROKES.text, 0)
bgmReadout.Parent = bgmRow

local function bindToggle(name: string, order: number, apply: (boolean) -> ()): (TextLabel, PopButton.PopButtonHandle)
	local row = makeRow(name, order)
	local label = makeCaption(row, "Label", 200)
	local button = makeSideButton(name .. "Toggle", row, 12, 160, "Neutral", "", function()
		local current = ClientSettingsStore.get()
		local enabled = if name == "ReducedVfx"
			then current.reducedVfx
			elseif name == "DamageText" then current.showDamageText
			else current.cameraShake
		withClick(function()
			apply(not enabled)
		end)
	end)
	return label, button
end

local reducedLabel, reducedButton = bindToggle("ReducedVfx", 3, function(enabled: boolean)
	ClientSettingsStore.patch({ reducedVfx = enabled })
end)
local damageLabel, damageButton = bindToggle("DamageText", 4, function(enabled: boolean)
	ClientSettingsStore.patch({ showDamageText = enabled })
end)
local shakeLabel, shakeButton = bindToggle("CameraShake", 5, function(enabled: boolean)
	ClientSettingsStore.patch({ cameraShake = enabled })
end)

local languageRow = makeRow("Language", 6)
local languageLabel = makeCaption(languageRow, "Label", 348)
local englishButton = makeSideButton("English", languageRow, 170, 150, "Neutral", "", function()
	withClick(function()
		ClientSettingsStore.patch({ locale = "en-us" })
	end)
end)
local koreanButton = makeSideButton("Korean", languageRow, 12, 150, "Neutral", "", function()
	withClick(function()
		ClientSettingsStore.patch({ locale = "ko" })
	end)
end)

local resetButton = own(PopButton.create({
	name = "ResetDefaults",
	parent = modal.content,
	size = UDim2.new(1, 0, 0, RESET_HEIGHT),
	layoutOrder = 7,
	variant = "Danger",
	maxTextSize = 28,
	minTextSize = 20,
	onActivated = function()
		withClick(function()
			ClientSettingsStore.resetDefaults()
		end)
	end,
}))
resetButton.root.ZIndex = 4

local function showToggle(button: PopButton.PopButtonHandle, enabled: boolean)
	button:setText(tr(if enabled then LocalizationKeys.Settings_Toggle_On else LocalizationKeys.Settings_Toggle_Off))
	button:setVariant(if enabled then "Primary" else "Neutral")
end

local function refresh()
	if cleaned then
		return
	end
	local settings = ClientSettingsStore.get()
	modal:setTitle(tr(LocalizationKeys.Settings_Modal_Title))
	sfxLabel.Text = tr(LocalizationKeys.Settings_SfxVolume_Label)
	bgmLabel.Text = tr(LocalizationKeys.Settings_BgmVolume_Label)
	reducedLabel.Text = tr(LocalizationKeys.Settings_ReducedVfx_Label)
	damageLabel.Text = tr(LocalizationKeys.Settings_DamageText_Label)
	shakeLabel.Text = tr(LocalizationKeys.Settings_CameraShake_Label)
	languageLabel.Text = tr(LocalizationKeys.Settings_Language_Label)
	sfxReadout.Text = string.format("%d%%", SettingsRules.volumeToPercent(settings.sfxVolume))
	bgmReadout.Text = string.format("%d%%", SettingsRules.volumeToPercent(settings.bgmVolume))
	showToggle(reducedButton, settings.reducedVfx)
	showToggle(damageButton, settings.showDamageText)
	showToggle(shakeButton, settings.cameraShake)
	local korean = settings.locale == "ko"
	englishButton:setText(tr(LocalizationKeys.Settings_Lang_En))
	koreanButton:setText(tr(LocalizationKeys.Settings_Lang_Ko))
	englishButton:setVariant(if korean then "Neutral" else "Reward")
	koreanButton:setVariant(if korean then "Reward" else "Neutral")
	resetButton:setText(tr(LocalizationKeys.Settings_Btn_Reset))
end

local stopSettings = ClientSettingsStore.onChanged(function()
	refresh()
end)
local stopLocale = Localization.onChanged(function()
	refresh()
end)
refresh()
syncCutsceneChrome()
trackTopbar(player:GetAttributeChangedSignal("FullSafeModalOwner"):Connect(syncCutsceneChrome))

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	for _, connection in topbarConnections do
		connection:Disconnect()
	end
	table.clear(topbarConnections)
	if topbarGui.Parent ~= nil then
		topbarGui:Destroy()
	end
	stopSettings()
	stopLocale()
	for _, handle in liveButtons do
		handle:destroy()
	end
	table.clear(liveButtons)
	modal:destroy()
	canvas.destroy()
	SoundManager.cleanup()
end

trackTopbar(topbarGui.AncestryChanged:Connect(function(_, parent)
	if parent == nil then
		cleanup()
	end
end))
script.Destroying:Connect(cleanup)
