--!strict
-- Per-grade look of held workout equipment in the 1F Gym.
-- Dark parts stay untouched, yellow trim parts shift color by grade, and outermost grey end-parts keep the metallic grade finish.

local CompanionGradeVisualRules = {}

export type RgbColor = { r: number, g: number, b: number }

export type PropPartRole = "Keep" | "YellowAccent" | "OuterGrey"

export type PropPartSample = {
	r: number,
	g: number,
	b: number,
	distFromPivot: number,
}

export type BeltStyle = "None" | "Powerlifting" | "Champion"

export type GearSpec = {
	gradeId: number,
	hasWristbands: boolean,
	hasBelt: boolean,
	beltStyle: BeltStyle,
	wristbandPrefabName: string,
	beltPrefabName: string,
	wristbandColor: RgbColor,
	wristbandStripeColor: RgbColor,
	beltStrapColor: RgbColor,
	beltBuckleColor: RgbColor,
	beltGemColor: RgbColor,
	hasMythicTrim: boolean,
}

export type EquipmentSkinSpec = {
	gradeId: number,
	yellowAccentColor: RgbColor,
	outerGreyColor: RgbColor,
	outerGreyMaterial: string, -- "Slate" | "Metal"
	plateScaleBonus: number, -- 1.00 .. 1.14 (higher grades look heavier)
}

export type SpeciesGearFit = {
	beltScaleMult: number, -- default 1.0 (clamp 0.65..1.45)
	beltYOffsetRatio: number, -- default 0.35 (fraction from Hips to Spine, clamp 0.0..0.85)
	wristScaleMult: number, -- diameter only
	beltForwardRatio: number, -- fraction of the unadjusted waist width
}

local MIN_GRADE = 1
local MAX_GRADE = 5
local OUTER_GREY_DIST_RATIO = 0.92
local OUTER_GREY_MIN_DIST = 0.05

local DEFAULT_BELT_SCALE = 1.0
local DEFAULT_BELT_Y_OFFSET = 0.35
local DEFAULT_WRIST_SCALE = 1.0
local MIN_GEAR_SCALE = 0.65
local MAX_GEAR_SCALE = 1.45
local MIN_BELT_Y_OFFSET = 0.0
local MAX_BELT_Y_OFFSET = 0.85

-- TASK-274 previews plus radial mesh samples at the waist and 72% along the forearm.
local SPECIES_GEAR_FIT: { [string]: SpeciesGearFit } = {
	["Tutorial/Boss"] = {
		beltScaleMult = 1.35,
		beltYOffsetRatio = 0.14,
		wristScaleMult = 1.59,
		beltForwardRatio = 0.034,
	},
	["Stage1/Boss"] = { beltScaleMult = 1.22, beltYOffsetRatio = 0.46, wristScaleMult = 1.88, beltForwardRatio = 0.012 },
	["Stage2/Boss"] = {
		beltScaleMult = 1.025,
		beltYOffsetRatio = 0.36,
		wristScaleMult = 1.63,
		beltForwardRatio = 0.034,
	},
	["Stage3/Boss"] = { beltScaleMult = 1.07, beltYOffsetRatio = 0.38, wristScaleMult = 1.83, beltForwardRatio = 0.019 },
	["Stage4/Boss"] = { beltScaleMult = 1.09, beltYOffsetRatio = 0.38, wristScaleMult = 1.89, beltForwardRatio = 0.01 },
	["Stage5/Boss"] = { beltScaleMult = 1.01, beltYOffsetRatio = 0.38, wristScaleMult = 1.73, beltForwardRatio = 0.03 },
	["Stage6/Boss"] = { beltScaleMult = 1.18, beltYOffsetRatio = 0.22, wristScaleMult = 1.94, beltForwardRatio = 0.023 },
	["Stage7/Boss"] = { beltScaleMult = 1.17, beltYOffsetRatio = 0.38, wristScaleMult = 1.73, beltForwardRatio = 0.053 },
	["Stage8/Boss"] = { beltScaleMult = 1.01, beltYOffsetRatio = 0.35, wristScaleMult = 1.57, beltForwardRatio = 0.03 },
	["Stage9/Boss"] = { beltScaleMult = 1.23, beltYOffsetRatio = 0.4, wristScaleMult = 1.78, beltForwardRatio = 0.06 },
	["Stage10/Boss"] = {
		beltScaleMult = 1.16,
		beltYOffsetRatio = 0.39,
		wristScaleMult = 1.77,
		beltForwardRatio = 0.065,
	},
	["Stage11/Boss"] = {
		beltScaleMult = 1.18,
		beltYOffsetRatio = 0.37,
		wristScaleMult = 2.06,
		beltForwardRatio = 0.026,
	},
	["Stage12/Boss"] = {
		beltScaleMult = 1.02,
		beltYOffsetRatio = 0.38,
		wristScaleMult = 1.62,
		beltForwardRatio = 0.045,
	},
	["Stage13/Boss"] = {
		beltScaleMult = 1.07,
		beltYOffsetRatio = 0.39,
		wristScaleMult = 1.97,
		beltForwardRatio = 0.025,
	},
	["Stage14/Boss"] = {
		beltScaleMult = 1.19,
		beltYOffsetRatio = 0.21,
		wristScaleMult = 2.24,
		beltForwardRatio = 0.031,
	},
	["Stage15/Boss"] = {
		beltScaleMult = 1.19,
		beltYOffsetRatio = 0.35,
		wristScaleMult = 1.79,
		beltForwardRatio = 0.052,
	},
}

