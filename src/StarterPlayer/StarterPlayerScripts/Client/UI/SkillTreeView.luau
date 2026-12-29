--!strict
-- Fixed 5-hub skill board. No scroll, zoom, or pan. PC keeps a right inspector.
-- Mobile (compact screens) inspects through a floating bottom drawer. Strings come from LocalizationKeys.
-- Beams are laid out in pure Scale space (see layoutBeams) so the ResponsiveCanvas UIScale never double-scales them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local SkillTreeUiRules = require(ReplicatedStorage.Shared.Rules.SkillTreeUiRules)
local SoundManager = require(script.Parent.Parent.Systems.SoundManager)
local UITheme = require(script.Parent.UITheme)
local PopButton = require(script.Parent.Components.PopButton)

local SkillTreeView = {}

export type Callbacks = {
	onApply: (ranksPayload: { [string]: number }) -> (),
	onReset: () -> (),
	-- Fired after every repaint so the modal header can show `Lv. X` and `SP: free / total`.
	onSummary: ((hunterLevel: number, freePoints: number, totalPoints: number) -> ())?,
}

-- Methods take an explicit `self` because the HUD calls them with `:` (`tree:sync(...)`). Declaring them without
-- `self` shifted every argument by one (sync saw the handle as the snapshot, setLayoutMode saw a truthy table).
export type SkillTreeViewHandle = {
	sync: (self: SkillTreeViewHandle, snapshot: any, inDungeon: boolean, forceDiscardDraft: boolean?) -> (),
	setLayoutMode: (self: SkillTreeViewHandle, isMobile: boolean) -> (),
	isDirty: (self: SkillTreeViewHandle) -> boolean,
	discardDraft: (self: SkillTreeViewHandle) -> (),
	requestDiscardConfirm: (self: SkillTreeViewHandle, onConfirmed: () -> ()) -> (),
	getSummary: (self: SkillTreeViewHandle) -> (number, number, number),
	destroy: (self: SkillTreeViewHandle) -> (),
}

type Hooks = {
	increment: () -> (),
	decrement: () -> (),
	apply: () -> (),
	reset: () -> (),
	dismiss: () -> (),
	select: (nodeId: number) -> (),
	confirmReset: () -> (),
	cancelPopup: () -> (),
	confirmDiscard: () -> (),
}

type NodeWidget = {
	id: number,
	nameKey: string,
	statType: string,
	iconId: number,
	shape: string,
	above: boolean,
	posX: number,
	posY: number,
	holder: Frame,
	rotator: Frame,
	halo: Frame,
	haloCorner: UICorner,
	button: TextButton,
	gradient: UIGradient,
	icon: ImageLabel,
	overlay: ImageLabel,
	title: TextLabel,
	rankPill: Frame,
	rank: TextLabel,
	lock: ImageLabel,
	badge: Frame,
	badgeText: TextLabel,
	stroke: UIStroke,
}

type HubWidget = {
	root: Frame,
	ring: Frame,
	medal: Frame,
	gradient: UIGradient,
	label: TextLabel,
	lock: ImageLabel,
	stroke: UIStroke,
}

type SegmentWidget = {
	glow: Frame,
	core: Frame,
	coreGradient: UIGradient,
	coreStroke: UIStroke,
	glowThickness: number,
	coreThickness: number,
	fromX: number,
	fromY: number,
	toX: number,
	toY: number,
	kind: string,
}

type PopupRefs = {
	card: ImageLabel,
	title: TextLabel,
	body: TextLabel,
	cancel: PopButton.PopButtonHandle,
	confirm: PopButton.PopButtonHandle,
}

type PillRefs = {
	frame: Frame,
	label: TextLabel,
}

type BoardUi = {
	root: Frame,
	boardCard: ImageLabel,
	board: ImageLabel,
	constellationScroll: ScrollingFrame,
	constellation: Frame,
	usedPill: PillRefs,
	pendingPill: PillRefs,
	freePill: PillRefs,
	banner: Frame,
	bannerLabel: TextLabel,
	inspector: ImageLabel,
	iconHolder: Frame,
	iconRotator: Frame,
	icon: ImageLabel,
	nodeName: TextLabel,
	rankPill: PillRefs,
	draftPill: PillRefs,
	subtitle: TextLabel,
	effect: ImageLabel,
	currentCaption: TextLabel,
	currentValue: TextLabel,
	draftCaption: TextLabel,
	draftValue: TextLabel,
	draftRow: Frame,
	nextCaption: TextLabel,
	nextValue: TextLabel,
	prompt: TextLabel,
	adjust: Frame,
	minus: PopButton.PopButtonHandle,
	plus: PopButton.PopButtonHandle,
	cost: TextLabel,
	divider: Frame,
	hint: TextLabel,
	pcActionRow: Frame,
	resetButton: PopButton.PopButtonHandle,
	applyButton: PopButton.PopButtonHandle,
	applyGlow: UIStroke,
	mobileStrip: Frame,
	mobileFree: PillRefs,
	mobileHint: PillRefs,
	mobileActionRow: Frame,
	drawer: ImageLabel,
	drawerIcon: ImageLabel,
	drawerName: TextLabel,
	drawerRank: PillRefs,
	drawerDelta: PillRefs,
	drawerPreview: TextLabel,
	drawerMinus: PopButton.PopButtonHandle,
	drawerPlus: PopButton.PopButtonHandle,
	dimmer: Frame,
	resetPopup: PopupRefs,
	discardPopup: PopupRefs,
	nodes: { NodeWidget },
	hubs: { HubWidget },
	segments: { SegmentWidget },
	buttons: { PopButton.PopButtonHandle },
	connections: { RBXScriptConnection },
}

local STAT_KEYS: { [string]: string } = {
	BaseDamagePct = LocalizationKeys.SkillStat_BaseDamagePct,
	BaseHPPct = LocalizationKeys.SkillStat_BaseHPPct,
	Skill1Unlock = LocalizationKeys.SkillStat_Skill1Unlock,
	Skill1MoveDistPct = LocalizationKeys.SkillStat_Skill1MoveDistPct,
	Skill1CooldownReducePct = LocalizationKeys.SkillStat_Skill1CooldownReducePct,
	Skill1DamagePct = LocalizationKeys.SkillStat_Skill1DamagePct,
	Skill2Unlock = LocalizationKeys.SkillStat_Skill2Unlock,
	Skill2RangePct = LocalizationKeys.SkillStat_Skill2RangePct,
	Skill2CooldownReducePct = LocalizationKeys.SkillStat_Skill2CooldownReducePct,
	Skill2DamagePct = LocalizationKeys.SkillStat_Skill2DamagePct,
	DodgeCooldownReducePct = LocalizationKeys.SkillStat_DodgeCooldownReducePct,
	PartBreakPct = LocalizationKeys.SkillStat_PartBreakPct,
	StunPct = LocalizationKeys.SkillStat_StunPct,
	MagicFindPct = LocalizationKeys.SkillStat_MagicFindPct,
	SpecialDamagePct = LocalizationKeys.SkillStat_SpecialDamagePct,
	KnockdownPct = LocalizationKeys.SkillStat_KnockdownPct,
	OverdriveDurationPct = LocalizationKeys.SkillStat_OverdriveDurationPct,
	BossDamagePct = LocalizationKeys.SkillStat_BossDamagePct,
	CritDamageAdd = LocalizationKeys.SkillStat_CritDamageAdd,
}

local COLOR = {
	text = UITheme.color(UIThemeTokens.COLORS.TextPrimary),
	muted = UITheme.color(UIThemeTokens.COLORS.TextMuted),
	emerald = UITheme.color(UIThemeTokens.COLORS.AccentEmerald),
	gold = UITheme.color(UIThemeTokens.COLORS.AccentGold),
	crimson = UITheme.color(UIThemeTokens.COLORS.AccentCrimson),
	amber = UITheme.color(UIThemeTokens.COLORS.AccentAmber),
	cyan = UITheme.color(UIThemeTokens.COLORS.AccentCyan),
	orange = UITheme.color(UIThemeTokens.COLORS.AccentOrange),
	slate = UITheme.color(UIThemeTokens.COLORS.StrokeRim),
	ink = UITheme.color(UIThemeTokens.COLORS.StrokeDark),
	card = UITheme.color(UIThemeTokens.COLORS.SurfaceCard),
	inset = UITheme.color(UIThemeTokens.COLORS.SurfaceInset),
	white = Color3.new(1, 1, 1),
	-- Mockup palette (TASK-111 section 4.4).
	track = UITheme.color("#1E293B"),
	trackRim = UITheme.color("#334155"),
	lockedFill = UITheme.color("#141B2D"),
	lockedRim = UITheme.color("#475569"),
	lockedNode = UITheme.color("#0F172A"),
	badgeFill = UITheme.color("#0F172A"),
	selected = UITheme.color("#FEF08A"),
	flame = UITheme.color("#EF4444"),
	ember = UITheme.color("#F97316"),
	brightGold = UITheme.color("#FDE047"),
	warmGold = UITheme.color("#F59E0B"),
	hubTop = UITheme.color("#451A1A"),
	hubBottom = UITheme.color("#1E1B2E"),
	bronzeTop = UITheme.color("#452414"),
	bronzeBottom = UITheme.color("#1C1917"),
	slateTop = UITheme.color("#1E293B"),
	slateBottom = UITheme.color("#0F172A"),
	pendingFill = UITheme.color("#14532D"),
	pendingRim = UITheme.color("#22C55E"),
	pendingText = UITheme.color("#4ADE80"),
	freeFill = UITheme.color("#422006"),
	headerWhite = UITheme.color("#F8FAFC"),
}

local player = Players.LocalPlayer

local function tr(key: string, args: { [string]: string | number }?): string
	return Localization.getText(key, player, args)
end

local function formatPctNumber(pct: number): string
	if pct ~= pct or pct >= math.huge or pct <= -math.huge then
		return "0"
	end
	local rounded = math.floor(pct * 10 + 0.5) / 10
	if math.abs(rounded - math.floor(rounded + 0.5)) < 1e-6 then
		return tostring(math.floor(rounded + 0.5))
	end
	return string.format("%.1f", rounded)
