--!strict
-- Pure Hunter Level-Up presentation planner, Boss-combat deferral queue, and rapid banner coalescer.
-- 100% pure Luau (zero Roblox engine globals).

local LevelUpFeedbackRules = {}

LevelUpFeedbackRules.BANNER_DURATION_SEC = 1.8

export type LevelUpEventPayload = {
	oldLevel: number,
	newLevel: number,
	skillPointsGained: number,
	milestones: { number },
	newlyUnlockedSlot: string?,
	inBossCombat: boolean,
}

export type PopupHighlight = {
	kind: string,
	value: string | number,
}

export type FeedbackAction = {
	bannerTitleKey: string,
	oldLevel: number,
	newLevel: number,
	soundCue: "LevelUp" | "LevelUpMilestone",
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

local function buildHighlights(
	skillPointsGained: number,
	milestones: { number },
	newlyUnlockedSlot: string?
): { PopupHighlight }
	local highlights: { PopupHighlight } = {}
	if skillPointsGained > 0 then
		table.insert(highlights, { kind = "SkillPoints", value = skillPointsGained })
	end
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
	local slot = cleanSlot(payload.newlyUnlockedSlot)
	local milestones = if type(payload.milestones) == "table" then payload.milestones else {}
	local hasMilestone = #milestones > 0 or slot ~= nil
	local inBossCombat = payload.inBossCombat == true

	if not hasMilestone then
		return {
			bannerTitleKey = "LevelUp.Banner.Title",
			oldLevel = oldLevel,
			newLevel = newLevel,
			soundCue = "LevelUp",
			showMilestonePopupNow = false,
			deferMilestonePopup = false,
			popupHighlights = {},
		}
	end

	return {
		bannerTitleKey = "LevelUp.Milestone.Title",
		oldLevel = oldLevel,
		newLevel = newLevel,
		soundCue = "LevelUpMilestone",
		showMilestonePopupNow = not inBossCombat,
		deferMilestonePopup = inBossCombat,
		popupHighlights = buildHighlights(spGained, milestones, slot),
	}
end

function LevelUpFeedbackRules.mergePendingMilestone(existing: FeedbackAction?, incoming: FeedbackAction): FeedbackAction
	if existing == nil then
		return {
			bannerTitleKey = incoming.bannerTitleKey,
			oldLevel = incoming.oldLevel,
			newLevel = incoming.newLevel,
			soundCue = incoming.soundCue,
			showMilestonePopupNow = incoming.showMilestonePopupNow,
			deferMilestonePopup = incoming.deferMilestonePopup,
			popupHighlights = cloneHighlights(incoming.popupHighlights),
		}
	end

	local mergedHighlights: { PopupHighlight } = {}
	local totalSp = 0
	local seenKeys: { [string]: boolean } = {}
	local function absorb(list: { PopupHighlight })
		for _, item in ipairs(list) do
			if item.kind == "SkillPoints" and isFinite(item.value) then
				totalSp += math.floor(item.value :: number)
			else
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
	end

	absorb(existing.popupHighlights)
	absorb(incoming.popupHighlights)
	if totalSp > 0 then
		table.insert(mergedHighlights, 1, { kind = "SkillPoints", value = totalSp })
	end

	return {
		bannerTitleKey = "LevelUp.Milestone.Title",
		oldLevel = math.min(existing.oldLevel, incoming.oldLevel),
		newLevel = math.max(existing.newLevel, incoming.newLevel),
		soundCue = "LevelUpMilestone",
		showMilestonePopupNow = incoming.showMilestonePopupNow,
		deferMilestonePopup = incoming.deferMilestonePopup,
		popupHighlights = mergedHighlights,
	}
end

function LevelUpFeedbackRules.coalesceRapidBanner(
	activeUntilSec: number,
	nowSec: number,
	newLevel: number
): CoalescedBanner
	local now = if isFinite(nowSec) and nowSec >= 0 then nowSec else 0
	local activeUntil = if isFinite(activeUntilSec) and activeUntilSec >= 0 then activeUntilSec else 0
	local targetUntil = now + LevelUpFeedbackRules.BANNER_DURATION_SEC
	return {
		extendUntilSec = math.max(activeUntil, targetUntil),
		displayLevel = wholeLevel(newLevel, 1),
	}
end

return LevelUpFeedbackRules
