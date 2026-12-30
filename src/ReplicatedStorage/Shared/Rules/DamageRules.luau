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

export type ConditionalSkillInput = {
	moveKey: string, -- "Special" (Q), "Skill1" (E), "Skill2" (R), or normal move
	bossPhase: string?,
	bossDamageState: string?,
	startDistanceStuds: number?, -- attacker to boss at skill cast start
	hitPartId: string?,
	partAlreadyBroken: boolean?,
}

export type ConditionalSkillTag = "None" | "BurstFinisher" | "GapClose" | "TailBreaker"

export type ConditionalSkillBonus = {
	hpDamageMult: number, -- [1.0, 1.45]
	partBreakMult: number, -- [1.0, 2.0]
	bonusTag: ConditionalSkillTag,
}

DamageRules.MAX_SKILL_HP_MULT = 1.45
DamageRules.MAX_SKILL_PART_BREAK_MULT = 2.0
DamageRules.MAX_COMBINED_EXTERNAL_MULT = 1.85
DamageRules.BURST_FINISHER_MULT = 1.35
DamageRules.GAP_CLOSE_MULT = 1.30
DamageRules.GAP_CLOSE_MIN_DIST = 12
DamageRules.TAIL_BREAKER_MULT = 2.0

local function skillBonus(hpMult: number, partMult: number, tag: ConditionalSkillTag): ConditionalSkillBonus
	return {
		hpDamageMult = math.clamp(hpMult, 1.0, DamageRules.MAX_SKILL_HP_MULT),
		partBreakMult = math.clamp(partMult, 1.0, DamageRules.MAX_SKILL_PART_BREAK_MULT),
		bonusTag = tag,
	}
end

function DamageRules.isBurstWindow(bossPhase: string?, bossDamageState: string?): boolean
	return bossPhase == "KnockedDown" or bossPhase == "Stunned" or bossDamageState == "GroggyExpose"
end

function DamageRules.computeConditionalSkillBonus(input: ConditionalSkillInput): ConditionalSkillBonus
	if type(input) ~= "table" then
		return skillBonus(1.0, 1.0, "None")
	end
	local moveKey = input.moveKey
	if moveKey == "Special" then
		if DamageRules.isBurstWindow(input.bossPhase, input.bossDamageState) then
			return skillBonus(DamageRules.BURST_FINISHER_MULT, 1.0, "BurstFinisher")
		end
	elseif moveKey == "Skill1" then
		local distance = input.startDistanceStuds
		if finitePositive(distance) and (distance :: number) >= DamageRules.GAP_CLOSE_MIN_DIST then
			return skillBonus(DamageRules.GAP_CLOSE_MULT, 1.0, "GapClose")
		end
	elseif moveKey == "Skill2" then
		local broken: any = input.partAlreadyBroken
		if input.hitPartId == "Tail" and (broken == nil or broken == false) then
			return skillBonus(1.0, DamageRules.TAIL_BREAKER_MULT, "TailBreaker")
		end
	end
	return skillBonus(1.0, 1.0, "None")
end

-- Share of a skill bonus left once boss-side multipliers (groggy, weaken, just dodge) are counted.
-- Never drops below 1.0, so an already-capped external multiplier is left untouched.
function DamageRules.capSkillBonusMult(skillMult: number?, externalMult: number?): number
	if not finitePositive(skillMult) or (skillMult :: number) <= 1 then
		return 1.0
	end
	local external = if finitePositive(externalMult) then math.max(1.0, externalMult :: number) else 1.0
	local capped = math.min(skillMult :: number, DamageRules.MAX_SKILL_HP_MULT)
	return math.max(1.0, math.min(capped, DamageRules.MAX_COMBINED_EXTERNAL_MULT / external))
end

return DamageRules
