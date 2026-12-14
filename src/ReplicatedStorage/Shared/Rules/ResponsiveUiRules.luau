--!strict
-- Pure cross-platform responsive UI layout rules (1920x1080 virtual canvas).
-- Zero Roblox engine globals so every device aspect ratio can be verified in Lune.

local ResponsiveUiRules = {}

export type AspectClass = "Ultrawide" | "Wide" | "Standard" | "Portrait"

export type ScaleConfig = {
	designWidth: number?,
	designHeight: number?,
	minScale: number?,
	maxScale: number?,
}

export type CanvasMetrics = {
	safeWidth: number,
	safeHeight: number,
	designWidth: number,
	designHeight: number,
	scale: number,
	virtualWidth: number,
	virtualHeight: number,
	aspectRatio: number,
	aspectClass: AspectClass,
	isCompact: boolean,
}

export type Rect = {
	x: number,
	y: number,
	w: number,
	h: number,
}

export type LobbyHudLayout = {
	topStatus: Rect,
	offlineBanner: Rect,
	dummyAutoBanner: Rect,
	carryBar: Rect,
	bottomLeftGold: Rect,
	rightActionRail: Rect,
	mobileJumpZone: Rect,
}

export type CombatHudLayout = {
	bottomHotbar: Rect,
	touchPad: Rect,
}

export type MobileTouchButtonLayout = {
	attack: Rect,
	jump: Rect,
	dodge: Rect,
	skill1: Rect,
	skill2: Rect,
	special: Rect,
	tackle: Rect,
}

export type DungeonHudLayout = {
	topLeftAction: Rect,
	bossHud: Rect,
	bossCallout: Rect,
	floorModal: Rect,
}

export type EquipmentHudLayout = {
	leftMenuRail: Rect,
	equipmentModal: Rect,
}

export type PenRosterHudLayout = {
	openButton: Rect,
	rosterModal: Rect,
}

export type SettingsHudLayout = {
	openButton: Rect,
	settingsModal: Rect,
}

ResponsiveUiRules.DESIGN_WIDTH = 1920
ResponsiveUiRules.DESIGN_HEIGHT = 1080
ResponsiveUiRules.DEFAULT_MIN_SCALE = 0.2
ResponsiveUiRules.DEFAULT_MAX_SCALE = 3.0
ResponsiveUiRules.COMPACT_SHORT_EDGE = 500

-- Canonical 1F Lobby HUD sizes & anchors in 1920x1080 design units.
ResponsiveUiRules.LOBBY_HUD = {
	topMargin = 14,
	edgeMargin = 24,
	bottomMargin = 20,
	topStatusWidth = 860,
	topStatusHeight = 74,
	offlineBannerWidth = 640,
	offlineBannerHeight = 52,
	offlineBannerGap = 10,
	goldCardWidth = 360,
	goldCardHeight = 94,
	actionRailWidth = 288,
	actionRailHeight = 202,
	actionRailAnchorY = 0.43,
	dummyAutoBannerGap = 10,
	dummyAutoBannerWidth = 520,
	dummyAutoBannerHeight = 48,
	carryBarWidth = 680,
	carryBarHeight = 62,
	actionButtonHeight = 62,
	actionButtonGap = 8,
	mobileJumpWidth = 440,
	mobileJumpHeight = 356,
}

-- Bottom-center combat cluster and the Bottom-Right touch pad (inside the jump zone).
ResponsiveUiRules.COMBAT_HUD = {
	bottomMargin = 18,
	hotbarWidth = 680,
	hotbarHeight = 116,
	touchPadWidth = 400,
	touchPadHeight = 330,
	touchPadMarginX = 20,
	touchPadMarginY = 18,
}

-- Top-left dungeon action, top-center boss gauges, and the centered floor modal.
ResponsiveUiRules.DUNGEON_HUD = {
	topLeftMarginX = 24,
	topLeftMarginY = 14,
	topLeftWidth = 220,
	topLeftHeight = 56,
	bossHudOffsetY = 98,
	bossHudWidth = 760,
	bossHudHeight = 134,
	bossCalloutOffsetY = 242, -- 10px below bossHud (98 + 134 + 10)
	bossCalloutWidth = 460,
	bossCalloutHeight = 46,
	floorModalWidth = 1120,
	floorModalHeight = 760,
}

