--!strict
-- Central registry of uploaded 9-Slice UI skins (assets/ui/skins/*.png -> Roblox rbxassetid).
-- Every entry carries the exact SliceCenter and the recommended SliceScale at the 1920x1080 design canvas.
-- Setting an asset id to 0 disables that skin: UITheme falls back to a flat Frame look (offline / unuploaded).

export type SkinKey =
	"PanelModal"
	| "PanelCard"
	| "PanelInset"
	| "BtnPrimary"
	| "BtnAction"
	| "BtnReward"
	| "BtnDanger"
	| "BtnNeutral"
	| "SlotEmpty"
	| "SlotGrade1"
	| "SlotGrade2"
	| "SlotGrade3"
	| "SlotGrade4"
	| "SlotGrade5"
	| "SlotSelected"

export type SkinInfo = {
	key: SkinKey,
	assetId: number,
	image: string,
	sliceCenter: Rect,
	sliceScale: number,
	sourceWidth: number,
	sourceHeight: number,
}

local function skin(
	key: SkinKey,
	assetId: number,
	sourceWidth: number,
	sourceHeight: number,
	sliceCenter: Rect,
	sliceScale: number
): SkinInfo
	return table.freeze({
		key = key,
		assetId = assetId,
		image = if assetId > 0 then "rbxassetid://" .. tostring(assetId) else "",
		sliceCenter = sliceCenter,
		sliceScale = sliceScale,
		sourceWidth = sourceWidth,
		sourceHeight = sourceHeight,
	})
end

local PANEL_SCALE = 1.0
local BUTTON_SCALE = 0.65
local SLOT_SCALE = 0.85

local SKINS: { [string]: SkinInfo } = {
	PanelModal = skin("PanelModal", 99029432345437, 128, 128, Rect.new(32, 32, 96, 96), PANEL_SCALE),
	PanelCard = skin("PanelCard", 106025311236359, 128, 128, Rect.new(28, 28, 100, 100), PANEL_SCALE),
	PanelInset = skin("PanelInset", 108483467512238, 128, 128, Rect.new(24, 24, 104, 104), PANEL_SCALE),
	BtnPrimary = skin("BtnPrimary", 84596358442488, 128, 96, Rect.new(28, 24, 100, 62), BUTTON_SCALE),
	BtnAction = skin("BtnAction", 140035350133946, 128, 96, Rect.new(28, 24, 100, 62), BUTTON_SCALE),
	BtnReward = skin("BtnReward", 131360187204072, 128, 96, Rect.new(28, 24, 100, 62), BUTTON_SCALE),
	BtnDanger = skin("BtnDanger", 98824294366815, 128, 96, Rect.new(28, 24, 100, 62), BUTTON_SCALE),
	BtnNeutral = skin("BtnNeutral", 93234118309155, 128, 96, Rect.new(28, 24, 100, 62), BUTTON_SCALE),
	SlotEmpty = skin("SlotEmpty", 117083552400202, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	SlotGrade1 = skin("SlotGrade1", 86207974527047, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	SlotGrade2 = skin("SlotGrade2", 98900161071358, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	SlotGrade3 = skin("SlotGrade3", 140290263516735, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	SlotGrade4 = skin("SlotGrade4", 120700081472074, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	SlotGrade5 = skin("SlotGrade5", 95142691522081, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	SlotSelected = skin("SlotSelected", 76222898507205, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
}
table.freeze(SKINS)

local BUTTON_SKIN_BY_VARIANT: { [string]: SkinKey } = {
	Primary = "BtnPrimary",
	Action = "BtnAction",
	Reward = "BtnReward",
	Danger = "BtnDanger",
	Neutral = "BtnNeutral",
}
table.freeze(BUTTON_SKIN_BY_VARIANT)

local GRADE_SKIN_KEYS: { SkinKey } = { "SlotGrade1", "SlotGrade2", "SlotGrade3", "SlotGrade4", "SlotGrade5" }
table.freeze(GRADE_SKIN_KEYS)

local UiSkinAssets = {
	Skins = SKINS,
}

-- Returns nil for unknown keys or skins whose asset id is not uploaded yet.
function UiSkinAssets.get(key: string): SkinInfo?
	local info = SKINS[key]
	if info == nil or info.image == "" then
		return nil
	end
	return info
end

function UiSkinAssets.buttonSkinKey(variant: string): SkinKey
	local key = BUTTON_SKIN_BY_VARIANT[variant]
	if key == nil then
		return "BtnNeutral"
	end
	return key
end

-- Grade ids outside 1..5 fall back to Grade 1.
function UiSkinAssets.gradeSkinKey(gradeId: number?): SkinKey
	if gradeId == nil or gradeId ~= gradeId or gradeId < 1 or gradeId > #GRADE_SKIN_KEYS then
		return "SlotGrade1"
	end
	local key = GRADE_SKIN_KEYS[math.floor(gradeId)]
	if key == nil then
		return "SlotGrade1"
	end
	return key
end

function UiSkinAssets.getAssetIds(): { number }
	local ids: { number } = {}
	for _, info in SKINS do
		if info.assetId > 0 then
			table.insert(ids, info.assetId)
		end
	end
	table.sort(ids)
	return ids
end

return UiSkinAssets
