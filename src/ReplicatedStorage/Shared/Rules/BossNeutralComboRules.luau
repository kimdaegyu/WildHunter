--!strict
-- Pure neutral-combo selection, cancellation, and post-combo exhaustion recovery.
-- Combo steps are explicit N-codes only; N01 punches and P044_Hyper dashes never count as steps.
-- Zero Roblox engine globals.

local BossNeutralComboRules = {}

export type ComboCode = "N11" | "N12" | "N13" | "N14" | "N15" | "N16" | "N17" | "N18" | "N19" | "N20"
export type ComboCancelReason =
	"WallCrash"
	| "TailBrokenMissingStep"
	| "BossCC"
	| "TargetLost"
	| "EncounterEnded"
	| "SignatureOrGimmickPriority"

export type ComboDefinition = {
	code: ComboCode,
	steps: { string }, -- explicit neutral N-codes only; never nest another ComboCode
	allowedMonsterIds: { [number]: boolean },
	requiresUnbrokenTailForStep: { [number]: boolean }?,
	forbidAfterPatternCodes: { [string]: boolean }?, -- e.g. N20 forbids consecutive placement with P044_Hyper
	minSafeStopIndex: number?, -- nil = atomic (select whole or exclude)
	requiresEnrageMonsterIds: { [number]: boolean }?,
}

export type ComboPlanResult = {
	comboCode: ComboCode?,
	steps: { string },
	exhaustionRecoverySec: number?,
}

export type ComboSelectContext = {
	monsterId: number,
	distance: number,
	tailBroken: boolean?,
	lastPatternCode: string?,
	minComboCount: number?,
	maxComboCount: number?,
	comboContinueChance: number?,
	comboRecoverySec: number?,
	lastStepGuaranteedSec: number?,
	lastStepScaledSec: number?,
	availableCodes: { [string]: boolean }?,
	cooldownReadyByCode: { [string]: boolean }?,
	arenaHasSpace: boolean?,
	bossCanAct: boolean?,
	targetPresent: boolean?,
	inExhaustedOrRecovery: boolean?,
	atSafeExchangeBoundary: boolean?,
	pendingSignature: boolean?,
	pendingComedyGimmick: boolean?,
	isEnraged: boolean?,
}

local NEUTRAL_STEP_CODES: { [string]: boolean } = {
	N01 = true,
	N02 = true,
	N03 = true,
	N04 = true,
	N05 = true,
	N06 = true,
	N07 = true,
	N08 = true,
	N09 = true,
	N10 = true,
}

local COMBO_CODES: { [string]: boolean } = {
	N11 = true,
	N12 = true,
	N13 = true,
	N14 = true,
	N15 = true,
	N16 = true,
	N17 = true,
	N18 = true,
	N19 = true,
	N20 = true,
}

local STEP_RANGE: { [string]: { min: number, max: number } } = {
	N01 = { min = 0, max = 16 },
	N02 = { min = 0, max = 18 },
	N03 = { min = 0, max = 18 },
	N04 = { min = 0, max = 17 },
	N05 = { min = 0, max = 20 },
	N06 = { min = 0, max = 42 },
	N07 = { min = 0, max = 38 },
	N08 = { min = 0, max = 18 },
	N09 = { min = 0, max = 36 },
	N10 = { min = 8, max = 48 },
}

local DEFINITIONS: { ComboDefinition } = {
	{
		code = "N16",
		steps = { "N10", "N06" },
		allowedMonsterIds = { [110] = true },
		minSafeStopIndex = 1,
	},
	{
		code = "N17",
		steps = { "N01", "N08" },
		allowedMonsterIds = { [102] = true },
		minSafeStopIndex = 1,
	},
	{
		code = "N18",
		steps = { "N06", "N06" },
		allowedMonsterIds = { [107] = true },
		minSafeStopIndex = 1,
	},
	{
		code = "N20",
		steps = { "N01", "N08", "N06" },
		allowedMonsterIds = { [115] = true },
		forbidAfterPatternCodes = { P044_Hyper = true },
		minSafeStopIndex = 2,
	},
	{
		code = "N11",
		steps = { "N02", "N03" },
		allowedMonsterIds = { [106] = true, [111] = true },
		minSafeStopIndex = 1,
	},
	{
		code = "N12",
		steps = { "N06", "N05" },
		allowedMonsterIds = { [104] = true, [109] = true },
		requiresUnbrokenTailForStep = { [2] = true },
		minSafeStopIndex = 1,
		requiresEnrageMonsterIds = { [104] = true },
	},
	{
		code = "N13",
		steps = { "N08", "N07" },
		allowedMonsterIds = { [101] = true },
		minSafeStopIndex = 1,
	},
	{
		code = "N14",
		steps = { "N04", "N06" },
		allowedMonsterIds = { [109] = true },
		minSafeStopIndex = 1,
	},
	{
		code = "N15",
		steps = { "N09", "N07" },
		allowedMonsterIds = { [106] = true, [114] = true },
		minSafeStopIndex = 1,
	},
	{
		code = "N19",
		steps = { "N03", "N09" },
		allowedMonsterIds = { [113] = true, [114] = true },
		minSafeStopIndex = 1,
	},
}

