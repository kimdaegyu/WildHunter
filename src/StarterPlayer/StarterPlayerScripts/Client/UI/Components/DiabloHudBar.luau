--!strict
-- Deep Slate Diablo dual-orb combat HUD. Native frames only (no border textures).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local DiabloHudRules = require(ReplicatedStorage.Shared.Rules.DiabloHudRules)
local UITheme = require(script.Parent.Parent.UITheme)

local DiabloHudBar = {}

export type DiabloHudBarConfig = {
	parent: Instance,
	onSkillActivated: (slotId: DiabloHudRules.DiabloSkillSlotId) -> (),
	onPvpToggled: () -> (),
}

export type DiabloHudBarHandle = {
	root: Frame,
	setInputMode: (self: DiabloHudBarHandle, mode: "Keyboard" | "Touch" | "Gamepad") -> (),
	setHealth: (self: DiabloHudBarHandle, currentHp: number, maxHp: number) -> (),
	setEnergy: (self: DiabloHudBarHandle, currentGauge: number, maxGauge: number, weaponType: string) -> (),
	setHunterProgress: (self: DiabloHudBarHandle, hunterLevel: number, hunterExp: number, requiredExp: number) -> (),
	setSkillSlot: (self: DiabloHudBarHandle, snapshot: DiabloHudRules.SkillSlotSnapshot) -> (),
	playSkillUnlockFx: (
		self: DiabloHudBarHandle,
		slotId: DiabloHudRules.DiabloSkillSlotId,
		reducedVfx: boolean?
	) -> (),
	setLobbyPvpState: (self: DiabloHudBarHandle, state: DiabloHudRules.LobbyPvpButtonState) -> (),
	destroy: (self: DiabloHudBarHandle) -> (),
}

type OrbView = {
	root: Frame,
	liquid: GuiObject,
	mask: UIGradient,
	image: ImageLabel,
	fallback: Frame,
	usesAtlas: boolean,
	outerStroke: UIStroke,
	meniscus: Frame,
	trail: Frame?,
	trailMask: UIGradient?,
}

type SkillSlotView = {
	slotId: DiabloHudRules.DiabloSkillSlotId,
	button: TextButton,
	face: Frame,
	stroke: UIStroke,
	iconParts: { Frame },
	curtain: Frame,
	timer: TextLabel,
	lockOverlay: Frame,
	lock: TextLabel,
	slotScale: UIScale,
	keycap: TextLabel,
	style: string,
}

type ExpCluster = {
	root: Frame,
	levelText: TextLabel,
	badge: Frame,
	badgeStroke: UIStroke,
	badgeScale: UIScale,
	fills: { Frame },
	tips: { Frame },
}

type PvpView = {
	button: TextButton,
	stroke: UIStroke,
	swords: { Frame },
	icon: ImageLabel,
	tag: TextLabel,
}

local SKILL_ICON_IDS: { [DiabloHudRules.DiabloSkillSlotId]: number } = {
	Special = HudIconUtil.Ids.SkillSpecial,
	Skill1 = HudIconUtil.Ids.Skill1,
	Skill2 = HudIconUtil.Ids.Skill2,
	Dodge = HudIconUtil.Ids.SkillDodge,
}

local PC_ORB = 132
local TOUCH_ORB = 124
local PC_PVP = 52
local TOUCH_PVP = 48
local SKILL_SIZE = 80
local HOUSING_PC_H = 124
local HOUSING_TOUCH_H = 54
local SKILL_GAP = 10
local LEVEL_SIZE = 40
local SEGMENT_COUNT = 10

local SLOT_ORDER: { DiabloHudRules.DiabloSkillSlotId } = { "Special", "Skill1", "Skill2", "Dodge" }

local COLORS = UIThemeTokens.COLORS
local FULL_BORDER = "#FDE047"

local function color(hex: string): Color3
	return UITheme.color(hex)
end

local function circle(parent: Instance)
	local corner = Instance.new("UICorner")
	corner.Name = "Circle"
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = parent
end

local function addPart(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	rotation: number,
	zIndex: number
): Frame
	local part = Instance.new("Frame")
	part.Name = name
	part.AnchorPoint = Vector2.new(0.5, 0.5)
	part.Position = position
	part.Size = size
	part.Rotation = rotation
	part.BackgroundColor3 = color(COLORS.TextPrimary)
	part.BorderSizePixel = 0
	part.Active = false
	part.ZIndex = zIndex
	part.Parent = parent
	return part
end

local function tintParts(parts: { Frame }, hex: string, transparency: number)
	local tint = color(hex)
	for _, part in parts do
		part.BackgroundColor3 = tint
		part.BackgroundTransparency = transparency
	end
end

local function clearGradient(parent: Instance)
	local existing = parent:FindFirstChild("ThemeGradient")
	if existing ~= nil then
		existing:Destroy()
	end
end

local function makeLiquidMask(parent: GuiObject): UIGradient
	local gradient = Instance.new("UIGradient")
	gradient.Name = "LiquidMask"
	gradient.Rotation = -90
	gradient.Transparency = NumberSequence.new(1)
	gradient.Parent = parent
	return gradient
end

