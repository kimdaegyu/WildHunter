--!strict
-- Style 1 color, corner, stroke, gradient, and 5-grade tokens.
-- Pure Luau SSOT: no Roblox globals. Border hex stays aligned with GradeDataSheet.

local UIThemeTokens = {}

export type RgbTuple = {
	r: number,
	g: number,
	b: number,
}

export type ButtonVariant = "Primary" | "Reward" | "Action" | "Danger" | "Neutral"
export type BarVariant = "PlayerHp" | "BossHp" | "CombatGauge" | "Stun" | "PartBreak" | "HunterExp"

export type OrbVariant = "Health" | "Greatsword" | "Hammer" | "DualBlades" | "Staff"

export type ButtonPalette = {
	top: string,
	mid: string,
	bottom: string,
	lip: string,
	text: string,
}

export type BarPalette = {
	left: string,
	right: string,
	border: string,
}

export type OrbPalette = {
	top: string,
	mid: string,
	bottom: string,
	glow: string,
}

export type PvpBadgePalette = {
	top: string,
	mid: string,
	bottom: string,
	rim: string,
	iconTint: string,
}

export type GradeStyle = {
	gradeId: number,
	code: string,
	borderHex: string,
	textHex: string,
}

export type TextGradientKey = "Gold" | "Exp" | "Friend" | "Mythic" | "Legendary" | "Epic" | "Rare" | "Primary" | "Danger"
export type TextGradientPalette = {
	top: string,
	bottom: string,
	stroke: string,
	shadow: string,
}

export type ModalThemeKey = "Gear" | "Skills" | "Beasts" | "Cages" | "Dungeon" | "Settings" | "Reward"
export type ModalThemePalette = {
	headerTop: string,
	headerBottom: string,
	accentHex: string,
	stripeHex: string,
	stripeTransparency: number,
	rimHex: string,
}

local COLORS = table.freeze({
	SurfacePanel = "#141B2D",
	SurfacePanelTop = "#1D2842",
	SurfaceCard = "#1E293B",
	SurfaceInset = "#0F172A",
	StrokeDark = "#090D16",
	StrokeRim = "#334155",
	AccentEmerald = "#22C55E",
	AccentGold = "#FFB800",
	AccentCyan = "#06B6D4",
	AccentCrimson = "#EF4444",
	AccentAmber = "#F59E0B",
	AccentOrange = "#FB923C",
	TextPrimary = "#F8FAFC",
	TextMuted = "#94A3B8",
})

local CORNERS = table.freeze({
	modal = 22,
	panel = 16,
	button = 16,
	card = 16,
	inset = 12,
	badge = 8,
})

local STROKES = table.freeze({
	outer = 3,
	rim = 2,
	text = 2,
	gradeBorder = 3.5,
})

local function buttonPalette(top: string, mid: string, bottom: string, lip: string, text: string): ButtonPalette
	return table.freeze({
		top = top,
		mid = mid,
		bottom = bottom,
		lip = lip,
		text = text,
	})
end

local BUTTONS = table.freeze({
	Primary = buttonPalette("#4ADE80", "#22C55E", "#15803D", "#14532D", "#FFFFFF"),
	Reward = buttonPalette("#FDE047", "#FFB800", "#D97706", "#78350F", "#FFFFFF"),
	Action = buttonPalette("#67E8F9", "#06B6D4", "#0E7490", "#164E63", "#FFFFFF"),
	Danger = buttonPalette("#FCA5A5", "#EF4444", "#B91C1C", "#7F1D1D", "#FFFFFF"),
	Neutral = buttonPalette("#475569", "#334155", "#1E293B", "#0F172A", "#CBD5E1"),
})

local BUTTON_LOOKUP: { [string]: ButtonPalette } = {
	Primary = BUTTONS.Primary,
	Reward = BUTTONS.Reward,
	Action = BUTTONS.Action,
	Danger = BUTTONS.Danger,
	Neutral = BUTTONS.Neutral,
}

local function barPalette(left: string, right: string, border: string): BarPalette
	return table.freeze({
		left = left,
		right = right,
		border = border,
	})