local DEFINITION_BY_CODE: { [string]: ComboDefinition } = {}
for _, definition in DEFINITIONS do
	DEFINITION_BY_CODE[definition.code] = definition
end

local CANCEL_REASONS: { [string]: boolean } = {
	WallCrash = true,
	TailBrokenMissingStep = true,
	BossCC = true,
	TargetLost = true,
	EncounterEnded = true,
	SignatureOrGimmickPriority = true,
}

local function isFiniteNumber(value: number): boolean
	return value == value and value < math.huge and value > -math.huge
end

local function positiveIntOr(value: number?, fallback: number): number
	if value ~= nil and isFiniteNumber(value) and value >= 1 and value == math.floor(value) then
		return value
	end
	return fallback
end

local function clampChanceOr(value: number?, fallback: number): number
	if value == nil or not isFiniteNumber(value) then
		return fallback
	end
	return math.clamp(value, 0, 1)
end

local function optionalPositiveFinite(value: number?): number?
	if value ~= nil and isFiniteNumber(value) and value > 0 then
		return value
	end
	return nil
end

local function copySteps(steps: { string }, count: number): { string }
	local copied: { string } = {}
	for index = 1, count do
		copied[index] = steps[index]
	end
	return copied
end

local function isExplicitNeutralStep(code: string): boolean
	return NEUTRAL_STEP_CODES[code] == true and COMBO_CODES[code] ~= true
end

local function definitionStepsAreValid(definition: ComboDefinition): boolean
	if #definition.steps < 2 then
		return false
	end
	for _, step in definition.steps do
		if not isExplicitNeutralStep(step) then
			return false
		end
	end
	return true
end

local function stepDistanceOk(step: string, distance: number): boolean
	if not isFiniteNumber(distance) then
		return false
	end
	local range = STEP_RANGE[step]
	if range == nil then
		return true
	end
	return distance >= range.min and distance <= range.max
end

local function stepAvailable(ctx: ComboSelectContext, step: string): boolean
	if ctx.availableCodes ~= nil and ctx.availableCodes[step] ~= true then
		return false
	end
	if ctx.cooldownReadyByCode ~= nil and ctx.cooldownReadyByCode[step] == false then
		return false
	end
	return stepDistanceOk(step, ctx.distance)
end

local function stepTailOk(definition: ComboDefinition, stepIndex: number, tailBroken: boolean?): boolean
	local required = definition.requiresUnbrokenTailForStep
	if required ~= nil and required[stepIndex] == true and tailBroken == true then
		return false
	end
	return true
end

local function comboForbiddenAfter(definition: ComboDefinition, lastPatternCode: string?): boolean
	local forbidden = definition.forbidAfterPatternCodes
	if forbidden == nil or lastPatternCode == nil then
		return false
	end
	return forbidden[lastPatternCode] == true
end

local function prefixStepsValid(definition: ComboDefinition, ctx: ComboSelectContext, count: number): boolean
	if count < 1 or count > #definition.steps then
		return false
	end
	for index = 1, count do
		local step = definition.steps[index]
		if not stepAvailable(ctx, step) or not stepTailOk(definition, index, ctx.tailBroken) then
			return false
		end
	end
	return true
end

local function canStartCombos(ctx: ComboSelectContext): boolean
	if ctx.inExhaustedOrRecovery == true then
		return false
	end
	if ctx.bossCanAct == false or ctx.targetPresent == false or ctx.arenaHasSpace == false then
		return false
	end
	if ctx.atSafeExchangeBoundary == true and (ctx.pendingSignature == true or ctx.pendingComedyGimmick == true) then
		return false
	end
	return true
end