end

local function signedPct(pct: number): string
	local text = formatPctNumber(pct)
	if pct > 0 then
		return "+" .. text
	end
	return text
end

local function effectLine(statType: string, pct: number): string
	local key = STAT_KEYS[statType]
	if key == nil then
		return ""
	end
	return tr(key, { pct = formatPctNumber(pct) })
end

local function makeLabel(
	parent: Instance,
	name: string,
	maxSize: number,
	minSize: number,
	color: Color3,
	align: Enum.TextXAlignment
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.Text = ""
	label.TextColor3 = color
	label.TextXAlignment = align
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextWrapped = true
	label.Active = false
	label.AutoLocalize = false
	ResponsiveCanvas.fitText(label, maxSize, minSize)
	label.Parent = parent
	return label
end

-- Content-sized pill. Fixed text size keeps AutomaticSize stable (TextScaled + AutomaticSize collapses).
local function makePill(
	parent: Instance,
	name: string,
	fill: Color3,
	textColor: Color3,
	rim: Color3,
	height: number,
	textSize: number
): PillRefs
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = fill
	frame.BackgroundTransparency = 0.05
	frame.BorderSizePixel = 0
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.Size = UDim2.fromOffset(0, height)
	frame.Active = false
	UITheme.applyCorner(frame, 10)
	UITheme.applyStroke(frame, rim, 2, 0)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = frame
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, height)
	label.Font = Enum.Font.GothamBold
	label.Text = ""
	label.TextSize = textSize
	label.TextColor3 = textColor
	label.TextWrapped = false
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Active = false
	label.AutoLocalize = false
	label.ZIndex = 2
	label.Parent = frame
	frame.Parent = parent
	return { frame = frame, label = label }
end

local function disableAutoLocalize(button: PopButton.PopButtonHandle)
	button.button.AutoLocalize = false
end

local function makeIcon(parent: Instance, name: string, iconId: number, size: UDim2, position: UDim2): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = position
	image.Size = size
	image.ScaleType = Enum.ScaleType.Fit
	image.Active = false
	image.ZIndex = 3
	HudIconUtil.applyIcon(image, iconId)
	image.Parent = parent
	return image
end

local function setGradient(gradient: UIGradient, top: Color3, bottom: Color3)
	gradient.Color = ColorSequence.new(top, bottom)
end

local function nodeSide(shape: string, mobile: boolean): number
	if shape == "Diamond" then
		return if mobile then 54 else 64
	elseif shape == "Square" then
		return if mobile then 68 else 82
	end
	return if mobile then 64 else 78
end

local function makeNode(parent: Instance, node: any, hooks: Hooks): NodeWidget
	local shape = if type(node.nodeShape) == "string" then node.nodeShape else "Circle"
	local posX = if type(node.posX) == "number" then node.posX else 0.5
	local posY = if type(node.posY) == "number" then node.posY else 0.5

	local holder = Instance.new("Frame")
	holder.Name = "Node" .. tostring(node.id)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Active = false
	holder.ZIndex = 5

	local rotator = Instance.new("Frame")
	rotator.Name = "Shape"
	rotator.AnchorPoint = Vector2.new(0.5, 0.5)
	rotator.Position = UDim2.fromScale(0.5, 0.5)
	rotator.Size = UDim2.fromScale(1, 1)
	rotator.BackgroundTransparency = 1
	rotator.BorderSizePixel = 0
	rotator.Active = false
	rotator.Rotation = if shape == "Diamond" then 45 else 0
	rotator.ZIndex = 5
	rotator.Parent = holder

	-- Radiant halo sits behind the button and matches the node silhouette (never a square frame on a circle).
	local halo = Instance.new("Frame")
	halo.Name = "Halo"
	halo.AnchorPoint = Vector2.new(0.5, 0.5)
	halo.Position = UDim2.fromScale(0.5, 0.5)
	halo.Size = UDim2.new(1, 14, 1, 14)
	halo.BackgroundTransparency = 1
	halo.BorderSizePixel = 0
	halo.Visible = false
	halo.Active = false
	halo.ZIndex = 4
	local haloCorner = UITheme.applyCorner(halo, if shape == "Square" then 18 else 6)
	if shape == "Circle" then
		haloCorner.CornerRadius = UDim.new(0.5, 0)
	end
	local haloStroke = UITheme.applyStroke(halo, COLOR.selected, 3, 0.45)
	haloStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	halo.Parent = rotator

	local button = Instance.new("TextButton")
	button.Name = "Hit"
	button.Size = UDim2.fromScale(1, 1)
	button.BackgroundColor3 = COLOR.white
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Text = ""
	button.AutoLocalize = false
	button.ZIndex = 5
	if shape == "Circle" then
		local circle = UITheme.applyCorner(button, 0)
		circle.CornerRadius = UDim.new(0.5, 0)
	elseif shape == "Square" then
		UITheme.applyCorner(button, 14)
	else
		UITheme.applyCorner(button, 6)
	end
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	setGradient(gradient, COLOR.slateTop, COLOR.slateBottom)
	gradient.Parent = button
	local stroke = UITheme.applyStroke(button, COLOR.slate, 3, 0)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	button.Parent = rotator

	-- Square nodes keep the authored SlotSelected skin; circles and diamonds use the halo only.
	local overlay = Instance.new("ImageLabel")
	overlay.Name = "Selected"
	overlay.AnchorPoint = Vector2.new(0.5, 0.5)
	overlay.Position = UDim2.fromScale(0.5, 0.5)
	overlay.Size = UDim2.new(1, 10, 1, 10)
	overlay.BackgroundTransparency = 1
	overlay.Visible = false
	overlay.Active = false
	overlay.ZIndex = 6
	UITheme.applySkin(overlay, "SlotSelected")
	overlay.Parent = button

	local iconId = if type(node.iconId) == "number" then node.iconId else HudIconUtil.Ids.Skills
	local iconScale = if shape == "Diamond" then 0.6 else 0.68
	local icon = makeIcon(button, "Icon", iconId, UDim2.fromScale(iconScale, iconScale), UDim2.fromScale(0.5, 0.5))
	icon.Rotation = if shape == "Diamond" then -45 else 0
	icon.ZIndex = 7

	local nodeId = node.id
	button.Activated:Connect(function()
		hooks.select(nodeId)
	end)

	local title = makeLabel(holder, "Title", 22, 13, COLOR.text, Enum.TextXAlignment.Center)
	title.TextWrapped = true
	title.ZIndex = 6
	UITheme.applyStroke(title, COLOR.ink, 1.5, 0)

	local rankPill = Instance.new("Frame")
	rankPill.Name = "RankPill"
	rankPill.AnchorPoint = Vector2.new(0.5, 0)
	rankPill.BackgroundColor3 = COLOR.badgeFill
	rankPill.BorderSizePixel = 0
	rankPill.Active = false
	rankPill.ZIndex = 6
	UITheme.applyCorner(rankPill, 6)
	UITheme.applyStroke(rankPill, COLOR.lockedRim, 1.5, 0)
	local rank = makeLabel(rankPill, "Rank", 20, 11, COLOR.text, Enum.TextXAlignment.Center)
	rank.Size = UDim2.fromScale(1, 1)
	rank.TextWrapped = false
	rank.ZIndex = 7
	rankPill.Parent = holder

	local lock = makeIcon(holder, "Lock", HudIconUtil.Ids.UiLock, UDim2.fromOffset(18, 18), UDim2.fromScale(0.5, 0.5))
	lock.Visible = false
	lock.ZIndex = 8

	local badge = Instance.new("Frame")
	badge.Name = "Delta"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Size = UDim2.fromOffset(38, 20)
	badge.BackgroundColor3 = COLOR.emerald
	badge.BorderSizePixel = 0
	badge.Visible = false
	badge.Active = false
	badge.ZIndex = 8
	UITheme.applyCorner(badge, 8)
	UITheme.applyStroke(badge, COLOR.ink, 1.5, 0)
	local badgeText = makeLabel(badge, "DeltaText", 15, 7, COLOR.ink, Enum.TextXAlignment.Center)
	badgeText.Size = UDim2.fromScale(1, 1)
	badgeText.TextWrapped = false
	badgeText.ZIndex = 9
	badge.Parent = holder

	holder.Parent = parent
	return {
		id = nodeId,
		nameKey = if type(node.nameKey) == "string" then node.nameKey else "",
		statType = if type(node.statType) == "string" then node.statType else "",
		iconId = iconId,
		shape = shape,
		above = posY < 0.5,
		posX = posX,
		posY = posY,
		holder = holder,
		rotator = rotator,
		halo = halo,
		haloCorner = haloCorner,
		button = button,
		gradient = gradient,
		icon = icon,
		overlay = overlay,
		title = title,
		rankPill = rankPill,
		rank = rank,
		lock = lock,
		badge = badge,
		badgeText = badgeText,
		stroke = stroke,
	}
end

-- Sizes and anchors a node for PC or Mobile. The diamond reaches beyond its holder after the 45 degree turn.
local function sizeNode(widget: NodeWidget, mobile: boolean)
	local side = nodeSide(widget.shape, mobile)
	local reach = if widget.shape == "Diamond" then math.floor(side * 0.21) else 0
	widget.holder.Size = UDim2.fromOffset(side, side)
	local pillW = if mobile then 58 else 66
	local pillH = if mobile then 22 else 26
	local titleW = if mobile then 104 else 116
	local titleH = if mobile then 34 else 42
	widget.rankPill.Size = UDim2.fromOffset(pillW, pillH)
	widget.rankPill.Position = UDim2.new(0.5, 0, 1, reach + 4)
	widget.title.Size = UDim2.fromOffset(titleW, titleH)
	if widget.above then
		widget.title.AnchorPoint = Vector2.new(0.5, 1)
		widget.title.Position = UDim2.new(0.5, 0, 0, -(reach + 4))
	else
		widget.title.AnchorPoint = Vector2.new(0.5, 0)
		widget.title.Position = UDim2.new(0.5, 0, 1, reach + 4 + pillH + 3)
	end
	local badgeK = if widget.shape == "Square" then 0.46 elseif widget.shape == "Diamond" then 0.38 else 0.4
	widget.badge.Position = UDim2.new(0.5, math.floor(side * badgeK), 0.5, -math.floor(side * badgeK))
	widget.lock.Position = UDim2.new(0.5, math.floor(side * 0.36), 0.5, math.floor(side * 0.36))
