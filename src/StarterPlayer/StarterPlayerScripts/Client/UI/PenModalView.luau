--!strict
-- Full-safe Beasts / Cages modal. Widgets live here so PenRosterController stays under Luau's register limit.
-- Every player-facing string is passed in already localized.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local MonsterIconUtil = require(ReplicatedStorage.Core.MonsterIconUtil)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local UITheme = require(script.Parent.UITheme)
local GradeCard = require(script.Parent.Components.GradeCard)
local PopButton = require(script.Parent.Components.PopButton)

local PenModalView = {}

export type PenTabId = "Beasts" | "Cages"

export type BeastTileModel = {
	uid: string,
	monsterId: number,
	gradeId: number,
	name: string,
	goldText: string,
	locked: boolean,
	selected: boolean,
}

export type CageTileModel = {
	uid: string,
	gradeId: number,
	gradeText: string,
	gradeColor: string,
	selected: boolean,
}

export type EggSlotModel = {
	occupied: boolean,
	gradeId: number?,
	countdown: string,
	ready: boolean,
	progress: number,
	uid: string?,
}

export type IncomeRowModel = {
	label: string,
	value: string,
	valueColor: string,
	iconId: number,
}

export type PossibleBeastModel = {
	monsterId: number,
	name: string,
	pctText: string,
}

export type ChoiceModel = {
	gradeId: number,
	text: string,
	enabled: boolean,
}

export type LayoutModel = {
	modalTop: number,
	modalWidth: number,
	modalHeight: number,
	leftWidth: number,
	rightWidth: number,
	gap: number,
	beastTile: number,
	beastColumns: number,
	cageTile: number,
	cageColumns: number,
	incubatingSlot: number,
}

export type PenModalModel = {
	open: boolean,
	tab: PenTabId,
	layout: LayoutModel,
	header: {
		beastsText: string,
		cagesText: string,
		cageBadge: string?,
		cageBadgeFull: boolean,
		goldText: string,
		deployedText: string,
		penCagesText: string,
		bagText: string,
	},
	beasts: {
		deployedTitle: string,
		penLevelText: string,
		autoBestText: string,
		storageTitle: string,
		sortText: string,
		batchText: string,
		emptyStorage: string,
		swapText: string?,
		cancelSwapText: string,
		deployed: { BeastTileModel },
		slotCount: number,
		storage: { BeastTileModel },
		storageCells: number,
	},
	cages: {
		incubatingTitle: string,
		bagTitle: string,
		sortText: string,
		sortNewest: boolean,
		emptyBag: string,
		slots: { EggSlotModel },
		bag: { CageTileModel },
		bagCells: number,
	},
	beastInspector: {
		empty: boolean,
		emptyText: string,
		uid: string?,
		monsterId: number,
		gradeId: number,
		name: string,
		gradeText: string,
		gradeColor: string,
		statusText: string,
		deployed: boolean,
		locked: boolean,
		incomeTitle: string,
		rows: { IncomeRowModel },
		showCompare: boolean,
		compareLabel: string,
		compareValue: string,
		compareColor: string,
		leftText: string,
		leftVariant: string,
		leftAction: string,
		leftEnabled: boolean,
		rightText: string,
		rightVariant: string,
		rightAction: string,
		rightEnabled: boolean,
	},
	cageInspector: {
		empty: boolean,
		emptyText: string,
		uid: string?,
		gradeId: number,
		name: string,
		gradeText: string,
		gradeColor: string,
		insideText: string,
		detailsTitle: string,
		guaranteedLabel: string,
		guaranteedValue: string,
		tameLabel: string,
		tameValue: string,
		possibleTitle: string,
		possible: { PossibleBeastModel },
		placeText: string,
		placeEnabled: boolean,
		slotsNote: string,
	},
	batch: {
		open: boolean,
		title: string,
		body: string,
		choices: { ChoiceModel },
	},
}

export type PenModalCallbacks = {
	onClose: () -> (),
	onTab: (PenTabId) -> (),
	onBeastSort: () -> (),
	onCageSort: () -> (),
	onAutoBest: () -> (),
	onBatchOpen: () -> (),
	onBatchClose: () -> (),
	onBatchGrade: (number) -> (),
	onSelectBeast: (string) -> (),
	onSelectCage: (string) -> (),
	onAction: (string, string) -> (),
	onToggleLock: (string, boolean) -> (),
}

export type PenModalHandle = {
	apply: (self: PenModalHandle, model: PenModalModel) -> (),
	setCountdowns: (self: PenModalHandle, slots: { EggSlotModel }) -> (),
	showToast: (self: PenModalHandle, text: string, colorHex: string) -> (),
	isOpen: (self: PenModalHandle) -> boolean,
	destroy: (self: PenModalHandle) -> (),
}

local textPrimary = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
local textMuted = UITheme.color(UIThemeTokens.COLORS.TextMuted)
local accentEmerald = UITheme.color(UIThemeTokens.COLORS.AccentEmerald)
local accentCrimson = UITheme.color(UIThemeTokens.COLORS.AccentCrimson)
local accentAmber = UITheme.color(UIThemeTokens.COLORS.AccentAmber)
local accentGold = UITheme.color(UIThemeTokens.COLORS.AccentGold)
local accentCyan = UITheme.color(UIThemeTokens.COLORS.AccentCyan)
local headerSlate = UITheme.color("#151E32")
local headerRule = UITheme.color("#090D16")

