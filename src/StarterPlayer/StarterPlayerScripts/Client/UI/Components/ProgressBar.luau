--!strict
-- Glossy beveled gauge for Player HP, Boss HP, Combat, Stun, and PartBreak.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local UITheme = require(script.Parent.Parent.UITheme)

local ProgressBar = {}

export type ProgressBarOptions = {
	name: string,
	parent: Instance,
	size: UDim2,
	position: UDim2?,
	anchorPoint: Vector2?,
	layoutOrder: number?,
	variant: UIThemeTokens.BarVariant?,
	initialRatio: number?,
}

export type ProgressBarHandle = {
	root: Frame,
	setRatio: (self: ProgressBarHandle, ratio: number, instant: boolean?) -> (),
	setVariant: (self: ProgressBarHandle, variant: UIThemeTokens.BarVariant) -> (),
	destroy: (self: ProgressBarHandle) -> (),
}

local FILL_INFO = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function clampRatio(ratio: number): number
	if type(ratio) ~= "number" or ratio ~= ratio or ratio <= -math.huge or ratio >= math.huge then
		return 0
	end
	if ratio < 0 then
		return 0
	end
	if ratio > 1 then
		return 1
	end
	return ratio
end

function ProgressBar.create(options: ProgressBarOptions): ProgressBarHandle
	local destroyed = false
	local fillTween: Tween? = nil
	local fillCompleted: RBXScriptConnection? = nil

	local root = Instance.new("Frame")
	root.Name = options.name
	root.Size = options.size
	root.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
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
	UITheme.applyCorner(root, UIThemeTokens.CORNERS.inset)
	local shellStroke =
		UITheme.applyStroke(root, UITheme.color(UIThemeTokens.COLORS.StrokeRim), UIThemeTokens.STROKES.rim, 0)

	local initial = if options.initialRatio ~= nil then clampRatio(options.initialRatio) else 1
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(initial, 1)
	fill.BorderSizePixel = 0
	fill.Active = false
	fill.ZIndex = 2
	UITheme.applyCorner(fill, UIThemeTokens.CORNERS.badge)

	local gradient = Instance.new("UIGradient")
	gradient.Name = "FillGradient"
	gradient.Rotation = 0
	gradient.Parent = fill
	UITheme.applyGlossOverlay(fill, UIThemeTokens.CORNERS.badge, 0.72)
	fill.Parent = root

	local function clearFillTween()
		local completed = fillCompleted
		local tween = fillTween
		fillCompleted = nil
		fillTween = nil
		if completed ~= nil then
			completed:Disconnect()
		end
		if tween ~= nil then
			tween:Cancel()
		end
	end

	local function applyVariant(variantName: string)
		local palette = UIThemeTokens.getBarPalette(variantName)
		gradient.Color = ColorSequence.new(UITheme.color(palette.left), UITheme.color(palette.right))
		shellStroke.Color = UITheme.color(palette.border)
		fill.BackgroundColor3 = Color3.new(1, 1, 1)
	end

	applyVariant(if options.variant ~= nil then options.variant else "PlayerHp")
	root.Parent = options.parent

	local function applyRatio(ratio: number, instant: boolean)
		local goal = UDim2.fromScale(clampRatio(ratio), 1)
		clearFillTween()
		if instant or destroyed then
			fill.Size = goal
			return
		end
		local tween = TweenService:Create(fill, FILL_INFO, {
			Size = goal,
		})
		fillTween = tween
		fillCompleted = tween.Completed:Connect(function()
			if fillTween ~= tween then
				return
			end
			fillTween = nil
			if fillCompleted ~= nil then
				fillCompleted:Disconnect()
				fillCompleted = nil
			end
		end)
		tween:Play()
	end

	return {
		root = root,
		setRatio = function(_self: ProgressBarHandle, ratio: number, instant: boolean?)
			if destroyed then
				return
			end
			applyRatio(ratio, instant == true)
		end,
		setVariant = function(_self: ProgressBarHandle, variant: UIThemeTokens.BarVariant)
			if destroyed then
				return
			end
			applyVariant(variant)
		end,
		destroy = function(_self: ProgressBarHandle)
			if destroyed then
				return
			end
			destroyed = true
			clearFillTween()
			if root.Parent ~= nil then
				root:Destroy()
			end
		end,
	}
end

return ProgressBar
