--!strict
-- Glossy 3D-lip pop button. Caller supplies every player-facing string.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local UiMotionRules = require(ReplicatedStorage.Shared.Rules.UiMotionRules)
local UITheme = require(script.Parent.Parent.UITheme)
local UiMotion = require(script.Parent.Parent.UiMotion)
local ClientSettingsStore = require(script.Parent.Parent.Parent.Systems.ClientSettingsStore)
local SoundManager = require(script.Parent.Parent.Parent.Systems.SoundManager)

local PopButton = {}

export type PopButtonOptions = {
	name: string,
	parent: Instance,
	size: UDim2,
	position: UDim2?,
	anchorPoint: Vector2?,
	layoutOrder: number?,
	variant: UIThemeTokens.ButtonVariant?,
	text: string?,
	maxTextSize: number?,
	minTextSize: number?,
	cornerRadius: number?,
	onActivated: (() -> ())?,
	sheen: boolean?,
	silentSfx: boolean?,
	fontRole: ("display" | "headline" | "body")?,
}

export type PopButtonHandle = {
	root: Frame,
	button: TextButton,
	setText: (self: PopButtonHandle, text: string) -> (),
	setVariant: (self: PopButtonHandle, variant: UIThemeTokens.ButtonVariant) -> (),
	setEnabled: (self: PopButtonHandle, enabled: boolean) -> (),
	-- Visually mutes an inactive tab without disabling it.
	setDimmed: (self: PopButtonHandle, dimmed: boolean) -> (),
	destroy: (self: PopButtonHandle) -> (),
}

local LIP_OFFSET = 5
local PRESS_OFFSET = 3
local HOVER_OFFSET = -1
local SKIN_TEXT_PADDING_BOTTOM = 10
local LEGACY_TEXT_PADDING_BOTTOM = 4
local DISABLED_SKIN_COLOR = Color3.fromRGB(150, 150, 160)
local DIMMED_SKIN_COLOR = Color3.fromRGB(165, 170, 180)
local BUTTON_STROKE = 2.5

local function finiteRadius(value: number?, fallback: number): number
	if value == nil or value ~= value or value < 0 or value >= math.huge then
		return fallback
	end
	return value
end

local function finiteTextSize(value: number?, fallback: number): number
	if value == nil or value ~= value or value <= 0 or value >= math.huge then
		return fallback
	end
	return value
end

