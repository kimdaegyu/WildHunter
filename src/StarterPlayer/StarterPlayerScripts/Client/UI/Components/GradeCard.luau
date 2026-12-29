--!strict
-- 5-grade item / egg / pet slot rendered on crisp 9-Slice skins (SlotGrade1..5 / SlotEmpty / SlotSelected).
-- Labels are passed in by the caller. `create` is the tall pet/egg card; `createSlot` is the square gear tile.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EquipIconUtil = require(ReplicatedStorage.Core.EquipIconUtil)
local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local UITheme = require(script.Parent.Parent.UITheme)
local UiMotion = require(script.Parent.Parent.UiMotion)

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

export type SlotTileOptions = {
	name: string,
	parent: Instance,
	size: UDim2?,
	layoutOrder: number?,
	-- Keep the tile 1:1 (UIAspectRatioConstraint) inside grid / list layouts.
	square: boolean?,
	-- nil or 0 renders the empty slot frame.
	gradeId: number?,
	-- EquipIconUtil sprite id (weapon / armor / accessory template id) for occupied slots.
	templateId: number?,
	-- HudIconUtil.EmptySlotBySlot id: faded silhouette shown when the slot is empty.
	emptyIconId: number?,
	-- Tiny muted caption under the silhouette so players recognise every empty slot.
	slotLabel: string?,
	selected: boolean?,
	equipped: boolean?,
	locked: boolean?,
	onActivated: (() -> ())?,
}

export type SlotTileHandle = {
	root: ImageButton,
	iconImage: ImageLabel,
	setSelected: (self: SlotTileHandle, selected: boolean) -> (),
	destroy: (self: SlotTileHandle) -> (),
}

local PADDING = 12
local BADGE_HEIGHT = 28
local TITLE_HEIGHT = 28
local STAT_HEIGHT = 24

local OCCUPIED_ICON_SCALE = 0.74
local EMPTY_ICON_SCALE = 0.6
local EMPTY_ICON_TRANSPARENCY = 0.25
local HOVER_TRANSPARENCY = 0.72
local TILE_HOVER_SCALE = 1.08
local BADGE_SCALE = 0.3

local function newBadgeBase(parent: GuiObject, name: string, anchorX: number): Frame
	local badge = Instance.new("Frame")
	badge.Name = name
	badge.AnchorPoint = Vector2.new(anchorX, 0)
	badge.Size = UDim2.fromScale(BADGE_SCALE, BADGE_SCALE)
	badge.BorderSizePixel = 0
	badge.Active = false
	badge.ZIndex = 8
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = 1
	ratio.Parent = badge
	badge.Parent = parent
	return badge
end