local function applyLiquidFill(liquid: GuiObject, mask: UIGradient, ratio: number)
	local transition = DiabloHudRules.computeOrbMaskTransition(ratio)
	if transition.fullyEmpty then
		liquid.Visible = false
		return
	end
	liquid.Visible = true
	if transition.fullyFull then
		mask.Transparency = NumberSequence.new(0)
		return
	end
	local solidEnd = math.clamp(ratio - 0.025, 0.001, 0.97)
	local clearStart = math.clamp(ratio + 0.025, solidEnd + 0.002, 0.999)
	mask.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(solidEnd, 0),
		NumberSequenceKeypoint.new(clearStart, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
end

local function placeMeniscus(strip: Frame, orbSize: number, displayRatio: number)
	local chord = DiabloHudRules.computeLiquidChordWidthRatio(displayRatio)
	if orbSize <= 0 or chord <= 0 then
		strip.Visible = false
		return
	end
	local inner = math.max(0, orbSize - 12)
	local y = 6 + (1 - displayRatio) * inner
	strip.Visible = true
	strip.Position = UDim2.fromOffset(orbSize * 0.5, y)
	strip.Size = UDim2.fromOffset(math.max(4, inner * chord), 4)
end

local function paintExpBar(exp: ExpCluster, ratio: number)
	local state = DiabloHudRules.computeExpBar(1, ratio, 1)
	for index, fill in exp.fills do
		local segment = 0
		if index <= state.filledSegments then
			segment = 1
		elseif index == state.filledSegments + 1 then
			segment = state.partialSegmentFill
		end
		fill.Size = UDim2.fromScale(segment, 1)
		local tip = exp.tips[index]
		local showTip = segment > 0 and segment < 1
		tip.Visible = showTip
		if showTip then
			tip.Position = UDim2.new(segment, 0, 0.5, 0)
		end
	end
end

local function makeOrb(name: string, size: number, iconId: number, withTrail: boolean): OrbView
	local root = Instance.new("Frame")
	root.Name = name
	root.AnchorPoint = Vector2.new(0, 0.5)
	root.Position = UDim2.new(0, 0, 0.5, 0)
	root.Size = UDim2.fromOffset(size, size)
	root.BackgroundColor3 = color(COLORS.SurfacePanel)
	root.BorderSizePixel = 0
	root.Active = false
	root.ZIndex = 3
	circle(root)
	local outerStroke = UITheme.applyStroke(root, color(COLORS.StrokeDark), UIThemeTokens.STROKES.outer, 0)
	outerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

	local rim = Instance.new("Frame")
	rim.Name = "InnerRim"
	rim.AnchorPoint = Vector2.new(0.5, 0.5)
	rim.Position = UDim2.fromScale(0.5, 0.5)
	rim.Size = UDim2.new(1, -10, 1, -10)
	rim.BackgroundTransparency = 1
	rim.BorderSizePixel = 0
	rim.Active = false
	rim.ZIndex = 4
	circle(rim)
	local rimStroke = UITheme.applyStroke(rim, color(COLORS.StrokeRim), UIThemeTokens.STROKES.rim, 0)
	rimStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = root

	local cavity = Instance.new("Frame")
	cavity.Name = "Cavity"
	cavity.AnchorPoint = Vector2.new(0.5, 0.5)
	cavity.Position = UDim2.fromScale(0.5, 0.5)
	cavity.Size = UDim2.new(1, -12, 1, -12)
	cavity.BackgroundColor3 = color(COLORS.SurfaceInset)
	cavity.BorderSizePixel = 0
	cavity.Active = false
	cavity.ZIndex = 2
	circle(cavity)
	cavity.Parent = root

	local image = Instance.new("ImageLabel")
	image.Name = "Liquid"
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.new(1, -12, 1, -12)
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.ScaleType = Enum.ScaleType.Stretch
	image.Active = false
	image.Visible = false
	image.ZIndex = 4
	circle(image)
	image.Parent = root

	local fallback = Instance.new("Frame")
	fallback.Name = "LiquidFallback"
	fallback.AnchorPoint = Vector2.new(0.5, 0.5)
	fallback.Position = UDim2.fromScale(0.5, 0.5)
	fallback.Size = UDim2.new(1, -12, 1, -12)
	fallback.BorderSizePixel = 0
	fallback.Active = false
	fallback.Visible = false
	fallback.ZIndex = 4
	circle(fallback)
	fallback.Parent = root

	local usesAtlas = HudIconUtil.applyIcon(image, iconId)
	local liquid: GuiObject = if usesAtlas then image else fallback
	local mask = makeLiquidMask(liquid)

	local trail: Frame? = nil
	local trailMask: UIGradient? = nil
	if withTrail then
		local ghost = Instance.new("Frame")
		ghost.Name = "DamageTrail"
		ghost.AnchorPoint = Vector2.new(0.5, 0.5)
		ghost.Position = UDim2.fromScale(0.5, 0.5)
		ghost.Size = UDim2.new(1, -12, 1, -12)
		ghost.BackgroundColor3 = color("#FECACA")
		ghost.BackgroundTransparency = 0.35
		ghost.BorderSizePixel = 0
		ghost.Active = false
		ghost.Visible = false
		ghost.ZIndex = 3
		circle(ghost)
		ghost.Parent = root
		trail = ghost
		trailMask = makeLiquidMask(ghost)
	end

	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.AnchorPoint = Vector2.new(0, 0)
	gloss.Position = UDim2.fromScale(0.14, 0.08)
	gloss.Size = UDim2.fromScale(0.48, 0.28)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = 0.72
	gloss.BorderSizePixel = 0
	gloss.Active = false
	gloss.ZIndex = 5
	circle(gloss)
	gloss.Parent = root

	local glass = Instance.new("ImageLabel")
	glass.Name = "GlassOverlay"
	glass.AnchorPoint = Vector2.new(0.5, 0.5)
	glass.Position = UDim2.fromScale(0.5, 0.5)
	glass.Size = UDim2.fromScale(1, 1)
	glass.BackgroundTransparency = 1
	glass.BorderSizePixel = 0
	glass.ScaleType = Enum.ScaleType.Stretch
	glass.Active = false
	glass.ZIndex = 6
	glass.Parent = root
	local glassLoaded = HudIconUtil.applyIcon(glass, HudIconUtil.Ids.OrbGlassOverlay)
	glass.Visible = glassLoaded
	rim.Visible = not glassLoaded
	gloss.Visible = not glassLoaded

	local meniscus = Instance.new("Frame")
	meniscus.Name = "Meniscus"
	meniscus.AnchorPoint = Vector2.new(0.5, 0.5)
	meniscus.BackgroundColor3 = color(if withTrail then "#FECACA" else "#FDBA74")
	meniscus.BackgroundTransparency = 0.12
	meniscus.BorderSizePixel = 0
	meniscus.Active = false
	meniscus.Visible = false
	meniscus.ZIndex = 7
	circle(meniscus)
	local fade = Instance.new("UIGradient")
	fade.Name = "MeniscusFade"
	fade.Rotation = 0
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = meniscus
	meniscus.Parent = root

	return {
		root = root,
		liquid = liquid,
		mask = mask,
		image = image,
		fallback = fallback,
		usesAtlas = usesAtlas,
		outerStroke = outerStroke,
		meniscus = meniscus,
		trail = trail,
		trailMask = trailMask,
	}
end

local function makeExpCluster(): ExpCluster
	local root = Instance.new("Frame")
	root.Name = "HunterProgress"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.new(0.5, 0, 0.18, 0)
	root.Size = UDim2.fromOffset(366, LEVEL_SIZE)
	root.Active = false
	root.ZIndex = 5

	local badge = Instance.new("Frame")
	badge.Name = "LevelDiamond"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.new(0, LEVEL_SIZE * 0.5, 0.5, 0)
	badge.Size = UDim2.fromOffset(LEVEL_SIZE, LEVEL_SIZE)
	badge.Rotation = 45
	badge.BackgroundColor3 = color(COLORS.SurfacePanel)
	badge.BorderSizePixel = 0
	badge.Active = false
	badge.ZIndex = 7
	UITheme.applyCorner(badge, 6)
	local badgeStroke = UITheme.applyStroke(badge, color(COLORS.AccentGold), UIThemeTokens.STROKES.outer, 0)
	badgeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local badgeScale = Instance.new("UIScale")
	badgeScale.Name = "LevelPunch"
	badgeScale.Scale = 1
	badgeScale.Parent = badge
	badge.Parent = root

	local levelText = Instance.new("TextLabel")
	levelText.Name = "Level"
	levelText.AnchorPoint = Vector2.new(0.5, 0.5)
	levelText.Position = UDim2.fromScale(0.5, 0.5)
	levelText.Size = UDim2.fromScale(0.72, 0.72)
	levelText.Rotation = -45
	levelText.BackgroundTransparency = 1
	levelText.BorderSizePixel = 0
	levelText.Font = Enum.Font.GothamBlack
	levelText.Text = "1"
	levelText.TextColor3 = color(COLORS.TextPrimary)
	levelText.TextXAlignment = Enum.TextXAlignment.Center
	levelText.TextYAlignment = Enum.TextYAlignment.Center
	levelText.ZIndex = 8
	ResponsiveCanvas.fitText(levelText, 22, 14)
	UITheme.applyStroke(levelText, color(COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)
	levelText.Parent = badge

	local track = Instance.new("Frame")
	track.Name = "ExpTrack"
	track.AnchorPoint = Vector2.new(0, 0.5)
	track.Position = UDim2.new(0, 0, 0.5, 0)
	track.Size = UDim2.new(1, 0, 0, 22)
	track.BackgroundColor3 = color("#0B1120")
	track.BorderSizePixel = 0
	track.Active = false
	track.ZIndex = 5
	UITheme.applyCorner(track, 6)
	local trackStroke = UITheme.applyStroke(track, color("#090D16"), 2, 0)
	trackStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	track.Parent = root

	local row = Instance.new("Frame")
	row.Name = "ExpSegments"
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Position = UDim2.fromOffset(LEVEL_SIZE - 4, 2)
	row.Size = UDim2.new(1, -(LEVEL_SIZE - 2), 1, -4)
	row.Active = false
	row.ZIndex = 5
	row.Parent = track

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 2)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Parent = row

	local fills: { Frame } = {}
	local tips: { Frame } = {}
	for index = 1, SEGMENT_COUNT do
		local slot = Instance.new("Frame")
		slot.Name = "Seg" .. tostring(index)
		slot.LayoutOrder = index
		slot.Size = UDim2.new(0.1, -1.8, 1, 0)
		slot.BackgroundTransparency = 1
		slot.BorderSizePixel = 0
		slot.Active = false
		slot.ClipsDescendants = true
		slot.ZIndex = 5
		slot.Parent = row

		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = Color3.new(1, 1, 1)
		fill.BorderSizePixel = 0
		fill.Active = false
		fill.ClipsDescendants = true
		fill.ZIndex = 6
		local gradient = Instance.new("UIGradient")
		gradient.Name = "ThemeGradient"
		gradient.Rotation = 90
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, color("#FDE68A")),
			ColorSequenceKeypoint.new(0.22, color("#F59E0B")),
			ColorSequenceKeypoint.new(0.78, color("#D97706")),
			ColorSequenceKeypoint.new(1, color("#92400E")),
		})
		gradient.Parent = fill
		local gloss = Instance.new("Frame")
		gloss.Name = "TopGloss"
		gloss.Size = UDim2.new(1, 0, 0, 1)
		gloss.BackgroundColor3 = color("#FFFBEB")
		gloss.BackgroundTransparency = 0.65
		gloss.BorderSizePixel = 0
		gloss.Active = false
		gloss.ZIndex = 7
		gloss.Parent = fill
		fill.Parent = slot
		fills[index] = fill

		local tip = Instance.new("Frame")
		tip.Name = "LeadingEdge"
		tip.AnchorPoint = Vector2.new(0.5, 0.5)
		tip.Position = UDim2.fromScale(0, 0.5)
		tip.Size = UDim2.fromOffset(2, 16)
		tip.BackgroundColor3 = color("#FFF6D6")
		tip.BorderSizePixel = 0
		tip.Active = false
		tip.Visible = false
		tip.ZIndex = 8
		tip.Parent = slot
		tips[index] = tip
	end

	return {
		root = root,
		levelText = levelText,
		badge = badge,
		badgeStroke = badgeStroke,
		badgeScale = badgeScale,
		fills = fills,
		tips = tips,
	}