local function resolveComboLength(
	definition: ComboDefinition,
	ctx: ComboSelectContext,
	minComboCount: number,
	maxComboCount: number,
	comboContinueChance: number,
	rng: () -> number
): number?
	local stepCount = #definition.steps
	local atomic = definition.minSafeStopIndex == nil
	if atomic then
		if stepCount > maxComboCount or not prefixStepsValid(definition, ctx, stepCount) then
			return nil
		end
		return stepCount
	end

	local minSafeStop = definition.minSafeStopIndex :: number
	if minSafeStop < 1 then
		minSafeStop = 1
	end
	local lengthCap = math.min(stepCount, maxComboCount)
	if lengthCap < 2 or lengthCap < minSafeStop then
		return nil
	end
	if not prefixStepsValid(definition, ctx, math.min(minSafeStop, lengthCap)) then
		return nil
	end

	local length = 1
	if not prefixStepsValid(definition, ctx, 1) then
		return nil
	end

	while length < minComboCount and length < lengthCap do
		if not prefixStepsValid(definition, ctx, length + 1) then
			break
		end
		length += 1
	end

	while length < lengthCap do
		if not prefixStepsValid(definition, ctx, length + 1) then
			break
		end
		local roll = rng()
		if not isFiniteNumber(roll) or roll >= comboContinueChance then
			break
		end
		length += 1
	end

	if length < 2 or length < minSafeStop then
		return nil
	end
	return length
end

function BossNeutralComboRules.getDefinition(code: string): ComboDefinition?
	local definition = DEFINITION_BY_CODE[code]
	if definition == nil or not definitionStepsAreValid(definition) then
		return nil
	end
	return definition
end

function BossNeutralComboRules.canUseCombos(monsterId: number, isEnraged: boolean): boolean
	if (monsterId == 107 or monsterId == 115) and not isEnraged then
		return false
	end
	for _, def in DEFINITIONS do
		if
			def.allowedMonsterIds[monsterId]
			and (isEnraged or not (def.requiresEnrageMonsterIds and def.requiresEnrageMonsterIds[monsterId]))
		then
			return true
		end
	end
	return false
end

function BossNeutralComboRules.selectPilotCombo(ctx: ComboSelectContext, rng: () -> number): ComboPlanResult?
	if not canStartCombos(ctx) then
		return nil
	end

	local minComboCount = positiveIntOr(ctx.minComboCount, 1)
	local maxComboCount = math.max(minComboCount, positiveIntOr(ctx.maxComboCount, 1))
	local comboContinueChance = clampChanceOr(ctx.comboContinueChance, 0)
	if maxComboCount < 2 then
		return nil
	end

	for _, definition in DEFINITIONS do
		if definition.allowedMonsterIds[ctx.monsterId] == true and definitionStepsAreValid(definition) then
			local enrageGate = definition.requiresEnrageMonsterIds
			if enrageGate ~= nil and enrageGate[ctx.monsterId] == true and ctx.isEnraged ~= true then
				continue
			end
			-- The wave/leap is a mid-range exchange. Close quarters use the jab or slam opener.
			if definition.code == "N15" and ctx.distance < 18 then
				continue
			end
			if definition.code == "N12" and ctx.distance < 14 then
				continue
			end
			if not comboForbiddenAfter(definition, ctx.lastPatternCode) then
				local length =
					resolveComboLength(definition, ctx, minComboCount, maxComboCount, comboContinueChance, rng)
				if length ~= nil then
					local steps = copySteps(definition.steps, length)
					local lastGuaranteed = if ctx.lastStepGuaranteedSec ~= nil then ctx.lastStepGuaranteedSec else 0
					local lastScaled = if ctx.lastStepScaledSec ~= nil then ctx.lastStepScaledSec else 0
					return {
						comboCode = definition.code,
						steps = steps,
						exhaustionRecoverySec = BossNeutralComboRules.computeComboRecoverySec(
							lastGuaranteed,
							lastScaled,
							optionalPositiveFinite(ctx.comboRecoverySec)
						),
					}
				end
			end
		end
	end

	return nil
end

function BossNeutralComboRules.shouldCancelRemainingSteps(
	reason: ComboCancelReason,
	inExhaustedOrRecovery: boolean
): boolean
	-- Already-shown Exhausted/Groggy/Punish poses cannot be cancelled into a follow-up step.
	if inExhaustedOrRecovery then
		return true
	end
	return CANCEL_REASONS[reason] == true
end

function BossNeutralComboRules.computeComboRecoverySec(
	lastStepGuaranteedSec: number,
	lastStepScaledSec: number,
	comboRecoverySec: number?
): number
	local guaranteed = if isFiniteNumber(lastStepGuaranteedSec) then lastStepGuaranteedSec else 0
	local scaled = if isFiniteNumber(lastStepScaledSec) then lastStepScaledSec else 0
	local comboRecovery = optionalPositiveFinite(comboRecoverySec) or 0
	return math.max(guaranteed, scaled, comboRecovery)
end

-- B8 Tiger raises max combo count on enrage. Other bosses keep the sheet value.
function BossNeutralComboRules.resolveMaxComboCount(
	monsterId: number,
	sheetMaxComboCount: number?,
	isEnraged: boolean?
): number
	local sheetMax = positiveIntOr(sheetMaxComboCount, 1)
	if monsterId == 108 and isEnraged == true then
		return math.max(sheetMax, 2)
	end
	return sheetMax
end

return BossNeutralComboRules