-- Left-middle equipment menu rail and the centered loadout modal.
ResponsiveUiRules.EQUIPMENT_HUD = {
	edgeMargin = 24,
	leftRailWidth = 220,
	leftRailHeight = 224, -- 3 PopButtons (62px) + 2 gaps (8px) + top/bottom padding (22px)
	leftRailAnchorY = 0.46,
	leftButtonHeight = 62,
	leftButtonGap = 8,
	modalWidth = 1240, -- <= 1280 safe box
	modalHeight = 820, -- <= 860 safe box
}

-- Top-left Beasts menu button directly beneath DUNGEON_HUD.topLeftAction (y = 14..70),
-- plus the centered Pen Beast Roster modal (<= 1280 x 860 safe box).
ResponsiveUiRules.PEN_ROSTER_HUD = {
	topLeftMarginX = 24,
	topLeftMarginY = 82, -- 12px gap below DungeonHud topLeftAction (14 + 56 + 12)
	topLeftWidth = 220,
	topLeftHeight = 56,
	modalWidth = 1240,
	modalHeight = 820,
}

-- Top-right Settings button symmetric with DUNGEON_HUD.topLeftAction (y = 14..70),
-- well above LOBBY_HUD.rightActionRail (y >= 258 on 1080h), plus centered 760x680 modal.
ResponsiveUiRules.SETTINGS_HUD = {
	topRightMarginX = 24,
	topRightMarginY = 14,
	topRightWidth = 220,
	topRightHeight = 56,
	modalWidth = 760,
	modalHeight = 680,
}

local function finitePositive(value: number?, fallback: number): number
	if type(value) == "number" and value == value and value > 0 and value < math.huge then
		return value
	end
	return fallback
end

local function classifyAspect(aspectRatio: number): AspectClass
	if aspectRatio > 1.85 then
		return "Ultrawide"
	elseif aspectRatio >= 1.55 then
		return "Wide"
	elseif aspectRatio >= 1.15 then
		return "Standard"
	end
	return "Portrait"
end

function ResponsiveUiRules.computeCanvas(safeWidth: number, safeHeight: number, config: ScaleConfig?): CanvasMetrics
	local designWidth =
		finitePositive(if config ~= nil then config.designWidth else nil, ResponsiveUiRules.DESIGN_WIDTH)
	local designHeight =
		finitePositive(if config ~= nil then config.designHeight else nil, ResponsiveUiRules.DESIGN_HEIGHT)
	local minScale = finitePositive(if config ~= nil then config.minScale else nil, ResponsiveUiRules.DEFAULT_MIN_SCALE)
	local maxScale = finitePositive(if config ~= nil then config.maxScale else nil, ResponsiveUiRules.DEFAULT_MAX_SCALE)
	if maxScale < minScale then
		maxScale = minScale
	end

	local validW = type(safeWidth) == "number" and safeWidth == safeWidth and safeWidth > 0 and safeWidth < math.huge
	local validH = type(safeHeight) == "number"
		and safeHeight == safeHeight
		and safeHeight > 0
		and safeHeight < math.huge
	local width = if validW then safeWidth else designWidth
	local height = if validH then safeHeight else designHeight

	local rawScale = math.min(width / designWidth, height / designHeight)
	local scale = math.clamp(rawScale, minScale, maxScale)
	local virtualWidth = width / scale
	local virtualHeight = height / scale
	local aspectRatio = width / height

	return {
		safeWidth = width,
		safeHeight = height,
		designWidth = designWidth,
		designHeight = designHeight,
		scale = scale,
		virtualWidth = virtualWidth,
		virtualHeight = virtualHeight,
		aspectRatio = aspectRatio,
		aspectClass = classifyAspect(aspectRatio),
		isCompact = math.min(width, height) <= ResponsiveUiRules.COMPACT_SHORT_EDGE,
	}
end

function ResponsiveUiRules.resolveAnchoredRect(
	canvasW: number,
	canvasH: number,
	anchorX: number,
	anchorY: number,
	posScaleX: number,
	posOffsetX: number,
	posScaleY: number,
	posOffsetY: number,
	sizeW: number,
	sizeH: number
): Rect
	return {
		x = canvasW * posScaleX + posOffsetX - sizeW * anchorX,
		y = canvasH * posScaleY + posOffsetY - sizeH * anchorY,
		w = sizeW,
		h = sizeH,
	}