end

local function makeBurstIcon(parent: Instance, zIndex: number): { Frame }
	local parts = {
		addPart(parent, "Core", UDim2.fromScale(0.5, 0.42), UDim2.fromOffset(16, 16), 45, zIndex),
		addPart(parent, "RayN", UDim2.fromScale(0.5, 0.18), UDim2.fromOffset(4, 10), 0, zIndex),
		addPart(parent, "RayS", UDim2.fromScale(0.5, 0.66), UDim2.fromOffset(4, 10), 0, zIndex),
		addPart(parent, "RayE", UDim2.fromScale(0.72, 0.42), UDim2.fromOffset(10, 4), 0, zIndex),
		addPart(parent, "RayW", UDim2.fromScale(0.28, 0.42), UDim2.fromOffset(10, 4), 0, zIndex),
	}
	return parts
end

local function makeDashIcon(parent: Instance, zIndex: number): { Frame }
	return {
		addPart(parent, "ChevronA", UDim2.fromScale(0.34, 0.38), UDim2.fromOffset(16, 4), -42, zIndex),
		addPart(parent, "ChevronB", UDim2.fromScale(0.34, 0.58), UDim2.fromOffset(16, 4), 42, zIndex),
		addPart(parent, "ChevronC", UDim2.fromScale(0.56, 0.38), UDim2.fromOffset(16, 4), -42, zIndex),
		addPart(parent, "ChevronD", UDim2.fromScale(0.56, 0.58), UDim2.fromOffset(16, 4), 42, zIndex),
	}
