--!strict
-- Pure Luau Golden Example: Combat damage rules (zero Roblox engine dependency)
-- Demonstrates how WildHunter separates pure domain logic for instant Lune unit testing.

local DamageRules = {}

export type HitContext = {
	baseAttack: number,
	motionValue: number,
	idlePowerMultiplier: number?,
	weakPointMultiplier: number?,
	isCritical: boolean?,
	critMultiplier: number?,
	targetDefense: number?,
	targetHasIFrame: boolean?,
	defenseConstant: number?,
}

export type HitResult = {
	evaded: boolean,
	damage: number,
	isCritical: boolean,
}

local DEFAULT_CRIT_MULTIPLIER = 1.5
local DEFENSE_CONSTANT = 100

local function finitePositive(value: number?): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

function DamageRules.calculateHit(ctx: HitContext): HitResult
	if ctx.targetHasIFrame then
		return {
			evaded = true,
			damage = 0,
			isCritical = false,
		}
	end

	local attack = math.max(0, ctx.baseAttack)
	local motion = math.max(0, ctx.motionValue)
	local idleMult = math.max(0, ctx.idlePowerMultiplier or 1)
	local weakMult = math.max(0, ctx.weakPointMultiplier or 1)
	local isCrit = ctx.isCritical == true
	local critMult = if isCrit then math.max(1, ctx.critMultiplier or DEFAULT_CRIT_MULTIPLIER) else 1
	local defense = math.max(0, ctx.targetDefense or 0)
	local k = if finitePositive(ctx.defenseConstant) then ctx.defenseConstant :: number else DEFENSE_CONSTANT

	local mitigation = k / (k + defense)
	local raw = attack * motion * idleMult * weakMult * critMult * mitigation
	local finalDamage = if raw > 0 then math.max(1, math.floor(raw + 0.5)) else 0

	return {
		evaded = false,
		damage = finalDamage,
		isCritical = isCrit,
	}
end

return DamageRules
