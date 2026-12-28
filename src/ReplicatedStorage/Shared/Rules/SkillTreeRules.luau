--!strict
-- Skill-tree purchases and the combat modifiers they grant.
-- Every transition returns a new state table and does not mutate the caller's tables.
-- Active nodes never overlap the 11 equipment stats. Legacy combat multipliers stay at identity
-- so existing callers that still read attack speed, charge time, damage, crit, or gauge gain do not nil-error.

local SkillTreeRules = {}

SkillTreeRules.SKILL1_UNLOCK_LEVEL = 5
SkillTreeRules.SKILL2_UNLOCK_LEVEL = 10

export type WeaponType = "Greatsword" | "Hammer" | "DualBlades" | "Staff"
export type ScopeType = "All" | WeaponType
export type NodeShape = "Circle" | "Square" | "Diamond"
export type StatType =
	"BaseDamagePct"
	| "BaseHPPct"
	| "Skill1Unlock"
	| "Skill1MoveDistPct"
	| "Skill1CooldownReducePct"
	| "Skill1DamagePct"
	| "Skill2Unlock"
	| "Skill2RangePct"
	| "Skill2CooldownReducePct"
	| "Skill2DamagePct"
	| "DodgeCooldownReducePct"
	| "PartBreakPct"
	| "StunPct"
	| "MagicFindPct"
	| "SpecialDamagePct"
	| "KnockdownPct"
	| "OverdriveDurationPct"
	| "BossDamagePct"
	| "CritDamageAdd"

export type SkillNodeConfig = {
	id: number,
	weaponType: ScopeType,
	statType: StatType,
	valuePerRank: number,
	maxRank: number,
	prereqNodeId: number,
	unlockHunterLv: number?,
	costType: "Gold" | "SkillPoint",
	baseCost: number,
	costGrowth: number,
	tier: number?,
	nodeShape: NodeShape?,
	posX: number?,
	posY: number?,
	iconId: number?,
}

export type ReconciledSkillTree = {
	ranks: { [number]: number },
	spentPoints: number,
	remainingPoints: number,
	changed: boolean,
}

export type SkillTreeState = {
	hunterLevel: number?,
	skillPoints: number,
	gold: number,
	ranks: { [number]: number },
}

export type CombatModifiers = {
	attackSpeedMult: number,
	chargeTimeMult: number,
	damageMult: number,
	criRateAdd: number,
	gaugeGainMult: number,
	dodgeCooldownMult: number,
	skill1Unlocked: boolean,
	skill1MoveDistMult: number,
	skill1CooldownMult: number,
	skill1DamageMult: number,
	skill2Unlocked: boolean,
	skill2RangeMult: number,
	skill2CooldownMult: number,
	skill2DamageMult: number,
	partBreakMult: number,
	stunMult: number,
	magicFindBonus: number,
	hpMult: number,
	baseDamagePct: number,
	baseHpPct: number,
	specialDamagePct: number,
	knockdownPct: number,
	overdriveDurationPct: number,
	bossDamagePct: number,
	critDamageAdd: number,
}

local STAT_TYPES: { [string]: boolean } = {
	BaseDamagePct = true,
	BaseHPPct = true,
	Skill1Unlock = true,
	Skill1MoveDistPct = true,
	Skill1CooldownReducePct = true,
	Skill1DamagePct = true,
	Skill2Unlock = true,
	Skill2RangePct = true,
	Skill2CooldownReducePct = true,
	Skill2DamagePct = true,
	DodgeCooldownReducePct = true,
	PartBreakPct = true,
	StunPct = true,
	MagicFindPct = true,
	SpecialDamagePct = true,
	KnockdownPct = true,
	OverdriveDurationPct = true,
	BossDamagePct = true,
	CritDamageAdd = true,
}

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function hunterLevelOf(state: SkillTreeState): number
	local level = state.hunterLevel
	if isFinite(level) then
		return level :: number
	end
	return 1
end

local function requiredHunterLevel(node: SkillNodeConfig): number
	local level = node.unlockHunterLv
	if isFinite(level) then
		return level :: number
	end
	return 1