function PopButton.create(options: PopButtonOptions): PopButtonHandle
	local radius = finiteRadius(options.cornerRadius, UIThemeTokens.CORNERS.button)
	local maxTextSize = finiteTextSize(options.maxTextSize, 28)
	local minTextSize = finiteTextSize(options.minTextSize, 14)
	if minTextSize > maxTextSize then
		minTextSize = maxTextSize
	end
	local silentSfx = options.silentSfx == true
	local fontRole: "display" | "headline" | "body" = if options.fontRole ~= nil then options.fontRole else "display"

	local enabled = true
	local dimmed = false
	local pressed = false
	local hovering = false
	local destroyed = false
	local connections: { RBXScriptConnection } = {}
	local motionTween: Tween? = nil
	local motionCompleted: RBXScriptConnection? = nil
	local scaleTween: Tween? = nil
	local sheenHandle: UiMotion.SheenHandle? = nil

	local root = Instance.new("Frame")
	root.Name = options.name
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Size = options.size
	root.Active = false
	if options.position ~= nil then
		root.Position = options.position
	end
	if options.anchorPoint ~= nil then
		root.AnchorPoint = options.anchorPoint
	end
	if options.layoutOrder ~= nil then
		root.LayoutOrder = options.layoutOrder
	end

	local lip = Instance.new("Frame")
	lip.Name = "Lip"
	lip.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
	lip.Size = UDim2.fromScale(1, 1)
	lip.Position = UDim2.fromOffset(0, LIP_OFFSET)
	lip.BorderSizePixel = 0
	lip.Active = false
	lip.ZIndex = 1
	UITheme.applyCorner(lip, radius)
	UITheme.applyStroke(lip, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.outer, 0)

	local mover = Instance.new("Frame")
	mover.Name = "FaceMover"
	mover.BackgroundTransparency = 1
	mover.BorderSizePixel = 0
	mover.Size = UDim2.fromScale(1, 1)
	mover.Active = false
	mover.ZIndex = 2

	local buttonScale = Instance.new("UIScale")
	buttonScale.Name = "ButtonScale"
	buttonScale.Scale = 1
	buttonScale.Parent = mover

	local face = Instance.new("Frame")
	face.Name = "Face"
	face.Size = UDim2.fromScale(1, 1)
	face.BorderSizePixel = 0
	face.Active = false
	face.ZIndex = 1
	UITheme.applyCorner(face, radius)
	UITheme.applyStroke(face, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.outer, 0)
	UITheme.applyGlossOverlay(face, radius, 0.72)

	-- Crisp 9-Slice skin face. The legacy gradient face above is only shown when the skin asset is unavailable.
	local skinFace = Instance.new("ImageLabel")
	skinFace.Name = "SkinFace"
	skinFace.Size = UDim2.fromScale(1, 1)
	skinFace.BackgroundTransparency = 1
	skinFace.BorderSizePixel = 0
	skinFace.Active = false
	skinFace.Visible = false
	skinFace.ZIndex = 1

	local button = Instance.new("TextButton")
	button.Name = "Button"
	button.Size = UDim2.fromScale(1, 1)
	button.BackgroundTransparency = 1
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Font = UITheme.resolveFont(fontRole)
	button.Text = if options.text ~= nil then options.text else ""
	button.TextXAlignment = Enum.TextXAlignment.Center
	button.TextYAlignment = Enum.TextYAlignment.Center
	button.ZIndex = 2
	ResponsiveCanvas.fitText(button, maxTextSize, minTextSize)
	UITheme.applyStroke(button, UITheme.color(UIThemeTokens.COLORS.StrokeDark), BUTTON_STROKE, 0)

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = button

	local skinned = false

	local function applyPalette(variantName: string)
		local palette = UIThemeTokens.getButtonPalette(variantName)
		button.TextColor3 = UITheme.color(palette.text)
		local skinKey = UITheme.buttonSkinKey(variantName)
		skinned = UITheme.hasSkin(skinKey)
		if skinned then
			UITheme.applySkin(skinFace, skinKey)
		end
		skinFace.Visible = skinned
		face.Visible = not skinned
		lip.Visible = not skinned
		padding.PaddingBottom = UDim.new(0, if skinned then SKIN_TEXT_PADDING_BOTTOM else LEGACY_TEXT_PADDING_BOTTOM)
		lip.BackgroundColor3 = UITheme.color(palette.lip)
		UITheme.applyVerticalGradient(face, palette.top, palette.mid, palette.bottom)
	end

	applyPalette(if options.variant ~= nil then options.variant else "Neutral")

	if options.sheen == true then
		sheenHandle = UiMotion.createSheenOverlay(mover, radius)
	end

	local function clearMotion()
		local completed = motionCompleted
		local tween = motionTween
		motionCompleted = nil
		motionTween = nil
		if completed ~= nil then
			completed:Disconnect()
		end
		if tween ~= nil then
			tween:Cancel()
		end
	end

	local function clearScaleTween()
		local tween = scaleTween
		scaleTween = nil
		if tween ~= nil then
			tween:Cancel()
		end
	end

	local function moveFace(yOffset: number, duration: number)
		if destroyed then
			return
		end
		clearMotion()
		local tween =
			TweenService:Create(mover, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(0, yOffset),
			})
		motionTween = tween
		motionCompleted = tween.Completed:Connect(function()
			if motionTween ~= tween then
				return
			end
			motionTween = nil
			if motionCompleted ~= nil then
				motionCompleted:Disconnect()
				motionCompleted = nil
			end
		end)
		tween:Play()
	end

	local function applyScale(duration: number, easing: Enum.EasingStyle)
		if destroyed then
			return
		end
		clearScaleTween()
		local goal = UiMotionRules.computeInteractiveScale({
			enabled = enabled,
			hovered = hovering,
			pressed = pressed,
			reducedVfx = ClientSettingsStore.get().reducedVfx,
		})
		scaleTween = UiMotion.tweenScale(buttonScale, goal, duration, easing)
	end

	local function restingOffset(): number
		if not enabled then
			return 0
		end
		if pressed then
			return PRESS_OFFSET
		end
		if hovering then
			return HOVER_OFFSET
		end
		return 0
	end

	table.insert(
		connections,
		button.MouseEnter:Connect(function()
			if not enabled then
				return
			end
			hovering = true
			if not pressed then
				moveFace(HOVER_OFFSET, UIThemeTokens.MOTION.hoverSec)
			end
			applyScale(UIThemeTokens.MOTION.hoverSec, Enum.EasingStyle.Back)
			if not silentSfx then
				UiMotion.tryPlayHoverSfx()
			end
			local sheen = sheenHandle
			if sheen ~= nil then
				sheen:trigger()
			end
		end)
	)
	table.insert(
		connections,
		button.MouseLeave:Connect(function()
			hovering = false
			pressed = false
			if enabled then
				moveFace(0, UIThemeTokens.MOTION.pressSec)
				applyScale(UIThemeTokens.MOTION.hoverSec, Enum.EasingStyle.Quad)
			end
		end)
	)
	table.insert(
		connections,
		button.MouseButton1Down:Connect(function()
			if not enabled then
				return
			end
			pressed = true
			moveFace(PRESS_OFFSET, UIThemeTokens.MOTION.pressSec)
			applyScale(UIThemeTokens.MOTION.pressSec, Enum.EasingStyle.Quad)
		end)
	)
	table.insert(
		connections,
		button.MouseButton1Up:Connect(function()
			if not enabled then
				return
			end
			pressed = false
			moveFace(restingOffset(), UIThemeTokens.MOTION.pressSec)
			applyScale(UIThemeTokens.MOTION.hoverSec, Enum.EasingStyle.Back)
		end)
	)
	table.insert(
		connections,
		button.Activated:Connect(function()
			if not enabled then
				return
			end
			if not silentSfx then
				SoundManager.playCue("UiClick")
			end
			if options.onActivated ~= nil then
				options.onActivated()
			end
		end)
	)

	face.Parent = mover
	skinFace.Parent = mover
	button.Parent = mover
	lip.Parent = root
	mover.Parent = root
	root.Parent = options.parent

	return {
		root = root,
		button = button,
		setText = function(_self: PopButtonHandle, text: string)
			button.Text = text
		end,
		setVariant = function(_self: PopButtonHandle, variant: UIThemeTokens.ButtonVariant)
			applyPalette(variant)
		end,
		setEnabled = function(_self: PopButtonHandle, isEnabled: boolean)
			enabled = isEnabled
			button.Active = isEnabled
			button.Selectable = isEnabled
			if not isEnabled then
				pressed = false
				hovering = false
				moveFace(0, UIThemeTokens.MOTION.pressSec)
				applyScale(UIThemeTokens.MOTION.pressSec, Enum.EasingStyle.Quad)
			end
			local transparency = if isEnabled then 0 else 0.45
			face.BackgroundTransparency = transparency
			lip.BackgroundTransparency = transparency
			skinFace.ImageTransparency = if isEnabled then 0 else 0.3
			skinFace.ImageColor3 = if not isEnabled
				then DISABLED_SKIN_COLOR
				elseif dimmed then DIMMED_SKIN_COLOR
				else Color3.new(1, 1, 1)
			button.TextTransparency = transparency
		end,
		setDimmed = function(_self: PopButtonHandle, isDimmed: boolean)
			dimmed = isDimmed
			if not enabled then
				return
			end
			skinFace.ImageColor3 = if isDimmed then DIMMED_SKIN_COLOR else Color3.new(1, 1, 1)
			button.TextTransparency = if isDimmed then 0.2 else 0
		end,
		destroy = function(_self: PopButtonHandle)
			if destroyed then
				return
			end
			destroyed = true
			clearMotion()
			clearScaleTween()
			local sheen = sheenHandle
			sheenHandle = nil
			if sheen ~= nil then
				sheen:destroy()
			end
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			if root.Parent ~= nil then
				root:Destroy()
			end
		end,
	}
end

return PopButton