end

local BARS = table.freeze({
	PlayerHp = barPalette("#15803D", "#4ADE80", "#475569"),
	BossHp = barPalette("#B91C1C", "#F87171", "#475569"),
	CombatGauge = barPalette("#0E7490", "#67E8F9", "#06B6D4"),
	Stun = barPalette("#D97706", "#FFB800", "#334155"),
	PartBreak = barPalette("#EA580C", "#FB923C", "#334155"),
	HunterExp = barPalette("#D97706", "#FDE047", "#78350F"),
})

local BAR_LOOKUP: { [string]: BarPalette } = {
	PlayerHp = BARS.PlayerHp,
	BossHp = BARS.BossHp,
	CombatGauge = BARS.CombatGauge,
	Stun = BARS.Stun,
	PartBreak = BARS.PartBreak,
	HunterExp = BARS.HunterExp,
}

local function orbPalette(top: string, mid: string, bottom: string, glow: string): OrbPalette
	return table.freeze({
		top = top,
		mid = mid,
		bottom = bottom,
		glow = glow,
	})
end

local ORBS = table.freeze({
	Health = orbPalette("#FCA5A5", "#EF4444", "#991B1B", "#DC2626"),
	Greatsword = orbPalette("#FDBA74", "#F97316", "#B91C1C", "#EF4444"),
	Hammer = orbPalette("#FEF08A", "#F59E0B", "#B45309", "#FDE047"),
	DualBlades = orbPalette("#67E8F9", "#06B6D4", "#0E7490", "#38BDF8"),
	Staff = orbPalette("#D8B4FE", "#A855F7", "#6B21A8", "#C084FC"),
})

local ORB_LOOKUP: { [string]: OrbPalette } = {
	Health = ORBS.Health,
	Greatsword = ORBS.Greatsword,
	Hammer = ORBS.Hammer,
	DualBlades = ORBS.DualBlades,
	Staff = ORBS.Staff,
}

local WEAPON_ORB_LOOKUP: { [string]: OrbPalette } = {
	Greatsword = ORBS.Greatsword,
	Hammer = ORBS.Hammer,
	DualBlades = ORBS.DualBlades,
	Staff = ORBS.Staff,
}

local function pvpBadgePalette(top: string, mid: string, bottom: string, rim: string, iconTint: string): PvpBadgePalette
	return table.freeze({
		top = top,
		mid = mid,
		bottom = bottom,
		rim = rim,
		iconTint = iconTint,
	})
end

local PVP_BADGE = table.freeze({
	Off = pvpBadgePalette("#475569", "#334155", "#1E293B", "#64748B", "#CBD5E1"),
	On = pvpBadgePalette("#FCA5A5", "#EF4444", "#991B1B", "#F87171", "#FFFFFF"),
})

local function gradeStyle(gradeId: number, code: string, borderHex: string, textHex: string): GradeStyle
	return table.freeze({
		gradeId = gradeId,
		code = code,
		borderHex = borderHex,
		textHex = textHex,
	})
end

-- borderHex matches GradeDataSheet.ColorHex. textHex is the Section 6.2 label tint.
local COMMON_GRADE = gradeStyle(1, "Common", "#B8C0CC", "#CBD5E1")
local GRADE_STYLES: { GradeStyle } = {
	COMMON_GRADE,
	gradeStyle(2, "Rare", "#3B82F6", "#60A5FA"),
	gradeStyle(3, "Epic", "#A855F7", "#C084FC"),
	gradeStyle(4, "Legendary", "#F59E0B", "#FCD34D"),
	gradeStyle(5, "Mythic", "#EF4444", "#FCA5A5"),
}
table.freeze(GRADE_STYLES)

local FONTS = table.freeze({
	display = "FredokaOne",
	headline = "GothamBlack",
	body = "GothamBold",
})

local function textGradientPalette(top: string, bottom: string, stroke: string, shadow: string): TextGradientPalette
	return table.freeze({
		top = top,
		bottom = bottom,
		stroke = stroke,
		shadow = shadow,
	})
end