local function makeLabel(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	maxSize: number,
	xAlign: Enum.TextXAlignment
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Position = position
	label.Size = size
	label.Font = Enum.Font.GothamBold
	label.Text = ""
	label.TextXAlignment = xAlign
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = textPrimary
	label.AutoLocalize = false
	label.ZIndex = 5
	ResponsiveCanvas.fitText(label, maxSize, 8)
	label.Parent = parent
	return label
end

local function trackButton(
	list: { PopButton.PopButtonHandle },
	handle: PopButton.PopButtonHandle
): PopButton.PopButtonHandle
	handle.button.AutoLocalize = false
	table.insert(list, handle)
	return handle
end

local function mountIcon(parent: Instance, iconId: number, sizePx: number, zIndex: number): ImageLabel
	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromOffset(sizePx, sizePx)
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Active = false
	icon.ZIndex = zIndex
	icon.Parent = parent
	if not HudIconUtil.applyIcon(icon, iconId) then
		icon.Visible = false
	end
	return icon
end

local function makeScroll(parent: Instance): (ScrollingFrame, UIGridLayout)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Grid"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = 0
	scroll.ZIndex = 3
	scroll.Parent = parent
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = scroll
	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.FillDirection = Enum.FillDirection.Horizontal
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Left
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll
	return scroll, grid
end

local function clearTiles(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") and child.Name == "Tile" then
			child:Destroy()
		end
	end
end

local function asVariant(value: string): UIThemeTokens.ButtonVariant
	if value == "Primary" or value == "Action" or value == "Danger" or value == "Reward" or value == "Neutral" then
		return value
	end
	return "Neutral"
end

local function pointInside(gui: GuiObject, x: number, y: number): boolean
	local origin = gui.AbsolutePosition
	local size = gui.AbsoluteSize
	return x >= origin.X and y >= origin.Y and x <= origin.X + size.X and y <= origin.Y + size.Y
end

type CardHandle = {
	root: ImageLabel,
	title: TextLabel,
	actions: Frame,
	inset: ImageLabel,
	scroll: ScrollingFrame?,
	grid: UIGridLayout?,
}

local function makeCard(parent: Instance, name: string, withGrid: boolean): CardHandle
	local root = UITheme.createPanel("Card", name, parent)
	root.ZIndex = 2
	local title =
		makeLabel(root, "Title", UDim2.fromOffset(12, 0), UDim2.new(1, -348, 0, 44), 20, Enum.TextXAlignment.Left)
	title.Font = Enum.Font.GothamBlack
	title.TextColor3 = UITheme.color(UITheme.SECTION_HEX)
	local actions = Instance.new("Frame")
	actions.Name = "HeaderActions"
	actions.BackgroundTransparency = 1
	actions.BorderSizePixel = 0
	actions.AnchorPoint = Vector2.new(1, 0.5)
	actions.Position = UDim2.new(1, -8, 0, 22)
	actions.Size = UDim2.fromOffset(330, 36)
	actions.ZIndex = 4
	actions.Parent = root
	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.HorizontalAlignment = Enum.HorizontalAlignment.Right
	row.VerticalAlignment = Enum.VerticalAlignment.Center
	row.Padding = UDim.new(0, 8)
	row.SortOrder = Enum.SortOrder.LayoutOrder
	row.Parent = actions
	local inset = UITheme.createPanel("Inset", "Inset", root)
	inset.Position = UDim2.fromOffset(10, 44)
	inset.Size = UDim2.new(1, -20, 1, -54)
	inset.ZIndex = 3
	local scroll: ScrollingFrame? = nil
	local grid: UIGridLayout? = nil
	if withGrid then
		scroll, grid = makeScroll(inset)
	end
	return {
		root = root,
		title = title,
		actions = actions,
		inset = inset,
		scroll = scroll,
		grid = grid,
	}
end

local function addNameLabel(parent: Instance, text: string, color: Color3)
	local name =
		makeLabel(parent, "Caption", UDim2.new(0.5, 0, 1, -4), UDim2.new(1, -8, 0, 18), 16, Enum.TextXAlignment.Center)
	name.AnchorPoint = Vector2.new(0.5, 1)
	name.Text = text
	name.TextColor3 = color
	name.ZIndex = 6
end

local function addBeastTile(
	parent: Instance,
	tile: BeastTileModel,
	order: number,
	deployed: boolean,
	onSelect: (string) -> ()
)
	local host = Instance.new("Frame")
	host.Name = "Tile"
	host.BackgroundTransparency = 1
	host.BorderSizePixel = 0
	host.LayoutOrder = order
	host.ZIndex = 4
	host.Parent = parent
	local uid = tile.uid
	local slot = GradeCard.createSlot({
		name = "Slot",
		parent = host,
		gradeId = tile.gradeId,
		selected = tile.selected,
		equipped = deployed,
		locked = tile.locked,
		onActivated = function()
			onSelect(uid)
		end,
	})
	slot.root.Size = UDim2.new(1, 0, 1, -26)
	slot.root.ClipsDescendants = true
	MonsterIconUtil.apply(slot.iconImage, tile.monsterId)
	addNameLabel(slot.root, tile.name, Color3.new(1, 1, 1))
	local pill = Instance.new("Frame")
	pill.Name = "Gold"
	pill.AnchorPoint = Vector2.new(0.5, 1)
	pill.Position = UDim2.new(0.5, 0, 1, 0)
	pill.Size = UDim2.new(0.92, 0, 0, 22)
	pill.BackgroundColor3 = headerSlate
	pill.BorderSizePixel = 0
	pill.ZIndex = 5
	UITheme.applyCorner(pill, 8)
	pill.Parent = host
	local gold = makeLabel(pill, "Value", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 16, Enum.TextXAlignment.Center)
	gold.Text = tile.goldText
	gold.TextColor3 = accentGold
	gold.ZIndex = 6
end

local function addEmptyBeast(parent: Instance, order: number)
	local host = Instance.new("Frame")
	host.Name = "Tile"
	host.BackgroundTransparency = 1
	host.BorderSizePixel = 0
	host.LayoutOrder = order
	host.Parent = parent
	local slot = GradeCard.createSlot({
		name = "Slot",
		parent = host,
		emptyIconId = HudIconUtil.Ids.Beasts,
	})
	slot.root.Size = UDim2.new(1, 0, 1, -26)
	slot.iconImage.ImageTransparency = 0.62
end

local function addCageTile(parent: Instance, tile: CageTileModel, order: number, onSelect: (string) -> ())
	local uid = tile.uid
	local slot = GradeCard.createSlot({
		name = "Tile",
		parent = parent,
		gradeId = tile.gradeId,
		selected = tile.selected,
		layoutOrder = order,
		onActivated = function()
			onSelect(uid)
		end,
	})
	slot.root.Size = UDim2.fromScale(1, 1)
	slot.root.ClipsDescendants = true
	local iconId = HudIconUtil.CageIconByGrade[tile.gradeId]
	if iconId ~= nil then
		HudIconUtil.applyIcon(slot.iconImage, iconId)
	end
	addNameLabel(slot.root, tile.gradeText, UITheme.color(tile.gradeColor))
end

local function addEmptyCage(parent: Instance, order: number)
	local slot = GradeCard.createSlot({
		name = "Tile",
		parent = parent,
		emptyIconId = HudIconUtil.Ids.UiCageTab,
		layoutOrder = order,
	})
	slot.root.Size = UDim2.fromScale(1, 1)
	slot.iconImage.ImageTransparency = 0.72
end

type EggWidgets = {
	label: TextLabel,
	fill: Frame,
}

local function addEggSlot(parent: Instance, slotModel: EggSlotModel, order: number, sizePx: number): EggWidgets
	local host = Instance.new("Frame")
	host.Name = "Tile"
	host.BackgroundTransparency = 1
	host.BorderSizePixel = 0
	host.LayoutOrder = order
	host.Size = UDim2.fromOffset(sizePx, sizePx)
	host.Parent = parent
	local slot = GradeCard.createSlot({
		name = "Slot",
		parent = host,
		gradeId = if slotModel.occupied then slotModel.gradeId else nil,
		emptyIconId = if slotModel.occupied then nil else HudIconUtil.Ids.UiCageTab,
	})
	slot.root.Size = UDim2.fromScale(1, 1)
	slot.root.ClipsDescendants = true
	if slotModel.occupied then
		local iconId = if slotModel.gradeId ~= nil then HudIconUtil.CageIconByGrade[slotModel.gradeId] else nil
		if iconId ~= nil then
			HudIconUtil.applyIcon(slot.iconImage, iconId)
		end
	else
		slot.iconImage.ImageTransparency = 0.72
	end
	local track = Instance.new("Frame")
	track.Name = "Bar"
	track.AnchorPoint = Vector2.new(0.5, 1)
	track.Position = UDim2.new(0.5, 0, 1, -6)
	track.Size = UDim2.new(0.78, 0, 0, 5)
	track.BackgroundColor3 = headerRule
	track.BorderSizePixel = 0
	track.Visible = slotModel.occupied
	track.ZIndex = 6
	UITheme.applyCorner(track, 3)
	track.Parent = slot.root
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.new(math.clamp(slotModel.progress, 0, 1), 0, 1, 0)
	fill.BackgroundColor3 = if slotModel.ready then accentEmerald else accentCyan
	fill.BorderSizePixel = 0
	fill.ZIndex = 7
	UITheme.applyCorner(fill, 3)
	fill.Parent = track
	local label = makeLabel(
		slot.root,
		"Countdown",
		UDim2.new(0.5, 0, 1, -14),
		UDim2.new(1, -6, 0, 16),
		14,
		Enum.TextXAlignment.Center
	)
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Text = slotModel.countdown
	label.TextColor3 = if slotModel.ready then accentEmerald else accentAmber
	label.Visible = slotModel.occupied
	label.ZIndex = 7
	return {
		label = label,
		fill = fill,
	}
end

local function decorateTab(handle: PopButton.PopButtonHandle, iconId: number)
	handle.button.TextXAlignment = Enum.TextXAlignment.Left
	local padding = handle.button:FindFirstChildOfClass("UIPadding")
	if padding ~= nil and padding:IsA("UIPadding") then
		padding.PaddingLeft = UDim.new(0, 40)
	end
	local icon = mountIcon(handle.button, iconId, 26, 6)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 10, 0.5, -2)
end

type HeaderHandle = {
	beastsTab: PopButton.PopButtonHandle,
	cagesTab: PopButton.PopButtonHandle,
	cageBadge: Frame,
	cageBadgeText: TextLabel,
	goldText: TextLabel,
	deployedText: TextLabel,
	penCagesText: TextLabel,
	bagText: TextLabel,
	beastPills: { GuiObject },
	cagePills: { GuiObject },
}

local function makeHeaderPill(parent: Instance, name: string, iconId: number, width: number, order: number): TextLabel
	local pill = UITheme.createPanel("Inset", name, parent)
	pill.LayoutOrder = order
	pill.Size = UDim2.fromOffset(width, 44)
	pill.ZIndex = 4
	if iconId > 0 then
		local icon = mountIcon(pill, iconId, 26, 5)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 22, 0.5, 0)
	end
	local label = makeLabel(
		pill,
		"Value",
		UDim2.fromOffset(if iconId > 0 then 40 else 8, 0),
		UDim2.new(1, if iconId > 0 then -48 else -16, 1, 0),
		20,
		Enum.TextXAlignment.Center
	)
	label.TextColor3 = textPrimary
	return label
