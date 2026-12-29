--!strict
-- Glossy beveled gauge for Player HP, Boss HP, Combat, Stun, and PartBreak.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UiSkinAssets = require(ReplicatedStorage.Core.UiSkinAssets)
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
	damageTrail: boolean?, -- when true, dropping ratio leaves a delayed pale-gold ghost bar draining over 0.45s
	stripeOverlay: boolean?, -- when true, overlays tiled HeaderStripe (if uploaded) at Transparency 0.85
}

export type ProgressBarHandle = {
	root: Frame,
	setRatio: (self: ProgressBarHandle, ratio: number, instant: boolean?) -> (),
	setVariant: (self: ProgressBarHandle, variant: UIThemeTokens.BarVariant) -> (),
	destroy: (self: ProgressBarHandle) -> (),
}

local FILL_INFO = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TRAIL_DELAY_SEC = 0.18
local TRAIL_INFO = TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TRAIL_COLOR = Color3.fromRGB(254, 240, 138)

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
	local trailTween: Tween? = nil
	local trailCompleted: RBXScriptConnection? = nil
	local trailDelayThread: thread? = nil
	local trail: Frame? = nil
	local currentRatio = if options.initialRatio ~= nil then clampRatio(options.initialRatio) else 1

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

	if options.damageTrail == true then
		local trailFrame = Instance.new("Frame")
		trailFrame.Name = "Trail"
		trailFrame.Size = UDim2.fromScale(currentRatio, 1)
		trailFrame.BackgroundColor3 = TRAIL_COLOR
		trailFrame.BorderSizePixel = 0
		trailFrame.Active = false
		trailFrame.ZIndex = 1
		UITheme.applyCorner(trailFrame, UIThemeTokens.CORNERS.badge)
		trailFrame.Parent = root
		trail = trailFrame
	end

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(currentRatio, 1)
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

	if options.stripeOverlay == true then
		local stripeInfo = UiSkinAssets.get("HeaderStripe")
		if stripeInfo ~= nil then
			local stripe = Instance.new("ImageLabel")
			stripe.Name = "StripeOverlay"
			stripe.BackgroundTransparency = 1
			stripe.BorderSizePixel = 0
			stripe.Size = UDim2.fromScale(1, 1)
			stripe.Image = stripeInfo.image
			stripe.ScaleType = Enum.ScaleType.Tile
			stripe.TileSize = UDim2.fromOffset(stripeInfo.sourceWidth, stripeInfo.sourceHeight)
			stripe.ImageTransparency = 0.85
			stripe.Active = false
			stripe.ZIndex = 3
			stripe.Parent = root
		end
	end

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

	local function clearTrailMotion()
		local delayThread = trailDelayThread
		trailDelayThread = nil
		if delayThread ~= nil then
			pcall(task.cancel, delayThread)
		end
		local completed = trailCompleted
		local tween = trailTween
		trailCompleted = nil
		trailTween = nil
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

	local function snapTrail(goal: UDim2)
		local trailFrame = trail
		if trailFrame == nil then
			return
		end
		clearTrailMotion()
		trailFrame.Size = goal
	end

	local function drainTrail(goal: UDim2)
		local trailFrame = trail
		if trailFrame == nil then
			return
		end
		clearTrailMotion()
		trailDelayThread = task.delay(TRAIL_DELAY_SEC, function()
			trailDelayThread = nil
			if destroyed or trailFrame.Parent == nil then
				return
			end
			local tween = TweenService:Create(trailFrame, TRAIL_INFO, {
				Size = goal,
			})
			trailTween = tween
			trailCompleted = tween.Completed:Connect(function()
				if trailTween ~= tween then
					return
				end
				trailTween = nil
				if trailCompleted ~= nil then
					trailCompleted:Disconnect()
					trailCompleted = nil
				end
			end)
			tween:Play()
		end)
	end

	local function applyRatio(ratio: number, instant: boolean)
		local nextRatio = clampRatio(ratio)
		local goal = UDim2.fromScale(nextRatio, 1)
		clearFillTween()
		if instant or destroyed then
			fill.Size = goal
			snapTrail(goal)
			currentRatio = nextRatio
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
		if nextRatio < currentRatio then
			drainTrail(goal)
		else
			snapTrail(goal)
		end
		currentRatio = nextRatio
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
			clearTrailMotion()
			if root.Parent ~= nil then
				root:Destroy()
			end
		end,
	}
end

return ProgressBar