local TEXT_GRADIENTS = table.freeze({
	Gold = textGradientPalette("#FFF066", "#F59E0B", "#090D16", "#451A03"),
	Exp = textGradientPalette("#F5D0FE", "#C026D3", "#090D16", "#3B0764"),
	Friend = textGradientPalette("#86EFAC", "#16A34A", "#090D16", "#052E16"),
	Mythic = textGradientPalette("#FCA5A5", "#DC2626", "#090D16", "#450A0A"),
	Legendary = textGradientPalette("#FDE68A", "#D97706", "#090D16", "#451A03"),
	Epic = textGradientPalette("#E9D5FF", "#9333EA", "#090D16", "#2E1065"),
	Rare = textGradientPalette("#BAE6FD", "#2563EB", "#090D16", "#172554"),
	Primary = textGradientPalette("#FFFFFF", "#CBD5E1", "#090D16", "#020617"),
	Danger = textGradientPalette("#FECACA", "#EF4444", "#090D16", "#450A0A"),
})

local TEXT_GRADIENT_LOOKUP: { [string]: TextGradientPalette } = {
	Gold = TEXT_GRADIENTS.Gold,
	Exp = TEXT_GRADIENTS.Exp,
	Friend = TEXT_GRADIENTS.Friend,
	Mythic = TEXT_GRADIENTS.Mythic,
	Legendary = TEXT_GRADIENTS.Legendary,
	Epic = TEXT_GRADIENTS.Epic,
	Rare = TEXT_GRADIENTS.Rare,
	Primary = TEXT_GRADIENTS.Primary,
	Danger = TEXT_GRADIENTS.Danger,
}

local function modalThemePalette(
	headerTop: string,
	headerBottom: string,
	accentHex: string,
	stripeHex: string,
	stripeTransparency: number,
	rimHex: string
): ModalThemePalette
	return table.freeze({
		headerTop = headerTop,
		headerBottom = headerBottom,
		accentHex = accentHex,
		stripeHex = stripeHex,
		stripeTransparency = stripeTransparency,
		rimHex = rimHex,
	})
end

local MODAL_THEMES = table.freeze({
	Gear = modalThemePalette("#0EA5E9", "#0369A1", "#38BDF8", "#E0F2FE", 0.84, "#38BDF8"),
	Skills = modalThemePalette("#F59E0B", "#B45309", "#FDE047", "#FEF3C7", 0.84, "#FBBF24"),
	Beasts = modalThemePalette("#F97316", "#C2410C", "#FDBA74", "#FFEDD5", 0.84, "#FB923C"),
	Cages = modalThemePalette("#10B981", "#047857", "#6EE7B7", "#D1FAE5", 0.84, "#34D399"),
	Dungeon = modalThemePalette("#DC2626", "#7F1D1D", "#FCA5A5", "#FEE2E2", 0.84, "#EF4444"),
	Settings = modalThemePalette("#475569", "#1E293B", "#94A3B8", "#E2E8F0", 0.88, "#64748B"),
	Reward = modalThemePalette("#FACC15", "#CA8A04", "#FEF08A", "#FEF9C3", 0.82, "#FDE047"),
})

local MODAL_THEME_LOOKUP: { [string]: ModalThemePalette } = {
	Gear = MODAL_THEMES.Gear,
	Skills = MODAL_THEMES.Skills,
	Beasts = MODAL_THEMES.Beasts,
	Cages = MODAL_THEMES.Cages,
	Dungeon = MODAL_THEMES.Dungeon,
	Settings = MODAL_THEMES.Settings,
	Reward = MODAL_THEMES.Reward,
}

local MOTION = table.freeze({
	blurSize = 14,
	blurInSec = 0.18,
	blurOutSec = 0.14,
	modalOpenScale = 0.90,
	modalOpenSec = 0.22,
	modalCloseScale = 0.94,
	modalCloseSec = 0.12,
	hoverScale = 1.04,
	pressScale = 0.94,
	hoverSec = 0.08,
	pressSec = 0.06,
	sheenDurationSec = 0.55,
	sheenCooldownSec = 1.2,
	hoverSfxCooldownSec = 0.06,
})