end

local function buildHeader(
	window: Instance,
	callbacks: PenModalCallbacks,
	buttons: { PopButton.PopButtonHandle }
): HeaderHandle
	local ui = {} :: HeaderHandle
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Position = UDim2.fromOffset(10, 8)
	header.Size = UDim2.new(1, -20, 0, 72)
	header.BackgroundColor3 = headerSlate
	header.BorderSizePixel = 0
	header.ZIndex = 5
	UITheme.applyCorner(header, 14)
	header.Parent = window
	local rule = Instance.new("Frame")
	rule.Name = "Rule"
	rule.AnchorPoint = Vector2.new(0, 1)
	rule.Position = UDim2.new(0, 8, 1, 0)
	rule.Size = UDim2.new(1, -16, 0, 2)
	rule.BackgroundColor3 = headerRule
	rule.BorderSizePixel = 0
	rule.ZIndex = 6
	rule.Parent = header

	ui.beastsTab = trackButton(
		buttons,
		PopButton.create({
			name = "BeastsTab",
			parent = header,
			position = UDim2.fromOffset(12, 12),
			size = UDim2.fromOffset(168, 48),
			variant = "Primary",
			maxTextSize = 24,
			minTextSize = 8,
			onActivated = function()
				callbacks.onTab("Beasts")
			end,
		})
	)
	decorateTab(ui.beastsTab, HudIconUtil.Ids.Beasts)
	ui.cagesTab = trackButton(
		buttons,
		PopButton.create({
			name = "CagesTab",
			parent = header,
			position = UDim2.fromOffset(188, 12),
			size = UDim2.fromOffset(168, 48),
			variant = "Neutral",
			maxTextSize = 24,
			minTextSize = 8,
			onActivated = function()
				callbacks.onTab("Cages")
			end,
		})
	)
	decorateTab(ui.cagesTab, HudIconUtil.Ids.UiCageTab)
	ui.cageBadge = Instance.new("Frame")
	ui.cageBadge.Name = "Count"
	ui.cageBadge.AnchorPoint = Vector2.new(1, 0)
	ui.cageBadge.Position = UDim2.new(1, 8, 0, -6)
	ui.cageBadge.Size = UDim2.fromOffset(22, 22)
	ui.cageBadge.BackgroundColor3 = accentCyan
	ui.cageBadge.BorderSizePixel = 0
	ui.cageBadge.Visible = false
	ui.cageBadge.ZIndex = 8
	UITheme.applyCorner(ui.cageBadge, 11)
	ui.cageBadge.Parent = ui.cagesTab.root
	ui.cageBadgeText =
		makeLabel(ui.cageBadge, "Value", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 14, Enum.TextXAlignment.Center)
	ui.cageBadgeText.TextColor3 = Color3.new(1, 1, 1)
	ui.cageBadgeText.ZIndex = 9

	local pills = Instance.new("Frame")
	pills.Name = "Pills"
	pills.BackgroundTransparency = 1
	pills.AnchorPoint = Vector2.new(1, 0.5)
	pills.Position = UDim2.new(1, -72, 0.5, 0)
	pills.Size = UDim2.fromOffset(460, 44)
	pills.ZIndex = 5
	pills.Parent = header
	local pillRow = Instance.new("UIListLayout")
	pillRow.FillDirection = Enum.FillDirection.Horizontal
	pillRow.HorizontalAlignment = Enum.HorizontalAlignment.Right
	pillRow.Padding = UDim.new(0, 8)
	pillRow.SortOrder = Enum.SortOrder.LayoutOrder
	pillRow.Parent = pills
	ui.goldText = makeHeaderPill(pills, "GoldPill", HudIconUtil.Ids.Gold, 168, 1)
	ui.goldText.TextColor3 = accentGold
	ui.deployedText = makeHeaderPill(pills, "DeployedPill", 0, 196, 2)
	ui.penCagesText = makeHeaderPill(pills, "PenCagesPill", 0, 196, 1)
	ui.bagText = makeHeaderPill(pills, "BagPill", 0, 150, 2)
	ui.beastPills = { ui.goldText.Parent :: GuiObject, ui.deployedText.Parent :: GuiObject }
	ui.cagePills = { ui.penCagesText.Parent :: GuiObject, ui.bagText.Parent :: GuiObject }

	local closeButton = trackButton(
		buttons,
		PopButton.create({
			name = "Close",
			parent = header,
			anchorPoint = Vector2.new(1, 0.5),
			position = UDim2.new(1, -10, 0.5, 0),
			size = UDim2.fromOffset(52, 48),
			variant = "Danger",
			text = "",
			maxTextSize = 22,
			minTextSize = 8,
			onActivated = function()
				callbacks.onClose()
			end,
		})
	)
	mountIcon(closeButton.button, HudIconUtil.Ids.UiCloseX, 26, 6)
	return ui
end

type BeastPage = {
	page: Frame,
	left: Frame,
	right: Frame,
	deployed: CardHandle,
	storage: CardHandle,
	deployedGrid: UIGridLayout,
	storageGrid: UIGridLayout,
	penLevel: TextLabel,
	autoBest: PopButton.PopButtonHandle,
	sortButton: PopButton.PopButtonHandle,
	batchButton: PopButton.PopButtonHandle,
	swapBanner: ImageLabel,
	swapLabel: TextLabel,
	cancelSwap: PopButton.PopButtonHandle,
	emptyStorage: TextLabel,
	portrait: GradeCard.SlotTileHandle,
	nameLabel: TextLabel,
	gradeChip: Frame,
	gradeLabel: TextLabel,
	statusChip: Frame,
	statusLabel: TextLabel,
	lockButton: PopButton.PopButtonHandle,
	incomeTitle: TextLabel,
	incomeRows: { { root: Frame, label: TextLabel, value: TextLabel, icon: ImageLabel } },
	compareRoot: Frame,
	compareLabel: TextLabel,
	compareValue: TextLabel,
	emptyLabel: TextLabel,
	detail: Frame,
	leftButton: PopButton.PopButtonHandle,
	rightButton: PopButton.PopButtonHandle,
}