end

local function makeHub(parent: Instance): HubWidget
	local root = Instance.new("Frame")
	root.Name = "Hub"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Size = UDim2.fromOffset(76, 76)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Active = false
	root.ZIndex = 4

	local ring = Instance.new("Frame")
	ring.Name = "OuterRing"
	ring.Size = UDim2.fromScale(1, 1)
	ring.BackgroundColor3 = COLOR.ink
	ring.BorderSizePixel = 0
	ring.Active = false
	ring.ZIndex = 4
	UITheme.applyCorner(ring, 0).CornerRadius = UDim.new(0.5, 0)
	ring.Parent = root

	local medal = Instance.new("Frame")
	medal.Name = "Medal"
	medal.AnchorPoint = Vector2.new(0.5, 0.5)
	medal.Position = UDim2.fromScale(0.5, 0.5)
	medal.Size = UDim2.new(1, -6, 1, -6)
	medal.BackgroundColor3 = COLOR.white
	medal.BorderSizePixel = 0
	medal.Active = false
	medal.ZIndex = 5
	UITheme.applyCorner(medal, 0).CornerRadius = UDim.new(0.5, 0)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	setGradient(gradient, COLOR.hubTop, COLOR.hubBottom)
	gradient.Parent = medal
	local stroke = UITheme.applyStroke(medal, COLOR.warmGold, 3.5, 0)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	medal.Parent = root

	local label = makeLabel(medal, "Level", 25, 12, COLOR.headerWhite, Enum.TextXAlignment.Center)
	label.Position = UDim2.fromOffset(4, 0)
	label.Size = UDim2.new(1, -8, 1, 0)
	label.TextWrapped = false
	label.ZIndex = 6
	local lock = makeIcon(medal, "Lock", HudIconUtil.Ids.UiLock, UDim2.fromOffset(20, 20), UDim2.fromScale(0.5, 0.34))
	lock.Visible = false
	lock.ZIndex = 6
	root.Parent = parent
	return { root = root, ring = ring, medal = medal, gradient = gradient, label = label, lock = lock, stroke = stroke }
end

local function makeBeam(parent: Instance, name: string, zIndex: number): (Frame, UIGradient)
	local beam = Instance.new("Frame")
	beam.Name = name
	beam.AnchorPoint = Vector2.new(0.5, 0.5)
	beam.BackgroundColor3 = COLOR.white
	beam.BorderSizePixel = 0
	beam.Active = false
	beam.ZIndex = zIndex
	UITheme.applyCorner(beam, 0).CornerRadius = UDim.new(0.5, 0)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 0
	gradient.Parent = beam
	beam.Parent = parent
	return beam, gradient
end

local function makePopup(
	parent: Instance,
	name: string,
	hooks: Hooks,
	confirmName: string,
	onConfirm: () -> ()
): PopupRefs
	local card = UITheme.createPanel("Card", name, parent)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(560, 280)
	card.ZIndex = 41
	card.Visible = false
	card.Active = true
	local title = makeLabel(card, "Title", 32, 8, COLOR.text, Enum.TextXAlignment.Center)
	title.Position = UDim2.fromOffset(24, 28)
	title.Size = UDim2.new(1, -48, 0, 40)
	title.ZIndex = 42
	local body = makeLabel(card, "Body", 22, 8, COLOR.muted, Enum.TextXAlignment.Center)
	body.Position = UDim2.fromOffset(28, 84)
	body.Size = UDim2.new(1, -56, 0, 72)
	body.ZIndex = 42
	local cancel = PopButton.create({
		name = "Cancel",
		parent = card,
		size = UDim2.fromOffset(220, 56),
		position = UDim2.new(0, 36, 1, -28),
		anchorPoint = Vector2.new(0, 1),
		variant = "Neutral",
		maxTextSize = 24,
		minTextSize = 8,
		onActivated = function()
			hooks.cancelPopup()
		end,
	})
	disableAutoLocalize(cancel)
	cancel.root.ZIndex = 42
	local confirm = PopButton.create({
		name = confirmName,
		parent = card,
		size = UDim2.fromOffset(220, 56),
		position = UDim2.new(1, -36, 1, -28),
		anchorPoint = Vector2.new(1, 1),
		variant = "Danger",
		maxTextSize = 24,
		minTextSize = 8,
		onActivated = onConfirm,
	})
	disableAutoLocalize(confirm)
	confirm.root.ZIndex = 42
	return { card = card, title = title, body = body, cancel = cancel, confirm = confirm }
end

local function collectNodes(catalog: any): ({ [number]: any }, { any })
	local byId: { [number]: any } = {}
	local list: { any } = {}
	local source = catalog.skillNodeList
	if type(source) ~= "table" then
		source = {}
		if type(catalog.skillNodesById) == "table" then
			for _, node in catalog.skillNodesById do
				table.insert(source, node)
			end
		end
	end
	for _, node in source do
		if type(node) == "table" and type(node.id) == "number" then
			byId[node.id] = node
			table.insert(list, node)
		end
	end
	table.sort(list, function(a: any, b: any)
		local tierA = if type(a.tier) == "number" then a.tier else 1
		local tierB = if type(b.tier) == "number" then b.tier else 1
		if tierA ~= tierB then
			return tierA < tierB
		end
		return a.id < b.id
	end)
	return byId, list
end

local function copyRanks(ranks: { [number]: number }): { [number]: number }
	local copy: { [number]: number } = {}
	for nodeId, rank in ranks do
		if type(nodeId) == "number" and type(rank) == "number" and rank > 0 then
			copy[nodeId] = rank
		end
	end
	return copy
end

local function ranksEqual(left: { [number]: number }, right: { [number]: number }): boolean
	local seen: { [number]: boolean } = {}
	for nodeId, rank in left do
		seen[nodeId] = true
		local other = right[nodeId] or 0
		local mine = if type(rank) == "number" then rank else 0
		if mine ~= other then
			return false
		end
	end
	for nodeId, rank in right do
		if not seen[nodeId] and (rank or 0) ~= (left[nodeId] or 0) then
			return false
		end
	end
	return true
end

local function readCommitted(snapshot: any): { [number]: number }
	local ranks: { [number]: number } = {}
	local raw = snapshot.skillRanks
	if type(raw) ~= "table" then
		return ranks
	end
	for key, value in raw :: { [any]: any } do
		local nodeId = if type(key) == "number" then key else tonumber(key)
		if type(nodeId) == "number" and nodeId > 0 and type(value) == "number" and value == value and value > 0 then
			ranks[nodeId] = math.floor(value)
		end
	end
	return ranks
end

local function makeArcaneRings(board: Instance)
	for index, diameter in { 360, 540, 720 } do
		local ring = Instance.new("Frame")
		ring.Name = "ArcaneRing" .. tostring(index)
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromOffset(diameter, diameter)
		ring.BackgroundTransparency = 1
		ring.BorderSizePixel = 0
		ring.Active = false
		ring.ZIndex = 1
		UITheme.applyCorner(ring, 0).CornerRadius = UDim.new(0.5, 0)
		local stroke = UITheme.applyStroke(ring, COLOR.trackRim, 1.5, 0.82)
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ring.Parent = board
	end
end