end

local function clampFinite(value: number, minValue: number, maxValue: number, fallback: number): number
	if not isFinite(value) then
		return fallback
	end
	return math.clamp(value, minValue, maxValue)
end

function SkillTreeRules.getUpgradeCost(node: SkillNodeConfig, currentRank: number): number
	local rank = currentRank
	if rank ~= rank or rank == math.huge or rank == -math.huge then
		rank = 0
	end
	local growth = node.costGrowth
	if growth ~= growth or growth == math.huge or growth == -math.huge then
		growth = 1
	end
	local cost = math.floor(node.baseCost * (growth ^ rank) + 0.5)
	if node.baseCost > 0 and cost < 1 then
		return 1
	end
	return cost
end

local function cloneState(state: SkillTreeState): SkillTreeState
	local ranks: { [number]: number } = {}
	for nodeId, rank in state.ranks do
		ranks[nodeId] = rank
	end
	return {
		hunterLevel = state.hunterLevel,
		skillPoints = state.skillPoints,
		gold = state.gold,
		ranks = ranks,
	}
end

function SkillTreeRules.canUpgrade(
	state: SkillTreeState,
	nodes: { [number]: SkillNodeConfig },
	nodeId: number
): (boolean, string?)
	local node = nodes[nodeId]
	if node == nil then
		return false, "UnknownNode"
	end
	local current = state.ranks[nodeId] or 0
	if current >= node.maxRank then
		return false, "MaxRank"
	end
	if hunterLevelOf(state) < requiredHunterLevel(node) then
		return false, "HunterLevelTooLow"
	end
	if node.prereqNodeId > 0 and (state.ranks[node.prereqNodeId] or 0) < 1 then
		return false, "MissingPrerequisite"
	end
	local cost = SkillTreeRules.getUpgradeCost(node, current)
	if node.costType == "SkillPoint" and state.skillPoints < cost then
		return false, "InsufficientSkillPoints"
	end
	if node.costType == "Gold" and state.gold < cost then
		return false, "InsufficientGold"
	end
	return true, nil
end

function SkillTreeRules.upgrade(
	state: SkillTreeState,
	nodes: { [number]: SkillNodeConfig },
	nodeId: number
): (boolean, SkillTreeState | string)
	local ok, reason = SkillTreeRules.canUpgrade(state, nodes, nodeId)
	if not ok then
		return false, reason or "UnknownNode"
	end
	local node = nodes[nodeId]
	local current = state.ranks[nodeId] or 0
	local cost = SkillTreeRules.getUpgradeCost(node, current)
	local nextState = cloneState(state)
	if node.costType == "SkillPoint" then
		nextState.skillPoints -= cost
	elseif node.costType == "Gold" then
		nextState.gold -= cost
	end
	nextState.ranks[nodeId] = current + 1
	return true, nextState
end

