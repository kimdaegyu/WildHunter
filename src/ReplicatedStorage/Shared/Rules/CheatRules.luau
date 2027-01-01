--!strict
-- Pure Studio-only developer cheat catalog and parameter rules. No Roblox globals.
-- The client panel renders `catalog()`; the server re-validates every payload with the same functions.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")

local CheatRules = {}

export type CheatId =
	"ResetAccountData"
	| "ZeroDamage"
	| "SetGold"
	| "GrantBossCage"
	| "SetHunterLevel"
	| "DamageMult"
	| "BossDebugTelegraph"
	| "TriggerGymComedy"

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

export type GrantBossCageSpec = {
	floor: number,
}

export type SetHunterLevelSpec = {
	level: number,
}

export type DamageMultSpec = {
	mult: number,
}

export type BossDebugTelegraphSpec = {
	enabled: boolean,
	showTiming: boolean,
}

export type TriggerGymComedySpec = {
	patternId: "G02" | "G03" | "G01" | "G04" | "G06" | "G05" | "G07" | "G08",
}

-- Narrow slices of the dungeon floor / boss monster rows. The adapter fills these from the live sheets.
export type BossCageFloor = {
	bossMonsterId: number,
}

export type BossCageMonster = {
	eggDropId: number?,
	eggDropChance: number,
}

export type BossCageGrant = {
	eggId: number,
	sourceFloor: number,
}