local function buildInspector(root: Frame, hooks: Hooks)
	local inspector = UITheme.createPanel("Card", "Inspector", root)
	inspector.Position = UDim2.new(0.68, 7, 0, 0)
	inspector.Size = UDim2.new(0.32, -7, 1, 0)
	inspector.ZIndex = 2

	local iconHolder = Instance.new("Frame")
	iconHolder.Name = "NodeIcon"
	iconHolder.Position = UDim2.fromOffset(16, 16)
	iconHolder.Size = UDim2.fromOffset(76, 76)
	iconHolder.BackgroundColor3 = COLOR.inset
	iconHolder.BorderSizePixel = 0
	iconHolder.Active = false
	iconHolder.ZIndex = 3
	UITheme.applyCorner(iconHolder, 14)
	UITheme.applyStroke(iconHolder, COLOR.gold, 3, 0)
	iconHolder.Parent = inspector
	local iconRotator = Instance.new("Frame")
	iconRotator.Name = "Rotator"
	iconRotator.BackgroundTransparency = 1
	iconRotator.Size = UDim2.fromScale(1, 1)
	iconRotator.Active = false
	iconRotator.ZIndex = 3
	iconRotator.Parent = iconHolder
	local icon =
		makeIcon(iconRotator, "Icon", HudIconUtil.Ids.Skills, UDim2.fromScale(0.68, 0.68), UDim2.fromScale(0.5, 0.5))

	local nodeName = makeLabel(inspector, "NodeName", 28, 8, COLOR.text, Enum.TextXAlignment.Left)
	nodeName.Position = UDim2.fromOffset(106, 14)
	nodeName.Size = UDim2.new(1, -122, 0, 34)
	nodeName.TextWrapped = false
	nodeName.ZIndex = 3

	local pillRow = Instance.new("Frame")
	pillRow.Name = "PillRow"
	pillRow.BackgroundTransparency = 1
	pillRow.BorderSizePixel = 0
	pillRow.Position = UDim2.fromOffset(106, 56)
	pillRow.Size = UDim2.new(1, -122, 0, 34)
	pillRow.Active = false
	pillRow.ZIndex = 3
	local pillLayout = Instance.new("UIListLayout")
	pillLayout.FillDirection = Enum.FillDirection.Horizontal
	pillLayout.Padding = UDim.new(0, 8)
	pillLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	pillLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pillLayout.Parent = pillRow
	pillRow.Parent = inspector
	local rankPill = makePill(pillRow, "RankPill", COLOR.freeFill, COLOR.brightGold, COLOR.warmGold, 30, 18)
	rankPill.frame.LayoutOrder = 1
	rankPill.frame.ZIndex = 3
	local draftPill = makePill(pillRow, "DraftPill", COLOR.pendingFill, COLOR.pendingText, COLOR.pendingRim, 30, 18)
	draftPill.frame.LayoutOrder = 2
	draftPill.frame.Visible = false
	draftPill.frame.ZIndex = 3

	local subtitle = makeLabel(inspector, "Unlock", 18, 8, COLOR.muted, Enum.TextXAlignment.Left)
	subtitle.Position = UDim2.fromOffset(16, 102)
	subtitle.Size = UDim2.new(1, -32, 0, 24)
	subtitle.ZIndex = 3

	-- Lower stack is anchored to the bottom: actions, hint, divider, cost, +/- buttons.
	local effect = UITheme.createPanel("Inset", "Effect", inspector)
	effect.Position = UDim2.fromOffset(16, 134)
	effect.Size = UDim2.new(1, -32, 1, -366)
	effect.ZIndex = 3
	local effectPad = Instance.new("UIPadding")
	effectPad.PaddingTop = UDim.new(0, 12)
	effectPad.PaddingBottom = UDim.new(0, 12)
	effectPad.PaddingLeft = UDim.new(0, 14)
	effectPad.PaddingRight = UDim.new(0, 14)
	effectPad.Parent = effect
	local effectLayout = Instance.new("UIListLayout")
	effectLayout.FillDirection = Enum.FillDirection.Vertical
	effectLayout.Padding = UDim.new(0, 10)
	effectLayout.SortOrder = Enum.SortOrder.LayoutOrder
	effectLayout.Parent = effect

	local function effectRow(name: string, order: number): (Frame, TextLabel, TextLabel)
		local row = Instance.new("Frame")
		row.Name = name
		row.BackgroundTransparency = 1
		row.Size = UDim2.new(1, 0, 0, 58)
		row.LayoutOrder = order
		row.Active = false
		row.ZIndex = 4
		local caption = makeLabel(row, "Caption", 16, 7, COLOR.muted, Enum.TextXAlignment.Left)
		caption.Size = UDim2.new(1, 0, 0, 20)
		caption.ZIndex = 4
		local value = makeLabel(row, "Value", 22, 8, COLOR.text, Enum.TextXAlignment.Left)
		value.Position = UDim2.fromOffset(0, 22)
		value.Size = UDim2.new(1, 0, 0, 32)
		value.ZIndex = 4
		row.Parent = effect
		return row, caption, value
	end

	local _currentRow, currentCaption, currentValue = effectRow("Current", 1)
	local draftRow, draftCaption, draftValue = effectRow("Draft", 2)
	draftCaption.TextColor3 = COLOR.pendingText
	draftValue.TextColor3 = COLOR.pendingText
	local _nextRow, nextCaption, nextValue = effectRow("Next", 3)

	local prompt = makeLabel(inspector, "Prompt", 22, 8, COLOR.muted, Enum.TextXAlignment.Center)
	prompt.Position = UDim2.fromOffset(16, 160)
	prompt.Size = UDim2.new(1, -32, 0, 80)
	prompt.Visible = false
	prompt.ZIndex = 4

	local adjust = Instance.new("Frame")
	adjust.Name = "Adjust"
	adjust.AnchorPoint = Vector2.new(0, 1)
	adjust.Position = UDim2.new(0, 16, 1, -164)
	adjust.Size = UDim2.new(1, -32, 0, 56)
	adjust.BackgroundTransparency = 1
	adjust.BorderSizePixel = 0
	adjust.Active = false
	adjust.ZIndex = 3
	adjust.Parent = inspector
	local minus = PopButton.create({
		name = "Minus",
		parent = adjust,
		size = UDim2.new(0.5, -6, 1, 0),
		position = UDim2.fromOffset(0, 0),
		variant = "Danger",
		text = "-",
		maxTextSize = 32,
		minTextSize = 8,
		onActivated = function()
			hooks.decrement()
		end,
	})
	disableAutoLocalize(minus)
	minus.root.ZIndex = 5
	local plus = PopButton.create({
		name = "Plus",
		parent = adjust,
		size = UDim2.new(0.5, -6, 1, 0),
		position = UDim2.new(0.5, 6, 0, 0),
		variant = "Primary",
		text = "+",
		maxTextSize = 32,
		minTextSize = 8,
		onActivated = function()
			hooks.increment()
		end,
	})
	disableAutoLocalize(plus)
	plus.root.ZIndex = 5
	local cost = makeLabel(inspector, "Cost", 18, 8, COLOR.muted, Enum.TextXAlignment.Center)
	cost.AnchorPoint = Vector2.new(0.5, 1)
	cost.Position = UDim2.new(0.5, 0, 1, -130)
	cost.Size = UDim2.new(1, -32, 0, 26)
	cost.ZIndex = 3

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.AnchorPoint = Vector2.new(0.5, 1)
	divider.Position = UDim2.new(0.5, 0, 1, -122)
	divider.Size = UDim2.new(1, -32, 0, 2)
	divider.BackgroundColor3 = COLOR.trackRim
	divider.BorderSizePixel = 0
	divider.Active = false
	divider.ZIndex = 3
	divider.Parent = inspector

	local hint = makeLabel(inspector, "Hint", 17, 7, COLOR.muted, Enum.TextXAlignment.Center)
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -92)
	hint.Size = UDim2.new(1, -32, 0, 26)
	hint.ZIndex = 3

	local pcActionRow = Instance.new("Frame")
	pcActionRow.Name = "Actions"
	pcActionRow.AnchorPoint = Vector2.new(0, 1)
	pcActionRow.Position = UDim2.new(0, 16, 1, -22)
	pcActionRow.Size = UDim2.new(1, -32, 0, 60)
	pcActionRow.BackgroundTransparency = 1
	pcActionRow.BorderSizePixel = 0
	pcActionRow.Active = false
	pcActionRow.ZIndex = 3
	pcActionRow.Parent = inspector

	return {
		inspector = inspector,
		iconHolder = iconHolder,
		iconRotator = iconRotator,
		icon = icon,
		nodeName = nodeName,
		rankPill = rankPill,
		draftPill = draftPill,
		subtitle = subtitle,
		effect = effect,
		currentCaption = currentCaption,
		currentValue = currentValue,
		draftCaption = draftCaption,
		draftValue = draftValue,
		draftRow = draftRow,
		nextCaption = nextCaption,
		nextValue = nextValue,
		prompt = prompt,
		adjust = adjust,
		minus = minus,
		plus = plus,
		cost = cost,
		divider = divider,
		hint = hint,
		pcActionRow = pcActionRow,
	}
end

local function buildDrawer(root: Frame, hooks: Hooks)
	local drawer = UITheme.createPanel("Card", "InspectDrawer", root)
	drawer.AnchorPoint = Vector2.new(0.5, 1)
	drawer.Position = UDim2.new(0.5, 0, 1, -76)
	drawer.Size = UDim2.new(0.56, 0, 0, 102)
	drawer.Visible = false
	drawer.Active = true -- swallow taps so they never reach BoardCatcher or the nodes underneath
	drawer.ZIndex = 20
	UITheme.applyStroke(drawer, COLOR.warmGold, 2, 0)
	local drawerIcon =
		makeIcon(drawer, "Icon", HudIconUtil.Ids.Skills, UDim2.fromOffset(60, 60), UDim2.fromOffset(46, 51))
	drawerIcon.ZIndex = 21

	local row = Instance.new("Frame")
	row.Name = "TitleRow"
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.ClipsDescendants = true
	row.Position = UDim2.fromOffset(88, 10)
	row.Size = UDim2.new(1, -250, 0, 34)
	row.Active = false
	row.ZIndex = 21
	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.Padding = UDim.new(0, 8)
	rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Parent = row
	row.Parent = drawer

	local drawerName = Instance.new("TextLabel")
	drawerName.Name = "Name"
	drawerName.BackgroundTransparency = 1
	drawerName.BorderSizePixel = 0
	drawerName.AutomaticSize = Enum.AutomaticSize.X
	drawerName.Size = UDim2.fromOffset(0, 34)
	drawerName.Font = Enum.Font.GothamBold
	drawerName.Text = ""
	drawerName.TextSize = 24
	drawerName.TextColor3 = COLOR.text
	drawerName.TextWrapped = false
	drawerName.TextXAlignment = Enum.TextXAlignment.Left
	drawerName.Active = false
	drawerName.AutoLocalize = false
	drawerName.LayoutOrder = 1
	drawerName.ZIndex = 22
	drawerName.Parent = row
	local drawerRank = makePill(row, "RankPill", COLOR.badgeFill, COLOR.muted, COLOR.lockedRim, 26, 16)
	drawerRank.frame.LayoutOrder = 2
	drawerRank.frame.ZIndex = 22
	local drawerDelta = makePill(row, "DeltaPill", COLOR.pendingFill, COLOR.pendingText, COLOR.pendingRim, 26, 16)
	drawerDelta.frame.LayoutOrder = 3
	drawerDelta.frame.ZIndex = 22

	local drawerPreview = makeLabel(drawer, "Preview", 20, 8, COLOR.text, Enum.TextXAlignment.Left)
	drawerPreview.Position = UDim2.fromOffset(88, 52)
	drawerPreview.Size = UDim2.new(1, -250, 0, 34)
	drawerPreview.TextWrapped = false
	drawerPreview.ZIndex = 21

	local drawerMinus = PopButton.create({
		name = "DrawerMinus",
		parent = drawer,
		anchorPoint = Vector2.new(1, 0.5),
		position = UDim2.new(1, -88, 0.56, 0),
		size = UDim2.fromOffset(64, 60),
		variant = "Danger",
		text = "-",
		maxTextSize = 32,
		minTextSize = 8,
		onActivated = function()
			hooks.decrement()
		end,
	})
	disableAutoLocalize(drawerMinus)
	drawerMinus.root.ZIndex = 23
	local drawerPlus = PopButton.create({
		name = "DrawerPlus",
		parent = drawer,
		anchorPoint = Vector2.new(1, 0.5),
		position = UDim2.new(1, -14, 0.56, 0),
		size = UDim2.fromOffset(64, 60),
		variant = "Primary",
		text = "+",
		maxTextSize = 32,
		minTextSize = 8,
		onActivated = function()
			hooks.increment()
		end,
	})
	disableAutoLocalize(drawerPlus)
	drawerPlus.root.ZIndex = 23

	local drawerClose = Instance.new("ImageButton")
	drawerClose.Name = "Dismiss"
	drawerClose.AnchorPoint = Vector2.new(0.5, 0.5)
	drawerClose.Position = UDim2.new(1, -6, 0, 6)
	drawerClose.Size = UDim2.fromOffset(28, 28)
	drawerClose.BackgroundTransparency = 1
	drawerClose.BorderSizePixel = 0
	drawerClose.AutoButtonColor = false
	drawerClose.ZIndex = 24
	drawerClose.Parent = drawer
	if not HudIconUtil.applyIcon(drawerClose, HudIconUtil.Ids.UiCloseX) then
		local fallback = makeLabel(drawerClose, "Fallback", 18, 8, COLOR.text, Enum.TextXAlignment.Center)
		fallback.Size = UDim2.fromScale(1, 1)
		fallback.Text = "X"
	end
	drawerClose.Activated:Connect(function()
		hooks.dismiss()
	end)

	return {
		drawer = drawer,
		drawerIcon = drawerIcon,
		drawerName = drawerName,
		drawerRank = drawerRank,
		drawerDelta = drawerDelta,
		drawerPreview = drawerPreview,
		drawerMinus = drawerMinus,
		drawerPlus = drawerPlus,
	}