local function rgb(r: number, g: number, b: number): RgbColor
	return { r = r, g = g, b = b }
end

-- GradeDataSheet ColorHex palette.
local COMMON = rgb(184, 192, 204) -- #B8C0CC
local RARE = rgb(59, 130, 246) -- #3B82F6
local EPIC = rgb(168, 85, 247) -- #A855F7
local LEGENDARY = rgb(245, 158, 11) -- #F59E0B
local MYTHIC = rgb(239, 68, 68) -- #EF4444

local EQUIPMENT: { EquipmentSkinSpec } = {
	{
		gradeId = 1,
		yellowAccentColor = COMMON,
		outerGreyColor = rgb(74, 80, 92),
		outerGreyMaterial = "Slate",
		plateScaleBonus = 1.00,
	},
	{
		gradeId = 2,
		yellowAccentColor = RARE,
		outerGreyColor = RARE,
		outerGreyMaterial = "Metal",
		plateScaleBonus = 1.03,
	},
	{
		gradeId = 3,
		yellowAccentColor = EPIC,
		outerGreyColor = EPIC,
		outerGreyMaterial = "Metal",
		plateScaleBonus = 1.06,
	},
	{
		gradeId = 4,
		yellowAccentColor = LEGENDARY,
		outerGreyColor = LEGENDARY,
		outerGreyMaterial = "Metal",
		plateScaleBonus = 1.10,
	},
	{
		gradeId = 5,
		yellowAccentColor = MYTHIC,
		outerGreyColor = rgb(32, 26, 36),
		outerGreyMaterial = "Metal",
		plateScaleBonus = 1.14,
	},
}

local CHAMPION_GOLD = rgb(235, 190, 75)
local OBSIDIAN_LEATHER = rgb(30, 26, 36)
local DARK_LEATHER = rgb(44, 34, 42)
local SILVER_STEEL = rgb(206, 214, 224)
local ICE_WHITE = rgb(232, 242, 255)

local GEAR: { GearSpec } = {
	{
		gradeId = 1,
		hasWristbands = false,
		hasBelt = false,
		beltStyle = "None",
		wristbandPrefabName = "",
		beltPrefabName = "",
		wristbandColor = COMMON,
		wristbandStripeColor = ICE_WHITE,
		beltStrapColor = DARK_LEATHER,
		beltBuckleColor = SILVER_STEEL,
		beltGemColor = COMMON,
		hasMythicTrim = false,
	},
	{
		gradeId = 2,
		hasWristbands = true,
		hasBelt = false,
		beltStyle = "None",
		wristbandPrefabName = "Wristband",
		beltPrefabName = "",
		wristbandColor = RARE,
		wristbandStripeColor = ICE_WHITE,
		beltStrapColor = DARK_LEATHER,
		beltBuckleColor = SILVER_STEEL,
		beltGemColor = RARE,
		hasMythicTrim = false,
	},
	{
		gradeId = 3,
		hasWristbands = true,
		hasBelt = true,
		beltStyle = "Powerlifting",
		wristbandPrefabName = "Wristband",
		beltPrefabName = "PowerliftingBelt",
		wristbandColor = EPIC,
		wristbandStripeColor = SILVER_STEEL,
		beltStrapColor = rgb(126, 58, 206),
		beltBuckleColor = SILVER_STEEL,
		beltGemColor = rgb(216, 168, 255),
		hasMythicTrim = false,
	},
	{
		gradeId = 4,
		hasWristbands = true,
		hasBelt = true,
		beltStyle = "Champion",
		wristbandPrefabName = "Wristband",
		beltPrefabName = "ChampionBelt",
		wristbandColor = LEGENDARY,
		wristbandStripeColor = OBSIDIAN_LEATHER,
		beltStrapColor = DARK_LEATHER,
		beltBuckleColor = CHAMPION_GOLD,
		beltGemColor = LEGENDARY,
		hasMythicTrim = false,
	},
	{
		gradeId = 5,
		hasWristbands = true,
		hasBelt = true,
		beltStyle = "Champion",
		wristbandPrefabName = "Wristband",
		beltPrefabName = "ChampionBelt",
		wristbandColor = MYTHIC,
		wristbandStripeColor = CHAMPION_GOLD,
		beltStrapColor = OBSIDIAN_LEATHER,
		beltBuckleColor = CHAMPION_GOLD,
		beltGemColor = MYTHIC,
		hasMythicTrim = true,
	},
}