local function buildBeastPage(
	parent: Instance,
	callbacks: PenModalCallbacks,
	buttons: { PopButton.PopButtonHandle }
): BeastPage
	local ui = {} :: BeastPage
	ui.page = Instance.new("Frame")
	ui.page.Name = "BeastsPage"
	ui.page.BackgroundTransparency = 1
	ui.page.Size = UDim2.fromScale(1, 1)
	ui.page.Parent = parent
	ui.left = Instance.new("Frame")
	ui.left.Name = "Left"
	ui.left.BackgroundTransparency = 1
	ui.left.Size = UDim2.fromScale(0.66, 1)
	ui.left.Parent = ui.page
	ui.right = Instance.new("Frame")
	ui.right.Name = "Right"
	ui.right.BackgroundTransparency = 1
	ui.right.Size = UDim2.fromScale(0.34, 1)
	ui.right.Parent = ui.page

	ui.deployed = makeCard(ui.left, "DeployedCard", true)
	ui.deployed.root.Size = UDim2.new(1, 0, 0.46, -6)
	ui.storage = makeCard(ui.left, "StorageCard", true)
	ui.storage.root.Position = UDim2.new(0, 0, 0.46, 6)
	ui.storage.root.Size = UDim2.new(1, 0, 0.54, -6)
	ui.deployedGrid = ui.deployed.grid :: UIGridLayout
	ui.storageGrid = ui.storage.grid :: UIGridLayout

	local levelPill = UITheme.createPanel("Inset", "PenLevel", ui.deployed.actions)
	levelPill.LayoutOrder = 1
	levelPill.Size = UDim2.fromOffset(168, 36)
	ui.penLevel =
		makeLabel(levelPill, "Value", UDim2.fromOffset(6, 0), UDim2.new(1, -12, 1, 0), 16, Enum.TextXAlignment.Center)
	ui.autoBest = trackButton(
		buttons,
		PopButton.create({
			name = "AutoBest",
			parent = ui.deployed.actions,
			size = UDim2.fromOffset(132, 36),
			layoutOrder = 2,
			variant = "Reward",
			maxTextSize = 18,
			minTextSize = 8,
			onActivated = function()
				callbacks.onAutoBest()
			end,
		})
	)
	ui.sortButton = trackButton(
		buttons,
		PopButton.create({
			name = "Sort",
			parent = ui.storage.actions,
			size = UDim2.fromOffset(124, 36),
			layoutOrder = 1,
			variant = "Neutral",
			maxTextSize = 16,
			minTextSize = 8,
			onActivated = function()
				callbacks.onBeastSort()
			end,
		})
	)
	ui.batchButton = trackButton(
		buttons,
		PopButton.create({
			name = "Batch",
			parent = ui.storage.actions,
			size = UDim2.fromOffset(176, 36),
			layoutOrder = 2,
			variant = "Danger",
			maxTextSize = 16,
			minTextSize = 8,
			onActivated = function()
				callbacks.onBatchOpen()
			end,
		})
	)

	ui.swapBanner = UITheme.createPanel("Inset", "SwapBanner", ui.storage.root)
	ui.swapBanner.Position = UDim2.fromOffset(10, 44)
	ui.swapBanner.Size = UDim2.new(1, -20, 0, 40)
	ui.swapBanner.Visible = false
	ui.swapBanner.ZIndex = 5
	ui.swapLabel = makeLabel(
		ui.swapBanner,
		"Text",
		UDim2.fromOffset(10, 0),
		UDim2.new(1, -150, 1, 0),
		16,
		Enum.TextXAlignment.Left
	)
	ui.swapLabel.TextColor3 = accentCyan
	ui.cancelSwap = trackButton(
		buttons,
		PopButton.create({
			name = "CancelSwap",
			parent = ui.swapBanner,
			anchorPoint = Vector2.new(1, 0.5),
			position = UDim2.new(1, -6, 0.5, 0),
			size = UDim2.fromOffset(128, 32),
			variant = "Neutral",
			maxTextSize = 16,
			minTextSize = 8,
			onActivated = function()
				callbacks.onAction("CancelSwap", "")
			end,
		})
	)
	ui.emptyStorage = makeLabel(
		ui.storage.inset,
		"Empty",
		UDim2.fromOffset(12, 12),
		UDim2.new(1, -24, 1, -24),
		20,
		Enum.TextXAlignment.Center
	)
	ui.emptyStorage.TextColor3 = textMuted
	ui.emptyStorage.TextWrapped = true
	ui.emptyStorage.Visible = false
	ui.emptyStorage.ZIndex = 6

	local inspector = UITheme.createPanel("Card", "BeastInspector", ui.right)
	inspector.Size = UDim2.fromScale(1, 1)
	inspector.ZIndex = 2
	ui.portrait = GradeCard.createSlot({
		name = "Portrait",
		parent = inspector,
		size = UDim2.fromOffset(96, 96),
		gradeId = 1,
	})
	ui.portrait.root.Position = UDim2.fromOffset(12, 14)
	ui.nameLabel =
		makeLabel(inspector, "Name", UDim2.fromOffset(120, 14), UDim2.new(1, -176, 0, 36), 28, Enum.TextXAlignment.Left)
	ui.nameLabel.Font = Enum.Font.GothamBlack
	ui.gradeChip = Instance.new("Frame")
	ui.gradeChip.Name = "Grade"
	ui.gradeChip.Position = UDim2.fromOffset(120, 54)
	ui.gradeChip.Size = UDim2.fromOffset(108, 26)
	ui.gradeChip.BorderSizePixel = 0
	ui.gradeChip.ZIndex = 4
	UITheme.applyCorner(ui.gradeChip, 8)
	ui.gradeChip.Parent = inspector
	ui.gradeLabel =
		makeLabel(ui.gradeChip, "Text", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 14, Enum.TextXAlignment.Center)
	ui.statusChip = Instance.new("Frame")
	ui.statusChip.Name = "Status"
	ui.statusChip.Position = UDim2.fromOffset(236, 54)
	ui.statusChip.Size = UDim2.fromOffset(118, 26)
	ui.statusChip.BackgroundColor3 = accentEmerald
	ui.statusChip.BorderSizePixel = 0
	ui.statusChip.ZIndex = 4
	UITheme.applyCorner(ui.statusChip, 8)
	ui.statusChip.Parent = inspector
	ui.statusLabel =
		makeLabel(ui.statusChip, "Text", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 14, Enum.TextXAlignment.Center)
	ui.lockButton = trackButton(
		buttons,
		PopButton.create({
			name = "Lock",
			parent = inspector,
			anchorPoint = Vector2.new(1, 0),
			position = UDim2.new(1, -12, 0, 14),
			size = UDim2.fromOffset(40, 40),
			variant = "Neutral",
			text = "",
			maxTextSize = 16,
			minTextSize = 8,
			onActivated = function()
				if ui.detail:GetAttribute("BeastUid") ~= nil then
					local uid = ui.detail:GetAttribute("BeastUid")
					local locked = ui.detail:GetAttribute("BeastLocked") == true
					if type(uid) == "string" then
						callbacks.onToggleLock(uid, not locked)
					end
				end
			end,
		})
	)
	mountIcon(ui.lockButton.button, HudIconUtil.Ids.UiLock, 22, 6)

	ui.detail = Instance.new("Frame")
	ui.detail.Name = "Detail"
	ui.detail.BackgroundTransparency = 1
	ui.detail.Size = UDim2.fromScale(1, 1)
	ui.detail.Parent = inspector
	local income = UITheme.createPanel("Inset", "Income", ui.detail)
	income.Position = UDim2.fromOffset(12, 124)
	income.Size = UDim2.new(1, -24, 1, -196)
	income.ZIndex = 3
	ui.incomeTitle =
		makeLabel(income, "Title", UDim2.fromOffset(10, 6), UDim2.new(1, -20, 0, 24), 16, Enum.TextXAlignment.Left)
	ui.incomeTitle.TextColor3 = textMuted
	ui.incomeTitle.Font = Enum.Font.GothamBlack
	local list = Instance.new("Frame")
	list.Name = "Rows"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(8, 34)
	list.Size = UDim2.new(1, -16, 1, -42)
	list.Parent = income
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	ui.incomeRows = {}
	for index = 1, 4 do
		local row = Instance.new("Frame")
		row.Name = "Row"
		row.BackgroundTransparency = 1
		row.Size = UDim2.new(1, 0, 0, 32)
		row.LayoutOrder = index
		row.Parent = list
		local icon = mountIcon(row, HudIconUtil.Ids.Gold, 22, 4)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 12, 0.5, 0)
		local label =
			makeLabel(row, "Label", UDim2.fromOffset(32, 0), UDim2.new(0.55, -32, 1, 0), 18, Enum.TextXAlignment.Left)
		label.TextColor3 = textMuted
		local value =
			makeLabel(row, "Value", UDim2.new(0.5, 0, 0, 0), UDim2.new(0.5, -8, 1, 0), 18, Enum.TextXAlignment.Right)
		table.insert(ui.incomeRows, { root = row, label = label, value = value, icon = icon })
	end
	ui.compareRoot = Instance.new("Frame")
	ui.compareRoot.Name = "Compare"
	ui.compareRoot.BackgroundTransparency = 1
	ui.compareRoot.Size = UDim2.new(1, 0, 0, 36)
	ui.compareRoot.LayoutOrder = 5
	ui.compareRoot.Visible = false
	ui.compareRoot.Parent = list
	ui.compareLabel = makeLabel(
		ui.compareRoot,
		"Label",
		UDim2.fromOffset(0, 0),
		UDim2.new(0.62, 0, 1, 0),
		16,
		Enum.TextXAlignment.Left
	)
	ui.compareLabel.TextColor3 = textMuted
	ui.compareValue = makeLabel(
		ui.compareRoot,
		"Value",
		UDim2.new(0.62, 0, 0, 0),
		UDim2.new(0.38, 0, 1, 0),
		16,
		Enum.TextXAlignment.Right
	)

	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.BackgroundTransparency = 1
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.new(0, 12, 1, -12)
	footer.Size = UDim2.new(1, -24, 0, 52)
	footer.ZIndex = 5
	footer.Parent = ui.detail
	ui.leftButton = trackButton(
		buttons,
		PopButton.create({
			name = "LeftAction",
			parent = footer,
			size = UDim2.new(0.5, -6, 1, 0),
			variant = "Neutral",
			maxTextSize = 22,
			minTextSize = 8,
			onActivated = function()
				local uid = ui.detail:GetAttribute("BeastUid")
				local action = ui.detail:GetAttribute("LeftAction")
				if type(uid) == "string" and type(action) == "string" then
					callbacks.onAction(action, uid)
				end
			end,
		})
	)
	ui.rightButton = trackButton(
		buttons,
		PopButton.create({
			name = "RightAction",
			parent = footer,
			position = UDim2.new(0.5, 6, 0, 0),
			size = UDim2.new(0.5, -6, 1, 0),
			variant = "Danger",
			maxTextSize = 22,
			minTextSize = 8,
			onActivated = function()
				local uid = ui.detail:GetAttribute("BeastUid")
				local action = ui.detail:GetAttribute("RightAction")
				if type(uid) == "string" and type(action) == "string" then
					callbacks.onAction(action, uid)
				end
			end,
		})
	)
	ui.emptyLabel = makeLabel(
		inspector,
		"Empty",
		UDim2.fromOffset(16, 16),
		UDim2.new(1, -32, 1, -32),
		22,
		Enum.TextXAlignment.Center
	)
	ui.emptyLabel.TextColor3 = textMuted
	ui.emptyLabel.TextWrapped = true
	ui.emptyLabel.Visible = false
	ui.emptyLabel.ZIndex = 6
	return ui