end

local function buildUi(parent: Instance, nodeList: { any }, hooks: Hooks): BoardUi
	local root = Instance.new("Frame")
	root.Name = "SkillTree"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Size = UDim2.fromScale(1, 1)
	root.Active = false
	root.Parent = parent

	-- Geometry below is the PC default; applyLayout() rewrites it for compact screens.
	local boardCard = UITheme.createPanel("Card", "BoardCard", root)
	boardCard.Position = UDim2.fromOffset(0, 0)
	boardCard.Size = UDim2.new(0.68, -7, 1, 0)
	boardCard.ZIndex = 1

	local board = UITheme.createPanel("Inset", "Board", boardCard)
	board.Position = UDim2.fromOffset(10, 10)
	board.Size = UDim2.new(1, -20, 1, -20)
	board.ClipsDescendants = true
	board.ZIndex = 1
	makeArcaneRings(board)

	local constellationScroll = Instance.new("ScrollingFrame")
	constellationScroll.Name = "ConstellationScroll"
	constellationScroll.BackgroundTransparency = 1
	constellationScroll.BorderSizePixel = 0
	constellationScroll.Size = UDim2.fromScale(1, 1)
	constellationScroll.CanvasSize = UDim2.fromScale(1, 1)
	constellationScroll.ScrollingDirection = Enum.ScrollingDirection.X
	constellationScroll.ScrollBarThickness = SkillTreeUiRules.SCROLL_BAR_THICKNESS
	constellationScroll.ScrollBarImageTransparency = 1
	constellationScroll.ElasticBehavior = Enum.ElasticBehavior.Never
	constellationScroll.ClipsDescendants = true
	constellationScroll.Active = true
	constellationScroll.ZIndex = 2
	constellationScroll.Parent = board

	local constellation = Instance.new("Frame")
	constellation.Name = "Constellation"
	constellation.BackgroundTransparency = 1
	constellation.BorderSizePixel = 0
	constellation.Size = UDim2.fromScale(1, 1)
	constellation.Active = false
	constellation.ZIndex = 2
	constellation.Parent = constellationScroll

	local catcher = Instance.new("TextButton")
	catcher.Name = "BoardCatcher"
	catcher.Size = UDim2.fromScale(1, 1)
	catcher.BackgroundTransparency = 1
	catcher.BorderSizePixel = 0
	catcher.Text = ""
	catcher.AutoButtonColor = false
	catcher.AutoLocalize = false
	catcher.ZIndex = 1
	catcher.Parent = constellation
	catcher.Activated:Connect(function()
		hooks.dismiss()
	end)

	local pillRow = Instance.new("Frame")
	pillRow.Name = "Pills"
	pillRow.BackgroundTransparency = 1
	pillRow.BorderSizePixel = 0
	pillRow.Position = UDim2.fromOffset(16, 12)
	pillRow.Size = UDim2.new(1, -32, 0, 34)
	pillRow.Active = false
	pillRow.ZIndex = 8
	local pillLayout = Instance.new("UIListLayout")
	pillLayout.FillDirection = Enum.FillDirection.Horizontal
	pillLayout.Padding = UDim.new(0, 8)
	pillLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	pillLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pillLayout.Parent = pillRow
	local usedPill = makePill(pillRow, "Used", COLOR.track, COLOR.text, COLOR.lockedRim, 32, 18)
	usedPill.frame.LayoutOrder = 1
	usedPill.frame.ZIndex = 8
	local pendingPill = makePill(pillRow, "Pending", COLOR.pendingFill, COLOR.pendingText, COLOR.pendingRim, 32, 18)
	pendingPill.frame.LayoutOrder = 2
	pendingPill.frame.Visible = false
	pendingPill.frame.ZIndex = 8
	local freePill = makePill(pillRow, "Free", COLOR.freeFill, COLOR.brightGold, COLOR.warmGold, 32, 18)
	freePill.frame.LayoutOrder = 3
	freePill.frame.ZIndex = 8
	pillRow.Parent = board

	local banner = Instance.new("Frame")
	banner.Name = "DungeonBanner"
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, 54)
	banner.Size = UDim2.new(0.72, 0, 0, 36)
	banner.BackgroundColor3 = COLOR.crimson
	banner.BackgroundTransparency = 0.08
	banner.BorderSizePixel = 0
	banner.Visible = false
	banner.Active = false
	banner.ZIndex = 9
	UITheme.applyCorner(banner, 8)
	UITheme.applyStroke(banner, COLOR.amber, 2, 0)
	local bannerLabel = makeLabel(banner, "Text", 18, 8, COLOR.text, Enum.TextXAlignment.Center)
	bannerLabel.Size = UDim2.fromScale(1, 1)
	bannerLabel.ZIndex = 9
	banner.Parent = board

	local inspectorRefs = buildInspector(root, hooks)

	local mobileStrip = Instance.new("Frame")
	mobileStrip.Name = "MobileActions"
	mobileStrip.Position = UDim2.new(0, 0, 1, -68)
	mobileStrip.Size = UDim2.new(1, 0, 0, 68)
	mobileStrip.BackgroundTransparency = 1
	mobileStrip.BorderSizePixel = 0
	mobileStrip.Visible = false
	mobileStrip.Active = false
	mobileStrip.ZIndex = 6
	mobileStrip.Parent = root
	local mobileLeft = Instance.new("Frame")
	mobileLeft.Name = "Left"
	mobileLeft.AnchorPoint = Vector2.new(0, 0.5)
	mobileLeft.Position = UDim2.new(0, 6, 0.5, 0)
	mobileLeft.Size = UDim2.new(0.4, 0, 0, 44)
	mobileLeft.BackgroundTransparency = 1
	mobileLeft.BorderSizePixel = 0
	mobileLeft.Active = false
	mobileLeft.ZIndex = 6
	local leftLayout = Instance.new("UIListLayout")
	leftLayout.FillDirection = Enum.FillDirection.Horizontal
	leftLayout.Padding = UDim.new(0, 10)
	leftLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	leftLayout.SortOrder = Enum.SortOrder.LayoutOrder
	leftLayout.Parent = mobileLeft
	mobileLeft.Parent = mobileStrip
	local mobileFree = makePill(mobileLeft, "FreeSp", COLOR.freeFill, COLOR.brightGold, COLOR.warmGold, 44, 22)
	mobileFree.frame.LayoutOrder = 1
	mobileFree.frame.ZIndex = 6
	local mobileHint = makePill(mobileLeft, "LobbyOnly", COLOR.badgeFill, COLOR.muted, COLOR.lockedRim, 36, 16)
	mobileHint.frame.LayoutOrder = 2
	mobileHint.frame.ZIndex = 6
	local mobileActionRow = Instance.new("Frame")
	mobileActionRow.Name = "Buttons"
	mobileActionRow.AnchorPoint = Vector2.new(1, 0.5)
	mobileActionRow.Position = UDim2.new(1, -6, 0.5, -3)
	mobileActionRow.Size = UDim2.new(0.55, 0, 0, 52)
	mobileActionRow.BackgroundTransparency = 1
	mobileActionRow.BorderSizePixel = 0
	mobileActionRow.Active = false
	mobileActionRow.ZIndex = 6
	local actionLayout = Instance.new("UIListLayout")
	actionLayout.FillDirection = Enum.FillDirection.Horizontal
	actionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	actionLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actionLayout.Padding = UDim.new(0, 12)
	actionLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actionLayout.Parent = mobileActionRow
	mobileActionRow.Parent = mobileStrip

	local resetButton = PopButton.create({
		name = "ResetAll",
		parent = inspectorRefs.pcActionRow,
		size = UDim2.new(0.5, -6, 1, 0),
		position = UDim2.fromOffset(0, 0),
		layoutOrder = 1,
		variant = "Danger",
		maxTextSize = 22,
		minTextSize = 8,
		onActivated = function()
			hooks.reset()
		end,
	})
	disableAutoLocalize(resetButton)
	resetButton.root.ZIndex = 5
	local applyButton = PopButton.create({
		name = "Apply",
		parent = inspectorRefs.pcActionRow,
		size = UDim2.new(0.5, -6, 1, 0),
		position = UDim2.new(0.5, 6, 0, 0),
		layoutOrder = 2,
		variant = "Primary",
		maxTextSize = 22,
		minTextSize = 8,
		onActivated = function()
			hooks.apply()
		end,
	})
	disableAutoLocalize(applyButton)
	applyButton.root.ZIndex = 5
	local applyGlow = Instance.new("UIStroke")
	applyGlow.Name = "DirtyGlow"
	applyGlow.Color = COLOR.brightGold
	applyGlow.Thickness = 3
	applyGlow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	applyGlow.Enabled = false
	applyGlow.Parent = applyButton.root

	local drawerRefs = buildDrawer(root, hooks)

	local dimmer = Instance.new("Frame")
	dimmer.Name = "PopupDimmer"
	dimmer.Size = UDim2.fromScale(1, 1)
	dimmer.BackgroundColor3 = COLOR.ink
	dimmer.BackgroundTransparency = 0.45
	dimmer.BorderSizePixel = 0
	dimmer.Visible = false
	dimmer.Active = true
	dimmer.ZIndex = 40
	dimmer.Parent = root

	local resetPopup = makePopup(dimmer, "ResetPopup", hooks, "Confirm", function()
		hooks.confirmReset()
	end)
	local discardPopup = makePopup(dimmer, "DiscardPopup", hooks, "Discard", function()
		hooks.confirmDiscard()
	end)

	local nodes: { NodeWidget } = {}
	for _, node in nodeList do
		table.insert(nodes, makeNode(constellation, node, hooks))
	end

	return {
		root = root,
		boardCard = boardCard,
		board = board,
		constellationScroll = constellationScroll,
		constellation = constellation,
		usedPill = usedPill,
		pendingPill = pendingPill,
		freePill = freePill,
		banner = banner,
		bannerLabel = bannerLabel,
		inspector = inspectorRefs.inspector,
		iconHolder = inspectorRefs.iconHolder,
		iconRotator = inspectorRefs.iconRotator,
		icon = inspectorRefs.icon,
		nodeName = inspectorRefs.nodeName,
		rankPill = inspectorRefs.rankPill,
		draftPill = inspectorRefs.draftPill,
		subtitle = inspectorRefs.subtitle,
		effect = inspectorRefs.effect,
		currentCaption = inspectorRefs.currentCaption,
		currentValue = inspectorRefs.currentValue,
		draftCaption = inspectorRefs.draftCaption,
		draftValue = inspectorRefs.draftValue,
		draftRow = inspectorRefs.draftRow,
		nextCaption = inspectorRefs.nextCaption,
		nextValue = inspectorRefs.nextValue,
		prompt = inspectorRefs.prompt,
		adjust = inspectorRefs.adjust,
		minus = inspectorRefs.minus,
		plus = inspectorRefs.plus,
		cost = inspectorRefs.cost,
		divider = inspectorRefs.divider,
		hint = inspectorRefs.hint,
		pcActionRow = inspectorRefs.pcActionRow,
		resetButton = resetButton,
		applyButton = applyButton,
		applyGlow = applyGlow,
		mobileStrip = mobileStrip,
		mobileFree = mobileFree,
		mobileHint = mobileHint,
		mobileActionRow = mobileActionRow,
		drawer = drawerRefs.drawer,
		drawerIcon = drawerRefs.drawerIcon,
		drawerName = drawerRefs.drawerName,
		drawerRank = drawerRefs.drawerRank,
		drawerDelta = drawerRefs.drawerDelta,
		drawerPreview = drawerRefs.drawerPreview,
		drawerMinus = drawerRefs.drawerMinus,
		drawerPlus = drawerRefs.drawerPlus,
		dimmer = dimmer,
		resetPopup = resetPopup,
		discardPopup = discardPopup,
		nodes = nodes,
		hubs = {},
		segments = {},
		buttons = {
			inspectorRefs.minus,
			inspectorRefs.plus,
			resetButton,
			applyButton,
			drawerRefs.drawerMinus,
			drawerRefs.drawerPlus,
			resetPopup.cancel,
			resetPopup.confirm,
			discardPopup.cancel,
			discardPopup.confirm,
		},
		connections = {},
	}
