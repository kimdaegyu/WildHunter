--!strict
-- Encounter-scoped HP-milestone signature pattern budget (2-3 casts/fight) for Tutorial + B1F..B15F bosses.
-- Zero Roblox engine globals. Pure deterministic state transitions.

local BossSignatureBudgetRules = {}

export type SignatureSlot = {
	slotIndex: number,
	patternCode: string,
	triggerOnStart: boolean?,
	hpThreshold: number?,
	waveCount: number?,
}

export type SignatureBudgetState = {
	monsterId: number,
	triggeredSlots: { [number]: boolean },
	pendingSlot: SignatureSlot?,
	queuedSlots: { SignatureSlot }?,
	consumedCount: number,
	needsNeutralExchange: boolean,
	encounterStarted: boolean,
}

BossSignatureBudgetRules.NEAR_DEATH_SUPPRESS_HP_RATIO = 0.10

local SCHEDULES: { [number]: { SignatureSlot } } = {
	-- Tutorial: Buff Chick (v3.2 neutral-only learning)
	[100] = {},
	-- B1F: Rabbit (v3.2 intro single jump-wave)
	[101] = {
		{ slotIndex = 1, patternCode = "P010", hpThreshold = 0.60, waveCount = 1 },
	},
	-- B2F: Crimson Striker Fox
	[102] = {
		{ slotIndex = 1, patternCode = "P002", triggerOnStart = true },
		{ slotIndex = 2, patternCode = "P015", hpThreshold = 0.65 },
		{ slotIndex = 3, patternCode = "P002", hpThreshold = 0.35 },
	},
	-- B3F: Wolf
	[103] = {
		{ slotIndex = 1, patternCode = "P047", hpThreshold = 0.70, waveCount = 1 },
		{ slotIndex = 2, patternCode = "P047", hpThreshold = 0.35, waveCount = 3 },
	},
	-- B4F: Boar
	[104] = {
		{ slotIndex = 1, patternCode = "P023", hpThreshold = 0.70 },
		{ slotIndex = 2, patternCode = "P023", hpThreshold = 0.35 },
	},
	-- B5F: Crocodile
	[105] = {
		{ slotIndex = 1, patternCode = "P042", hpThreshold = 0.75 },
		{ slotIndex = 2, patternCode = "P042", hpThreshold = 0.40 },
	},
	-- B6F: Gorilla
	[106] = {
		{ slotIndex = 1, patternCode = "P056", hpThreshold = 0.70 },
		{ slotIndex = 2, patternCode = "P056", hpThreshold = 0.30 },
	},
	-- B7F: Bull
	[107] = {
		{ slotIndex = 1, patternCode = "P058", hpThreshold = 0.70 },
		{ slotIndex = 2, patternCode = "P058", hpThreshold = 0.35 },
	},
	-- B8F: Tiger
	[108] = {
		{ slotIndex = 1, patternCode = "P046", hpThreshold = 0.70 },
		{ slotIndex = 2, patternCode = "P059", hpThreshold = 0.35 },
	},
	-- B9F: Lion
	[109] = {
		{ slotIndex = 1, patternCode = "P044", hpThreshold = 0.70 },
		{ slotIndex = 2, patternCode = "P054", hpThreshold = 0.35 },
	},
	-- B10F: Magma Rhino
	[110] = {
		{ slotIndex = 1, patternCode = "P002_Magma", hpThreshold = 0.70 },
		{ slotIndex = 2, patternCode = "P002_Magma", hpThreshold = 0.35 },
	},
	-- B11F: Inferno Bear
	[111] = {
		{ slotIndex = 1, patternCode = "P028", hpThreshold = 0.70 },
		{ slotIndex = 2, patternCode = "P032", hpThreshold = 0.35 },
	},
	-- B12F: Magma Dragon
	[112] = {
		{ slotIndex = 1, patternCode = "P034", hpThreshold = 0.75 },
		{ slotIndex = 2, patternCode = "P014", hpThreshold = 0.35 },
	},
	-- B13F: Polar Bear
	[113] = {
		{ slotIndex = 1, patternCode = "P022", hpThreshold = 0.75 },
		{ slotIndex = 2, patternCode = "P031", hpThreshold = 0.40 },
	},
	-- B14F: Glacier Mammoth
	[114] = {
		{ slotIndex = 1, patternCode = "P006", hpThreshold = 0.70 },
		{ slotIndex = 2, patternCode = "P025", hpThreshold = 0.20 },
	},
	-- B15F: Supreme Cute Pomeranian
	[115] = {
		{ slotIndex = 1, patternCode = "P044_Hyper", hpThreshold = 0.70 },
		{ slotIndex = 2, patternCode = "P035", hpThreshold = 0.30 },
	},
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function copySlot(slot: SignatureSlot): SignatureSlot
	return {
		slotIndex = slot.slotIndex,
		patternCode = slot.patternCode,
		triggerOnStart = slot.triggerOnStart,
		hpThreshold = slot.hpThreshold,
		waveCount = slot.waveCount,
	}
end

local function copyState(state: SignatureBudgetState): SignatureBudgetState
	local triggered: { [number]: boolean } = {}
	for index, flag in state.triggeredSlots do
		triggered[index] = flag
	end
	local queued: { SignatureSlot } = {}
	if type(state.queuedSlots) == "table" then
		for _, slot in state.queuedSlots do
			table.insert(queued, copySlot(slot))
		end
	end
	return {
		monsterId = state.monsterId,
		triggeredSlots = triggered,
		pendingSlot = if state.pendingSlot ~= nil then copySlot(state.pendingSlot) else nil,
		queuedSlots = queued,
		consumedCount = state.consumedCount,
		needsNeutralExchange = state.needsNeutralExchange == true,
		encounterStarted = state.encounterStarted == true,
	}
end

function BossSignatureBudgetRules.getSchedule(monsterId: number): { SignatureSlot }
	local raw = SCHEDULES[monsterId]
	if raw == nil then
		return {}
	end
	local copy: { SignatureSlot } = {}
	for _, slot in raw do
		table.insert(copy, copySlot(slot))
	end
	return copy
end

function BossSignatureBudgetRules.getSignatureCodeSet(monsterId: number): { [string]: boolean }
	local codes: { [string]: boolean } = {}
	local raw = SCHEDULES[monsterId]
	if raw == nil then
		return codes
	end
	for _, slot in raw do
		codes[slot.patternCode] = true
	end
	return codes
end

function BossSignatureBudgetRules.createInitial(monsterId: number): SignatureBudgetState
	return {
		monsterId = monsterId,
		triggeredSlots = {},
		pendingSlot = nil,
		queuedSlots = {},
		consumedCount = 0,
		needsNeutralExchange = false,
		encounterStarted = false,
	}
end

function BossSignatureBudgetRules.onEncounterStart(state: SignatureBudgetState): SignatureBudgetState
	local nextState = copyState(state)
	if nextState.encounterStarted then
		return nextState
	end
	nextState.encounterStarted = true
	local schedule = SCHEDULES[nextState.monsterId]
	if schedule == nil then
		return nextState
	end
	for _, slot in schedule do
		if slot.triggerOnStart == true and nextState.triggeredSlots[slot.slotIndex] ~= true then
			nextState.triggeredSlots[slot.slotIndex] = true
			nextState.pendingSlot = copySlot(slot)
			break
		end
	end
	return nextState
end

function BossSignatureBudgetRules.onHpRatioChanged(
	state: SignatureBudgetState,
	prevHpRatio: number,
	curHpRatio: number
): SignatureBudgetState
	local nextState = copyState(state)
	if not isFinite(prevHpRatio) or not isFinite(curHpRatio) then
		return nextState
	end
	if curHpRatio <= 0 or curHpRatio >= prevHpRatio then
		return nextState
	end
	local schedule = SCHEDULES[nextState.monsterId]
	if schedule == nil then
		return nextState
	end

	-- Crossed thresholds collapse to the lowest HP threshold slot when burst skips multiple milestones.
	local lowestCrossed: SignatureSlot? = nil
	for _, slot in schedule do
		local threshold = slot.hpThreshold
		if
			threshold ~= nil
			and nextState.triggeredSlots[slot.slotIndex] ~= true
			and prevHpRatio > threshold
			and curHpRatio <= threshold
		then
			nextState.triggeredSlots[slot.slotIndex] = true
			if
				lowestCrossed == nil
				or (lowestCrossed.hpThreshold ~= nil and threshold < (lowestCrossed.hpThreshold :: number))
			then
				lowestCrossed = slot
			end
		end
	end

	if lowestCrossed ~= nil then
		if nextState.pendingSlot == nil then
			nextState.pendingSlot = copySlot(lowestCrossed)
		else
			local queued = nextState.queuedSlots
			if queued == nil then
				queued = {}
				nextState.queuedSlots = queued
			end
			table.insert(queued, copySlot(lowestCrossed))
		end
	end
	return nextState
end

function BossSignatureBudgetRules.peekReadySlot(state: SignatureBudgetState, curHpRatio: number): SignatureSlot?
	if state.pendingSlot == nil then
		return nil
	end
	if not isFinite(curHpRatio) or curHpRatio <= BossSignatureBudgetRules.NEAR_DEATH_SUPPRESS_HP_RATIO then
		return nil
	end
	if state.needsNeutralExchange == true then
		return nil
	end
	return copySlot(state.pendingSlot)
end

function BossSignatureBudgetRules.markSlotConsumed(state: SignatureBudgetState, slotIndex: number): SignatureBudgetState
	local nextState = copyState(state)
	nextState.triggeredSlots[slotIndex] = true
	if nextState.pendingSlot ~= nil and nextState.pendingSlot.slotIndex == slotIndex then
		nextState.pendingSlot = nil
		if type(nextState.queuedSlots) == "table" and #(nextState.queuedSlots :: { SignatureSlot }) > 0 then
			nextState.pendingSlot = table.remove(nextState.queuedSlots :: { SignatureSlot }, 1)
		end
	end
	nextState.consumedCount += 1
	nextState.needsNeutralExchange = true
	return nextState
end

function BossSignatureBudgetRules.markNeutralExchangeStarted(state: SignatureBudgetState): SignatureBudgetState
	local nextState = copyState(state)
	nextState.needsNeutralExchange = false
	return nextState
end

-- Collapses multiple unstarted queued thresholds crossed during a single punish window into the lowest threshold only.
function BossSignatureBudgetRules.collapsePendingToLowest(state: SignatureBudgetState): SignatureBudgetState
	local nextState = copyState(state)
	local queued = nextState.queuedSlots
	if nextState.pendingSlot == nil or queued == nil or #queued == 0 then
		return nextState
	end
	local lowest = nextState.pendingSlot
	for _, slot in queued do
		local curThreshold = if lowest ~= nil and lowest.hpThreshold ~= nil then lowest.hpThreshold else 2
		local candThreshold = if slot.hpThreshold ~= nil then slot.hpThreshold else 2
		if candThreshold < curThreshold then
			lowest = slot
		end
	end
	nextState.pendingSlot = if lowest ~= nil then copySlot(lowest) else nil
	nextState.queuedSlots = {}
	return nextState
end

function BossSignatureBudgetRules.clearPending(state: SignatureBudgetState): SignatureBudgetState
	local nextState = copyState(state)
	nextState.pendingSlot = nil
	nextState.queuedSlots = {}
	return nextState
end

function BossSignatureBudgetRules.reset(monsterId: number): SignatureBudgetState
	return BossSignatureBudgetRules.createInitial(monsterId)
end

return BossSignatureBudgetRules
