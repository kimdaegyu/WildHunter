--!strict
-- Pure Hunter Level-Up presentation planner and rapid banner coalescer.
-- Non-blocking toast design: never shows a Confirm-gated modal that interrupts combat flow.
-- 100% pure Luau (zero Roblox engine globals).

local LevelUpFeedbackRules = {}

LevelUpFeedbackRules.BANNER_DURATION_SEC = 2.4
LevelUpFeedbackRules.MILESTONE_BANNER_DURATION_SEC = 4.2

export type LevelUpEventPayload = {
	oldLevel: number,
	newLevel: number,
	skillPointsGained: number,
	milestones: { number },
	newlyUnlockedSlot: string?,
	inBossCombat: boolean,
	baseHpDelta: number?,
	baseDamageDelta: number?,
}

export type PopupHighlight = {
	kind: string,
	value: string | number,
}

export type FeedbackAction = {
	bannerTitleKey: string,
	oldLevel: number,
	newLevel: number,
	baseHpDelta: number,
	baseDamageDelta: number,
	skillPointsGained: number,
	soundCue: "LevelUp" | "LevelUpMilestone",
	bannerDurationSec: number,
	requiresConfirm: boolean,
	showMilestonePopupNow: boolean,
	deferMilestonePopup: boolean,
	popupHighlights: { PopupHighlight },
}