end

type CagePage = {
	page: Frame,
	left: Frame,
	right: Frame,
	incubating: CardHandle,
	bag: CardHandle,
	eggHost: Frame,
	bagGrid: UIGridLayout,
	sortButton: PopButton.PopButtonHandle,
	emptyBag: TextLabel,
	portrait: GradeCard.SlotTileHandle,
	nameLabel: TextLabel,
	insideChip: Frame,
	insideLabel: TextLabel,
	detailsTitle: TextLabel,
	guaranteedLabel: TextLabel,
	guaranteedValue: TextLabel,
	tameLabel: TextLabel,
	tameValue: TextLabel,
	possibleTitle: TextLabel,
	possibleHost: Frame,
	placeButton: PopButton.PopButtonHandle,
	slotsNote: TextLabel,
	emptyLabel: TextLabel,
	detail: Frame,
	eggs: { EggWidgets },
}

local function buildCagePage(
	parent: Instance,
	callbacks: PenModalCallbacks,
	buttons: { PopButton.PopButtonHandle }
): CagePage
	local ui = {} :: CagePage
	ui.eggs = {}
	ui.page = Instance.new("Frame")
	ui.page.Name = "CagesPage"
	ui.page.BackgroundTransparency = 1
	ui.page.Size = UDim2.fromScale(1, 1)
	ui.page.Visible = false
	ui.page.Parent = parent
	ui.left = Instance.new("Frame")
	ui.left.Name = "Left"
	ui.left.BackgroundTransparency = 1
	ui.left.Size = UDim2.fromScale(0.66, 1)
	ui.left.Parent = ui.page
	ui.right = Instance.new("Frame")
	ui.right.Name = "Right"
	ui.right.BackgroundTransparency = 1
	ui.right.Size = UDim2.fromScale(0.34, 1)
	ui.right.Parent = ui.page

	ui.incubating = makeCard(ui.left, "IncubatingCard", false)
	ui.incubating.root.Size = UDim2.new(1, 0, 0, 210)
	ui.bag = makeCard(ui.left, "BagCard", true)
	ui.bag.root.Position = UDim2.fromOffset(0, 220)
	ui.bag.root.Size = UDim2.new(1, 0, 1, -220)
	ui.bagGrid = ui.bag.grid :: UIGridLayout
	ui.eggHost = Instance.new("Frame")
	ui.eggHost.Name = "Eggs"
	ui.eggHost.BackgroundTransparency = 1
	ui.eggHost.Size = UDim2.fromScale(1, 1)
	ui.eggHost.Parent = ui.incubating.inset
	local eggRow = Instance.new("UIListLayout")
	eggRow.FillDirection = Enum.FillDirection.Horizontal
	eggRow.Padding = UDim.new(0, 8)
	eggRow.VerticalAlignment = Enum.VerticalAlignment.Center
	eggRow.SortOrder = Enum.SortOrder.LayoutOrder
	eggRow.Parent = ui.eggHost
	local eggPad = Instance.new("UIPadding")
	eggPad.PaddingLeft = UDim.new(0, 8)
	eggPad.PaddingRight = UDim.new(0, 8)
	eggPad.Parent = ui.eggHost
	ui.incubating.inset.ClipsDescendants = true

	ui.sortButton = trackButton(
		buttons,
		PopButton.create({
			name = "CageSort",
			parent = ui.bag.actions,
			size = UDim2.fromOffset(140, 36),
			variant = "Neutral",
			maxTextSize = 16,
			minTextSize = 8,
			onActivated = function()
				callbacks.onCageSort()
			end,
		})
	)
	ui.emptyBag = makeLabel(
		ui.bag.inset,
		"Empty",
		UDim2.fromOffset(12, 12),
		UDim2.new(1, -24, 1, -24),
		20,
		Enum.TextXAlignment.Center
	)
	ui.emptyBag.TextColor3 = textMuted
	ui.emptyBag.TextWrapped = true
	ui.emptyBag.Visible = false
	ui.emptyBag.ZIndex = 6

	local inspector = UITheme.createPanel("Card", "CageInspector", ui.right)
	inspector.Size = UDim2.fromScale(1, 1)
	inspector.ZIndex = 2
	ui.portrait = GradeCard.createSlot({
		name = "Portrait",
		parent = inspector,
		size = UDim2.fromOffset(96, 96),
		gradeId = 1,
	})
	ui.portrait.root.Position = UDim2.fromOffset(12, 14)
	ui.nameLabel =
		makeLabel(inspector, "Name", UDim2.fromOffset(120, 12), UDim2.new(1, -140, 0, 52), 26, Enum.TextXAlignment.Left)
	ui.nameLabel.Font = Enum.Font.GothamBlack
	ui.nameLabel.TextWrapped = true
	ui.insideChip = Instance.new("Frame")
	ui.insideChip.Name = "Inside"
	ui.insideChip.Position = UDim2.fromOffset(120, 68)
	ui.insideChip.Size = UDim2.fromOffset(210, 26)
	ui.insideChip.BorderSizePixel = 0
	ui.insideChip.ZIndex = 4
	UITheme.applyCorner(ui.insideChip, 8)
	ui.insideChip.Parent = inspector
	ui.insideLabel =
		makeLabel(ui.insideChip, "Text", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 14, Enum.TextXAlignment.Center)

	ui.detail = Instance.new("Frame")
	ui.detail.Name = "Detail"
	ui.detail.BackgroundTransparency = 1
	ui.detail.Size = UDim2.fromScale(1, 1)
	ui.detail.Parent = inspector
	local details = UITheme.createPanel("Inset", "Details", ui.detail)
	details.Position = UDim2.fromOffset(12, 124)
	details.Size = UDim2.new(1, -24, 1, -210)
	details.ZIndex = 3
	ui.detailsTitle =
		makeLabel(details, "Title", UDim2.fromOffset(10, 6), UDim2.new(1, -20, 0, 22), 16, Enum.TextXAlignment.Left)
	ui.detailsTitle.Font = Enum.Font.GothamBlack
	ui.detailsTitle.TextColor3 = textMuted
	ui.guaranteedLabel = makeLabel(
		details,
		"Guaranteed",
		UDim2.fromOffset(10, 32),
		UDim2.new(0.46, 0, 0, 28),
		18,
		Enum.TextXAlignment.Left
	)
	ui.guaranteedLabel.TextColor3 = textMuted
	ui.guaranteedValue = makeLabel(
		details,
		"GuaranteedValue",
		UDim2.new(0.46, 0, 0, 32),
		UDim2.new(0.54, -12, 0, 28),
		18,
		Enum.TextXAlignment.Right
	)
	ui.tameLabel =
		makeLabel(details, "Tame", UDim2.fromOffset(10, 64), UDim2.new(0.4, 0, 0, 28), 18, Enum.TextXAlignment.Left)
	ui.tameLabel.TextColor3 = textMuted
	ui.tameValue = makeLabel(
		details,
		"TameValue",
		UDim2.new(0.4, 0, 0, 64),
		UDim2.new(0.6, -12, 0, 28),
		18,
		Enum.TextXAlignment.Right
	)
	ui.possibleTitle = makeLabel(
		details,
		"Possible",
		UDim2.fromOffset(10, 100),
		UDim2.new(1, -20, 0, 22),
		16,
		Enum.TextXAlignment.Left
	)
	ui.possibleTitle.Font = Enum.Font.GothamBlack
	ui.possibleTitle.TextColor3 = textMuted
	ui.possibleHost = Instance.new("Frame")
	ui.possibleHost.Name = "PossibleList"
	ui.possibleHost.BackgroundTransparency = 1
	ui.possibleHost.Position = UDim2.fromOffset(8, 126)
	ui.possibleHost.Size = UDim2.new(1, -16, 1, -134)
	ui.possibleHost.Parent = details
	local possibleLayout = Instance.new("UIListLayout")
	possibleLayout.Padding = UDim.new(0, 4)
	possibleLayout.SortOrder = Enum.SortOrder.LayoutOrder
	possibleLayout.Parent = ui.possibleHost

	ui.placeButton = trackButton(
		buttons,
		PopButton.create({
			name = "Place",
			parent = ui.detail,
			anchorPoint = Vector2.new(0, 1),
			position = UDim2.new(0, 12, 1, -36),
			size = UDim2.new(1, -24, 0, 52),
			variant = "Primary",
			maxTextSize = 24,
			minTextSize = 8,
			onActivated = function()
				local uid = ui.detail:GetAttribute("CageUid")
				if type(uid) == "string" then
					callbacks.onAction("Place", uid)
				end
			end,
		})
	)
	ui.slotsNote = makeLabel(
		ui.detail,
		"Slots",
		UDim2.new(0, 12, 1, -30),
		UDim2.new(1, -24, 0, 24),
		16,
		Enum.TextXAlignment.Center
	)
	ui.slotsNote.TextColor3 = textMuted
	ui.emptyLabel = makeLabel(
		inspector,
		"Empty",
		UDim2.fromOffset(16, 16),
		UDim2.new(1, -32, 1, -32),
		22,
		Enum.TextXAlignment.Center
	)
	ui.emptyLabel.TextColor3 = textMuted
	ui.emptyLabel.TextWrapped = true
	ui.emptyLabel.Visible = false
	ui.emptyLabel.ZIndex = 6
	return ui