end

local function makeCleaveIcon(parent: Instance, zIndex: number): { Frame }
	return {
		addPart(parent, "Blade1", UDim2.fromScale(0.34, 0.48), UDim2.fromOffset(6, 34), 28, zIndex),
		addPart(parent, "Blade2", UDim2.fromScale(0.5, 0.46), UDim2.fromOffset(6, 38), 28, zIndex),
		addPart(parent, "Blade3", UDim2.fromScale(0.66, 0.44), UDim2.fromOffset(6, 34), 28, zIndex),
	}
end

local function makeDodgeIcon(parent: Instance, zIndex: number): { Frame }
	return {
		addPart(parent, "WingL", UDim2.fromScale(0.28, 0.4), UDim2.fromOffset(16, 6), -28, zIndex),
		addPart(parent, "WingR", UDim2.fromScale(0.48, 0.34), UDim2.fromOffset(16, 6), 24, zIndex),
		addPart(parent, "Boot", UDim2.fromScale(0.56, 0.62), UDim2.fromOffset(18, 10), -18, zIndex),
		addPart(parent, "Sole", UDim2.fromScale(0.66, 0.72), UDim2.fromOffset(16, 4), -8, zIndex),
	}
end

local function makeIcon(parent: Instance, slotId: DiabloHudRules.DiabloSkillSlotId, zIndex: number): { Frame }
	if slotId == "Special" then
		return makeBurstIcon(parent, zIndex)
	end
	if slotId == "Skill1" then
		return makeDashIcon(parent, zIndex)
	end
	if slotId == "Skill2" then
		return makeCleaveIcon(parent, zIndex)
	end
	return makeDodgeIcon(parent, zIndex)
end

