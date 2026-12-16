--!strict
-- Cross-platform 1920x1080 virtual canvas wrapper for Roblox ScreenGuis.
-- Keeps proportions identical across Mobile Phones, Tablets, PC High-Res, and PC Windowed mode.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)

local ResponsiveCanvas = {}

export type CanvasOptions = {
	displayOrder: number?,
	resetOnSpawn: boolean?,
	replaceExisting: boolean?,
	scaleConfig: ResponsiveUiRules.ScaleConfig?,
}

export type CanvasHandle = {
	screenGui: ScreenGui,
	root: Frame,
	uiScale: UIScale,
	getMetrics: () -> ResponsiveUiRules.CanvasMetrics,
	onResized: (listener: (ResponsiveUiRules.CanvasMetrics) -> ()) -> () -> (),
	destroy: () -> (),
}

local function readSafeSize(screenGui: ScreenGui): (number, number)
	local abs = screenGui.AbsoluteSize
	if abs.X > 0 and abs.Y > 0 then
		return abs.X, abs.Y
	end
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		local viewport = camera.ViewportSize
		if viewport.X > 0 and viewport.Y > 0 then
			return viewport.X, viewport.Y
		end
	end
	return ResponsiveUiRules.DESIGN_WIDTH, ResponsiveUiRules.DESIGN_HEIGHT
end

function ResponsiveCanvas.fitText(label: TextLabel | TextButton, maxDesignSize: number, minDesignSize: number?)
	label.TextScaled = true
	label.TextSize = maxDesignSize
	label.AutoLocalize = false

	local existing = label:FindFirstChildOfClass("UITextSizeConstraint")
	local constraint = existing or Instance.new("UITextSizeConstraint")
	constraint.MinTextSize = math.clamp(minDesignSize or 6, 4, 8)
	constraint.MaxTextSize = maxDesignSize
	constraint.Parent = label
end

function ResponsiveCanvas.create(parent: Instance, name: string, options: CanvasOptions?): CanvasHandle
	local replaceExisting = if options ~= nil and options.replaceExisting ~= nil then options.replaceExisting else true
	if replaceExisting then
		local existing = parent:FindFirstChild(name)
		if existing ~= nil then
			existing:Destroy()
		end
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = name
	screenGui.ResetOnSpawn = if options ~= nil and options.resetOnSpawn ~= nil then options.resetOnSpawn else false
	screenGui.IgnoreGuiInset = false
	screenGui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.DisplayOrder = if options ~= nil and options.displayOrder ~= nil then options.displayOrder else 10
	screenGui.Parent = parent

	local root = Instance.new("Frame")
	root.Name = "CanvasRoot"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Active = false
	root.Parent = screenGui

	local uiScale = Instance.new("UIScale")
	uiScale.Name = "CanvasScale"
	uiScale.Parent = root

	local scaleConfig = if options ~= nil then options.scaleConfig else nil
	local listeners: { (ResponsiveUiRules.CanvasMetrics) -> () } = {}
	local connections: { RBXScriptConnection } = {}
	local cameraConnection: RBXScriptConnection? = nil
	local destroyed = false
	local currentMetrics =
		ResponsiveUiRules.computeCanvas(ResponsiveUiRules.DESIGN_WIDTH, ResponsiveUiRules.DESIGN_HEIGHT, scaleConfig)

	local function applyResize()
		if destroyed or screenGui.Parent == nil then
			return
		end
		local width, height = readSafeSize(screenGui)
		local nextMetrics = ResponsiveUiRules.computeCanvas(width, height, scaleConfig)
		local changed = math.abs(nextMetrics.safeWidth - currentMetrics.safeWidth) > 0.5
			or math.abs(nextMetrics.safeHeight - currentMetrics.safeHeight) > 0.5
			or math.abs(nextMetrics.scale - currentMetrics.scale) > 1e-4

		currentMetrics = nextMetrics
		uiScale.Scale = nextMetrics.scale
		root.Size = UDim2.fromOffset(nextMetrics.virtualWidth, nextMetrics.virtualHeight)

		if changed then
			for _, listener in table.clone(listeners) do
				task.spawn(listener, nextMetrics)
			end
		end
	end

	local function bindCamera()
		if cameraConnection ~= nil then
			cameraConnection:Disconnect()
			cameraConnection = nil
		end
		local camera = Workspace.CurrentCamera
		if camera ~= nil then
			cameraConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(applyResize)
		end
	end

	table.insert(connections, screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyResize))
	table.insert(
		connections,
		Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
			bindCamera()
			applyResize()
		end)
	)
	bindCamera()
	applyResize()
	-- Re-apply once layout settles on the first frame so DeviceSafeInsets are reflected immediately.
	task.defer(applyResize)

	local function destroy()
		if destroyed then
			return
		end
		destroyed = true
		if cameraConnection ~= nil then
			cameraConnection:Disconnect()
			cameraConnection = nil
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		table.clear(listeners)
		if screenGui.Parent ~= nil then
			screenGui:Destroy()
		end
	end

	return {
		screenGui = screenGui,
		root = root,
		uiScale = uiScale,
		getMetrics = function()
			return currentMetrics
		end,
		onResized = function(listener: (ResponsiveUiRules.CanvasMetrics) -> ())
			table.insert(listeners, listener)
			return function()
				local index = table.find(listeners, listener)
				if index ~= nil then
					table.remove(listeners, index)
				end
			end
		end,
		destroy = destroy,
	}
end

return ResponsiveCanvas
