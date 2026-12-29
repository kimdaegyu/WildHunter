--!strict
-- Pure loot-toast queue: TTL, grade-aware eviction, and ReducedVfx visible caps.
-- Zero Roblox engine globals so Lune can verify every edge case.

local LootToastRules = {}

export type ToastKind = "Equipment" | "Beast" | "Cage" | "Reward"

export type ToastInput = {
	kind: ToastKind,
	title: string,
	subtitle: string?,
	gradeId: number,
	iconKind: "Equip" | "Monster" | "Hud",
	iconId: number,
}

export type ActiveToast = {
	id: number,
	kind: ToastKind,
	title: string,
	subtitle: string,
	gradeId: number,
	iconKind: "Equip" | "Monster" | "Hud",
	iconId: number,
	createdAt: number,
	expiresAt: number,
}

export type ToastQueueState = {
	nextId: number,
	items: { ActiveToast },
}

LootToastRules.DEFAULT_MAX_VISIBLE = 3
LootToastRules.REDUCED_VFX_MAX_VISIBLE = 2
LootToastRules.DEFAULT_TTL_SEC = 3.2
LootToastRules.HIGH_GRADE_TTL_SEC = 4.2 -- Grade 4 (Legendary) & Grade 5 (Mythic)

local function isFiniteNumber(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function clampGrade(gradeId: number): number
	if not isFiniteNumber(gradeId) then
		return 1
	end
	local grade = math.floor(gradeId)
	if grade < 1 then
		return 1
	end
	if grade > 5 then
		return 5
	end
	return grade
end

local function ttlForGrade(gradeId: number): number
	if gradeId >= 4 then
		return LootToastRules.HIGH_GRADE_TTL_SEC
	end
	return LootToastRules.DEFAULT_TTL_SEC
end

local function maxVisible(reducedVfx: boolean?): number
	if reducedVfx == true then
		return LootToastRules.REDUCED_VFX_MAX_VISIBLE
	end
	return LootToastRules.DEFAULT_MAX_VISIBLE
end

local function findEvictionIndex(items: { ActiveToast }): number
	local lowestGrade = items[1].gradeId
	for index = 2, #items do
		local grade = items[index].gradeId
		if grade < lowestGrade then
			lowestGrade = grade
		end
	end
	local oldestIndex = 1
	local oldestAt = items[1].createdAt
	for index = 1, #items do
		local item = items[index]
		if item.gradeId == lowestGrade and item.createdAt <= oldestAt then
			oldestAt = item.createdAt
			oldestIndex = index
		end
	end
	return oldestIndex
end

function LootToastRules.createState(): ToastQueueState
	return {
		nextId = 1,
		items = {},
	}
end

function LootToastRules.push(
	state: ToastQueueState,
	input: ToastInput,
	nowSec: number,
	reducedVfx: boolean?
): ActiveToast?
	if type(input) ~= "table" or type(input.title) ~= "string" or input.title == "" then
		return nil
	end
	if not isFiniteNumber(nowSec) then
		return nil
	end

	local gradeId = clampGrade(input.gradeId)
	local cap = maxVisible(reducedVfx)
	if #state.items >= cap then
		local minExistingGrade = state.items[1].gradeId
		for index = 2, #state.items do
			local grade = state.items[index].gradeId
			if grade < minExistingGrade then
				minExistingGrade = grade
			end
		end
		if gradeId < minExistingGrade then
			return nil
		end
		table.remove(state.items, findEvictionIndex(state.items))
	end

	local toast: ActiveToast = {
		id = state.nextId,
		kind = input.kind,
		title = input.title,
		subtitle = if type(input.subtitle) == "string" then input.subtitle else "",
		gradeId = gradeId,
		iconKind = input.iconKind,
		iconId = if isFiniteNumber(input.iconId) then math.floor(input.iconId) else 0,
		createdAt = nowSec,
		expiresAt = nowSec + ttlForGrade(gradeId),
	}
	state.nextId += 1
	table.insert(state.items, toast)
	return toast
end

function LootToastRules.step(state: ToastQueueState, nowSec: number): { number }
	local expired: { number } = {}
	if not isFiniteNumber(nowSec) then
		return expired
	end
	local kept: { ActiveToast } = {}
	for _, item in state.items do
		if nowSec >= item.expiresAt then
			table.insert(expired, item.id)
		else
			table.insert(kept, item)
		end
	end
	state.items = kept
	return expired
end

function LootToastRules.clear(state: ToastQueueState): ()
	table.clear(state.items)
end

return LootToastRules
