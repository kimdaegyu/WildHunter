--!strict
-- Pure cross-platform responsive UI layout rules (1920x1080 virtual canvas).
-- Zero Roblox engine globals so every device aspect ratio can be verified in Lune.

local ResponsiveUiRules = {}

export type AspectClass = "Ultrawide" | "Wide" | "Standard" | "Portrait"

export type InputLayoutMode = "Keyboard" | "Touch"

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
	bottomLeftStats: Rect,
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
}

export type DungeonHudLayout = {
	topLeftAction: Rect,
	bossHud: Rect,
	bossMeta: Rect,
	bossCallout: Rect,
	floorModal: Rect,
}

export type DungeonLoadingLayout = {
	lobbyPanel: Rect,
	combatStrip: Rect,
	lobbyFailure: Rect,
	combatFailure: Rect,
}

export type EquipmentHudLayout = {
	leftMenuRail: Rect,
	equipmentModal: Rect,
}

export type PenRosterHudLayout = {
	openButton: Rect,
	rosterModal: Rect,
}

export type TopbarIconPlacement = {
	x: number,
	y: number,
	size: number,
	anchorY: number, -- 1 when using TopbarSafeInsets compact strip (height <= 96), 0 on full-height fallback
}

export type BehindCameraPose = {
	eyeX: number,
	eyeY: number,
	eyeZ: number,
	targetX: number,
	targetY: number,
	targetZ: number,
}

export type SettingsHudLayout = {
	openButton: Rect,
	settingsModal: Rect,
}

export type FullSafeModalLayout = {
	modalTop: number,
	modalWidth: number,
	modalHeight: number,
	headerHeight: number,
	leftColWidth: number,
	centerColWidth: number,
	rightColWidth: number,
	bagColumns: number,
	bagTileSize: number,
	stagedRowHeight: number,
	stagedTitleSize: number,
	stagedDescSize: number,
	scrollBarThickness: number,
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
	topStatusWidth = 0,
	topStatusHeight = 0,
	offlineBannerWidth = 640,
	offlineBannerHeight = 52,
	offlineBannerGap = 0,
	goldCardWidth = 260,
	goldCardHeight = 178,
	touchStatsMarginX = 236,
	actionRailWidth = 88,
	actionRailHeight = 88,
	actionRailAnchorY = 0.43,
	cageBagGap = 8,
	dummyAutoBannerGap = 10,
	dummyAutoBannerWidth = 520,
	dummyAutoBannerHeight = 48,
	carryBarWidth = 720,
	carryBarHeight = 62,
	actionButtonHeight = 62,
	actionButtonGap = 8,
	mobileJumpWidth = 440,
	mobileJumpHeight = 356,
}

-- Bottom-center combat cluster and the Bottom-Right touch pad (inside the jump zone).
ResponsiveUiRules.COMBAT_HUD = {
	bottomMargin = 14,
	hotbarWidth = 664,
	hotbarHeight = 144,
	pcBarWidth = 664,
	pcBarHeight = 144,
	touchBarWidth = 540,
	touchBarHeight = 132,
	touchPadWidth = 400,
	touchPadHeight = 330,
	touchPadMarginX = 20,
	touchPadMarginY = 18,
}

-- Top-left dungeon action, slim topbar-aligned boss HP bar, top-right timer/revive pills, and floor modal.
ResponsiveUiRules.DUNGEON_HUD = {
	topLeftMarginX = 24,
	topLeftMarginY = 78,
	topLeftWidth = 220,
	topLeftHeight = 56,
	bossHudOffsetY = 14,
	bossHudWidth = 760,
	bossHudHeight = 45,
	bossMetaMarginX = 24,
	bossMetaOffsetY = 14,
	bossMetaGap = 10,
	bossMetaTimerWidth = 142,
	bossMetaReviveWidth = 116,
	bossMetaWidth = 268, -- 142 + 10 + 116
	bossMetaHeight = 45,
	bossCalloutOffsetY = 69, -- 10px below bossHud (14 + 45 + 10)
	bossCalloutWidth = 460,
	bossCalloutHeight = 46,
	floorModalWidth = 1120,
	floorModalHeight = 760,
}

-- Post-boot dungeon admission HUD. Lobby uses a centered panel; combat uses a
-- compact strip below the boss callout so telegraphs and the action HUD stay clear.
ResponsiveUiRules.DUNGEON_LOADING = {
	lobbyPanelWidth = 720,
	lobbyPanelHeight = 280,
	combatStripWidth = 640,
	combatStripHeight = 88,
	combatStripGap = 10,
	lobbyFailureWidth = 640,
	lobbyFailureHeight = 88,
	combatFailureWidth = 640,
	combatFailureHeight = 72,
}

