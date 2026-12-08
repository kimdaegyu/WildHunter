--!strict
-- Thin Roblox adapter over the pure UIThemeTokens SSOT.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)

local UITheme = {}

export type PanelStyleOptions = {
	corner: number?,
	rimColor: Color3?,
	transparency: number?,
}

local WHITE = Color3.new(1, 1, 1)

function UITheme.color(hex: string): Color3
	if type(hex) ~= "string" then
		return WHITE
	end
	local rgb = UIThemeTokens.parseHex(hex)
	if rgb == nil then
		return WHITE
	end
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

function UITheme.applyCorner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.Name = "ThemeCorner"
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

function UITheme.applyStroke(parent: Instance, color: Color3, thickness: number, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Name = "ThemeStroke"
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = if transparency ~= nil then transparency else 0
	stroke.Parent = parent
	return stroke
end

function UITheme.applyVerticalGradient(parent: Instance, topHex: string, midHex: string?, bottomHex: string): UIGradient
	if parent:IsA("GuiObject") then
		parent.BackgroundColor3 = WHITE
	end
	local existing = parent:FindFirstChild("ThemeGradient")
	if existing ~= nil then
		existing:Destroy()
	end

	local gradient = Instance.new("UIGradient")
	gradient.Name = "ThemeGradient"
	gradient.Rotation = 90
	local top = UITheme.color(topHex)
	local bottom = UITheme.color(bottomHex)
	if midHex ~= nil and midHex ~= "" then
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, top),
			ColorSequenceKeypoint.new(0.5, UITheme.color(midHex)),
			ColorSequenceKeypoint.new(1, bottom),
		})
	else
		gradient.Color = ColorSequence.new(top, bottom)
	end
	gradient.Parent = parent
	return gradient
end

function UITheme.applyPanelStyle(frame: Frame, options: PanelStyleOptions?)
	local cornerRadius = UIThemeTokens.CORNERS.panel
	local transparency = 0
	local rimColor: Color3? = nil
	if options ~= nil then
		if options.corner ~= nil then
			cornerRadius = options.corner
		end
		if options.transparency ~= nil then
			transparency = options.transparency
		end
		rimColor = options.rimColor
	end

	frame.BorderSizePixel = 0
	frame.BackgroundTransparency = transparency
	UITheme.applyVerticalGradient(frame, UIThemeTokens.COLORS.SurfacePanelTop, nil, UIThemeTokens.COLORS.SurfacePanel)
	UITheme.applyCorner(frame, cornerRadius)
	UITheme.applyStroke(frame, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.outer, 0)

	-- Rim is a child Frame. Put UIListLayout / UIGridLayout on an inner body, not on `frame`.
	if rimColor ~= nil then
		local rim = Instance.new("Frame")
		rim.Name = "Rim"
		rim.BackgroundTransparency = 1
		rim.BorderSizePixel = 0
		rim.Active = false
		rim.Selectable = false
		rim.Size = UDim2.new(1, -4, 1, -4)
		rim.Position = UDim2.fromOffset(2, 2)
		rim.ZIndex = 1
		UITheme.applyCorner(rim, math.max(0, cornerRadius - 2))
		UITheme.applyStroke(rim, rimColor, UIThemeTokens.STROKES.rim, 0)
		rim.Parent = frame
	end
end

function UITheme.applyGlossOverlay(parent: GuiObject, radius: number, topTransparency: number?): Frame
	local shine = if topTransparency ~= nil then topTransparency else 0.72
	if shine ~= shine or shine < 0 or shine > 1 then
		shine = 0.72
	end

	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.BackgroundColor3 = WHITE
	gloss.BackgroundTransparency = 0
	gloss.BorderSizePixel = 0
	gloss.Size = UDim2.new(1, 0, 0.46, 0)
	gloss.Active = false
	gloss.Selectable = false
	gloss.ZIndex = parent.ZIndex + 1
	gloss.Parent = parent
	UITheme.applyCorner(gloss, radius)

	local fade = Instance.new("UIGradient")
	fade.Name = "GlossGradient"
	fade.Rotation = 90
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, shine),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = gloss
	return gloss
end

return UITheme
