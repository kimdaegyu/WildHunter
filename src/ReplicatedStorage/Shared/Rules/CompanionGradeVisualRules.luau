--!strict
-- Per-grade look of tamed companions in the 1F Gym: held workout gear, pumping aura and overhead border.

local CompanionGradeVisualRules = {}

export type RgbColor = { r: number, g: number, b: number }

export type EquipmentSkinSpec = {
	gradeId: number,
	handleColor: RgbColor,
	plateColor: RgbColor,
	accentColor: RgbColor,
	handleMaterial: string, -- "Metal" | "Slate"
	plateMaterial: string, -- "Slate" | "Metal" | "Foil"
	accentMaterial: string, -- "Metal" | "Neon"
	hasAccentGlow: boolean,
	plateScaleBonus: number, -- 1.00 .. 1.14 (higher grades look heavier)
}

export type PumpingAuraSpec = {
	gradeId: number,
	enabled: boolean,
	steamRate: number,
	sparkRate: number,
	primaryColor: RgbColor,
	accentColor: RgbColor,
	lightEmission: number,
	sizeScale: number,
}

export type OverheadBorderSpec = {
	gradeId: number,
	strokeColor: RgbColor,
	strokeThickness: number,
	bgColor: RgbColor,
	bgTransparency: number,
	cornerRadiusScale: number,
}

local MIN_GRADE = 1
local MAX_GRADE = 5
local REDUCED_RATE_SCALE = 0.35
local REDUCED_SPARK_MIN_GRADE = 4
local PILL_CORNER_SCALE = 0.5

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
		handleColor = rgb(92, 98, 110),
		plateColor = rgb(74, 80, 92),
		accentColor = rgb(120, 126, 138),
		handleMaterial = "Slate",
		plateMaterial = "Slate",
		accentMaterial = "Metal",
		hasAccentGlow = false,
		plateScaleBonus = 1.00,
	},
	{
		gradeId = 2,
		handleColor = rgb(185, 200, 220),
		plateColor = RARE,
		accentColor = rgb(147, 197, 253),
		handleMaterial = "Metal",
		plateMaterial = "Metal",
		accentMaterial = "Metal",
		hasAccentGlow = false,
		plateScaleBonus = 1.03,
	},
	{
		gradeId = 3,
		handleColor = rgb(58, 64, 78),
		plateColor = EPIC,
		accentColor = rgb(216, 160, 255),
		handleMaterial = "Metal",
		plateMaterial = "Metal",
		accentMaterial = "Neon",
		hasAccentGlow = true,
		plateScaleBonus = 1.06,
	},
	{
		gradeId = 4,
		handleColor = rgb(235, 190, 75),
		plateColor = LEGENDARY,
		accentColor = rgb(255, 214, 102),
		handleMaterial = "Metal",
		plateMaterial = "Metal",
		accentMaterial = "Neon",
		hasAccentGlow = true,
		plateScaleBonus = 1.10,
	},
	{
		gradeId = 5,
		handleColor = rgb(240, 195, 80),
		plateColor = rgb(32, 26, 36),
		accentColor = MYTHIC,
		handleMaterial = "Metal",
		plateMaterial = "Metal",
		accentMaterial = "Neon",
		hasAccentGlow = true,
		plateScaleBonus = 1.14,
	},
}

local AURAS: { PumpingAuraSpec } = {
	{
		gradeId = 1,
		enabled = false,
		steamRate = 0,
		sparkRate = 0,
		primaryColor = COMMON,
		accentColor = COMMON,
		lightEmission = 0,
		sizeScale = 1.0,
	},
	{
		gradeId = 2,
		enabled = true,
		steamRate = 3,
		sparkRate = 0,
		primaryColor = rgb(147, 197, 253),
		accentColor = RARE,
		lightEmission = 0.2,
		sizeScale = 0.9,
	},
	{
		gradeId = 3,
		enabled = true,
		steamRate = 6,
		sparkRate = 2,
		primaryColor = EPIC,
		accentColor = rgb(216, 180, 254),
		lightEmission = 0.35,
		sizeScale = 1.0,
	},
	{
		gradeId = 4,
		enabled = true,
		steamRate = 9,
		sparkRate = 5,
		primaryColor = LEGENDARY,
		accentColor = rgb(255, 224, 130),
		lightEmission = 0.5,
		sizeScale = 1.1,
	},
	{
		gradeId = 5,
		enabled = true,
		steamRate = 13,
		sparkRate = 8,
		primaryColor = MYTHIC,
		accentColor = rgb(240, 195, 80),
		lightEmission = 0.65,
		sizeScale = 1.25,
	},
}