end

local function setBeamColors(widget: SegmentWidget, top: Color3, bottom: Color3, glowColor: Color3, glowAlpha: number)
	setGradient(widget.coreGradient, top, bottom)
	widget.glow.BackgroundColor3 = glowColor
	widget.glow.BackgroundTransparency = glowAlpha
end

-- Lit spine = warm glow + bright core. Unlit spine = dark double track. Branches are thinner versions.
local function styleSegment(widget: SegmentWidget, lit: boolean)
	local isSpine = widget.kind == "Spine"
	widget.glow.Visible = lit
	widget.coreStroke.Enabled = isSpine and not lit
	widget.core.BackgroundTransparency = 0
	if isSpine and lit then
		widget.glowThickness = 14
		widget.coreThickness = 5
		setBeamColors(widget, COLOR.brightGold, COLOR.ember, COLOR.flame, 0.65)
	elseif isSpine then
		widget.glowThickness = 14
		widget.coreThickness = 8
		setBeamColors(widget, COLOR.track, COLOR.track, COLOR.flame, 1)
	elseif lit then
		widget.glowThickness = 10
		widget.coreThickness = 4
		setBeamColors(widget, COLOR.brightGold, COLOR.brightGold, COLOR.warmGold, 0.72)
	else
		widget.glowThickness = 10
		widget.coreThickness = 3
		setBeamColors(widget, COLOR.trackRim, COLOR.trackRim, COLOR.warmGold, 1)
		widget.core.BackgroundTransparency = 0.35
	end
end