-- Left-middle equipment + BM rail (Equipment, Skills, Step-Up EXP, Monthly Boost; Craft hidden) and centered modal.
-- Anchored at Y=0.40 with a compact 2x2 square-card grid so bottom stays strictly above Y < 0.66.
ResponsiveUiRules.EQUIPMENT_HUD = {
	edgeMargin = 24,
	leftRailWidth = 204, -- 8 + 88 + 12 + 88 + 8
	leftRailHeight = 208, -- 8 + 88 + 12 + 92 + 8
	leftRailAnchorY = 0.40,
	leftButtonHeight = 88,
	leftButtonGap = 12,
	leftRailMaxButtons = 4,
	modalWidth = 1240, -- <= 1280 safe box
	modalHeight = 820, -- <= 860 safe box
}

-- Mid-right icon-only Beasts button (anchor (1, 0.5) at 40% height), plus the centered roster modal.
-- Legacy topLeft* fields stay so the current PenRoster button keeps compiling until TASK-097.
ResponsiveUiRules.PEN_ROSTER_HUD = {
	edgeMargin = 24,
	anchorScaleY = 0.4,
	buttonSize = 88,
	topLeftMarginX = 24,
	topLeftMarginY = 82,
	topLeftWidth = 220,
	topLeftHeight = 56,
	modalWidth = 1240,
	modalHeight = 820,
}

-- Circular Settings gear just right of the Roblox Unibar, plus the centered 760x680 modal.
-- Legacy topRight* fields stay so the current Settings button keeps compiling until TASK-097.
ResponsiveUiRules.SETTINGS_HUD = {
	topLeftReserveWidth = 220,
	topLeftMarginY = 10,
	buttonSize = 56,
	topRightMarginX = 24,
	topRightMarginY = 14,
	topRightWidth = 220,
	topRightHeight = 56,
	modalWidth = 760,
	modalHeight = 680,
}

ResponsiveUiRules.MOBILE_THUMBSTICK = {
	width = 200,
	height = 200,
}

local function finitePositive(value: number?, fallback: number): number
	if type(value) == "number" and value == value and value > 0 and value < math.huge then
		return value
	end
	return fallback
end

local function finiteNumber(value: number?, fallback: number): number
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return fallback
end

local function isFinitePositive(value: number?): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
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

local function beastsOpenButtonRect(canvasW: number, canvasH: number): Rect
	local cfg = ResponsiveUiRules.PEN_ROSTER_HUD
	return ResponsiveUiRules.resolveAnchoredRect(
		canvasW,
		canvasH,
		1,
		0.5,
		1,
		-cfg.edgeMargin,
		cfg.anchorScaleY,
		0,
		cfg.buttonSize,
		cfg.buttonSize
	)
end

function ResponsiveUiRules.computeBottomLeftStatsRect(metrics: CanvasMetrics, isTouchMode: boolean): Rect
	local cfg = ResponsiveUiRules.LOBBY_HUD
	local marginX = cfg.edgeMargin
	if isTouchMode ~= true and isTouchMode ~= false then
		marginX = cfg.edgeMargin
	end
	return ResponsiveUiRules.resolveAnchoredRect(
		metrics.virtualWidth,
		metrics.virtualHeight,
		0,
		1,
		0,
		marginX,
		1,
		-cfg.bottomMargin,
		cfg.goldCardWidth,
		cfg.goldCardHeight
	)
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
	local bottomLeftStats = ResponsiveUiRules.computeBottomLeftStatsRect(metrics, false)
	local beasts = beastsOpenButtonRect(w, h)
	-- One mid-right Beasts button. The separate cage-bag button is gone; this legacy rect
	-- stays equal to that button so older overlap checks still describe a single control.
	local rightActionRail = {
		x = beasts.x,
		y = beasts.y,
		w = beasts.w,
		h = beasts.h,
	}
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
		bottomLeftGold = bottomLeftStats,
		bottomLeftStats = bottomLeftStats,
		rightActionRail = rightActionRail,
		mobileJumpZone = mobileJumpZone,
	}
end

function ResponsiveUiRules.computeCombatHudLayout(metrics: CanvasMetrics, mode: InputLayoutMode?): CombatHudLayout
	local cfg = ResponsiveUiRules.COMBAT_HUD
	local w = metrics.virtualWidth
	local h = metrics.virtualHeight
	local useTouch = mode == "Touch"
	local barWidth = if useTouch then cfg.touchBarWidth else cfg.pcBarWidth
	local barHeight = if useTouch then cfg.touchBarHeight else cfg.pcBarHeight
	local bottomHotbar =
		ResponsiveUiRules.resolveAnchoredRect(w, h, 0.5, 1, 0.5, 0, 1, -cfg.bottomMargin, barWidth, barHeight)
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