local GOLD_POPUP_OUTLINES: { RgbColor } = {
	rgb(68, 76, 92), -- 1 Common: cool dark slate
	rgb(37, 99, 235), -- 2 Rare: royal blue (#2563EB)
	rgb(147, 51, 234), -- 3 Epic: vivid purple (#9333EA)
	rgb(234, 88, 12), -- 4 Legendary: deep amber-orange (#EA580C, crisp contrast against gold fill)
	rgb(220, 38, 38), -- 5 Mythic: crimson red (#DC2626)
}

local function isFinite(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) ~= math.huge
end

local function copyColor(color: RgbColor): RgbColor
	return { r = color.r, g = color.g, b = color.b }
end

-- Finite numbers clamp into 1..5; anything else falls back to Common.
function CompanionGradeVisualRules.sanitizeGradeId(gradeId: any): number
	if not isFinite(gradeId) then
		return MIN_GRADE
	end
	return math.clamp(math.floor(gradeId), MIN_GRADE, MAX_GRADE)
end

function CompanionGradeVisualRules.getEquipmentSkin(gradeId: any): EquipmentSkinSpec
	local spec = table.clone(EQUIPMENT[CompanionGradeVisualRules.sanitizeGradeId(gradeId)])
	spec.yellowAccentColor = copyColor(spec.yellowAccentColor)
	spec.outerGreyColor = copyColor(spec.outerGreyColor)
	return spec
end

function CompanionGradeVisualRules.getGoldPopupOutlineColor(gradeId: any): RgbColor
	return copyColor(GOLD_POPUP_OUTLINES[CompanionGradeVisualRules.sanitizeGradeId(gradeId)])
end

function CompanionGradeVisualRules.getGearSpec(gradeId: any): GearSpec
	local spec = table.clone(GEAR[CompanionGradeVisualRules.sanitizeGradeId(gradeId)])
	spec.wristbandColor = copyColor(spec.wristbandColor)
	spec.wristbandStripeColor = copyColor(spec.wristbandStripeColor)
	spec.beltStrapColor = copyColor(spec.beltStrapColor)
	spec.beltBuckleColor = copyColor(spec.beltBuckleColor)
	spec.beltGemColor = copyColor(spec.beltGemColor)
	return spec
end

local function clampFinite(value: any, fallback: number, minValue: number, maxValue: number): number
	if not isFinite(value) then
		return fallback
	end
	return math.clamp(value, minValue, maxValue)
end

local function normalizePrefabName(prefabName: string?): string
	if type(prefabName) ~= "string" then
		return ""
	end
	local trimmed = (string.gsub(prefabName, "^%s*(.-)%s*$", "%1"))
	return (string.gsub(trimmed, "_", "/"))
end

-- Per-species waist/wrist fit. Unknown, nil, or empty names return the clamped defaults.
function CompanionGradeVisualRules.getSpeciesGearFit(prefabName: string?): SpeciesGearFit
	local key = normalizePrefabName(prefabName)
	local raw = SPECIES_GEAR_FIT[key]
	local beltScale = if raw ~= nil then raw.beltScaleMult else DEFAULT_BELT_SCALE
	local beltY = if raw ~= nil then raw.beltYOffsetRatio else DEFAULT_BELT_Y_OFFSET
	local wristScale = if raw ~= nil then raw.wristScaleMult else DEFAULT_WRIST_SCALE
	return {
		beltScaleMult = clampFinite(beltScale, DEFAULT_BELT_SCALE, MIN_GEAR_SCALE, MAX_GEAR_SCALE),
		beltYOffsetRatio = clampFinite(beltY, DEFAULT_BELT_Y_OFFSET, MIN_BELT_Y_OFFSET, MAX_BELT_Y_OFFSET),
		wristScaleMult = clampFinite(wristScale, DEFAULT_WRIST_SCALE, MIN_GEAR_SCALE, 2.5),
		beltForwardRatio = if raw then raw.beltForwardRatio else 0,
	}
end

-- Computes proportional wristband (length, diameter) from the scaled ForeArm -> Hand bone distance.
function CompanionGradeVisualRules.computeWristbandSize(forearmLength: number, diameterMult: number?): (number, number)
	local safeLen = if isFinite(forearmLength) and forearmLength > 0 then forearmLength else 2.0
	local base = safeLen * 0.46
	return base * 0.72, base * clampFinite(diameterMult or 1, 1, MIN_GEAR_SCALE, 2.5)
end

-- Keep dimensional limits relative to the rig, including during hatch scale tweens.
function CompanionGradeVisualRules.computeBeltSize(
	hipToSpine: number,
	bodyWidth: number,
	bodyDepth: number
): (number, number, number)
	local safeHip = if isFinite(hipToSpine) and hipToSpine > 0 then hipToSpine else 1.0
	local safeW = if isFinite(bodyWidth) and bodyWidth > 0 then bodyWidth else safeHip * 6.0
	local safeD = if isFinite(bodyDepth) and bodyDepth > 0 then bodyDepth else safeHip * 3.5
	local waistWidth = math.clamp(safeW * 0.34, safeHip * 2.2, safeHip * 4.6)
	local waistDepth = math.clamp(safeD * 0.48, safeHip * 1.8, waistWidth * 0.92)
	return waistWidth, safeHip * 0.95, waistDepth
end

-- Matches warm yellow/amber trim parts (e.g. Dumbbell TrimBand (220,150,20), Barbell Disc4 / Kettlebell Socket & RuneFrame (246,165,45)).
function CompanionGradeVisualRules.isYellowPartColor(r: number, g: number, b: number): boolean
	if not (isFinite(r) and isFinite(g) and isFinite(b)) then
		return false
	end
	return r >= 180 and g >= 110 and b <= 90 and (r - b) >= 100
end

-- Matches dark iron/charcoal body & plate parts that must stay untouched (max channel <= 120).
function CompanionGradeVisualRules.isDarkPartColor(r: number, g: number, b: number): boolean
	if not (isFinite(r) and isFinite(g) and isFinite(b)) then
		return false
	end
	return math.max(r, g, b) <= 120
end

-- Matches light metallic grey parts (e.g. Dumbbell (200,205,210), Barbell/Kettlebell (177,193,210)).
function CompanionGradeVisualRules.isLightGreyPartColor(r: number, g: number, b: number): boolean
	if not (isFinite(r) and isFinite(g) and isFinite(b)) then
		return false
	end
	local lo = math.min(r, g, b)
	local hi = math.max(r, g, b)
	return lo >= 140 and (hi - lo) <= 45
end

-- Classifies each part of a cloned workout prop into:
--   "YellowAccent" -> recolor only (preserve material)
--   "OuterGrey"    -> outermost light-grey parts keep the improved metallic grade finish
--   "Keep"         -> dark parts, inner handles/collars, and other colors stay untouched
function CompanionGradeVisualRules.classifyPropParts(parts: { PropPartSample }): { PropPartRole }
	local roles: { PropPartRole } = table.create(#parts, "Keep")
	local greyIndices: { number } = {}
	local greyDists: { number } = {}
	local maxGreyDist = 0

	for i, sample in parts do
		if type(sample) ~= "table" then
			continue
		end
		if CompanionGradeVisualRules.isYellowPartColor(sample.r, sample.g, sample.b) then
			roles[i] = "YellowAccent"
		elseif
			not CompanionGradeVisualRules.isDarkPartColor(sample.r, sample.g, sample.b)
			and CompanionGradeVisualRules.isLightGreyPartColor(sample.r, sample.g, sample.b)
		then
			local dist = if isFinite(sample.distFromPivot) and sample.distFromPivot > 0 then sample.distFromPivot else 0
			table.insert(greyIndices, i)
			table.insert(greyDists, dist)
			if dist > maxGreyDist then
				maxGreyDist = dist
			end
		end
	end

	if maxGreyDist > OUTER_GREY_MIN_DIST then
		local threshold = maxGreyDist * OUTER_GREY_DIST_RATIO
		for j, partIndex in greyIndices do
			if greyDists[j] >= threshold then
				roles[partIndex] = "OuterGrey"
			end
		end
	end

	return roles
end

return CompanionGradeVisualRules