CheatRules.RESET_CONFIRM_WORD = "RESET"
CheatRules.MAX_PARAM_LENGTH = 32
CheatRules.MAX_STARTING_GOLD = 1e18
CheatRules.MAX_GOLD = BigNumberRules.MAX_CAP
-- Matches CageCarryRules.startCarry, which rejects sourceFloor outside 1..15.
CheatRules.MIN_DUNGEON_FLOOR = 1
CheatRules.MAX_DUNGEON_FLOOR = 15
-- Parser cap. The live sheet still has to contain the row or the grant is rejected.
CheatRules.MIN_HUNTER_LEVEL = 1
CheatRules.MAX_HUNTER_LEVEL = 999
CheatRules.MIN_DAMAGE_MULT = 1
CheatRules.MAX_DAMAGE_MULT = 10000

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
		{
			id = "GrantBossCage",
			nameKey = "Cheat.GrantBossCage.Name",
			descKey = "Cheat.GrantBossCage.Desc",
			param1LabelKey = "Cheat.GrantBossCage.P1",
			param2LabelKey = "Cheat.GrantBossCage.P2",
			param1Default = "1",
			param2Default = "",
		},
		{
			id = "SetHunterLevel",
			nameKey = "Cheat.SetHunterLevel.Name",
			descKey = "Cheat.SetHunterLevel.Desc",
			param1LabelKey = "Cheat.SetHunterLevel.P1",
			param2LabelKey = "Cheat.SetHunterLevel.P2",
			param1Default = "1",
			param2Default = "",
		},
		{
			id = "DamageMult",
			nameKey = "Cheat.DamageMult.Name",
			descKey = "Cheat.DamageMult.Desc",
			param1LabelKey = "Cheat.DamageMult.P1",
			param2LabelKey = "Cheat.DamageMult.P2",
			param1Default = "10",
			param2Default = "",
		},
		{
			id = "BossDebugTelegraph",
			nameKey = "Cheat.DebugTelegraph.Name",
			descKey = "Cheat.DebugTelegraph.Desc",
			param1LabelKey = "Cheat.DebugTelegraph.P1",
			param2LabelKey = "Cheat.DebugTelegraph.P2",
			param1Default = "1",
			param2Default = "1",
		},
		{
			id = "TriggerGymComedy",
			nameKey = "Cheat.TriggerGymComedy.Name",
			descKey = "Cheat.TriggerGymComedy.Desc",
			param1LabelKey = "Cheat.TriggerGymComedy.P1",
			param2LabelKey = "Cheat.TriggerGymComedy.P2",
			param1Default = "G08",
			param2Default = "",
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

-- Param 1 is the dealt-damage multiplier. 1 restores normal damage. Param 2 is unused.
function CheatRules.parseDamageMult(param1: unknown, _param2: unknown): (boolean, string?, DamageMultSpec?)
	local multText = readParam(param1)
	if multText == nil or multText == "" then
		return false, "InvalidParam", nil
	end
	local mult = tonumber(multText)
	if mult == nil or not isFinite(mult) or mult < CheatRules.MIN_DAMAGE_MULT or mult > CheatRules.MAX_DAMAGE_MULT then
		return false, "InvalidParam", nil
	end
	return true, nil, { mult = mult }
end

-- Scales a sanitized damage amount. A missing or invalid multiplier leaves the amount unchanged.
function CheatRules.applyDamageMult(amount: number, mult: number?): number
	if type(amount) ~= "number" or not isFinite(amount) or amount < 0 then
		return 0
	end
	if type(mult) ~= "number" or not isFinite(mult) or mult <= 0 then
		return amount
	end
	local scaled = amount * mult
	if not isFinite(scaled) or scaled < 0 then
		return 0
	end
	return scaled
end

-- Param 1 is the hunter level. Param 2 is unused so a leftover panel value cannot reject the grant.
function CheatRules.parseSetHunterLevel(param1: unknown, _param2: unknown): (boolean, string?, SetHunterLevelSpec?)
	local levelText = readParam(param1)
	if levelText == nil or levelText == "" then
		return false, "InvalidParam", nil
	end
	local level = tonumber(levelText)
	if
		level == nil
		or not isFinite(level)
		or level ~= math.floor(level)
		or level < CheatRules.MIN_HUNTER_LEVEL
		or level > CheatRules.MAX_HUNTER_LEVEL
	then
		return false, "InvalidParam", nil
	end
	return true, nil, { level = level }
end

-- Param 1 is the dungeon floor id (1-15). Param 2 is unused so a leftover panel value cannot reject the grant.
function CheatRules.parseGrantBossCage(param1: unknown, _param2: unknown): (boolean, string?, GrantBossCageSpec?)
	local floorText = readParam(param1)
	if floorText == nil or floorText == "" then
		return false, "InvalidParam", nil
	end
	local floor = tonumber(floorText)
	if
		floor == nil
		or not isFinite(floor)
		or floor ~= math.floor(floor)
		or floor < CheatRules.MIN_DUNGEON_FLOOR
		or floor > CheatRules.MAX_DUNGEON_FLOOR
	then
		return false, "InvalidParam", nil
	end
	return true, nil, { floor = floor }
end

-- Always grants the boss cage when the floor's boss is configured to drop one. Skips the live drop roll.
function CheatRules.resolveBossCageGrant(
	floor: number,
	floorsByNumber: { [number]: BossCageFloor },
	monstersById: { [number]: BossCageMonster }
): (boolean, string?, BossCageGrant?)
	if
		type(floor) ~= "number"
		or not isFinite(floor)
		or floor ~= math.floor(floor)
		or floor < CheatRules.MIN_DUNGEON_FLOOR
		or floor > CheatRules.MAX_DUNGEON_FLOOR
	then
		return false, "InvalidParam", nil
	end
	local floorCfg = floorsByNumber[floor]
	if floorCfg == nil or type(floorCfg.bossMonsterId) ~= "number" then
		return false, "UnknownDungeon", nil
	end
	local monster = monstersById[floorCfg.bossMonsterId]
	local eggId = if monster ~= nil then monster.eggDropId else nil
	local chance = if monster ~= nil then monster.eggDropChance else nil
	if
		monster == nil
		or type(eggId) ~= "number"
		or not isFinite(eggId)
		or eggId ~= math.floor(eggId)
		or eggId <= 0
		or type(chance) ~= "number"
		or not isFinite(chance)
		or chance <= 0
	then
		return false, "NoCageDrop", nil
	end
	return true, nil, { eggId = eggId, sourceFloor = floor }
end

local function parseToggle(token: string, defaultOn: boolean): boolean?
	if token == "" then
		return defaultOn
	end
	if token == "1" or token == "on" or token == "true" then
		return true
	end
	if token == "0" or token == "off" or token == "false" then
		return false
	end
	return nil
end

-- Param 1 enables the Studio ground overlay. Param 2 shows the timing HUD. Empty defaults to on.
function CheatRules.parseBossDebugTelegraph(
	param1: unknown,
	param2: unknown
): (boolean, string?, BossDebugTelegraphSpec?)
	local enabledText = readParam(param1)
	local timingText = readParam(param2)
	if enabledText == nil or timingText == nil then
		return false, "InvalidParam", nil
	end
	local enabled = parseToggle(enabledText, true)
	local showTiming = parseToggle(timingText, true)
	if enabled == nil or showTiming == nil then
		return false, "InvalidParam", nil
	end
	return true, nil, { enabled = enabled, showTiming = showTiming }
end

-- Param 1 selects a gym-comedy pattern. Param 2 is unused so a leftover panel value cannot reject the trigger.
function CheatRules.parseTriggerGymComedy(param1: unknown, _param2: unknown): (boolean, string?, TriggerGymComedySpec?)
	local token = readParam(param1)
	if token == nil or token == "" then
		return false, "InvalidParam", nil
	end
	local patternId: ("G02" | "G03" | "G01" | "G04" | "G06" | "G05" | "G07" | "G08")? = nil
	if token == "g02" or token == "2" or token == "mirror" then
		patternId = "G02"
	elseif token == "g03" or token == "3" or token == "squat" then
		patternId = "G03"
	elseif token == "g01" or token == "1" or token == "protein" then
		patternId = "G01"
	elseif token == "g04" or token == "4" or token == "kettlebell" or token == "kb" then
		patternId = "G04"
	elseif token == "g06" or token == "6" or token == "treadmill" or token == "tm" then
		patternId = "G06"
	elseif token == "g05" or token == "5" or token == "pushup" or token == "push-up" then
		patternId = "G05"
	elseif token == "g07" or token == "7" or token == "cheatday" or token == "cheat-day" or token == "food" then
		patternId = "G07"
	elseif token == "g08" or token == "8" or token == "flexbattle" or token == "flex-battle" or token == "flex" then
		patternId = "G08"
	end
	if patternId == nil then
		return false, "InvalidParam", nil
	end
	return true, nil, { patternId = patternId }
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