-- Returns all 6 right-thumb radial-arc buttons in virtual canvas coordinates,
-- positioned relative to the provided touchPad Rect (expected 400 x 330).
function ResponsiveUiRules.computeMobileTouchButtons(touchPad: Rect): MobileTouchButtonLayout
	return {
		attack = buttonFromBottomRight(touchPad, 116, 116, 12, 12),
		jump = buttonFromBottomRight(touchPad, 86, 86, 14, 144),
		special = buttonFromBottomRight(touchPad, 82, 82, 18, 242),
		dodge = buttonFromBottomRight(touchPad, 86, 86, 144, 14),
		skill1 = buttonFromBottomRight(touchPad, 76, 76, 140, 122),
		skill2 = buttonFromBottomRight(touchPad, 76, 76, 118, 218),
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
		bossMeta = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			1,
			0,
			1,
			-cfg.bossMetaMarginX,
			0,
			cfg.bossMetaOffsetY,
			cfg.bossMetaWidth,
			cfg.bossMetaHeight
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

function ResponsiveUiRules.loadingProgress(done: number, total: number): number
	if type(done) ~= "number" or type(total) ~= "number" then
		return 0
	end
	if done ~= done or total ~= total then
		return 0
	end
	if done <= -math.huge or done >= math.huge or total <= -math.huge or total >= math.huge then
		return 0
	end
	if total <= 0 then
		return 0
	end
	return math.clamp(done / total, 0, 1)
end

function ResponsiveUiRules.computeDungeonLoadingLayout(metrics: CanvasMetrics): DungeonLoadingLayout
	local cfg = ResponsiveUiRules.DUNGEON_LOADING
	local dungeon = ResponsiveUiRules.DUNGEON_HUD
	local w = metrics.virtualWidth
	local h = metrics.virtualHeight
	local stripY = dungeon.bossCalloutOffsetY + dungeon.bossCalloutHeight + cfg.combatStripGap
	return {
		lobbyPanel = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0.5,
			0.5,
			0.5,
			0,
			0.5,
			0,
			cfg.lobbyPanelWidth,
			cfg.lobbyPanelHeight
		),
		combatStrip = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0.5,
			0,
			0.5,
			0,
			0,
			stripY,
			cfg.combatStripWidth,
			cfg.combatStripHeight
		),
		lobbyFailure = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0.5,
			0.5,
			0.5,
			0,
			0.5,
			0,
			cfg.lobbyFailureWidth,
			cfg.lobbyFailureHeight
		),
		combatFailure = ResponsiveUiRules.resolveAnchoredRect(
			w,
			h,
			0.5,
			0,
			0.5,
			0,
			0,
			stripY,
			cfg.combatFailureWidth,
			cfg.combatFailureHeight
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
		openButton = beastsOpenButtonRect(w, h),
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
		openButton = {
			x = cfg.topLeftReserveWidth,
			y = cfg.topLeftMarginY,
			w = cfg.buttonSize,
			h = cfg.buttonSize,
		},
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

function ResponsiveUiRules.computeFullSafeModalLayout(
	virtualW: number,
	virtualH: number,
	isTouch: boolean?,
	topInsetDesignPx: number?
): FullSafeModalLayout
	local width = finitePositive(virtualW, ResponsiveUiRules.DESIGN_WIDTH)
	local height = finitePositive(virtualH, ResponsiveUiRules.DESIGN_HEIGHT)
	local touch = isTouch == true
	-- DeviceSafeInsets does not include the Roblox TopBar. 84 design px clears it on 1080p, 4K, tablet, and phone.
	local DEFAULT_TOPBAR_DESIGN_PX = 84
	local reportedTop = if isFinitePositive(topInsetDesignPx) then math.ceil(topInsetDesignPx :: number) + 12 else 0
	local topSafe = math.max(DEFAULT_TOPBAR_DESIGN_PX, reportedTop)
	local bottomMargin = if touch then 20 else 16
	local marginX = 16
	local colGap = 14
	local bodyPad = 14
	local modalTop = topSafe
	local availableHeight = math.floor(height - topSafe - bottomMargin)
	if availableHeight < 0 then
		availableHeight = 0
	end
	-- Prefer at least 700px, but never draw through the bottom margin when the canvas is shorter than that.
	local modalHeight = math.max(700, availableHeight)
	if modalTop + modalHeight > height - bottomMargin then
		modalHeight = availableHeight
	end
	local modalWidth = math.max(1200, math.floor(width - marginX * 2))
	local innerW = modalWidth - bodyPad * 2 - colGap * 2
	local leftColWidth = math.clamp(math.floor(modalHeight * 0.60), 540, 640)
	local centerColWidth = math.clamp(math.floor(modalHeight * 0.50), 460, 530)
	local rightColWidth = math.max(380, innerW - leftColWidth - centerColWidth)
	local targetStep = if touch then 152 else 142
	local bagColumns = math.clamp(math.floor((rightColWidth - 24 + 12) / targetStep), 3, 6)
	local bagTileSize = math.floor((rightColWidth - 24 - (bagColumns - 1) * 12) / bagColumns)
	return {
		modalTop = modalTop,
		modalWidth = modalWidth,
		modalHeight = modalHeight,
		headerHeight = 84,
		leftColWidth = leftColWidth,
		centerColWidth = centerColWidth,
		rightColWidth = rightColWidth,
		bagColumns = bagColumns,
		bagTileSize = bagTileSize,
		stagedRowHeight = if touch then 104 else 74,
		stagedTitleSize = if touch then 28 else 24,
		stagedDescSize = if touch then 24 else 20,
		scrollBarThickness = 0,
	}
end

-- Enlarged Training Dummy Exit button, centered under the yellow ring and above the Diablo HUD bar.
function ResponsiveUiRules.computeDummyExitButtonRect(metrics: CanvasMetrics, isTouch: boolean): Rect
	local hud = ResponsiveUiRules.COMBAT_HUD
	local w = if isTouch then 216 else 236
	local h = if isTouch then 64 else 68
	local barHeight = if isTouch then hud.touchBarHeight else hud.pcBarHeight
	local gapAboveHud = if isTouch then 88 else 104
	local x = math.floor((metrics.virtualWidth - w) * 0.5)
	local y = math.max(120, math.floor(metrics.virtualHeight - hud.bottomMargin - barHeight - gapAboveHud - h))
	return {
		x = x,
		y = y,
		w = w,
		h = h,
	}
end

-- Computes exact pixel placement for topbar circular icon slotIndex (0 = SettingsGear, 1 = ReturnLobby, 2 = PartyOpen)
-- matching SettingsController's layoutGear() rules.
function ResponsiveUiRules.computeTopbarIconPlacement(
	slotIndex: number,
	topbarHeight: number,
	insetMinX: number,
	insetMaxY: number
): TopbarIconPlacement
	local slot = 0
	if type(slotIndex) == "number" and slotIndex == slotIndex and slotIndex > -math.huge and slotIndex < math.huge then
		slot = math.max(0, math.floor(slotIndex))
	end
	local height = finiteNumber(topbarHeight, 58)
	local minX = finiteNumber(insetMinX, 0)
	local maxY = finiteNumber(insetMaxY, 58)
	local size = 44
	local gap = 8
	local leftPad = 8
	local bottomPad = 2
	if height <= 96 then
		return {
			x = leftPad + slot * (size + gap),
			y = -bottomPad,
			size = size,
			anchorY = 1,
		}
	end
	local baseX = math.max(minX, 168) + leftPad
	local bottomY = if maxY >= 44 then maxY else 58
	return {
		x = baseX + slot * (size + gap),
		y = bottomY - size - bottomPad,
		size = size,
		anchorY = 0,
	}
end

-- Computes a behind-the-back 3rd-person camera pose from root position and horizontal facing vector (lookX, lookZ).
-- If (lookX, lookZ) is degenerate/non-finite, defaults to north (0, -1).
-- Default distanceBack = 14, heightUp = 6, focusUp = 2.5, lookAhead = 16.
function ResponsiveUiRules.computeBehindCameraPose(
	rootX: number,
	rootY: number,
	rootZ: number,
	lookX: number,
	lookZ: number,
	distanceBack: number?,
	heightUp: number?
): BehindCameraPose
	local x = finiteNumber(rootX, 0)
	local y = finiteNumber(rootY, 0)
	local z = finiteNumber(rootZ, 0)
	local lx = lookX
	local lz = lookZ
	local lookFinite = type(lx) == "number"
		and lx == lx
		and lx > -math.huge
		and lx < math.huge
		and type(lz) == "number"
		and lz == lz
		and lz > -math.huge
		and lz < math.huge
	local mag = if lookFinite then math.sqrt(lx * lx + lz * lz) else 0
	if not lookFinite or mag < 1e-3 then
		lx = 0
		lz = -1
		mag = 1
	end
	lx /= mag
	lz /= mag
	local back = finiteNumber(distanceBack, 14)
	local up = finiteNumber(heightUp, 6)
	local focusUp = 2.5
	local lookAhead = 16
	local focusX = x
	local focusY = y + focusUp
	local focusZ = z
	return {
		eyeX = focusX - lx * back,
		eyeY = focusY + up,
		eyeZ = focusZ - lz * back,
		targetX = focusX + lx * lookAhead,
		targetY = focusY,
		targetZ = focusZ + lz * lookAhead,
	}
end

return ResponsiveUiRules