function SkillTreeView.create(parent: GuiObject, catalog: any, callbacks: Callbacks): SkillTreeViewHandle
	local nodesById, nodeList = collectNodes(catalog)
	local hunterLevelsByLevel: { [number]: any }? = if type(catalog.hunterLevelsByLevel) == "table"
		then catalog.hunterLevelsByLevel
		else nil
	local hooks: Hooks = {
		increment = function() end,
		decrement = function() end,
		apply = function() end,
		reset = function() end,
		dismiss = function() end,
		select = function(_nodeId: number) end,
		confirmReset = function() end,
		cancelPopup = function() end,
		confirmDiscard = function() end,
	}
	local ui = buildUi(parent, nodeList, hooks)
	local session = SkillTreeUiRules.createDraft(1, 0, {}, nodesById, false, nil)
	local isMobile = false
	local userPicked = false
	local pendingDiscard: (() -> ())? = nil
	local destroyed = false

	-- Pure Scale math: Position is a 0..1 fraction and Size.X.Scale = dist / AbsoluteSize.X resolves to exactly `dist`
	-- screen pixels under any UIScale. Offsets only carry the thickness, which the UIScale is meant to scale.
	local function layoutBeams()
		local size = ui.constellation.AbsoluteSize
		if size.X <= 1 or size.Y <= 1 then
			return
		end
		for _, segment in ui.segments do
			local dx = (segment.toX - segment.fromX) * size.X
			local dy = (segment.toY - segment.fromY) * size.Y
			local dist = math.sqrt(dx * dx + dy * dy)
			local midX = (segment.fromX + segment.toX) * 0.5
			local midY = (segment.fromY + segment.toY) * 0.5
			local lengthScale = math.max(dist / size.X, 0.001)
			local angle = math.deg(math.atan2(dy, dx))
			for _, beam in { segment.glow, segment.core } do
				local thickness = if beam == segment.glow then segment.glowThickness else segment.coreThickness
				beam.AnchorPoint = Vector2.new(0.5, 0.5)
				beam.Position = UDim2.fromScale(midX, midY)
				beam.Size = UDim2.new(lengthScale, 0, 0, thickness)
				beam.Rotation = angle
			end
		end
	end

	local function ensureGeometry(hunterLevel: number, draftRanks: { [number]: number })
		local hubs, segments = SkillTreeUiRules.buildConstellation(nodesById, hunterLevel, draftRanks, isMobile)
		local canvasScale = SkillTreeUiRules.computeBoardCanvasScale(#hubs, isMobile)
		ui.constellationScroll.CanvasSize = UDim2.fromScale(canvasScale, 1)
		ui.constellation.Size = UDim2.fromScale(1, 1)
		if #ui.hubs ~= #hubs then
			for _, hub in ui.hubs do
				hub.root:Destroy()
			end
			table.clear(ui.hubs)
			for _index = 1, #hubs do
				table.insert(ui.hubs, makeHub(ui.constellation))
			end
		end
		local hubSide = if isMobile then 64 else 76
		for index, hub in hubs do
			local widget = ui.hubs[index]
			widget.root.Size = UDim2.fromOffset(hubSide, hubSide)
			widget.root.Position = UDim2.fromScale(hub.posX, hub.posY)
			widget.label.Text = tr(LocalizationKeys.SkillUi_HubLabel, { level = hub.unlockHunterLv })
			widget.lock.Visible = not hub.unlocked
			if hub.unlocked then
				widget.label.Position = UDim2.fromOffset(4, 0)
				widget.label.Size = UDim2.new(1, -8, 1, 0)
				widget.label.TextColor3 = COLOR.headerWhite
				widget.stroke.Color = COLOR.warmGold
				widget.stroke.Thickness = 3.5
				setGradient(widget.gradient, COLOR.hubTop, COLOR.hubBottom)
			else
				widget.label.Position = UDim2.new(0, 4, 0.52, 0)
				widget.label.Size = UDim2.new(1, -8, 0.34, 0)
				widget.label.TextColor3 = COLOR.muted
				widget.stroke.Color = COLOR.lockedRim
				widget.stroke.Thickness = 3
				setGradient(widget.gradient, COLOR.lockedFill, COLOR.lockedFill)
			end
		end
		if #ui.segments ~= #segments then
			for _, segment in ui.segments do
				segment.glow:Destroy()
				segment.core:Destroy()
			end
			table.clear(ui.segments)
			for _, segment in segments do
				local glow = makeBeam(ui.constellation, segment.kind .. "Glow", 2)
				local core, coreGradient = makeBeam(ui.constellation, segment.kind, 3)
				local coreStroke = UITheme.applyStroke(core, COLOR.trackRim, 1.5, 0)
				coreStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				coreStroke.Enabled = false
				table.insert(ui.segments, {
					glow = glow,
					core = core,
					coreGradient = coreGradient,
					coreStroke = coreStroke,
					glowThickness = 10,
					coreThickness = 4,
					fromX = segment.fromX,
					fromY = segment.fromY,
					toX = segment.toX,
					toY = segment.toY,
					kind = segment.kind,
				})
			end
		end
		for index, segment in segments do
			local widget = ui.segments[index]
			widget.fromX = segment.fromX
			widget.fromY = segment.fromY
			widget.toX = segment.toX
			widget.toY = segment.toY
			widget.kind = segment.kind
			styleSegment(widget, segment.lit)
		end
		layoutBeams()
	end

	local function paintNode(widget: NodeWidget, model: SkillTreeUiRules.NodeViewModel)
		local selected = session.selectedNodeId == widget.id
		widget.title.Text = tr(widget.nameKey)
		widget.halo.Visible = selected
		widget.overlay.Visible = selected and widget.shape == "Square"
		widget.stroke.Thickness = if selected then 4 else 3
		widget.stroke.Color = if selected
			then COLOR.selected
			elseif model.visualState == "Maxed" then COLOR.gold
			elseif model.visualState == "Invested" then COLOR.orange
			elseif model.visualState == "Available" then COLOR.cyan
			else COLOR.lockedRim
		if model.visualState == "Locked" then
			setGradient(widget.gradient, COLOR.lockedNode, COLOR.lockedNode)
		elseif model.visualState == "Available" then
			setGradient(widget.gradient, COLOR.slateTop, COLOR.slateBottom)
		else
			setGradient(widget.gradient, COLOR.bronzeTop, COLOR.bronzeBottom)
		end
		widget.icon.ImageTransparency = if model.visualState == "Locked" then 0.5 else 0
		widget.lock.Visible = not model.unlocked
		if model.unlocked then
			widget.rank.Text = string.format("%d/%d", model.draftRank, model.maxRank)
			widget.rank.TextColor3 = if model.visualState == "Maxed" then COLOR.gold else COLOR.text
		else
			widget.rank.Text = tr(LocalizationKeys.SkillUi_HubLabel, { level = model.unlockHunterLv })
			widget.rank.TextColor3 = COLOR.muted
		end
		widget.badge.Visible = model.delta ~= 0
		if model.delta > 0 then
			widget.badge.BackgroundColor3 = COLOR.emerald
			widget.badgeText.Text = "+" .. tostring(model.delta)
		elseif model.delta < 0 then
			widget.badge.BackgroundColor3 = COLOR.amber
			widget.badgeText.Text = tostring(model.delta)
		end
	end

	local function applyShape(shape: string)
		ui.iconRotator.Rotation = if shape == "Diamond" then 45 else 0
		ui.icon.Rotation = if shape == "Diamond" then -45 else 0
		local corner = ui.iconHolder:FindFirstChildOfClass("UICorner")
		if corner ~= nil then
			corner.CornerRadius = if shape == "Circle" then UDim.new(0.5, 0) else UDim.new(0, 14)
		end
	end

	local function currentSummary(): (number, number, number)
		local summary = SkillTreeUiRules.summarize(session, nodesById)
		return session.hunterLevel, summary.freePoints, session.totalEarnedPoints
	end

	local function paint()
		if destroyed then
			return
		end
		local summary = SkillTreeUiRules.summarize(session, nodesById)
		ui.usedPill.label.Text = tr(LocalizationKeys.SkillUi_UsedPill, { used = summary.usedCommitted })
		ui.pendingPill.label.Text = tr(LocalizationKeys.SkillUi_PendingPill, { pending = summary.pendingAdded })
		ui.pendingPill.frame.Visible = summary.pendingChangedCount > 0
		ui.freePill.label.Text = tr(LocalizationKeys.SkillUi_FreeSpPill, { free = summary.freePoints })
		ui.freePill.frame.Visible = not isMobile
		ui.mobileFree.label.Text = tr(LocalizationKeys.SkillUi_FreeSpPill, { free = summary.freePoints })
		ui.bannerLabel.Text = tr(LocalizationKeys.SkillUi_DungeonReadOnlyBanner)
		ui.banner.Visible = session.inDungeon
		ui.hint.Text = tr(LocalizationKeys.SkillUi_LobbyOnlyHint)
		ui.mobileHint.label.Text = tr(LocalizationKeys.SkillUi_LobbyOnlyHint)
		ui.currentCaption.Text = tr(LocalizationKeys.SkillUi_CurrentEffect)
		ui.draftCaption.Text = tr(LocalizationKeys.SkillUi_DraftPreview)
		ui.prompt.Text = tr(LocalizationKeys.SkillUi_SelectPrompt)
		ui.resetPopup.title.Text = tr(LocalizationKeys.SkillUi_Popup_ResetTitle)
		ui.resetPopup.body.Text = tr(LocalizationKeys.SkillUi_Popup_ResetBody, { points = summary.usedCommitted })
		ui.discardPopup.title.Text = tr(LocalizationKeys.SkillUi_Popup_DiscardTitle)
		ui.discardPopup.body.Text = tr(LocalizationKeys.SkillUi_Popup_DiscardBody)
		ui.resetPopup.cancel:setText(tr(LocalizationKeys.SkillUi_Btn_Cancel))
		ui.discardPopup.cancel:setText(tr(LocalizationKeys.SkillUi_Btn_Cancel))
		ui.resetPopup.confirm:setText(tr(LocalizationKeys.SkillUi_Btn_Confirm))
		ui.discardPopup.confirm:setText(tr(LocalizationKeys.SkillUi_Btn_Discard))
		ui.resetButton:setText(tr(LocalizationKeys.SkillUi_Btn_ResetAll))
		if summary.isDirty then
			ui.applyButton:setText(tr(LocalizationKeys.SkillUi_Btn_ApplyCount, { count = summary.pendingChangedCount }))
		else
			ui.applyButton:setText(tr(LocalizationKeys.SkillUi_Btn_Apply))
		end
		ui.resetButton:setEnabled(summary.canReset)
		ui.applyButton:setEnabled(summary.canApply)
		ui.applyGlow.Enabled = summary.isDirty and not session.inDungeon

		ensureGeometry(session.hunterLevel, session.draftRanks)
		for _, widget in ui.nodes do
			local model = SkillTreeUiRules.getNodeViewModel(session, nodesById, widget.id)
			if model ~= nil then
				paintNode(widget, model)
			end
		end

		local onSummary = callbacks.onSummary
		if onSummary ~= nil then
			onSummary(session.hunterLevel, summary.freePoints, session.totalEarnedPoints)
		end

		local selectedId = session.selectedNodeId
		local selectedModel = if selectedId ~= nil
			then SkillTreeUiRules.getNodeViewModel(session, nodesById, selectedId)
			else nil
		local hasSelection = selectedModel ~= nil
		ui.prompt.Visible = not hasSelection
		ui.effect.Visible = hasSelection
		ui.adjust.Visible = hasSelection
		ui.cost.Visible = hasSelection
		ui.divider.Visible = true
		ui.nodeName.Visible = hasSelection
		ui.rankPill.frame.Visible = hasSelection
		ui.subtitle.Visible = hasSelection
		ui.iconHolder.Visible = hasSelection
		ui.drawer.Visible = isMobile and hasSelection
		if selectedModel == nil or selectedId == nil then
			ui.draftPill.frame.Visible = false
			return
		end

		local widget: NodeWidget? = nil
		for _, candidate in ui.nodes do
			if candidate.id == selectedId then
				widget = candidate
				break
			end
		end
		local meta = widget
		local statType = if meta ~= nil then meta.statType else ""
		local nameKey = if meta ~= nil then meta.nameKey else ""
		applyShape(if meta ~= nil then meta.shape else "Circle")
		if meta ~= nil then
			HudIconUtil.applyIcon(ui.icon, meta.iconId)
			HudIconUtil.applyIcon(ui.drawerIcon, meta.iconId)
		end
		ui.nodeName.Text = tr(nameKey)
		ui.drawerName.Text = tr(nameKey)
		-- Live labels show the DRAFT rank so +/- is reflected immediately (committed rank is the baseline only).
		local rankText = tr(LocalizationKeys.SkillUi_RankBadge, {
			rank = selectedModel.draftRank,
			max = selectedModel.maxRank,
		})
		ui.rankPill.label.Text = rankText
		ui.drawerRank.label.Text = rankText
		if selectedModel.unlocked then
			ui.subtitle.Text = tr(LocalizationKeys.SkillUi_UnlockedAt, { level = selectedModel.unlockHunterLv })
		else
			ui.subtitle.Text = tr(LocalizationKeys.SkillUi_UnlockAt, { level = selectedModel.unlockHunterLv })
		end
		ui.draftPill.frame.Visible = selectedModel.delta ~= 0
		ui.drawerDelta.frame.Visible = selectedModel.delta ~= 0
		if selectedModel.delta > 0 then
			local deltaText = tr(LocalizationKeys.SkillUi_DraftDelta, { delta = selectedModel.delta })
			ui.draftPill.label.Text = deltaText
			ui.draftPill.frame.BackgroundColor3 = COLOR.pendingFill
			ui.drawerDelta.label.Text = "+" .. tostring(selectedModel.delta)
			ui.drawerDelta.frame.BackgroundColor3 = COLOR.pendingFill
			ui.drawerDelta.label.TextColor3 = COLOR.pendingText
		elseif selectedModel.delta < 0 then
			ui.draftPill.label.Text = tr(LocalizationKeys.SkillUi_DraftDeltaNeg, { delta = selectedModel.delta })
			ui.draftPill.frame.BackgroundColor3 = COLOR.freeFill
			ui.drawerDelta.label.Text = tostring(selectedModel.delta)
			ui.drawerDelta.frame.BackgroundColor3 = COLOR.freeFill
			ui.drawerDelta.label.TextColor3 = COLOR.amber
		end
		ui.currentValue.Text = effectLine(statType, selectedModel.currentEffectPct)
		ui.draftRow.Visible = selectedModel.delta ~= 0
		local deltaPct = selectedModel.draftEffectPct - selectedModel.currentEffectPct
		ui.draftValue.Text = effectLine(statType, selectedModel.draftEffectPct) .. " (" .. signedPct(deltaPct) .. "%)"
		if selectedModel.nextEffectPct ~= nil then
			ui.nextCaption.Text = tr(LocalizationKeys.SkillUi_NextRank, {
				rank = selectedModel.draftRank + 1,
				max = selectedModel.maxRank,
			})
			ui.nextCaption.TextColor3 = COLOR.muted
			ui.nextValue.Visible = true
			ui.nextValue.Text = effectLine(statType, selectedModel.nextEffectPct)
		else
			ui.nextCaption.Text = tr(LocalizationKeys.SkillUi_MaxRankReached)
			ui.nextCaption.TextColor3 = COLOR.gold
			ui.nextValue.Visible = false
		end
		ui.cost.Text = tr(LocalizationKeys.SkillUi_CostSp, { amount = selectedModel.nextCost })
		ui.minus:setEnabled(selectedModel.canDecrement)
		ui.plus:setEnabled(selectedModel.canIncrement)
		ui.drawerMinus:setEnabled(selectedModel.canDecrement)
		ui.drawerPlus:setEnabled(selectedModel.canIncrement)
		if selectedModel.delta == 0 then
			ui.drawerPreview.Text = effectLine(statType, selectedModel.currentEffectPct)
		else
			ui.drawerPreview.Text = signedPct(selectedModel.currentEffectPct)
				.. "% → "
				.. effectLine(statType, selectedModel.draftEffectPct)
		end
	end

	local function hidePopups()
		ui.dimmer.Visible = false
		ui.resetPopup.card.Visible = false
		ui.discardPopup.card.Visible = false
		pendingDiscard = nil
	end

	local function changeRank(direction: number)
		local selectedId = session.selectedNodeId
		if selectedId == nil then
			return
		end
		local before = session.draftRanks[selectedId] or 0
		if direction > 0 then
			session = SkillTreeUiRules.increment(session, nodesById, selectedId)
		else
			session = SkillTreeUiRules.decrement(session, nodesById, selectedId)
		end
		if (session.draftRanks[selectedId] or 0) ~= before then
			SoundManager.playCue("UiClick")
		end
		paint()
	end

	hooks.increment = function()
		changeRank(1)
	end
	hooks.decrement = function()
		changeRank(-1)
	end
	hooks.apply = function()
		local summary = SkillTreeUiRules.summarize(session, nodesById)
		if not summary.canApply then
			return
		end
		SoundManager.playCue("UiClick")
		callbacks.onApply(SkillTreeUiRules.toApplyPayload(session))
	end
	hooks.reset = function()
		local summary = SkillTreeUiRules.summarize(session, nodesById)
		if not summary.canReset then
			return
		end
		SoundManager.playCue("UiClick")
		ui.discardPopup.card.Visible = false
		ui.resetPopup.card.Visible = true
		ui.dimmer.Visible = true
		paint()
	end
	hooks.dismiss = function()
		if not isMobile or session.selectedNodeId == nil then
			return
		end
		userPicked = false
		session.selectedNodeId = nil
		SoundManager.playCue("UiClick")
		paint()
	end
	hooks.select = function(nodeId: number)
		userPicked = true
		session.selectedNodeId = nodeId
		SoundManager.playCue("UiClick")
		paint()
	end
	hooks.cancelPopup = function()
		SoundManager.playCue("UiClick")
		hidePopups()
	end
	hooks.confirmReset = function()
		SoundManager.playCue("UiClick")
		hidePopups()
		callbacks.onReset()
	end
	hooks.confirmDiscard = function()
		SoundManager.playCue("UiClick")
		local proceed = pendingDiscard
		session = SkillTreeUiRules.discardDraft(session)
		hidePopups()
		paint()
		if proceed ~= nil then
			proceed()
		end
	end

	local function placeActionButton(button: PopButton.PopButtonHandle, parentFrame: Frame, size: UDim2, order: number)
		button.root.Parent = parentFrame
		button.root.AnchorPoint = Vector2.zero
		button.root.Position = UDim2.fromOffset(0, 0)
		button.root.Size = size
		button.root.LayoutOrder = order
	end

	local function applyLayout()
		ui.inspector.Visible = not isMobile
		ui.mobileStrip.Visible = isMobile
		if isMobile then
			ui.boardCard.Position = UDim2.fromOffset(0, 0)
			ui.boardCard.Size = UDim2.new(1, 0, 1, -78)
			ui.board.Position = UDim2.fromOffset(8, 8)
			ui.board.Size = UDim2.new(1, -16, 1, -16)
			placeActionButton(ui.resetButton, ui.mobileActionRow, UDim2.fromOffset(170, 52), 1)
			placeActionButton(ui.applyButton, ui.mobileActionRow, UDim2.fromOffset(190, 52), 2)
		else
			ui.boardCard.Position = UDim2.fromOffset(0, 0)
			ui.boardCard.Size = UDim2.new(0.68, -7, 1, 0)
			ui.board.Position = UDim2.fromOffset(10, 10)
			ui.board.Size = UDim2.new(1, -20, 1, -20)
			placeActionButton(ui.resetButton, ui.pcActionRow, UDim2.new(0.5, -6, 1, 0), 1)
			placeActionButton(ui.applyButton, ui.pcActionRow, UDim2.new(0.5, -6, 1, 0), 2)
			ui.applyButton.root.Position = UDim2.new(0.5, 6, 0, 0)
		end
		for _, widget in ui.nodes do
			sizeNode(widget, isMobile)
			local layoutX, layoutY = SkillTreeUiRules.getLayoutPos({ posX = widget.posX, posY = widget.posY }, isMobile)
			widget.holder.Position = UDim2.fromScale(layoutX, layoutY)
		end
		task.defer(layoutBeams)
	end

	table.insert(ui.connections, ui.constellation:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutBeams))
	table.insert(
		ui.connections,
		parent:GetPropertyChangedSignal("Visible"):Connect(function()
			if parent.Visible then
				task.defer(layoutBeams)
			end
		end)
	)
	applyLayout()
	paint()

	local handle: SkillTreeViewHandle = {
		sync = function(_self: SkillTreeViewHandle, snapshot: any, inDungeon: boolean, forceDiscardDraft: boolean?)
			if destroyed or type(snapshot) ~= "table" then
				return
			end
			local committed = readCommitted(snapshot)
			local level = snapshot.hunterLevel
			local flooredLevel = if type(level) == "number"
					and level == level
					and level > 0
					and level < math.huge
				then math.floor(level)
				else 1
			local probe = SkillTreeUiRules.createDraft(flooredLevel, 0, committed, nodesById, false, nil)
			local usedCommitted = SkillTreeUiRules.summarize(probe, nodesById).usedCommitted
			local earned = SkillTreeUiRules.resolveTotalEarnedPoints(
				flooredLevel,
				snapshot.skillPoints,
				usedCommitted,
				hunterLevelsByLevel
			)
			local previous = session
			local discard = forceDiscardDraft == true
				or inDungeon == true
				or previous.hunterLevel ~= flooredLevel
				or not ranksEqual(previous.committedRanks, committed)
			local preferred = previous.selectedNodeId
			local nextSession =
				SkillTreeUiRules.createDraft(flooredLevel, earned, committed, nodesById, inDungeon == true, preferred)
			if not discard then
				nextSession.draftRanks = copyRanks(previous.draftRanks)
				nextSession.selectedNodeId = previous.selectedNodeId
			elseif isMobile and not userPicked then
				nextSession.selectedNodeId = nil
			end
			session = nextSession
			paint()
		end,
		setLayoutMode = function(_self: SkillTreeViewHandle, mobile: boolean)
			if destroyed then
				return
			end
			if isMobile == mobile then
				return
			end
			isMobile = mobile
			if mobile and not userPicked then
				session.selectedNodeId = nil
			elseif not mobile and session.selectedNodeId == nil then
				local picked = SkillTreeUiRules.createDraft(
					session.hunterLevel,
					session.totalEarnedPoints,
					session.committedRanks,
					nodesById,
					session.inDungeon,
					nil
				)
				session.selectedNodeId = picked.selectedNodeId
			end
			applyLayout()
			paint()
		end,
		isDirty = function(_self: SkillTreeViewHandle): boolean
			if destroyed then
				return false
			end
			return SkillTreeUiRules.summarize(session, nodesById).isDirty
		end,
		discardDraft = function(_self: SkillTreeViewHandle)
			if destroyed then
				return
			end
			session = SkillTreeUiRules.discardDraft(session)
			paint()
		end,
		requestDiscardConfirm = function(_self: SkillTreeViewHandle, onConfirmed: () -> ())
			if destroyed then
				return
			end
			if not SkillTreeUiRules.summarize(session, nodesById).isDirty then
				onConfirmed()
				return
			end
			pendingDiscard = onConfirmed
			ui.resetPopup.card.Visible = false
			ui.discardPopup.card.Visible = true
			ui.dimmer.Visible = true
			paint()
		end,
		getSummary = function(_self: SkillTreeViewHandle): (number, number, number)
			return currentSummary()
		end,
		destroy = function(_self: SkillTreeViewHandle)
			if destroyed then
				return
			end
			destroyed = true
			pendingDiscard = nil
			for _, connection in ui.connections do
				connection:Disconnect()
			end
			table.clear(ui.connections)
			for _, button in ui.buttons do
				button:destroy()
			end
			if ui.root.Parent ~= nil then
				ui.root:Destroy()
			end
		end,
	}
	return handle
end

return SkillTreeView