end

local function fillPossible(parent: Instance, rows: { PossibleBeastModel })
	clearTiles(parent)
	for index, row in rows do
		local host = Instance.new("Frame")
		host.Name = "Tile"
		host.BackgroundTransparency = 1
		host.BorderSizePixel = 0
		host.Size = UDim2.new(1, 0, 0, 36)
		host.LayoutOrder = index
		host.Parent = parent
		local icon = Instance.new("ImageLabel")
		icon.Name = "Portrait"
		icon.BackgroundTransparency = 1
		icon.Size = UDim2.fromOffset(32, 32)
		icon.Position = UDim2.fromOffset(0, 2)
		icon.ScaleType = Enum.ScaleType.Fit
		icon.ZIndex = 4
		icon.Parent = host
		MonsterIconUtil.apply(icon, row.monsterId)
		local name =
			makeLabel(host, "Name", UDim2.fromOffset(40, 0), UDim2.new(1, -110, 1, 0), 18, Enum.TextXAlignment.Left)
		name.Text = row.name
		local pct =
			makeLabel(host, "Pct", UDim2.new(1, -70, 0, 0), UDim2.fromOffset(70, 36), 18, Enum.TextXAlignment.Right)
		pct.Text = row.pctText
		pct.TextColor3 = textMuted
	end
end

type BatchHandle = {
	dimmer: Frame,
	panel: ImageLabel,
	title: TextLabel,
	body: TextLabel,
	buttons: { PopButton.PopButtonHandle },
}

local function buildBatch(
	parent: Instance,
	callbacks: PenModalCallbacks,
	buttons: { PopButton.PopButtonHandle }
): BatchHandle
	local ui = {} :: BatchHandle
	ui.dimmer = Instance.new("Frame")
	ui.dimmer.Name = "BatchDimmer"
	ui.dimmer.Size = UDim2.fromScale(1, 1)
	ui.dimmer.BackgroundColor3 = Color3.new(0, 0, 0)
	ui.dimmer.BackgroundTransparency = 0.45
	ui.dimmer.BorderSizePixel = 0
	ui.dimmer.Visible = false
	ui.dimmer.Active = true
	ui.dimmer.ZIndex = 40
	ui.dimmer.Parent = parent
	ui.panel = UITheme.createPanel("Card", "BatchPanel", ui.dimmer)
	ui.panel.AnchorPoint = Vector2.new(0.5, 0.5)
	ui.panel.Position = UDim2.fromScale(0.5, 0.5)
	ui.panel.Size = UDim2.fromOffset(560, 460)
	ui.panel.ZIndex = 41
	ui.title =
		makeLabel(ui.panel, "Title", UDim2.fromOffset(20, 16), UDim2.new(1, -80, 0, 36), 28, Enum.TextXAlignment.Left)
	ui.title.Font = Enum.Font.GothamBlack
	ui.body =
		makeLabel(ui.panel, "Body", UDim2.fromOffset(20, 56), UDim2.new(1, -40, 0, 64), 18, Enum.TextXAlignment.Left)
	ui.body.TextColor3 = textMuted
	ui.body.TextWrapped = true
	ui.body.TextYAlignment = Enum.TextYAlignment.Top
	local closeButton = trackButton(
		buttons,
		PopButton.create({
			name = "BatchClose",
			parent = ui.panel,
			anchorPoint = Vector2.new(1, 0),
			position = UDim2.new(1, -12, 0, 12),
			size = UDim2.fromOffset(44, 40),
			variant = "Danger",
			text = "",
			maxTextSize = 18,
			minTextSize = 8,
			onActivated = function()
				callbacks.onBatchClose()
			end,
		})
	)
	mountIcon(closeButton.button, HudIconUtil.Ids.UiCloseX, 22, 6)
	ui.buttons = {}
	for gradeId = 1, 4 do
		local grade = gradeId
		local button = trackButton(
			buttons,
			PopButton.create({
				name = "Grade" .. tostring(grade),
				parent = ui.panel,
				position = UDim2.fromOffset(20, 130 + (grade - 1) * 72),
				size = UDim2.new(1, -40, 0, 60),
				variant = "Danger",
				maxTextSize = 22,
				minTextSize = 8,
				onActivated = function()
					callbacks.onBatchGrade(grade)
				end,
			})
		)
		table.insert(ui.buttons, button)
	end
	ui.dimmer.InputBegan:Connect(function(input: InputObject)
		local pointer = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		if pointer and not pointInside(ui.panel, input.Position.X, input.Position.Y) then
			callbacks.onBatchClose()
		end
	end)
	return ui
end

local function signatureOf(model: PenModalModel): string
	local parts = {
		model.tab,
		tostring(model.layout.beastTile),
		tostring(model.layout.beastColumns),
		tostring(model.layout.cageTile),
		tostring(model.layout.cageColumns),
		tostring(model.layout.incubatingSlot),
		tostring(model.beasts.slotCount),
		tostring(model.beasts.storageCells),
		tostring(model.cages.bagCells),
	}
	for _, tile in model.beasts.deployed do
		table.insert(
			parts,
			tile.uid
				.. tile.name
				.. tile.goldText
				.. tostring(tile.gradeId)
				.. tostring(tile.locked)
				.. tostring(tile.selected)
		)
	end
	for _, tile in model.beasts.storage do
		table.insert(
			parts,
			"s" .. tile.uid .. tile.name .. tile.goldText .. tostring(tile.locked) .. tostring(tile.selected)
		)
	end
	for _, tile in model.cages.bag do
		table.insert(parts, "c" .. tile.uid .. tile.gradeText .. tostring(tile.gradeId) .. tostring(tile.selected))
	end
	for _, slot in model.cages.slots do
		table.insert(parts, "e" .. tostring(slot.uid) .. tostring(slot.gradeId) .. tostring(slot.occupied))
	end
	return table.concat(parts, "|")