export type CoalescedBanner = {
	extendUntilSec: number,
	displayLevel: number,
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function wholeLevel(value: any, fallback: number): number
	if not isFinite(value) then
		return fallback
	end
	return math.clamp(math.floor(value), 1, 99)
end

local function nonNegInt(value: any): number
	if not isFinite(value) or value <= 0 then
		return 0
	end
	return math.floor(value)
end

local function nonNegNumber(value: any): number
	if not isFinite(value) or value <= 0 then
		return 0
	end
	return value
end

local function cleanSlot(value: any): string?
	if type(value) ~= "string" then
		return nil
	end
	local trimmed = string.match(value, "^%s*(.-)%s*$")
	if trimmed == nil or trimmed == "" then
		return nil
	end
	return trimmed
end

local function cloneHighlights(list: { PopupHighlight }): { PopupHighlight }
	local copy: { PopupHighlight } = {}
	for _, entry in ipairs(list) do
		table.insert(copy, {
			kind = entry.kind,
			value = entry.value,
		})
	end
	return copy
end

local function buildHighlights(milestones: { number }, newlyUnlockedSlot: string?): { PopupHighlight }
	local highlights: { PopupHighlight } = {}
	local seenMilestones: { [number]: boolean } = {}
	if type(milestones) == "table" then
		for _, raw in ipairs(milestones) do
			if isFinite(raw) then
				local lv = math.floor(raw)
				if not seenMilestones[lv] then
					seenMilestones[lv] = true
					if lv == 5 then
						table.insert(highlights, { kind = "SkillUnlock", value = 1 })
					elseif lv == 10 then
						table.insert(highlights, { kind = "SkillUnlock", value = 2 })
					elseif lv == 99 then
						table.insert(highlights, { kind = "MaxLevel", value = 99 })
					elseif lv == 15 or lv == 30 or lv == 35 or lv == 50 or lv == 75 then
						table.insert(highlights, { kind = "HubUnlock", value = lv })
					end
				end
			end
		end
	end
	if newlyUnlockedSlot ~= nil then
		table.insert(highlights, { kind = "SlotUnlock", value = newlyUnlockedSlot })
	end
	return highlights
end

function LevelUpFeedbackRules.planFeedback(payload: LevelUpEventPayload): FeedbackAction
	local oldLevel = wholeLevel(payload.oldLevel, 1)
	local newLevel = math.max(oldLevel, wholeLevel(payload.newLevel, oldLevel))
	local spGained = nonNegInt(payload.skillPointsGained)
	local hpDelta = nonNegNumber(payload.baseHpDelta)
	local dmgDelta = nonNegNumber(payload.baseDamageDelta)
	local slot = cleanSlot(payload.newlyUnlockedSlot)
	local milestones = if type(payload.milestones) == "table" then payload.milestones else {}
	local highlights = buildHighlights(milestones, slot)
	local hasMilestone = #highlights > 0

	if not hasMilestone then
		return {
			bannerTitleKey = "LevelUp.Banner.Title",
			oldLevel = oldLevel,
			newLevel = newLevel,
			baseHpDelta = hpDelta,
			baseDamageDelta = dmgDelta,
			skillPointsGained = spGained,
			soundCue = "LevelUp",
			bannerDurationSec = LevelUpFeedbackRules.BANNER_DURATION_SEC,
			requiresConfirm = false,
			showMilestonePopupNow = false,
			deferMilestonePopup = false,
			popupHighlights = {},
		}
	end

	return {
		bannerTitleKey = "LevelUp.Milestone.Title",
		oldLevel = oldLevel,
		newLevel = newLevel,
		baseHpDelta = hpDelta,
		baseDamageDelta = dmgDelta,
		skillPointsGained = spGained,
		soundCue = "LevelUpMilestone",
		bannerDurationSec = LevelUpFeedbackRules.MILESTONE_BANNER_DURATION_SEC,
		requiresConfirm = false,
		showMilestonePopupNow = false,
		deferMilestonePopup = false,
		popupHighlights = highlights,
	}
end

function LevelUpFeedbackRules.mergePendingMilestone(existing: FeedbackAction?, incoming: FeedbackAction): FeedbackAction
	if existing == nil then
		return {
			bannerTitleKey = incoming.bannerTitleKey,
			oldLevel = incoming.oldLevel,
			newLevel = incoming.newLevel,
			baseHpDelta = incoming.baseHpDelta,
			baseDamageDelta = incoming.baseDamageDelta,
			skillPointsGained = incoming.skillPointsGained,
			soundCue = incoming.soundCue,
			bannerDurationSec = incoming.bannerDurationSec,
			requiresConfirm = false,
			showMilestonePopupNow = false,
			deferMilestonePopup = false,
			popupHighlights = cloneHighlights(incoming.popupHighlights),
		}
	end

	local mergedHighlights: { PopupHighlight } = {}
	local seenKeys: { [string]: boolean } = {}
	local function absorb(list: { PopupHighlight })
		for _, item in ipairs(list) do
			local key = item.kind .. ":" .. tostring(item.value)
			if not seenKeys[key] then
				seenKeys[key] = true
				table.insert(mergedHighlights, {
					kind = item.kind,
					value = item.value,
				})
			end
		end
	end

	absorb(existing.popupHighlights)
	absorb(incoming.popupHighlights)
	local hasMilestone = #mergedHighlights > 0

	return {
		bannerTitleKey = if hasMilestone then "LevelUp.Milestone.Title" else "LevelUp.Banner.Title",
		oldLevel = math.min(existing.oldLevel, incoming.oldLevel),
		newLevel = math.max(existing.newLevel, incoming.newLevel),
		baseHpDelta = existing.baseHpDelta + incoming.baseHpDelta,
		baseDamageDelta = existing.baseDamageDelta + incoming.baseDamageDelta,
		skillPointsGained = existing.skillPointsGained + incoming.skillPointsGained,
		soundCue = if hasMilestone then "LevelUpMilestone" else "LevelUp",
		bannerDurationSec = if hasMilestone
			then LevelUpFeedbackRules.MILESTONE_BANNER_DURATION_SEC
			else LevelUpFeedbackRules.BANNER_DURATION_SEC,
		requiresConfirm = false,
		showMilestonePopupNow = false,
		deferMilestonePopup = false,
		popupHighlights = mergedHighlights,
	}
end

function LevelUpFeedbackRules.coalesceRapidBanner(
	activeUntilSec: number,
	nowSec: number,
	newLevel: number,
	durationSec: number?
): CoalescedBanner
	local now = if isFinite(nowSec) and nowSec >= 0 then nowSec else 0
	local activeUntil = if isFinite(activeUntilSec) and activeUntilSec >= 0 then activeUntilSec else 0
	local dur = if isFinite(durationSec) and (durationSec :: number) > 0
		then durationSec :: number
		else LevelUpFeedbackRules.BANNER_DURATION_SEC
	local targetUntil = now + dur
	return {
		extendUntilSec = math.max(activeUntil, targetUntil),
		displayLevel = wholeLevel(newLevel, 1),
	}
end

LevelUpFeedbackRules.KO_DEFER_SEC = 2.2
LevelUpFeedbackRules.KO_MAX_DEFER_SEC = 3.0

-- Holds level-up feedback through the opening beat of a Boss KO cutscene.
function LevelUpFeedbackRules.shouldDeferLevelUpBanner(bossKoCutsceneActive: boolean?, koElapsedSec: number?): boolean
	if bossKoCutsceneActive ~= true or not isFinite(koElapsedSec) then
		return false
	end
	local window = math.clamp(LevelUpFeedbackRules.KO_DEFER_SEC, 0, LevelUpFeedbackRules.KO_MAX_DEFER_SEC)
	return math.max(0, koElapsedSec :: number) < window
end

return LevelUpFeedbackRules