function GradeCard.createSlot(options: SlotTileOptions): SlotTileHandle
	local destroyed = false
	local connections: { RBXScriptConnection } = {}
	local hoverTween: Tween? = nil
	local occupied = options.gradeId ~= nil and options.gradeId >= 1

	local root = Instance.new("ImageButton")
	root.Name = options.name
	root.Size = if options.size ~= nil then options.size else UDim2.fromOffset(96, 96)
	root.AutoButtonColor = false
	root.Active = options.onActivated ~= nil
	root.BorderSizePixel = 0
	if options.layoutOrder ~= nil then
		root.LayoutOrder = options.layoutOrder
	end
	local frameKey: UITheme.SkinKey = if occupied then UITheme.gradeSkinKey(options.gradeId) else "SlotEmpty"
	UITheme.applySkin(root, frameKey)
	if options.square == true then
		local ratio = Instance.new("UIAspectRatioConstraint")
		ratio.AspectRatio = 1
		ratio.Parent = root
	end

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Active = false
	icon.ZIndex = 3
	local iconRatio = Instance.new("UIAspectRatioConstraint")
	iconRatio.AspectRatio = 1
	iconRatio.Parent = icon

	if occupied then
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromScale(OCCUPIED_ICON_SCALE, OCCUPIED_ICON_SCALE)
		if options.templateId == nil or not EquipIconUtil.apply(icon, options.templateId) then
			icon.Image = ""
		end
	else
		local hasLabel = options.slotLabel ~= nil and options.slotLabel ~= ""
		icon.Position = UDim2.fromScale(0.5, if hasLabel then 0.44 else 0.5)
		icon.Size = UDim2.fromScale(EMPTY_ICON_SCALE, EMPTY_ICON_SCALE)
		if options.emptyIconId == nil or not HudIconUtil.applyIcon(icon, options.emptyIconId) then
			icon.Image = ""
		end
		icon.ImageTransparency = EMPTY_ICON_TRANSPARENCY
	end
	icon.Parent = root

	local tileScale = Instance.new("UIScale")
	tileScale.Name = "TileScale"
	tileScale.Scale = 1
	tileScale.Parent = icon

	if not occupied and options.slotLabel ~= nil and options.slotLabel ~= "" then
		local caption = Instance.new("TextLabel")
		caption.Name = "SlotLabel"
		caption.AnchorPoint = Vector2.new(0.5, 1)
		caption.Position = UDim2.fromScale(0.5, 0.94)
		caption.Size = UDim2.fromScale(0.86, 0.2)
		caption.BackgroundTransparency = 1
		caption.Font = Enum.Font.GothamBold
		caption.Text = options.slotLabel
		caption.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextMuted)
		caption.TextTransparency = 0.15
		caption.TextXAlignment = Enum.TextXAlignment.Center
		caption.TextYAlignment = Enum.TextYAlignment.Center
		caption.Active = false
		caption.ZIndex = 4
		ResponsiveCanvas.fitText(caption, 16, 8)
		caption.Parent = root
	end

	local hover = Instance.new("Frame")
	hover.Name = "Hover"
	hover.Size = UDim2.fromScale(1, 1)
	hover.BackgroundColor3 = Color3.new(1, 1, 1)
	hover.BackgroundTransparency = 1
	hover.BorderSizePixel = 0
	hover.Active = false
	hover.ZIndex = 5
	UITheme.applyCorner(hover, UIThemeTokens.CORNERS.inset)
	hover.Parent = root

	local selectedRing = Instance.new("ImageLabel")
	selectedRing.Name = "Selected"
	selectedRing.Size = UDim2.fromScale(1, 1)
	selectedRing.BorderSizePixel = 0
	selectedRing.Active = false
	selectedRing.ZIndex = 7
	UITheme.applySkin(selectedRing, "SlotSelected")
	selectedRing.Visible = options.selected == true
	selectedRing.Parent = root

	local equipped = options.equipped == true and occupied
	local locked = options.locked == true and occupied
	if equipped then
		local badge = newBadgeBase(root, "EquippedBadge", 1)
		badge.Position = UDim2.fromScale(0.97, 0.03)
		badge.BackgroundColor3 = UITheme.color(UITheme.EQUIPPED_BADGE_HEX)
		UITheme.applyCorner(badge, 6)
		UITheme.applyStroke(badge, UITheme.color(UIThemeTokens.COLORS.StrokeDark), 2, 0)
		local letter = Instance.new("TextLabel")
		letter.Name = "Letter"
		letter.Size = UDim2.fromScale(1, 1)
		letter.BackgroundTransparency = 1
		letter.Font = Enum.Font.GothamBlack
		letter.Text = "E"
		letter.TextColor3 = Color3.new(1, 1, 1)
		letter.TextXAlignment = Enum.TextXAlignment.Center
		letter.TextYAlignment = Enum.TextYAlignment.Center
		letter.Active = false
		letter.ZIndex = 9
		ResponsiveCanvas.fitText(letter, 18, 8)
		letter.Parent = badge
	end
	if locked then
		local lockBadge = newBadgeBase(root, "LockBadge", 1)
		lockBadge.BackgroundTransparency = 1
		-- Offset beside the "E" badge when the item is both equipped and locked.
		lockBadge.Position = UDim2.fromScale(if equipped then 0.97 - BADGE_SCALE - 0.02 else 0.97, 0.03)
		local lockIcon = Instance.new("ImageLabel")
		lockIcon.Name = "LockIcon"
		lockIcon.Size = UDim2.fromScale(1, 1)
		lockIcon.BackgroundTransparency = 1
		lockIcon.BorderSizePixel = 0
		lockIcon.ScaleType = Enum.ScaleType.Fit
		lockIcon.Active = false
		lockIcon.ZIndex = 9
		if HudIconUtil.applyIcon(lockIcon, HudIconUtil.Ids.UiLock) then
			lockIcon.Parent = lockBadge
		else
			lockIcon:Destroy()
			lockBadge:Destroy()
		end
	end

	local function cancelHoverTween()
		local tween = hoverTween
		hoverTween = nil
		if tween ~= nil then
			tween:Cancel()
		end
	end

	local function tweenTile(goal: number)
		if destroyed then
			return
		end
		cancelHoverTween()
		hoverTween = UiMotion.tweenScale(tileScale, goal, UIThemeTokens.MOTION.hoverSec, Enum.EasingStyle.Back)
	end

	table.insert(
		connections,
		root.MouseEnter:Connect(function()
			if destroyed then
				return
			end
			hover.BackgroundTransparency = HOVER_TRANSPARENCY
			root.ImageColor3 = Color3.new(1, 1, 1)
			tweenTile(TILE_HOVER_SCALE)
			UiMotion.tryPlayHoverSfx()
		end)
	)
	table.insert(
		connections,
		root.MouseLeave:Connect(function()
			if destroyed then
				return
			end
			hover.BackgroundTransparency = 1
			tweenTile(1)
		end)
	)

	if options.onActivated ~= nil then
		local activated = options.onActivated
		table.insert(
			connections,
			root.Activated:Connect(function()
				if not destroyed then
					activated()
				end
			end)
		)
	end

	root.Parent = options.parent

	return {
		root = root,
		iconImage = icon,
		setSelected = function(_self: SlotTileHandle, selected: boolean)
			selectedRing.Visible = selected
		end,
		destroy = function(_self: SlotTileHandle)
			if destroyed then
				return
			end
			destroyed = true
			cancelHoverTween()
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

function GradeCard.create(options: GradeCardOptions): GradeCardHandle
	local destroyed = false
	local connections: { RBXScriptConnection } = {}

	local root = UITheme.createSlotFrame(options.name, nil, options.gradeId)
	root.Size = if options.size ~= nil then options.size else UDim2.fromOffset(220, 280)
	if options.layoutOrder ~= nil then
		root.LayoutOrder = options.layoutOrder
	end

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
		UITheme.applySkin(root, UITheme.gradeSkinKey(gradeId))
		badgeStroke.Color = UITheme.color(style.borderHex)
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