end

function PenModalView.create(parent: Instance, callbacks: PenModalCallbacks): PenModalHandle
	local buttons: { PopButton.PopButtonHandle } = {}
	local builtSig = ""
	local toastToken = 0
	local opened = false
	local batchVisible = false

	local backdrop = Instance.new("Frame")
	backdrop.Name = "PenModal"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Active = true
	backdrop.ZIndex = 20
	backdrop.Parent = parent

	local window = UITheme.createPanel("Modal", "Window", backdrop)
	window.AnchorPoint = Vector2.new(0.5, 0)
	window.Position = UDim2.new(0.5, 0, 0, 84)
	window.Size = UDim2.fromOffset(1200, 800)
	window.Active = true
	window.ClipsDescendants = true
	window.ZIndex = 21

	local header = buildHeader(window, callbacks, buttons)
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(14, 88)
	body.Size = UDim2.new(1, -28, 1, -102)
	body.ZIndex = 3
	body.Parent = window
	local beasts = buildBeastPage(body, callbacks, buttons)
	local cages = buildCagePage(body, callbacks, buttons)
	local batch = buildBatch(backdrop, callbacks, buttons)

	local toastPill = UITheme.createPanel("Inset", "Toast", window)
	toastPill.AnchorPoint = Vector2.new(0.5, 0)
	toastPill.Position = UDim2.new(0.5, 0, 0, 86)
	toastPill.Size = UDim2.fromOffset(520, 36)
	toastPill.Visible = false
	toastPill.ZIndex = 30
	local toastLabel =
		makeLabel(toastPill, "Text", UDim2.fromOffset(8, 0), UDim2.new(1, -16, 1, 0), 18, Enum.TextXAlignment.Center)

	local function setCountdowns(slots: { EggSlotModel })
		for index, widgets in cages.eggs do
			local slot = slots[index]
			local show = slot ~= nil and slot.occupied
			widgets.label.Visible = show
			widgets.label.Text = if slot ~= nil then slot.countdown else ""
			widgets.label.TextColor3 = if slot ~= nil and slot.ready then accentEmerald else accentAmber
			local track = widgets.fill.Parent
			if track ~= nil and track:IsA("GuiObject") then
				track.Visible = show
			end
			local progress = if slot ~= nil then math.clamp(slot.progress, 0, 1) else 0
			widgets.fill.Size = UDim2.new(progress, 0, 1, 0)
			widgets.fill.BackgroundColor3 = if slot ~= nil and slot.ready then accentEmerald else accentCyan
		end
	end

	local function fillBeasts(model: PenModalModel)
		local deployedScroll = beasts.deployed.scroll
		local storageScroll = beasts.storage.scroll
		if deployedScroll == nil or storageScroll == nil then
			return
		end
		local tile = math.max(1, model.layout.beastTile)
		local columns = math.max(1, model.layout.beastColumns)
		beasts.deployedGrid.CellSize = UDim2.fromOffset(tile, tile + 28)
		beasts.deployedGrid.FillDirectionMaxCells = columns
		beasts.storageGrid.CellSize = UDim2.fromOffset(tile, tile + 28)
		beasts.storageGrid.FillDirectionMaxCells = columns
		clearTiles(deployedScroll)
		clearTiles(storageScroll)
		local shown = math.min(#model.beasts.deployed, model.beasts.slotCount)
		for index = 1, shown do
			addBeastTile(deployedScroll, model.beasts.deployed[index], index, true, callbacks.onSelectBeast)
		end
		for index = shown + 1, model.beasts.slotCount do
			addEmptyBeast(deployedScroll, index)
		end
		local stored = math.min(#model.beasts.storage, model.beasts.storageCells)
		for index = 1, stored do
			addBeastTile(storageScroll, model.beasts.storage[index], index, false, callbacks.onSelectBeast)
		end
		for index = stored + 1, model.beasts.storageCells do
			addEmptyBeast(storageScroll, index)
		end
	end

	local function fillCages(model: PenModalModel)
		local bagScroll = cages.bag.scroll
		if bagScroll == nil then
			return
		end
		local tile = math.max(1, model.layout.cageTile)
		cages.bagGrid.CellSize = UDim2.fromOffset(tile, tile)
		cages.bagGrid.FillDirectionMaxCells = math.max(1, model.layout.cageColumns)
		clearTiles(bagScroll)
		clearTiles(cages.eggHost)
		local bagCount = math.min(#model.cages.bag, model.cages.bagCells)
		for index = 1, bagCount do
			addCageTile(bagScroll, model.cages.bag[index], index, callbacks.onSelectCage)
		end
		for index = bagCount + 1, model.cages.bagCells do
			addEmptyCage(bagScroll, index)
		end
		local widgets: { EggWidgets } = {}
		local slotSize = math.max(1, model.layout.incubatingSlot)
		for index, slot in model.cages.slots do
			table.insert(widgets, addEggSlot(cages.eggHost, slot, index, slotSize))
		end
		cages.eggs = widgets
	end

	local function applyHeader(model: PenModalModel)
		local onBeasts = model.tab == "Beasts"
		header.beastsTab:setText(model.header.beastsText)
		header.cagesTab:setText(model.header.cagesText)
		header.beastsTab:setVariant(if onBeasts then "Primary" else "Neutral")
		header.cagesTab:setVariant(if onBeasts then "Neutral" else "Action")
		local badge = model.header.cageBadge
		header.cageBadge.Visible = badge ~= nil and badge ~= ""
		header.cageBadgeText.Text = if badge ~= nil then badge else ""
		header.cageBadge.BackgroundColor3 = if model.header.cageBadgeFull then accentCrimson else accentCyan
		for _, pill in header.beastPills do
			pill.Visible = onBeasts
		end
		for _, pill in header.cagePills do
			pill.Visible = not onBeasts
		end
		header.goldText.Text = model.header.goldText
		header.deployedText.Text = model.header.deployedText
		header.penCagesText.Text = model.header.penCagesText
		header.bagText.Text = model.header.bagText
		beasts.page.Visible = onBeasts
		cages.page.Visible = not onBeasts
	end

	local function applyLayout(model: PenModalModel)
		local layout = model.layout
		window.Position = UDim2.new(0.5, 0, 0, layout.modalTop)
		window.Size = UDim2.fromOffset(layout.modalWidth, layout.modalHeight)
		local bodyHeight = math.max(200, layout.modalHeight - 102)
		beasts.left.Size = UDim2.new(0, layout.leftWidth, 1, 0)
		beasts.right.Position = UDim2.fromOffset(layout.leftWidth + layout.gap, 0)
		beasts.right.Size = UDim2.new(0, layout.rightWidth, 1, 0)
		cages.left.Size = beasts.left.Size
		cages.right.Position = beasts.right.Position
		cages.right.Size = beasts.right.Size
		local columns = math.max(1, layout.beastColumns)
		local rows = math.ceil(math.max(1, model.beasts.slotCount) / columns)
		local wanted = 56 + rows * (layout.beastTile + 36)
		local deployedH = math.clamp(wanted, 180, math.floor(bodyHeight * 0.5))
		local storageH = math.max(150, bodyHeight - deployedH - 10)
		beasts.deployed.root.Size = UDim2.new(1, 0, 0, deployedH)
		beasts.storage.root.Position = UDim2.fromOffset(0, deployedH + 10)
		beasts.storage.root.Size = UDim2.new(1, 0, 0, storageH)
		local incubatingH = math.clamp(56 + layout.incubatingSlot, 150, math.floor(bodyHeight * 0.36))
		local bagH = math.max(160, bodyHeight - incubatingH - 10)
		cages.incubating.root.Size = UDim2.new(1, 0, 0, incubatingH)
		cages.bag.root.Position = UDim2.fromOffset(0, incubatingH + 10)
		cages.bag.root.Size = UDim2.new(1, 0, 0, bagH)
	end

	local function applyBeastInspector(model: PenModalModel)
		local info = model.beastInspector
		local empty = info.empty or info.uid == nil
		beasts.detail.Visible = not empty
		beasts.portrait.root.Visible = not empty
		beasts.nameLabel.Visible = not empty
		beasts.gradeChip.Visible = not empty
		beasts.statusChip.Visible = not empty
		beasts.lockButton.root.Visible = not empty
		beasts.emptyLabel.Visible = empty
		beasts.emptyLabel.Text = info.emptyText
		if empty or info.uid == nil then
			return
		end
		beasts.detail:SetAttribute("BeastUid", info.uid)
		beasts.detail:SetAttribute("BeastLocked", info.locked)
		beasts.detail:SetAttribute("LeftAction", info.leftAction)
		beasts.detail:SetAttribute("RightAction", info.rightAction)
		UITheme.applySkin(beasts.portrait.root, UITheme.gradeSkinKey(info.gradeId))
		MonsterIconUtil.apply(beasts.portrait.iconImage, info.monsterId)
		beasts.nameLabel.Text = info.name
		beasts.gradeChip.BackgroundColor3 = UITheme.color(info.gradeColor)
		beasts.gradeLabel.Text = info.gradeText
		beasts.statusChip.BackgroundColor3 = if info.deployed then accentEmerald else UITheme.color("#334155")
		beasts.statusLabel.Text = info.statusText
		beasts.incomeTitle.Text = info.incomeTitle
		local lockIcon = beasts.lockButton.button:FindFirstChild("Icon")
		if lockIcon ~= nil and lockIcon:IsA("ImageLabel") then
			HudIconUtil.applyIcon(lockIcon, if info.locked then HudIconUtil.Ids.UiLock else HudIconUtil.Ids.UiUnlock)
		end
		for index, rowUi in beasts.incomeRows do
			local row = info.rows[index]
			rowUi.root.Visible = row ~= nil
			if row ~= nil then
				rowUi.label.Text = row.label
				rowUi.value.Text = row.value
				rowUi.value.TextColor3 = UITheme.color(row.valueColor)
				if row.iconId > 0 then
					rowUi.icon.Visible = true
					HudIconUtil.applyIcon(rowUi.icon, row.iconId)
					rowUi.label.Position = UDim2.fromOffset(32, 0)
				else
					rowUi.icon.Visible = false
					rowUi.label.Position = UDim2.fromOffset(0, 0)
				end
			end
		end
		beasts.compareRoot.Visible = info.showCompare
		beasts.compareLabel.Text = info.compareLabel
		beasts.compareValue.Text = info.compareValue
		beasts.compareValue.TextColor3 = UITheme.color(info.compareColor)
		beasts.leftButton:setText(info.leftText)
		beasts.leftButton:setVariant(asVariant(info.leftVariant))
		beasts.leftButton:setEnabled(info.leftEnabled)
		beasts.rightButton:setText(info.rightText)
		beasts.rightButton:setVariant(asVariant(info.rightVariant))
		beasts.rightButton:setEnabled(info.rightEnabled)
	end

	local function applyCageInspector(model: PenModalModel)
		local info = model.cageInspector
		local empty = info.empty or info.uid == nil
		cages.detail.Visible = not empty
		cages.portrait.root.Visible = not empty
		cages.nameLabel.Visible = not empty
		cages.insideChip.Visible = not empty
		cages.emptyLabel.Visible = empty
		cages.emptyLabel.Text = info.emptyText
		if empty or info.uid == nil then
			return
		end
		cages.detail:SetAttribute("CageUid", info.uid)
		UITheme.applySkin(cages.portrait.root, UITheme.gradeSkinKey(info.gradeId))
		local iconId = HudIconUtil.CageIconByGrade[info.gradeId]
		if iconId ~= nil then
			HudIconUtil.applyIcon(cages.portrait.iconImage, iconId)
		end
		cages.nameLabel.Text = info.name
		cages.insideChip.BackgroundColor3 = UITheme.color(info.gradeColor)
		cages.insideLabel.Text = info.insideText
		cages.detailsTitle.Text = info.detailsTitle
		cages.guaranteedLabel.Text = info.guaranteedLabel
		cages.guaranteedValue.Text = info.guaranteedValue
		cages.guaranteedValue.TextColor3 = UITheme.color(info.gradeColor)
		cages.tameLabel.Text = info.tameLabel
		cages.tameValue.Text = info.tameValue
		cages.possibleTitle.Text = info.possibleTitle
		fillPossible(cages.possibleHost, info.possible)
		cages.placeButton:setText(info.placeText)
		cages.placeButton:setEnabled(info.placeEnabled)
		cages.slotsNote.Text = info.slotsNote
	end

	local function applyBatch(model: PenModalModel)
		batchVisible = model.batch.open
		batch.dimmer.Visible = model.batch.open
		batch.title.Text = model.batch.title
		batch.body.Text = model.batch.body
		for index, button in batch.buttons do
			local choice = model.batch.choices[index]
			button.root.Visible = choice ~= nil
			if choice ~= nil then
				button:setText(choice.text)
				button:setEnabled(choice.enabled)
			end
		end
	end

	local function apply(model: PenModalModel)
		opened = model.open
		if not model.open then
			backdrop.Visible = false
			batch.dimmer.Visible = false
			batchVisible = false
			builtSig = ""
			return
		end
		backdrop.Visible = true
		applyLayout(model)
		applyHeader(model)
		beasts.deployed.title.Text = model.beasts.deployedTitle
		beasts.penLevel.Text = model.beasts.penLevelText
		beasts.autoBest:setText(model.beasts.autoBestText)
		beasts.storage.title.Text = model.beasts.storageTitle
		beasts.sortButton:setText(model.beasts.sortText)
		beasts.batchButton:setText(model.beasts.batchText)
		beasts.cancelSwap:setText(model.beasts.cancelSwapText)
		local swapping = model.beasts.swapText ~= nil
		beasts.swapBanner.Visible = swapping
		if swapping and model.beasts.swapText ~= nil then
			beasts.swapLabel.Text = model.beasts.swapText
			beasts.storage.inset.Position = UDim2.fromOffset(10, 90)
			beasts.storage.inset.Size = UDim2.new(1, -20, 1, -100)
		else
			beasts.storage.inset.Position = UDim2.fromOffset(10, 44)
			beasts.storage.inset.Size = UDim2.new(1, -20, 1, -54)
		end
		beasts.emptyStorage.Visible = #model.beasts.storage == 0
		beasts.emptyStorage.Text = model.beasts.emptyStorage
		cages.incubating.title.Text = model.cages.incubatingTitle
		cages.bag.title.Text = model.cages.bagTitle
		cages.sortButton:setText(model.cages.sortText)
		cages.sortButton:setVariant(if model.cages.sortNewest then "Action" else "Neutral")
		cages.emptyBag.Visible = #model.cages.bag == 0
		cages.emptyBag.Text = model.cages.emptyBag
		local sig = signatureOf(model)
		if sig ~= builtSig then
			builtSig = sig
			fillBeasts(model)
			fillCages(model)
		end
		setCountdowns(model.cages.slots)
		applyBeastInspector(model)
		applyCageInspector(model)
		applyBatch(model)
	end

	backdrop.InputBegan:Connect(function(input: InputObject)
		if batchVisible then
			return
		end
		local pointer = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		if pointer and not pointInside(window, input.Position.X, input.Position.Y) then
			callbacks.onClose()
		end
	end)

	local handle: PenModalHandle = {
		apply = function(_self: PenModalHandle, model: PenModalModel)
			apply(model)
		end,
		setCountdowns = function(_self: PenModalHandle, slots: { EggSlotModel })
			setCountdowns(slots)
		end,
		showToast = function(_self: PenModalHandle, text: string, colorHex: string)
			toastToken += 1
			local token = toastToken
			toastLabel.Text = text
			toastLabel.TextColor3 = UITheme.color(colorHex)
			toastPill.Visible = true
			task.delay(2.5, function()
				if token == toastToken then
					toastPill.Visible = false
				end
			end)
		end,
		isOpen = function(_self: PenModalHandle): boolean
			return opened
		end,
		destroy = function(_self: PenModalHandle)
			toastToken += 1
			opened = false
			for _, button in buttons do
				button:destroy()
			end
			table.clear(buttons)
			if backdrop.Parent ~= nil then
				backdrop:Destroy()
			end
		end,
	}
	return handle
end

return PenModalView