end

function ResponsiveUiRules.rectsOverlap(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and a.x + a.w > b.x and a.y < b.y + b.h and a.y + a.h > b.y
end

function ResponsiveUiRules.rectInsideCanvas(r: Rect, canvasW: number, canvasH: number): boolean
	local eps = 1e-4
	return r.x >= -eps and r.y >= -eps and r.x + r.w <= canvasW + eps and r.y + r.h <= canvasH + eps
end

function ResponsiveUiRules.computeLobbyHudLayout(metrics: CanvasMetrics): LobbyHudLayout
	local cfg = ResponsiveUiRules.LOBBY_HUD
	local w = metrics.virtualWidth
	local h = metrics.virtualHeight

	local topStatus = ResponsiveUiRules.resolveAnchoredRect(
		w,
		h,
		0.5,
		0,
		0.5,
		0,
		0,
		cfg.topMargin,
		cfg.topStatusWidth,
		cfg.topStatusHeight
	)
	local offlineBanner = ResponsiveUiRules.resolveAnchoredRect(
		w,
		h,
		0.5,
		0,
		0.5,
		0,
		0,
		cfg.topMargin + cfg.topStatusHeight + cfg.offlineBannerGap,
		cfg.offlineBannerWidth,
		cfg.offlineBannerHeight
	)
	local sharedBannerY = cfg.topMargin
		+ cfg.topStatusHeight
		+ cfg.offlineBannerGap
		+ cfg.offlineBannerHeight
		+ cfg.dummyAutoBannerGap
	local dummyAutoBanner = ResponsiveUiRules.resolveAnchoredRect(
		w,
		h,
		0.5,
		0,
		0.5,
		0,
		0,
		sharedBannerY,
		cfg.dummyAutoBannerWidth,
		cfg.dummyAutoBannerHeight
	)
	local bottomLeftGold = ResponsiveUiRules.resolveAnchoredRect(
		w,
		h,
		0,
		1,
		0,
		cfg.edgeMargin,
		1,
		-cfg.bottomMargin,
		cfg.goldCardWidth,
		cfg.goldCardHeight
	)
	local rightActionRail = ResponsiveUiRules.resolveAnchoredRect(
		w,
		h,
		1,
		0.5,
		1,
		-cfg.edgeMargin,
		cfg.actionRailAnchorY,
		0,
		cfg.actionRailWidth,
		cfg.actionRailHeight
	)
	local mobileJumpZone =
		ResponsiveUiRules.resolveAnchoredRect(w, h, 1, 1, 1, 0, 1, 0, cfg.mobileJumpWidth, cfg.mobileJumpHeight)

	return {
		topStatus = topStatus,
		offlineBanner = offlineBanner,
		dummyAutoBanner = dummyAutoBanner,
		carryBar = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0.5,
			0,
			0.5,
			0,
			0,
			sharedBannerY,
			cfg.carryBarWidth,
			cfg.carryBarHeight
		),
		bottomLeftGold = bottomLeftGold,
		rightActionRail = rightActionRail,
		mobileJumpZone = mobileJumpZone,
	}
end

function ResponsiveUiRules.computeCombatHudLayout(metrics: CanvasMetrics): CombatHudLayout
	local cfg = ResponsiveUiRules.COMBAT_HUD
	local w = metrics.virtualWidth
	local h = metrics.virtualHeight
	local bottomHotbar = ResponsiveUiRules.resolveAnchoredRect(
		w,
		h,
		0.5,
		1,
		0.5,
		0,
		1,
		-cfg.bottomMargin,
		cfg.hotbarWidth,
		cfg.hotbarHeight
	)
	local touchPad = ResponsiveUiRules.resolveAnchoredRect(
		w,
		h,
		1,
		1,
		1,
		-cfg.touchPadMarginX,
		1,
		-cfg.touchPadMarginY,
		cfg.touchPadWidth,
		cfg.touchPadHeight
	)
	return {
		bottomHotbar = bottomHotbar,
		touchPad = touchPad,
	}
end

