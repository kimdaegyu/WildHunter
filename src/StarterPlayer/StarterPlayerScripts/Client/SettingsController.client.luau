--!strict
-- Top-right Settings button and the centered game-settings modal.
-- Every player-facing string comes from LocalizationKeys. Visuals use Style 1 UITheme.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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
local menuButton = own(PopButton.create({
	name = "SettingsMenu",
	parent = root,
	anchorPoint = Vector2.new(1, 0),
	position = UDim2.new(1, -hud.topRightMarginX, 0, hud.topRightMarginY),
	size = UDim2.fromOffset(hud.topRightWidth, hud.topRightHeight),
	variant = "Neutral",
	maxTextSize = 28,
	minTextSize = 20,
	onActivated = function()
		if modal:isOpen() then
			modal:close()
		else
			modal:open()
			SoundManager.playCue("UiOpen")
		end
	end,
}))
menuButton.root.ZIndex = 6

modal = ModalShell.create({
	name = "SettingsModal",
	parent = root,
	width = hud.modalWidth,
	height = hud.modalHeight,
	title = "",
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
	menuButton:setText(tr(LocalizationKeys.Menu_Settings_Btn))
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

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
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

script.Destroying:Connect(cleanup)
