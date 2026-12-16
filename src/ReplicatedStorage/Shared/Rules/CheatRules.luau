--!strict
-- Pure Studio-only developer cheat catalog and parameter rules. No Roblox globals.
-- The client panel renders `catalog()`; the server re-validates every payload with the same functions.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")

local CheatRules = {}

export type CheatId = "ResetAccountData" | "ZeroDamage" | "SetGold"

export type CheatDef = {
	id: CheatId,
	nameKey: string,
	descKey: string,
	param1LabelKey: string,
	param2LabelKey: string,
	param1Default: string,
	param2Default: string,
}

export type ZeroDamageSpec = {
	dealZero: boolean,
	takeZero: boolean,
	enabled: boolean,
}

export type ZeroDamageState = {
	dealZero: boolean,
	takeZero: boolean,
}

export type ResetSpec = {
	startingGold: number,
}

export type SetGoldMode = "Set" | "Add"

export type SetGoldSpec = {
	amount: number,
	mode: SetGoldMode,
}

CheatRules.RESET_CONFIRM_WORD = "RESET"
CheatRules.MAX_PARAM_LENGTH = 32
CheatRules.MAX_STARTING_GOLD = 1e18
CheatRules.MAX_GOLD = BigNumberRules.MAX_CAP

-- Fresh table every call so UI code can never mutate the shared catalog.
function CheatRules.catalog(): { CheatDef }
	return {
		{
			id = "ResetAccountData",
			nameKey = "Cheat.Reset.Name",
			descKey = "Cheat.Reset.Desc",
			param1LabelKey = "Cheat.Reset.P1",
			param2LabelKey = "Cheat.Reset.P2",
			param1Default = "",
			param2Default = "0",
		},
		{
			id = "ZeroDamage",
			nameKey = "Cheat.ZeroDamage.Name",
			descKey = "Cheat.ZeroDamage.Desc",
			param1LabelKey = "Cheat.ZeroDamage.P1",
			param2LabelKey = "Cheat.ZeroDamage.P2",
			param1Default = "2",
			param2Default = "1",
		},
		{
			id = "SetGold",
			nameKey = "Cheat.SetGold.Name",
			descKey = "Cheat.SetGold.Desc",
			param1LabelKey = "Cheat.SetGold.P1",
			param2LabelKey = "Cheat.SetGold.P2",
			param1Default = "",
			param2Default = "0",
		},
	}
end

function CheatRules.find(cheatId: unknown): CheatDef?
	if type(cheatId) ~= "string" then
		return nil
	end
	for _, def in CheatRules.catalog() do
		if def.id == cheatId then
			return def
		end
	end
	return nil
end

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

-- Raw client text -> trimmed lowercase string, or nil when the type or length is unacceptable.
local function readParam(raw: unknown): string?
	if raw == nil then
		return ""
	end
	local text: string
	if type(raw) == "number" then
		if not isFinite(raw) then
			return nil
		end
		text = tostring(raw)
	elseif type(raw) == "string" then
		text = raw
	else
		return nil
	end
	if #text > CheatRules.MAX_PARAM_LENGTH then
		return nil
	end
	local trimmed = string.match(text, "^%s*(.-)%s*$")
	if trimmed == nil then
		return nil
	end
	return string.lower(trimmed)
end

function CheatRules.parseResetAccountData(param1: unknown, param2: unknown): (boolean, string?, ResetSpec?)
	local confirm = readParam(param1)
	local goldText = readParam(param2)
	if confirm == nil or goldText == nil then
		return false, "InvalidParam", nil
	end
	if confirm ~= string.lower(CheatRules.RESET_CONFIRM_WORD) then
		return false, "InvalidParam", nil
	end
	local gold = 0
	if goldText ~= "" then
		local parsed = tonumber(goldText)
		if parsed == nil or not isFinite(parsed) or parsed < 0 or parsed > CheatRules.MAX_STARTING_GOLD then
			return false, "InvalidParam", nil
		end
		gold = parsed
	end
	return true, nil, { startingGold = gold }
end

-- Param 1 is the gold amount. Param 2 defaults to set (`0`). Add (`1`) requires a strictly positive amount.
function CheatRules.parseSetGold(param1: unknown, param2: unknown): (boolean, string?, SetGoldSpec?)
	local amountText = readParam(param1)
	local modeText = readParam(param2)
	if amountText == nil or modeText == nil or amountText == "" then
		return false, "InvalidParam", nil
	end
	if modeText == "" then
		modeText = "0"
	end

	local amount = tonumber(amountText)
	if amount == nil or not isFinite(amount) or amount < 0 or amount > CheatRules.MAX_GOLD then
		return false, "InvalidParam", nil
	end

	local mode: SetGoldMode
	if modeText == "0" or modeText == "set" or modeText == "s" then
		mode = "Set"
	elseif modeText == "1" or modeText == "add" or modeText == "a" then
		if amount <= 0 then
			return false, "InvalidParam", nil
		end
		mode = "Add"
	else
		return false, "InvalidParam", nil
	end

	return true, nil, { amount = amount, mode = mode }
end

function CheatRules.parseZeroDamage(param1: unknown, param2: unknown): (boolean, string?, ZeroDamageSpec?)
	local mode = readParam(param1)
	local toggle = readParam(param2)
	if mode == nil or toggle == nil then
		return false, "InvalidParam", nil
	end
	if mode == "" then
		mode = "2"
	end
	if toggle == "" then
		toggle = "1"
	end

	local dealZero = false
	local takeZero = false
	if mode == "0" or mode == "deal" or mode == "d" then
		dealZero = true
	elseif mode == "1" or mode == "take" or mode == "t" then
		takeZero = true
	elseif mode == "2" or mode == "both" or mode == "b" then
		dealZero = true
		takeZero = true
	else
		return false, "InvalidParam", nil
	end

	local enabled: boolean
	if toggle == "1" or toggle == "on" or toggle == "true" then
		enabled = true
	elseif toggle == "0" or toggle == "off" or toggle == "false" then
		enabled = false
	else
		return false, "InvalidParam", nil
	end

	return true, nil, { dealZero = dealZero, takeZero = takeZero, enabled = enabled }
end

function CheatRules.createZeroDamageState(): ZeroDamageState
	return { dealZero = false, takeZero = false }
end

-- Enabling sets only the selected channels; disabling clears only the selected channels.
function CheatRules.applyZeroDamage(state: ZeroDamageState, spec: ZeroDamageSpec): ZeroDamageState
	local nextState: ZeroDamageState = { dealZero = state.dealZero, takeZero = state.takeZero }
	if spec.dealZero then
		nextState.dealZero = spec.enabled
	end
	if spec.takeZero then
		nextState.takeZero = spec.enabled
	end
	return nextState
end

-- Returns true when incoming damage and crowd-control impacts are pinned to 0/immune.
function CheatRules.isTakeZero(state: ZeroDamageState?): boolean
	return state ~= nil and state.takeZero == true
end

-- Returns 0 when the matching channel is pinned, otherwise the sanitized (finite, non-negative) amount.
function CheatRules.resolveDamage(state: ZeroDamageState?, channel: "Deal" | "Take", amount: number): number
	if type(amount) ~= "number" or not isFinite(amount) or amount < 0 then
		return 0
	end
	if state ~= nil then
		if channel == "Deal" and state.dealZero then
			return 0
		end
		if channel == "Take" and state.takeZero then
			return 0
		end
	end
	return amount
end

return CheatRules