function SkillTreeRules.computeModifiers(
	ranks: { [number]: number },
	nodes: { [number]: SkillNodeConfig },
	weaponType: WeaponType,
	hunterLevel: number?
): CombatModifiers
	local sums: { [string]: number } = {
		BaseDamagePct = 0,
		BaseHPPct = 0,
		Skill1Unlock = 0,
		Skill1MoveDistPct = 0,
		Skill1CooldownReducePct = 0,
		Skill1DamagePct = 0,
		Skill2Unlock = 0,
		Skill2RangePct = 0,
		Skill2CooldownReducePct = 0,
		Skill2DamagePct = 0,
		DodgeCooldownReducePct = 0,
		PartBreakPct = 0,
		StunPct = 0,
		MagicFindPct = 0,
		SpecialDamagePct = 0,
		KnockdownPct = 0,
		OverdriveDurationPct = 0,
		BossDamagePct = 0,
		CritDamageAdd = 0,
	}
	local skill1Unlocked = false
	local skill2Unlocked = false

	for _, node in nodes do
		if node.weaponType == "All" or node.weaponType == weaponType then
			if STAT_TYPES[node.statType] then
				local rank = ranks[node.id] or 0
				if not isFinite(rank) or rank < 0 then
					rank = 0
				elseif rank > node.maxRank then
					rank = node.maxRank
				end
				local gain = node.valuePerRank * rank
				if isFinite(gain) then
					sums[node.statType] += gain
				end
				if node.statType == "Skill1Unlock" and rank >= 1 then
					skill1Unlocked = true
				elseif node.statType == "Skill2Unlock" and rank >= 1 then
					skill2Unlocked = true
				end
			end
		end
	end

	local dodge = 1 - sums.DodgeCooldownReducePct
	if not isFinite(dodge) then
		dodge = 1
	end
	local partBreak = 1 + sums.PartBreakPct
	if not isFinite(partBreak) then
		partBreak = 1
	end
	local stun = 1 + sums.StunPct
	if not isFinite(stun) then
		stun = 1
	end
	if isFinite(hunterLevel) then
		local level = hunterLevel :: number
		skill1Unlocked = level >= SkillTreeRules.SKILL1_UNLOCK_LEVEL
		skill2Unlocked = level >= SkillTreeRules.SKILL2_UNLOCK_LEVEL
	end

	local baseDamagePct = sums.BaseDamagePct
	if not isFinite(baseDamagePct) then
		baseDamagePct = 0
	end
	local baseHpPct = sums.BaseHPPct
	if not isFinite(baseHpPct) then
		baseHpPct = 0
	end

	return {
		attackSpeedMult = 1,
		chargeTimeMult = 1,
		damageMult = clampFinite(1 + baseDamagePct, 1, 5, 1),
		criRateAdd = 0,
		gaugeGainMult = 1,
		dodgeCooldownMult = math.max(0.30, dodge),
		skill1Unlocked = skill1Unlocked,
		skill1MoveDistMult = clampFinite(1 + sums.Skill1MoveDistPct, 1, 1.35, 1),
		skill1CooldownMult = clampFinite(1 - sums.Skill1CooldownReducePct, 0.65, 1, 1),
		skill1DamageMult = clampFinite(1 + sums.Skill1DamagePct, 1, 2, 1),
		skill2Unlocked = skill2Unlocked,
		skill2RangeMult = clampFinite(1 + sums.Skill2RangePct, 1, 1.30, 1),
		skill2CooldownMult = clampFinite(1 - sums.Skill2CooldownReducePct, 0.65, 1, 1),
		skill2DamageMult = clampFinite(1 + sums.Skill2DamagePct, 1, 2, 1),
		partBreakMult = partBreak,
		stunMult = stun,
		magicFindBonus = 0,
		hpMult = clampFinite(1 + baseHpPct, 1, 5, 1),
		baseDamagePct = baseDamagePct,
		baseHpPct = baseHpPct,
		specialDamagePct = if isFinite(sums.SpecialDamagePct) then sums.SpecialDamagePct else 0,
		knockdownPct = if isFinite(sums.KnockdownPct) then sums.KnockdownPct else 0,
		overdriveDurationPct = if isFinite(sums.OverdriveDurationPct) then sums.OverdriveDurationPct else 0,
		bossDamagePct = if isFinite(sums.BossDamagePct) then sums.BossDamagePct else 0,
		critDamageAdd = if isFinite(sums.CritDamageAdd) then sums.CritDamageAdd else 0,
	}
end

local function earnedBudget(totalEarnedPoints: number): number
	if not isFinite(totalEarnedPoints) then
		return 0
	end
	return math.max(0, math.floor(totalEarnedPoints))
end

local function nodeRankCost(node: SkillNodeConfig, rank: number): number
	local total = 0
	for step = 0, rank - 1 do
		local cost = SkillTreeRules.getUpgradeCost(node, step)
		if isFinite(cost) and cost > 0 then
			total += cost
		end
	end
	return total
end

local function sortedNumericIds(map: { [any]: any }): { number }
	local ids: { number } = {}
	for key in map do
		if type(key) == "number" and isFinite(key) then
			table.insert(ids, key)
		end
	end
	table.sort(ids)
	return ids
end

