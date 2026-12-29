--!strict
-- Deep Slate modal window. Title, badge, and close glyph are caller- or chrome-owned.
-- Width and height clamp to the 1280 x 860 safe box from UI guidelines Section 2.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local UITheme = require(script.Parent.Parent.UITheme)
local UiMotion = require(script.Parent.Parent.UiMotion)
local PopButton = require(script.Parent.PopButton)
local SoundManager = require(script.Parent.Parent.Parent.Systems.SoundManager)

local ModalShell = {}

export type ModalShellOptions = {
	name: string,
	parent: Instance,
	width: number,
	height: number,
	title: string,
	badgeText: string?,
	onClose: (() -> ())?,
	themeKey: UIThemeTokens.ModalThemeKey?,
	headerIconId: number?,
}

export type ModalShellHandle = {
	backdrop: Frame,
	window: ImageLabel,
	content: Frame,
	setTitle: (self: ModalShellHandle, title: string) -> (),
	setBadge: (self: ModalShellHandle, badgeText: string?) -> (),
	open: (self: ModalShellHandle) -> (),
	close: (self: ModalShellHandle) -> (),
	isOpen: (self: ModalShellHandle) -> boolean,
	destroy: (self: ModalShellHandle) -> (),
}

local MAX_MODAL_WIDTH = 1280
local MAX_MODAL_HEIGHT = 860
local HEADER_HEIGHT = 72
local OPEN_INFO = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CLOSE_INFO = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local function clampDesign(value: number, maxValue: number): number
	if type(value) ~= "number" or value ~= value or value <= -math.huge or value >= math.huge then
		return maxValue
	end
	if value < 1 then
		return 1
	end
	if value > maxValue then
		return maxValue
	end
	return value
end

local function pointInside(gui: GuiObject, x: number, y: number): boolean
	local origin = gui.AbsolutePosition
	local size = gui.AbsoluteSize
	return x >= origin.X and y >= origin.Y and x <= origin.X + size.X and y <= origin.Y + size.Y
end