local function makeSkillSlot(slotId: DiabloHudRules.DiabloSkillSlotId, index: number): SkillSlotView
	local button = Instance.new("TextButton")
	button.Name = slotId
	button.AutoButtonColor = false
	button.Text = ""
	button.AutoLocalize = false
	button.BackgroundTransparency = 1
	button.BorderSizePixel = 0
	button.Position = UDim2.fromOffset((index - 1) * (SKILL_SIZE + SKILL_GAP), 0)
	button.Size = UDim2.fromOffset(SKILL_SIZE, SKILL_SIZE)
	button.ClipsDescendants = true
	button.ZIndex = 4
	UITheme.applyCorner(button, UIThemeTokens.CORNERS.inset)
	local stroke = UITheme.applyStroke(button, color(COLORS.StrokeDark), UIThemeTokens.STROKES.outer, 0)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

	local face = Instance.new("Frame")
	face.Name = "Face"
	face.Size = UDim2.fromScale(1, 1)
	face.BackgroundColor3 = color(COLORS.SurfacePanel)
	face.BorderSizePixel = 0
	face.Active = false
	face.ZIndex = 4
	UITheme.applyCorner(face, UIThemeTokens.CORNERS.inset)
	face.Parent = button

	local iconHost = Instance.new("Frame")
	iconHost.Name = "Icon"
	iconHost.BackgroundTransparency = 1
	iconHost.BorderSizePixel = 0
	iconHost.Size = UDim2.fromScale(1, 1)
	iconHost.Active = false
	iconHost.ZIndex = 5
	iconHost.Parent = button
	local iconParts = makeIcon(iconHost, slotId, 5)

	local skillIcon = Instance.new("ImageLabel")
	skillIcon.Name = "SkillIcon"
	skillIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	skillIcon.Position = UDim2.new(0.5, 0, 0.5, -6)
	skillIcon.Size = UDim2.fromOffset(68, 68)
	skillIcon.BackgroundTransparency = 1
	skillIcon.BorderSizePixel = 0
	skillIcon.ScaleType = Enum.ScaleType.Fit
	skillIcon.Active = false
	skillIcon.ZIndex = 5
	skillIcon.Parent = button
	local skillApplied = HudIconUtil.applyIcon(skillIcon, SKILL_ICON_IDS[slotId])
	skillIcon.Visible = skillApplied
	if skillApplied then
		for _, part in iconParts do
			part.Visible = false
		end
	end

	local curtain = Instance.new("Frame")
	curtain.Name = "CooldownCurtain"
	curtain.AnchorPoint = Vector2.new(0, 0)
	curtain.Position = UDim2.fromScale(0, 0)
	curtain.Size = UDim2.fromScale(1, 0)
	curtain.BackgroundColor3 = color(COLORS.StrokeDark)
	curtain.BackgroundTransparency = 0.28
	curtain.BorderSizePixel = 0
	curtain.Active = false
	curtain.Visible = false
	curtain.ZIndex = 7
	curtain.Parent = button

	local timer = Instance.new("TextLabel")
	timer.Name = "CooldownText"
	timer.BackgroundTransparency = 1
	timer.Size = UDim2.fromScale(1, 1)
	timer.Font = Enum.Font.GothamBlack
	timer.Text = ""
	timer.TextColor3 = color(COLORS.TextPrimary)
	timer.TextXAlignment = Enum.TextXAlignment.Center
	timer.TextYAlignment = Enum.TextYAlignment.Center
	timer.Visible = false
	timer.ZIndex = 8
	ResponsiveCanvas.fitText(timer, 24, 16)
	UITheme.applyStroke(timer, color(COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)
	timer.Parent = button

	local lockOverlay = Instance.new("Frame")
	lockOverlay.Name = "LockOverlay"
	lockOverlay.Size = UDim2.fromScale(1, 1)
	lockOverlay.BackgroundColor3 = color(COLORS.StrokeDark)
	lockOverlay.BackgroundTransparency = 0.32
	lockOverlay.BorderSizePixel = 0
	lockOverlay.Active = false
	lockOverlay.Visible = false
	lockOverlay.ZIndex = 7
	UITheme.applyCorner(lockOverlay, UIThemeTokens.CORNERS.inset)
	lockOverlay.Parent = button

	local lock = Instance.new("TextLabel")
	lock.Name = "LockTag"
	lock.AnchorPoint = Vector2.new(0.5, 0.5)
	lock.Position = UDim2.fromScale(0.5, 0.5)
	lock.Size = UDim2.new(1, -6, 0, 28)
	lock.BackgroundTransparency = 1
	lock.BorderSizePixel = 0
	lock.Font = Enum.Font.GothamBlack
	lock.Text = ""
	lock.TextColor3 = color(COLORS.AccentGold)
	lock.TextXAlignment = Enum.TextXAlignment.Center
	lock.TextYAlignment = Enum.TextYAlignment.Center
	lock.Visible = false
	lock.ZIndex = 8
	ResponsiveCanvas.fitText(lock, 22, 10)
	UITheme.applyStroke(lock, color(COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)
	lock.Parent = lockOverlay

	local slotScale = Instance.new("UIScale")
	slotScale.Name = "UnlockScale"
	slotScale.Scale = 1
	slotScale.Parent = button

	local seed = DiabloHudRules.computeSkillSlot({
		slotId = slotId,
		isUnlocked = true,
	})
	local keycap = Instance.new("TextLabel")
	keycap.Name = "Keycap"
	keycap.AnchorPoint = Vector2.new(0.5, 1)
	keycap.Position = UDim2.new(0.5, 0, 1, -2)
	keycap.Size = UDim2.fromOffset(if seed.keycap == "Shift" then 48 else 24, 16)
	keycap.BackgroundColor3 = color(COLORS.SurfaceInset)
	keycap.BorderSizePixel = 0
	keycap.Font = Enum.Font.GothamBold
	keycap.Text = seed.keycap
	keycap.TextColor3 = color(COLORS.AccentGold)
	keycap.ZIndex = 9
	ResponsiveCanvas.fitText(keycap, 14, 11)
	UITheme.applyCorner(keycap, UIThemeTokens.CORNERS.badge)
	local keyStroke = UITheme.applyStroke(keycap, color(COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)
	keyStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	keycap.Parent = button

	return {
		slotId = slotId,
		button = button,
		face = face,
		stroke = stroke,
		iconParts = iconParts,
		curtain = curtain,
		timer = timer,
		lockOverlay = lockOverlay,
		lock = lock,
		slotScale = slotScale,
		keycap = keycap,
		style = "",
	}
end

local function makePvpButton(): PvpView
	local button = Instance.new("TextButton")
	button.Name = "LobbyPvp"
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.new(0, 12, 1, -24)
	button.Size = UDim2.fromOffset(PC_PVP, PC_PVP)
	button.AutoButtonColor = false
	button.Text = ""
	button.AutoLocalize = false
	button.BorderSizePixel = 0
	button.BackgroundColor3 = Color3.new(1, 1, 1)
	button.Visible = false
	button.ZIndex = 8
	circle(button)
	local stroke = UITheme.applyStroke(button, color(UIThemeTokens.PVP_BADGE.Off.rim), UIThemeTokens.STROKES.rim, 0)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

	local swords = {
		addPart(button, "SwordA", UDim2.fromScale(0.5, 0.4), UDim2.fromOffset(4, 18), 42, 9),
		addPart(button, "SwordB", UDim2.fromScale(0.5, 0.4), UDim2.fromOffset(4, 18), -42, 9),
	}
	local icon = Instance.new("ImageLabel")
	icon.Name = "PvpIcon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.42)
	icon.Size = UDim2.fromOffset(34, 34)
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Active = false
	icon.ZIndex = 9
	icon.Parent = button
	local pvpApplied = HudIconUtil.applyIcon(icon, HudIconUtil.Ids.Pvp)
	icon.Visible = pvpApplied
	icon.ImageColor3 = color(UIThemeTokens.PVP_BADGE.Off.iconTint)
	if pvpApplied then
		for _, sword in swords do
			sword.Visible = false
		end
	end

	local tag = Instance.new("TextLabel")
	tag.Name = "PvpTag"
	tag.AnchorPoint = Vector2.new(0.5, 1)
	tag.Position = UDim2.new(0.5, 0, 1, -4)
	tag.Size = UDim2.new(1, -6, 0, 14)
	tag.BackgroundTransparency = 1
	tag.Font = Enum.Font.GothamBlack
	tag.Text = "PVP"
	tag.TextColor3 = color(UIThemeTokens.PVP_BADGE.Off.iconTint)
	tag.ZIndex = 9
	ResponsiveCanvas.fitText(tag, 12, 9)
	tag.Parent = button

	local off = UIThemeTokens.getPvpBadgePalette(false)
	UITheme.applyVerticalGradient(button, off.top, off.mid, off.bottom)

	return {
		button = button,
		stroke = stroke,
		swords = swords,
		icon = icon,
		tag = tag,
	}
end

local function applySlotStyle(view: SkillSlotView, snapshot: DiabloHudRules.SkillSlotSnapshot)
	local nextStyle = if snapshot.slotId == "Special"
		then if snapshot.isSpecialFull then "full" else "empty"
		else if snapshot.isUnlocked then "ready" else "locked"
	if view.style == nextStyle then
		return
	end
	view.style = nextStyle
	if nextStyle == "full" then
		local reward = UIThemeTokens.BUTTONS.Reward
		UITheme.applyVerticalGradient(view.face, reward.top, reward.mid, reward.bottom)
		view.face.BackgroundTransparency = 0
		view.stroke.Color = color(FULL_BORDER)
		view.stroke.Thickness = 3.5
		view.stroke.Transparency = 0
		tintParts(view.iconParts, COLORS.TextPrimary, 0)
	else
		clearGradient(view.face)
		view.face.BackgroundColor3 = color(COLORS.SurfacePanel)
		view.face.BackgroundTransparency = 0
		view.stroke.Color = color(COLORS.StrokeDark)
		view.stroke.Thickness = UIThemeTokens.STROKES.outer
		view.stroke.Transparency = 0
		local iconHex = if snapshot.isUnlocked then COLORS.TextPrimary else COLORS.TextMuted
		tintParts(view.iconParts, iconHex, 0)
	end
end

function DiabloHudBar.create(config: DiabloHudBarConfig): DiabloHudBarHandle
	local destroyed = false
	local connections: { RBXScriptConnection } = {}
	local energyWeapon = ""
	local energyFull = false
	local pvpStyle = ""
	local pvpPulse: Tween? = nil
	local hpTarget = 0
	local hpVisual = 0
	local hpTrail = 0
	local hpTrailHold = 0
	local energyTarget = 0
	local energyVisual = 0
	local expTarget = 0
	local expVisual = 0
	local shownLevel: number? = nil
	local elapsed = 0

	local root = Instance.new("Frame")
	root.Name = "DiabloHudBar"
	root.AnchorPoint = Vector2.new(0.5, 1)
	root.Position = UDim2.new(0.5, 0, 1, -ResponsiveUiRules.COMBAT_HUD.bottomMargin)
	root.Size = UDim2.fromOffset(ResponsiveUiRules.COMBAT_HUD.pcBarWidth, ResponsiveUiRules.COMBAT_HUD.pcBarHeight)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Active = false
	root.ZIndex = 2

	local housing = Instance.new("Frame")
	housing.Name = "HousingPanel"
	housing.BackgroundColor3 = color(COLORS.SurfacePanel)
	housing.BackgroundTransparency = 0.14
	housing.BorderSizePixel = 0
	housing.Active = false
	housing.ZIndex = 1
	UITheme.applyCorner(housing, 22)
	local housingStroke = UITheme.applyStroke(housing, color(COLORS.StrokeDark), UIThemeTokens.STROKES.outer, 0)
	housingStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	UITheme.applyVerticalGradient(housing, COLORS.SurfacePanelTop, nil, COLORS.SurfacePanel)
	local housingRim = Instance.new("Frame")
	housingRim.Name = "HousingRim"
	housingRim.AnchorPoint = Vector2.new(0.5, 0.5)
	housingRim.Position = UDim2.fromScale(0.5, 0.5)
	housingRim.Size = UDim2.new(1, -6, 1, -6)
	housingRim.BackgroundTransparency = 1
	housingRim.BorderSizePixel = 0
	housingRim.Active = false
	housingRim.ZIndex = 2
	UITheme.applyCorner(housingRim, 20)
	local housingRimStroke = UITheme.applyStroke(housingRim, color(COLORS.StrokeRim), UIThemeTokens.STROKES.rim, 0)
	housingRimStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	housingRim.Parent = housing
	housing.Parent = root

	local hp = makeOrb("HpOrb", PC_ORB, HudIconUtil.Ids.OrbHealth, true)
	local health = UIThemeTokens.getOrbPalette("Health")
	hp.fallback.BackgroundColor3 = color(health.mid)
	hp.root.Parent = root

	local energy = makeOrb("EnergyOrb", PC_ORB, HudIconUtil.Ids.OrbGreatsword, false)
	energy.root.AnchorPoint = Vector2.new(1, 0.5)
	energy.root.Position = UDim2.new(1, 0, 0.5, 0)
	local starter = UIThemeTokens.getOrbPalette("Greatsword")
	energy.fallback.BackgroundColor3 = color(starter.mid)
	energy.meniscus.BackgroundColor3 = color(starter.top)
	energyWeapon = "Greatsword"
	energy.root.Parent = root

	local bridge = Instance.new("Frame")
	bridge.Name = "Bridge"
	bridge.BackgroundTransparency = 1
	bridge.BorderSizePixel = 0
	bridge.Position = UDim2.fromOffset(PC_ORB, 0)
	bridge.Size = UDim2.new(1, -(PC_ORB * 2), 1, 0)
	bridge.Active = false
	bridge.ZIndex = 3
	bridge.Parent = root

	local exp = makeExpCluster()
	exp.root.Parent = bridge

	local skillWidth = SKILL_SIZE * #SLOT_ORDER + SKILL_GAP * (#SLOT_ORDER - 1)
	local skillRow = Instance.new("Frame")
	skillRow.Name = "SkillRow"
	skillRow.AnchorPoint = Vector2.new(0.5, 1)
	skillRow.Position = UDim2.new(0.5, 0, 1, -4)
	skillRow.Size = UDim2.fromOffset(skillWidth, SKILL_SIZE)
	skillRow.BackgroundTransparency = 1
	skillRow.BorderSizePixel = 0
	skillRow.Active = false
	skillRow.ZIndex = 4
	skillRow.Parent = bridge

	local slots: { [string]: SkillSlotView } = {}
	for index, slotId in SLOT_ORDER do
		local view = makeSkillSlot(slotId, index)
		view.button.Parent = skillRow
		slots[slotId] = view
		table.insert(
			connections,
			view.button.Activated:Connect(function()
				if destroyed then
					return
				end
				config.onSkillActivated(slotId)
			end)
		)
	end

	local pvp = makePvpButton()
	pvp.button.Parent = energy.root
	table.insert(
		connections,
		pvp.button.Activated:Connect(function()
			if destroyed then
				return
			end
			config.onPvpToggled()
		end)
	)

	local function stopPvpPulse()
		local pulse = pvpPulse
		pvpPulse = nil
		if pulse ~= nil then
			pulse:Cancel()
		end
		pvp.stroke.Transparency = 0
	end

	local function applyMode(mode: "Keyboard" | "Touch" | "Gamepad")
		local touch = mode == "Touch"
		local hud = ResponsiveUiRules.COMBAT_HUD
		local barWidth = if touch then hud.touchBarWidth else hud.pcBarWidth
		local barHeight = if touch then hud.touchBarHeight else hud.pcBarHeight
		local orbSize = if touch then TOUCH_ORB else PC_ORB
		local pvpSize = if touch then TOUCH_PVP else PC_PVP
		root.Size = UDim2.fromOffset(barWidth, barHeight)
		hp.root.Size = UDim2.fromOffset(orbSize, orbSize)
		energy.root.Size = UDim2.fromOffset(orbSize, orbSize)
		bridge.Position = UDim2.fromOffset(orbSize, 0)
		bridge.Size = UDim2.new(1, -(orbSize * 2), 1, 0)
		if touch then
			exp.root.AnchorPoint = Vector2.new(0, 0.5)
			exp.root.Position = UDim2.new(0, 4, 0.5, 0)
			exp.root.Size = UDim2.new(1, -8, 0, LEVEL_SIZE)
		else
			exp.root.AnchorPoint = Vector2.new(0.5, 0.5)
			exp.root.Position = UDim2.new(0.5, 0, 0.18, 0)
			exp.root.Size = UDim2.fromOffset(366, LEVEL_SIZE)
		end
		skillRow.Visible = DiabloHudRules.shouldShowCenterSkillSlots(mode)
		local showKeycaps = mode == "Keyboard"
		for _, view in slots do
			view.keycap.Visible = showKeycaps
		end
		pvp.button.Size = UDim2.fromOffset(pvpSize, pvpSize)
		local houseH = if touch then HOUSING_TOUCH_H else HOUSING_PC_H
		local houseY = if touch then (barHeight - houseH) * 0.5 else barHeight - 4 - houseH
		housing.Position = UDim2.fromOffset(orbSize * 0.5, houseY)
		housing.Size = UDim2.fromOffset(math.max(0, barWidth - orbSize), houseH)
	end

	local function playLevelPunch()
		exp.badgeScale.Scale = 1
		local grow = TweenService:Create(
			exp.badgeScale,
			TweenInfo.new(0.125, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true),
			{ Scale = 1.24 }
		)
		grow:Play()
		exp.badgeStroke.Color = color("#FDE047")
		exp.badgeStroke.Thickness = 5
		task.delay(0.25, function()
			if destroyed then
				return
			end
			exp.badgeStroke.Color = color(COLORS.AccentGold)
			exp.badgeStroke.Thickness = UIThemeTokens.STROKES.outer
		end)
	end

	local function stepLivingGauges(dt: number)
		elapsed += dt
		hpVisual = DiabloHudRules.stepExpSmooth(hpVisual, hpTarget, dt, 12)
		if hpTarget < hpTrail - 0.001 then
			if hpTrailHold > 0 then
				hpTrailHold -= dt
			else
				hpTrail = DiabloHudRules.stepExpSmooth(hpTrail, hpTarget, dt, 4.5)
			end
		else
			hpTrail = hpTarget
			hpTrailHold = 0
		end
		energyVisual = DiabloHudRules.stepExpSmooth(energyVisual, energyTarget, dt, 11)
		expVisual = DiabloHudRules.stepExpSmooth(expVisual, expTarget, dt, 8)

		applyLiquidFill(hp.liquid, hp.mask, hpVisual)
		local trail = hp.trail
		local trailMask = hp.trailMask
		if trail ~= nil and trailMask ~= nil then
			applyLiquidFill(trail, trailMask, hpTrail)
		end
		applyLiquidFill(energy.liquid, energy.mask, energyVisual)
		placeMeniscus(hp.meniscus, hp.root.Size.X.Offset, hpVisual)
		placeMeniscus(energy.meniscus, energy.root.Size.X.Offset, energyVisual)
		paintExpBar(exp, expVisual)

		if hpTarget > 0 and hpTarget < 0.30 then
			local wave = 0.5 + 0.5 * math.sin(elapsed * 6)
			hp.outerStroke.Color = color(COLORS.StrokeDark):Lerp(color(COLORS.AccentCrimson), wave)
		else
			hp.outerStroke.Color = color(COLORS.StrokeDark)
			hp.outerStroke.Thickness = UIThemeTokens.STROKES.outer
		end
		if energyTarget >= 0.999 then
			local wave = 0.5 + 0.5 * math.sin(elapsed * 5)
			local glow = UIThemeTokens.getWeaponEnergyOrbPalette(energyWeapon).glow
			energy.outerStroke.Color = color(COLORS.StrokeDark):Lerp(color(glow), wave)
			energy.outerStroke.Thickness = 3.5
			local special = slots.Special
			if special ~= nil then
				special.stroke.Color = color(COLORS.StrokeDark):Lerp(color(glow), wave)
				special.stroke.Thickness = 2 + wave * 1.5
			end
		end
	end

	local api = {} :: DiabloHudBarHandle
	api.root = root

	function api.setInputMode(_self: DiabloHudBarHandle, mode: "Keyboard" | "Touch" | "Gamepad")
		if destroyed then
			return
		end
		applyMode(mode)
	end

	function api.setHealth(_self: DiabloHudBarHandle, currentHp: number, maxHp: number)
		if destroyed then
			return
		end
		local ratio = DiabloHudRules.computeOrbFillRatio(currentHp, maxHp)
		if ratio < hpTrail - 0.001 then
			hpTrailHold = 0.28
		else
			hpTrail = ratio
			hpTrailHold = 0
		end
		hpTarget = ratio
	end

	function api.setEnergy(_self: DiabloHudBarHandle, currentGauge: number, maxGauge: number, weaponType: string)
		if destroyed then
			return
		end
		local ratio = DiabloHudRules.computeOrbFillRatio(currentGauge, maxGauge)
		local weapon = DiabloHudRules.normalizeWeaponType(weaponType)
		local full = ratio >= 1
		local weaponChanged = weapon ~= energyWeapon
		if weaponChanged then
			energyWeapon = weapon
			if energy.usesAtlas then
				HudIconUtil.applyIcon(energy.image, DiabloHudRules.getWeaponOrbIconId(weapon))
			end
			local palette = UIThemeTokens.getOrbPalette(weapon)
			energy.fallback.BackgroundColor3 = color(palette.mid)
			energy.meniscus.BackgroundColor3 = color(palette.top)
		end
		energyTarget = ratio
		if weaponChanged or full ~= energyFull then
			energyFull = full
			local palette = UIThemeTokens.getWeaponEnergyOrbPalette(energyWeapon)
			energy.outerStroke.Color = if full then color(palette.glow) else color(COLORS.StrokeDark)
			energy.outerStroke.Thickness = if full then 3.5 else UIThemeTokens.STROKES.outer
		end
	end

	function api.setHunterProgress(
		_self: DiabloHudBarHandle,
		hunterLevel: number,
		hunterExp: number,
		requiredExp: number
	)
		if destroyed then
			return
		end
		local state = DiabloHudRules.computeExpBar(hunterLevel, hunterExp, requiredExp)
		exp.levelText.Text = tostring(state.hunterLevel)
		if shownLevel ~= nil and state.hunterLevel > shownLevel then
			playLevelPunch()
		end
		shownLevel = state.hunterLevel
		expTarget = state.expRatio
	end

	function api.setSkillSlot(_self: DiabloHudBarHandle, snapshot: DiabloHudRules.SkillSlotSnapshot)
		if destroyed then
			return
		end
		local view = slots[snapshot.slotId]
		if view == nil then
			return
		end
		applySlotStyle(view, snapshot)
		local showTimer = snapshot.isUnlocked and snapshot.cooldownText ~= ""
		view.curtain.Size = UDim2.fromScale(1, if snapshot.isUnlocked then snapshot.cooldownRatio else 0)
		view.curtain.Visible = snapshot.isUnlocked and snapshot.cooldownRatio > 0
		view.timer.Visible = showTimer
		if showTimer and view.timer.Text ~= snapshot.cooldownText then
			view.timer.Text = snapshot.cooldownText
		end
		if snapshot.isUnlocked then
			view.lockOverlay.Visible = false
			view.lock.Visible = false
		else
			view.lockOverlay.Visible = true
			view.lock.Visible = true
			local level = if type(snapshot.unlockLevel) == "number" then snapshot.unlockLevel else 1
			local lockText = Localization.getText(LocalizationKeys.Equip_Req_Level, nil, { level = level })
			if view.lock.Text ~= lockText then
				view.lock.Text = lockText
			end
		end
	end

	function api.playSkillUnlockFx(
		_self: DiabloHudBarHandle,
		slotId: DiabloHudRules.DiabloSkillSlotId,
		reducedVfx: boolean?
	)
		if destroyed then
			return
		end
		local view = slots[slotId]
		if view == nil then
			return
		end
		view.lockOverlay.Visible = false
		view.lock.Visible = false
		view.slotScale.Scale = 1
		local punch = TweenService:Create(
			view.slotScale,
			TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true),
			{ Scale = 1.18 }
		)
		punch:Play()

		local flash = Instance.new("Frame")
		flash.Name = "UnlockFlash"
		flash.Size = UDim2.fromScale(1, 1)
		flash.BackgroundColor3 = color("#FEF08A")
		flash.BackgroundTransparency = 0.15
		flash.BorderSizePixel = 0
		flash.Active = false
		flash.ZIndex = 10
		UITheme.applyCorner(flash, UIThemeTokens.CORNERS.inset)
		flash.Parent = view.button
		local fade = TweenService:Create(
			flash,
			TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		)
		fade.Completed:Connect(function()
			if flash.Parent ~= nil then
				flash:Destroy()
			end
		end)
		fade:Play()

		view.stroke.Color = color("#FDE047")
		view.stroke.Thickness = 4.5
		task.delay(0.60, function()
			if destroyed then
				return
			end
			if view.style ~= "full" then
				view.stroke.Color = color(COLORS.StrokeDark)
				view.stroke.Thickness = UIThemeTokens.STROKES.outer
			end
		end)

		if reducedVfx == true then
			return
		end
		for index = 0, 5 do
			local spark = Instance.new("Frame")
			spark.Name = "UnlockSpark"
			spark.AnchorPoint = Vector2.new(0.5, 0.5)
			spark.Position = UDim2.fromScale(0.5, 0.5)
			spark.Size = UDim2.fromOffset(12, 12)
			spark.Rotation = 45
			spark.BackgroundColor3 = if index % 2 == 0 then color("#FEF08A") else color("#FFFFFF")
			spark.BorderSizePixel = 0
			spark.Active = false
			spark.ZIndex = 11
			spark.Parent = view.button
			local angle = math.rad(index * 60)
			local distance = 32 + (index % 3) * 5
			local burst =
				TweenService:Create(spark, TweenInfo.new(0.58, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Position = UDim2.new(0.5, math.cos(angle) * distance, 0.5, math.sin(angle) * distance),
					Size = UDim2.fromOffset(2, 2),
					BackgroundTransparency = 1,
				})
			burst.Completed:Connect(function()
				if spark.Parent ~= nil then
					spark:Destroy()
				end
			end)
			burst:Play()
		end
	end

	function api.setLobbyPvpState(_self: DiabloHudBarHandle, state: DiabloHudRules.LobbyPvpButtonState)
		if destroyed then
			return
		end
		pvp.button.Visible = state.visible
		local styleKey = if state.enabled then "on" else "off"
		if state.locked then
			styleKey ..= "-locked"
		end
		if styleKey == pvpStyle then
			return
		end
		pvpStyle = styleKey
		local palette = UIThemeTokens.getPvpBadgePalette(state.enabled)
		UITheme.applyVerticalGradient(pvp.button, palette.top, palette.mid, palette.bottom)
		pvp.stroke.Color = color(palette.rim)
		pvp.stroke.Thickness = if state.enabled then 3 else UIThemeTokens.STROKES.rim
		local dim = if state.locked then 0.55 else 0
		pvp.button.BackgroundTransparency = dim
		tintParts(pvp.swords, palette.iconTint, dim)
		pvp.icon.ImageColor3 = color(palette.iconTint)
		pvp.icon.ImageTransparency = dim
		pvp.tag.TextColor3 = color(palette.iconTint)
		pvp.tag.TextTransparency = dim
		stopPvpPulse()
		if state.enabled and not state.locked then
			local pulse = TweenService:Create(
				pvp.stroke,
				TweenInfo.new(0.65, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Transparency = 0.45 }
			)
			pvpPulse = pulse
			pulse:Play()
		end
	end

	function api.destroy(_self: DiabloHudBarHandle)
		if destroyed then
			return
		end
		destroyed = true
		stopPvpPulse()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		if root.Parent ~= nil then
			root:Destroy()
		end
	end

	table.insert(
		connections,
		RunService.RenderStepped:Connect(function(dt: number)
			if destroyed then
				return
			end
			stepLivingGauges(dt)
		end)
	)

	applyMode("Keyboard")
	root.Parent = config.parent
	return api
end

return DiabloHudBar