local function buttonFromBottomRight(touchPad: Rect, width: number, height: number, right: number, bottom: number): Rect
	return {
		x = touchPad.x + touchPad.w - right - width,
		y = touchPad.y + touchPad.h - bottom - height,
		w = width,
		h = height,
	}
end

-- Returns all 7 right-thumb radial-arc buttons in virtual canvas coordinates,
-- positioned relative to the provided touchPad Rect (expected 400 x 330).
function ResponsiveUiRules.computeMobileTouchButtons(touchPad: Rect): MobileTouchButtonLayout
	return {
		attack = buttonFromBottomRight(touchPad, 116, 116, 12, 12),
		jump = buttonFromBottomRight(touchPad, 86, 86, 14, 144),
		special = buttonFromBottomRight(touchPad, 82, 82, 18, 242),
		dodge = buttonFromBottomRight(touchPad, 86, 86, 144, 14),
		skill1 = buttonFromBottomRight(touchPad, 76, 76, 140, 122),
		skill2 = buttonFromBottomRight(touchPad, 76, 76, 118, 218),
		tackle = buttonFromBottomRight(touchPad, 72, 72, 246, 16),
	}
end

function ResponsiveUiRules.computeDungeonHudLayout(metrics: CanvasMetrics): DungeonHudLayout
	local cfg = ResponsiveUiRules.DUNGEON_HUD
	local w = metrics.virtualWidth
	local h = metrics.virtualHeight
	return {
		topLeftAction = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0,
			0,
			0,
			cfg.topLeftMarginX,
			0,
			cfg.topLeftMarginY,
			cfg.topLeftWidth,
			cfg.topLeftHeight
		),
		bossHud = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0.5,
			0,
			0.5,
			0,
			0,
			cfg.bossHudOffsetY,
			cfg.bossHudWidth,
			cfg.bossHudHeight
		),
		bossCallout = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0.5,
			0,
			0.5,
			0,
			0,
			cfg.bossCalloutOffsetY,
			cfg.bossCalloutWidth,
			cfg.bossCalloutHeight
		),
		floorModal = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0.5,
			0.5,
			0.5,
			0,
			0.5,
			0,
			cfg.floorModalWidth,
			cfg.floorModalHeight
		),
	}
end

function ResponsiveUiRules.computeEquipmentHudLayout(metrics: CanvasMetrics): EquipmentHudLayout
	local cfg = ResponsiveUiRules.EQUIPMENT_HUD
	local w = metrics.virtualWidth
	local h = metrics.virtualHeight
	return {
		leftMenuRail = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0,
			0.5,
			0,
			cfg.edgeMargin,
			cfg.leftRailAnchorY,
			0,
			cfg.leftRailWidth,
			cfg.leftRailHeight
		),
		equipmentModal = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0.5,
			0.5,
			0.5,
			0,
			0.5,
			0,
			cfg.modalWidth,
			cfg.modalHeight
		),
	}
end

function ResponsiveUiRules.computePenRosterHudLayout(metrics: CanvasMetrics): PenRosterHudLayout
	local cfg = ResponsiveUiRules.PEN_ROSTER_HUD
	local w = metrics.virtualWidth
	local h = metrics.virtualHeight
	return {
		openButton = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0,
			0,
			0,
			cfg.topLeftMarginX,
			0,
			cfg.topLeftMarginY,
			cfg.topLeftWidth,
			cfg.topLeftHeight
		),
		rosterModal = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0.5,
			0.5,
			0.5,
			0,
			0.5,
			0,
			cfg.modalWidth,
			cfg.modalHeight
		),
	}
end

function ResponsiveUiRules.computeSettingsHudLayout(metrics: CanvasMetrics): SettingsHudLayout
	local cfg = ResponsiveUiRules.SETTINGS_HUD
	local w = metrics.virtualWidth
	local h = metrics.virtualHeight
	return {
		openButton = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			1,
			0,
			1,
			-cfg.topRightMarginX,
			0,
			cfg.topRightMarginY,
			cfg.topRightWidth,
			cfg.topRightHeight
		),
		settingsModal = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0.5,
			0.5,
			0.5,
			0,
			0.5,
			0,
			cfg.modalWidth,
			cfg.modalHeight
		),
	}
end

return ResponsiveUiRules