function ModalShell.create(options: ModalShellOptions): ModalShellHandle
	local width = clampDesign(options.width, MAX_MODAL_WIDTH)
	local height = clampDesign(options.height, MAX_MODAL_HEIGHT)
	local fullSize = UDim2.fromOffset(width, height)
	local onClose = options.onClose
	local themeKey: UIThemeTokens.ModalThemeKey = if options.themeKey ~= nil then options.themeKey else "Reward"
	local blurOwnerId = "ModalShell:" .. options.name

	local openFlag = false
	local destroyed = false
	local animToken = 0
	local connections: { RBXScriptConnection } = {}
	local tweenConnections: { RBXScriptConnection } = {}
	local activeTweens: { Tween } = {}

	local backdrop = Instance.new("Frame")
	backdrop.Name = options.name
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.Active = true
	backdrop.Visible = false
	backdrop.ZIndex = 40

	local window = UITheme.createPanel("Modal", "Window", nil)
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = fullSize
	window.Active = true
	window.ClipsDescendants = false
	window.ZIndex = 1

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, HEADER_HEIGHT)
	header.BorderSizePixel = 0
	header.Active = false
	header.ZIndex = 3
	UITheme.applyHeaderTheme(header, themeKey)

	local headerRule = Instance.new("Frame")
	headerRule.Name = "HeaderRule"
	headerRule.AnchorPoint = Vector2.new(0, 1)
	headerRule.Position = UDim2.fromScale(0, 1)
	headerRule.Size = UDim2.new(1, 0, 0, UIThemeTokens.STROKES.outer)
	headerRule.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.StrokeDark)
	headerRule.BorderSizePixel = 0
	headerRule.Active = false
	headerRule.Parent = header

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromOffset(20, 0)
	titleLabel.Size = UDim2.new(1, -250, 1, 0)
	titleLabel.Font = UITheme.resolveFont("display")
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextYAlignment = Enum.TextYAlignment.Center
	titleLabel.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
	titleLabel.Text = options.title
	ResponsiveCanvas.fitText(titleLabel, 34, 20)
	UITheme.applyStroke(titleLabel, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)
	titleLabel.Parent = header

	local badgeLabel = Instance.new("TextLabel")
	badgeLabel.Name = "Badge"
	badgeLabel.AnchorPoint = Vector2.new(1, 0.5)
	badgeLabel.Position = UDim2.new(1, -76, 0.5, 0)
	badgeLabel.Size = UDim2.fromOffset(132, 32)
	badgeLabel.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
	badgeLabel.BorderSizePixel = 0
	badgeLabel.Font = Enum.Font.GothamBold
	badgeLabel.TextXAlignment = Enum.TextXAlignment.Center
	badgeLabel.TextYAlignment = Enum.TextYAlignment.Center
	badgeLabel.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
	badgeLabel.Text = ""
	badgeLabel.Visible = false
	badgeLabel.Active = false
	ResponsiveCanvas.fitText(badgeLabel, 22, 14)
	UITheme.applyCorner(badgeLabel, UIThemeTokens.CORNERS.badge)
	UITheme.applyStroke(badgeLabel, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)
	badgeLabel.Parent = header

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.Position = UDim2.fromOffset(16, HEADER_HEIGHT + 12)
	content.Size = UDim2.new(1, -32, 1, -(HEADER_HEIGHT + 24))
	content.Active = false
	content.ZIndex = 2

	header.Parent = window
	content.Parent = window
	window.Parent = backdrop
	backdrop.Parent = options.parent

	local modalChrome = UITheme.attachModalChrome(window, header, themeKey, options.headerIconId)

	local function cancelTweens()
		for _, connection in tweenConnections do
			connection:Disconnect()
		end
		table.clear(tweenConnections)
		for _, tween in activeTweens do
			tween:Cancel()
		end
		table.clear(activeTweens)
	end

	local function playTween(tween: Tween)
		table.insert(activeTweens, tween)
		tween:Play()
	end

	local function applyBadge(badgeText: string?)
		if badgeText == nil or badgeText == "" then
			badgeLabel.Visible = false
			badgeLabel.Text = ""
			return
		end
		badgeLabel.Visible = true
		badgeLabel.Text = badgeText
	end

	applyBadge(options.badgeText)

	local function releaseBlur()
		UiMotion.setBlurOwner(blurOwnerId, false)
	end

	local function closeModal()
		if destroyed or not openFlag then
			return
		end
		openFlag = false
		animToken += 1
		local token = animToken
		cancelTweens()
		releaseBlur()
		SoundManager.playCue("UiClose")
		local fade = TweenService:Create(backdrop, CLOSE_INFO, {
			BackgroundTransparency = 1,
		})
		table.insert(
			tweenConnections,
			fade.Completed:Connect(function(playbackState: Enum.PlaybackState)
				if destroyed or token ~= animToken or openFlag then
					return
				end
				if playbackState == Enum.PlaybackState.Completed then
					backdrop.Visible = false
				end
			end)
		)
		playTween(fade)
		UiMotion.playModalClose(window, nil, function()
			if destroyed or token ~= animToken or openFlag then
				return
			end
			backdrop.Visible = false
		end)
		if onClose ~= nil then
			onClose()
		end
	end

	local function openModal()
		if destroyed or openFlag then
			return
		end
		openFlag = true
		animToken += 1
		cancelTweens()
		if not backdrop.Visible then
			backdrop.BackgroundTransparency = 1
		end
		window.Size = fullSize
		backdrop.Visible = true
		UiMotion.setBlurOwner(blurOwnerId, true)
		SoundManager.playCue("UiOpen")
		playTween(TweenService:Create(backdrop, OPEN_INFO, {
			BackgroundTransparency = 0.45,
		}))
		UiMotion.playModalOpen(window)
	end

	local closeButton = PopButton.create({
		name = "Close",
		parent = header,
		size = UDim2.fromOffset(48, 48),
		position = UDim2.new(1, -14, 0.5, 0),
		anchorPoint = Vector2.new(1, 0.5),
		variant = "Danger",
		text = "X",
		maxTextSize = 28,
		minTextSize = 16,
		onActivated = function()
			closeModal()
		end,
	})

	table.insert(
		connections,
		backdrop.InputBegan:Connect(function(input: InputObject)
			if destroyed or not openFlag then
				return
			end
			local inputType = input.UserInputType
			local isPointer = inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.Touch
			if not isPointer then
				return
			end
			if pointInside(window, input.Position.X, input.Position.Y) then
				return
			end
			closeModal()
		end)
	)

	local function destroyHandle()
		if destroyed then
			return
		end
		destroyed = true
		openFlag = false
		animToken += 1
		cancelTweens()
		releaseBlur()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		closeButton:destroy()
		modalChrome:destroy()
		if backdrop.Parent ~= nil then
			backdrop:Destroy()
		end
	end

	return {
		backdrop = backdrop,
		window = window,
		content = content,
		setTitle = function(_self: ModalShellHandle, title: string)
			titleLabel.Text = title
		end,
		setBadge = function(_self: ModalShellHandle, badgeText: string?)
			applyBadge(badgeText)
		end,
		open = function(_self: ModalShellHandle)
			openModal()
		end,
		close = function(_self: ModalShellHandle)
			closeModal()
		end,
		isOpen = function(_self: ModalShellHandle): boolean
			return openFlag
		end,
		destroy = function(_self: ModalShellHandle)
			destroyHandle()
		end,
	}
end

return ModalShell
