--!strict
-- 5-grade item / egg / pet slot. Labels are passed in by the caller.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local UITheme = require(script.Parent.Parent.UITheme)

local GradeCard = {}

export type GradeCardOptions = {
	name: string,
	parent: Instance,
	size: UDim2?,
	layoutOrder: number?,
	gradeId: number,
	gradeLabel: string,
	title: string,
	statText: string?,
	onActivated: (() -> ())?,
}

export type GradeCardHandle = {
	root: GuiObject,
	iconImage: ImageLabel,
	setGrade: (self: GradeCardHandle, gradeId: number, gradeLabel: string) -> (),
	setTitle: (self: GradeCardHandle, title: string) -> (),
	setStatText: (self: GradeCardHandle, statText: string?) -> (),
	destroy: (self: GradeCardHandle) -> (),
}

local PADDING = 12
local BADGE_HEIGHT = 28
local TITLE_HEIGHT = 28
local STAT_HEIGHT = 24

function GradeCard.create(options: GradeCardOptions): GradeCardHandle
	local destroyed = false
	local connections: { RBXScriptConnection } = {}

	local root = Instance.new("Frame")
	root.Name = options.name
	root.Size = if options.size ~= nil then options.size else UDim2.fromOffset(220, 280)
	root.BorderSizePixel = 0
	root.Active = false
	if options.layoutOrder ~= nil then
		root.LayoutOrder = options.layoutOrder
	end
	UITheme.applyVerticalGradient(root, UIThemeTokens.COLORS.SurfacePanelTop, nil, UIThemeTokens.COLORS.SurfaceCard)
	UITheme.applyCorner(root, UIThemeTokens.CORNERS.card)
	local borderStroke =
		UITheme.applyStroke(root, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.gradeBorder, 0)

	local badge = Instance.new("Frame")
	badge.Name = "GradeBadge"
	badge.Position = UDim2.fromOffset(PADDING, PADDING)
	badge.Size = UDim2.new(1, -PADDING * 2, 0, BADGE_HEIGHT)
	badge.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
	badge.BorderSizePixel = 0
	badge.Active = false
	badge.ZIndex = 2
	UITheme.applyCorner(badge, UIThemeTokens.CORNERS.badge)
	local badgeStroke =
		UITheme.applyStroke(badge, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.rim, 0)
	badge.Parent = root

	local badgeLabel = Instance.new("TextLabel")
	badgeLabel.Name = "GradeLabel"
	badgeLabel.BackgroundTransparency = 1
	badgeLabel.Size = UDim2.fromScale(1, 1)
	badgeLabel.Font = Enum.Font.GothamBold
	badgeLabel.TextXAlignment = Enum.TextXAlignment.Center
	badgeLabel.TextYAlignment = Enum.TextYAlignment.Center
	badgeLabel.Text = ""
	badgeLabel.Active = false
	ResponsiveCanvas.fitText(badgeLabel, 20, 12)
	UITheme.applyStroke(badgeLabel, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)
	badgeLabel.Parent = badge

	local iconTop = PADDING + BADGE_HEIGHT + 8
	local iconBottom = PADDING + STAT_HEIGHT + TITLE_HEIGHT + 14
	local iconHolder = Instance.new("Frame")
	iconHolder.Name = "IconHolder"
	iconHolder.Position = UDim2.fromOffset(PADDING, iconTop)
	iconHolder.Size = UDim2.new(1, -PADDING * 2, 1, -(iconTop + iconBottom))
	iconHolder.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
	iconHolder.BorderSizePixel = 0
	iconHolder.Active = false
	iconHolder.ZIndex = 2
	UITheme.applyCorner(iconHolder, UIThemeTokens.CORNERS.inset)
	iconHolder.Parent = root

	local iconImage = Instance.new("ImageLabel")
	iconImage.Name = "Icon"
	iconImage.AnchorPoint = Vector2.new(0.5, 0.5)
	iconImage.Position = UDim2.fromScale(0.5, 0.5)
	iconImage.Size = UDim2.fromScale(0.84, 0.84)
	iconImage.BackgroundTransparency = 1
	iconImage.BorderSizePixel = 0
	iconImage.ScaleType = Enum.ScaleType.Fit
	iconImage.Image = ""
	iconImage.Active = false
	iconImage.Parent = iconHolder

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.AnchorPoint = Vector2.new(0, 1)
	titleLabel.Position = UDim2.new(0, PADDING, 1, -(PADDING + STAT_HEIGHT + 6))
	titleLabel.Size = UDim2.new(1, -PADDING * 2, 0, TITLE_HEIGHT)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextXAlignment = Enum.TextXAlignment.Center
	titleLabel.TextYAlignment = Enum.TextYAlignment.Center
	titleLabel.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
	titleLabel.Text = options.title
	titleLabel.Active = false
	titleLabel.ZIndex = 2
	ResponsiveCanvas.fitText(titleLabel, 24, 14)
	UITheme.applyStroke(titleLabel, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)
	titleLabel.Parent = root

	local statLabel = Instance.new("TextLabel")
	statLabel.Name = "Stat"
	statLabel.AnchorPoint = Vector2.new(0, 1)
	statLabel.Position = UDim2.new(0, PADDING, 1, -PADDING)
	statLabel.Size = UDim2.new(1, -PADDING * 2, 0, STAT_HEIGHT)
	statLabel.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
	statLabel.BorderSizePixel = 0
	statLabel.Font = Enum.Font.GothamBold
	statLabel.TextXAlignment = Enum.TextXAlignment.Center
	statLabel.TextYAlignment = Enum.TextYAlignment.Center
	statLabel.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
	statLabel.Text = ""
	statLabel.Visible = false
	statLabel.Active = false
	statLabel.ZIndex = 2
	ResponsiveCanvas.fitText(statLabel, 20, 12)
	UITheme.applyCorner(statLabel, UIThemeTokens.CORNERS.badge)
	statLabel.Parent = root

	local function applyGrade(gradeId: number, gradeLabel: string)
		local style = UIThemeTokens.getGradeStyle(gradeId)
		local borderColor = UITheme.color(style.borderHex)
		borderStroke.Color = borderColor
		badgeStroke.Color = borderColor
		badgeLabel.TextColor3 = UITheme.color(style.textHex)
		badgeLabel.Text = gradeLabel
	end

	local function applyStat(statText: string?)
		if statText == nil or statText == "" then
			statLabel.Visible = false
			statLabel.Text = ""
			return
		end
		statLabel.Visible = true
		statLabel.Text = statText
	end

	applyGrade(options.gradeId, options.gradeLabel)
	applyStat(options.statText)

	if options.onActivated ~= nil then
		local activated = options.onActivated
		local hit = Instance.new("TextButton")
		hit.Name = "Hit"
		hit.Size = UDim2.fromScale(1, 1)
		hit.BackgroundTransparency = 1
		hit.BorderSizePixel = 0
		hit.Text = ""
		hit.AutoButtonColor = false
		hit.ZIndex = 5
		ResponsiveCanvas.fitText(hit, 20, 12)
		hit.Parent = root
		table.insert(
			connections,
			hit.Activated:Connect(function()
				if not destroyed then
					activated()
				end
			end)
		)
	end

	root.Parent = options.parent

	return {
		root = root,
		iconImage = iconImage,
		setGrade = function(_self: GradeCardHandle, gradeId: number, gradeLabel: string)
			applyGrade(gradeId, gradeLabel)
		end,
		setTitle = function(_self: GradeCardHandle, title: string)
			titleLabel.Text = title
		end,
		setStatText = function(_self: GradeCardHandle, statText: string?)
			applyStat(statText)
		end,
		destroy = function(_self: GradeCardHandle)
			if destroyed then
				return
			end
			destroyed = true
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

return GradeCard