function SkillTreeRules.reconcileRanks(
	rawRanks: { [number]: number },
	nodes: { [number]: SkillNodeConfig },
	hunterLevel: number,
	totalEarnedPoints: number
): ReconciledSkillTree
	local level = if isFinite(hunterLevel) then math.floor(hunterLevel) else 1
	local budget = if isFinite(totalEarnedPoints) then totalEarnedPoints else 0
	local clean: { [number]: number } = {}
	local spent = 0
	local changed = false

	for _, nodeId in sortedNumericIds(rawRanks) do
		local node = nodes[nodeId]
		local rank = rawRanks[nodeId]
		if node == nil or type(rank) ~= "number" or not isFinite(rank) or rank <= 0 then
			changed = true
			continue
		end
		local whole = math.floor(rank)
		if whole ~= rank or whole < 1 then
			changed = true
		end
		if whole < 1 then
			continue
		end
		if level < requiredHunterLevel(node) then
			changed = true
			continue
		end
		if whole > node.maxRank then
			whole = node.maxRank
			changed = true
		end
		if whole < 1 then
			changed = true
			continue
		end
		clean[nodeId] = whole
		spent += nodeRankCost(node, whole)
	end

	for key in rawRanks do
		if type(key) ~= "number" then
			changed = true
			break
		end
	end

	if spent > budget then
		changed = true
		local ids = sortedNumericIds(clean)
		local index = #ids
		while spent > budget and index >= 1 do
			local nodeId = ids[index]
			local node = nodes[nodeId]
			local rank = clean[nodeId]
			if node == nil or rank == nil or rank <= 0 then
				index -= 1
				continue
			end
			local lastCost = SkillTreeRules.getUpgradeCost(node, rank - 1)
			if not isFinite(lastCost) or lastCost < 0 then
				lastCost = 0
			end
			rank -= 1
			spent -= lastCost
			if spent < 0 then
				spent = 0
			end
			if rank <= 0 then
				clean[nodeId] = nil
				index -= 1
			else
				clean[nodeId] = rank
			end
		end
	end

	return {
		ranks = clean,
		spentPoints = spent,
		remainingPoints = math.max(0, budget - spent),
		changed = changed,
	}
end

function SkillTreeRules.applySnapshot(
	hunterLevel: number,
	totalEarnedPoints: number,
	nodes: { [number]: SkillNodeConfig },
	proposedRanks: { [number]: number }
): (boolean, ReconciledSkillTree | string)
	if type(proposedRanks) ~= "table" then
		return false, "InvalidPayload"
	end
	for key in proposedRanks do
		if type(key) ~= "number" then
			return false, "UnknownNode"
		end
	end

	local level = if isFinite(hunterLevel) then math.floor(hunterLevel) else 0
	local clean: { [number]: number } = {}
	local totalCost = 0
	for _, nodeId in sortedNumericIds(proposedRanks) do
		local node = nodes[nodeId]
		if node == nil then
			return false, "UnknownNode"
		end
		local rank = proposedRanks[nodeId]
		if type(rank) ~= "number" or not isFinite(rank) or rank < 0 or rank % 1 ~= 0 then
			return false, "InvalidRank"
		end
		if rank == 0 then
			continue
		end
		if rank > node.maxRank then
			return false, "MaxRank"
		end
		if level < requiredHunterLevel(node) then
			return false, "HunterLevelTooLow"
		end
		if node.prereqNodeId > 0 and (proposedRanks[node.prereqNodeId] or 0) < 1 then
			return false, "MissingPrerequisite"
		end
		clean[nodeId] = rank
		totalCost += nodeRankCost(node, rank)
	end

	local budget = earnedBudget(totalEarnedPoints)
	if totalCost > budget then
		return false, "InsufficientSkillPoints"
	end
	return true,
		{
			ranks = clean,
			spentPoints = totalCost,
			remainingPoints = budget - totalCost,
			changed = true,
		}
end

function SkillTreeRules.resetRanks(totalEarnedPoints: number): ReconciledSkillTree
	return {
		ranks = {},
		spentPoints = 0,
		remainingPoints = earnedBudget(totalEarnedPoints),
		changed = true,
	}
end

return SkillTreeRules