local function isInUnitByte(value: number): boolean
	return value == value and value >= 0 and value <= 255
end

function UIThemeTokens.parseHex(hex: string): RgbTuple?
	if type(hex) ~= "string" then
		return nil
	end
	local body = hex
	if string.sub(body, 1, 1) == "#" then
		body = string.sub(body, 2)
	end
	if string.match(body, "^%x%x%x%x%x%x$") == nil then
		return nil
	end
	local r = tonumber(string.sub(body, 1, 2), 16)
	local g = tonumber(string.sub(body, 3, 4), 16)
	local b = tonumber(string.sub(body, 5, 6), 16)
	if r == nil or g == nil or b == nil then
		return nil
	end
	if not isInUnitByte(r) or not isInUnitByte(g) or not isInUnitByte(b) then
		return nil
	end
	return {
		r = r,
		g = g,
		b = b,
	}
end

local function isUsableGradeId(gradeId: number): boolean
	if type(gradeId) ~= "number" or gradeId ~= gradeId then
		return false
	end
	if gradeId <= -math.huge or gradeId >= math.huge then
		return false
	end
	if math.floor(gradeId) ~= gradeId then
		return false
	end
	return gradeId >= 1 and gradeId <= #GRADE_STYLES
end

function UIThemeTokens.getGradeStyle(gradeId: number): GradeStyle
	if isUsableGradeId(gradeId) then
		local style = GRADE_STYLES[gradeId]
		if style ~= nil then
			return style
		end
	end
	return COMMON_GRADE
end

function UIThemeTokens.getButtonPalette(variant: string): ButtonPalette
	local palette = BUTTON_LOOKUP[variant]
	if palette == nil then
		return BUTTONS.Neutral
	end
	return palette
end

function UIThemeTokens.getBarPalette(variant: string): BarPalette
	local palette = BAR_LOOKUP[variant]
	if palette == nil then
		return BARS.PlayerHp
	end
	return palette
end

function UIThemeTokens.getOrbPalette(variant: string): OrbPalette
	local palette = ORB_LOOKUP[variant]
	if palette == nil then
		return ORBS.Health
	end
	return palette
end

function UIThemeTokens.getWeaponEnergyOrbPalette(weaponType: string?): OrbPalette
	if type(weaponType) ~= "string" then
		return ORBS.Greatsword
	end
	local palette = WEAPON_ORB_LOOKUP[weaponType]
	if palette == nil then
		return ORBS.Greatsword
	end
	return palette
end

function UIThemeTokens.getPvpBadgePalette(enabled: boolean): PvpBadgePalette
	if enabled == true then
		return PVP_BADGE.On
	end
	return PVP_BADGE.Off
end

function UIThemeTokens.getTextGradient(key: string): TextGradientPalette
	if type(key) ~= "string" then
		return TEXT_GRADIENTS.Primary
	end
	local palette = TEXT_GRADIENT_LOOKUP[key]
	if palette == nil then
		return TEXT_GRADIENTS.Primary
	end
	return palette
end

function UIThemeTokens.getModalTheme(key: string): ModalThemePalette
	if type(key) ~= "string" then
		return MODAL_THEMES.Settings
	end
	local palette = MODAL_THEME_LOOKUP[key]
	if palette == nil then
		return MODAL_THEMES.Settings
	end
	return palette
end

UIThemeTokens.COLORS = COLORS
UIThemeTokens.CORNERS = CORNERS
UIThemeTokens.STROKES = STROKES
UIThemeTokens.BUTTONS = BUTTONS
UIThemeTokens.BARS = BARS
UIThemeTokens.ORBS = ORBS
UIThemeTokens.PVP_BADGE = PVP_BADGE
UIThemeTokens.GRADES = GRADE_STYLES
UIThemeTokens.FONTS = FONTS
UIThemeTokens.TEXT_GRADIENTS = TEXT_GRADIENTS
UIThemeTokens.MODAL_THEMES = MODAL_THEMES
UIThemeTokens.MOTION = MOTION

return UIThemeTokens
