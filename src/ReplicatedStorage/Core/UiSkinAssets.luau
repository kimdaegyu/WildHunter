--!strict
-- Central registry for 9-slice skins and tintable overlays in assets/ui.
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
	| "HeaderStripe"
	| "ModalPattern"
	| "RadialAura"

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
	PanelModal = skin("PanelModal", 102963811667331, 128, 128, Rect.new(32, 32, 96, 96), PANEL_SCALE),
	PanelCard = skin("PanelCard", 107776513196575, 128, 128, Rect.new(28, 28, 100, 100), PANEL_SCALE),
	PanelInset = skin("PanelInset", 130189536276127, 128, 128, Rect.new(24, 24, 104, 104), PANEL_SCALE),
	BtnPrimary = skin("BtnPrimary", 114792870054163, 128, 96, Rect.new(28, 24, 100, 62), BUTTON_SCALE),
	BtnAction = skin("BtnAction", 110800952425687, 128, 96, Rect.new(28, 24, 100, 62), BUTTON_SCALE),
	BtnReward = skin("BtnReward", 75151916277311, 128, 96, Rect.new(28, 24, 100, 62), BUTTON_SCALE),
	BtnDanger = skin("BtnDanger", 107807121706931, 128, 96, Rect.new(28, 24, 100, 62), BUTTON_SCALE),
	BtnNeutral = skin("BtnNeutral", 92930800928122, 128, 96, Rect.new(28, 24, 100, 62), BUTTON_SCALE),
	SlotEmpty = skin("SlotEmpty", 78164588905894, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	SlotGrade1 = skin("SlotGrade1", 121717115296753, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	SlotGrade2 = skin("SlotGrade2", 92407543749575, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	SlotGrade3 = skin("SlotGrade3", 77881400933477, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	SlotGrade4 = skin("SlotGrade4", 84268762975857, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	SlotGrade5 = skin("SlotGrade5", 137297347032803, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	SlotSelected = skin("SlotSelected", 106121971854630, 128, 128, Rect.new(24, 24, 104, 104), SLOT_SCALE),
	-- Overlays use the full texture. Tile the first two and stretch the aura.
	HeaderStripe = skin("HeaderStripe", 125136716540018, 128, 128, Rect.new(0, 0, 128, 128), 1),
	ModalPattern = skin("ModalPattern", 125806926968973, 128, 128, Rect.new(0, 0, 128, 128), 1),
	RadialAura = skin("RadialAura", 85354552866862, 256, 256, Rect.new(0, 0, 256, 256), 1),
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