local BORDERS: { OverheadBorderSpec } = {
	{
		gradeId = 1,
		strokeColor = COMMON,
		strokeThickness = 2.0,
		bgColor = rgb(20, 24, 32),
		bgTransparency = 0.42,
		cornerRadiusScale = PILL_CORNER_SCALE,
	},
	{
		gradeId = 2,
		strokeColor = RARE,
		strokeThickness = 2.5,
		bgColor = rgb(14, 24, 46),
		bgTransparency = 0.36,
		cornerRadiusScale = PILL_CORNER_SCALE,
	},
	{
		gradeId = 3,
		strokeColor = EPIC,
		strokeThickness = 3.0,
		bgColor = rgb(30, 16, 48),
		bgTransparency = 0.32,
		cornerRadiusScale = PILL_CORNER_SCALE,
	},
	{
		gradeId = 4,
		strokeColor = LEGENDARY,
		strokeThickness = 3.5,
		bgColor = rgb(40, 26, 10),
		bgTransparency = 0.28,
		cornerRadiusScale = PILL_CORNER_SCALE,
	},
	{
		gradeId = 5,
		strokeColor = MYTHIC,
		strokeThickness = 4.0,
		bgColor = rgb(52, 12, 18),
		bgTransparency = 0.24,
		cornerRadiusScale = PILL_CORNER_SCALE,
	},
}

local function copyColor(color: RgbColor): RgbColor
	return { r = color.r, g = color.g, b = color.b }
end

-- Finite numbers clamp into 1..5; anything else falls back to Common.
function CompanionGradeVisualRules.sanitizeGradeId(gradeId: any): number
	if type(gradeId) ~= "number" or gradeId ~= gradeId or math.abs(gradeId) == math.huge then
		return MIN_GRADE
	end
	return math.clamp(math.floor(gradeId), MIN_GRADE, MAX_GRADE)
end

function CompanionGradeVisualRules.getEquipmentSkin(gradeId: any): EquipmentSkinSpec
	local spec = table.clone(EQUIPMENT[CompanionGradeVisualRules.sanitizeGradeId(gradeId)])
	spec.handleColor = copyColor(spec.handleColor)
	spec.plateColor = copyColor(spec.plateColor)
	spec.accentColor = copyColor(spec.accentColor)
	return spec
end

function CompanionGradeVisualRules.getPumpingAura(gradeId: any, reducedVfx: boolean?): PumpingAuraSpec
	local spec = table.clone(AURAS[CompanionGradeVisualRules.sanitizeGradeId(gradeId)])
	spec.primaryColor = copyColor(spec.primaryColor)
	spec.accentColor = copyColor(spec.accentColor)
	if reducedVfx == true then
		if spec.steamRate > 0 then
			spec.steamRate = math.max(1, math.floor(spec.steamRate * REDUCED_RATE_SCALE + 0.5))
		end
		if spec.gradeId < REDUCED_SPARK_MIN_GRADE then
			spec.sparkRate = 0
		else
			spec.sparkRate = math.max(1, math.floor(spec.sparkRate * REDUCED_RATE_SCALE))
		end
	end
	return spec
end

function CompanionGradeVisualRules.getOverheadBorder(gradeId: any): OverheadBorderSpec
	local spec = table.clone(BORDERS[CompanionGradeVisualRules.sanitizeGradeId(gradeId)])
	spec.strokeColor = copyColor(spec.strokeColor)
	spec.bgColor = copyColor(spec.bgColor)
	return spec
end

return CompanionGradeVisualRules
