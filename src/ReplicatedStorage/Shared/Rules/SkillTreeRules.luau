--!strict
-- Skill-tree purchases and the combat modifiers they grant.
-- Every transition returns a new state table and does not mutate the caller's tables.

local SkillTreeRules = {}

export type WeaponType = "Greatsword" | "Hammer" | "DualBlades" | "Staff"
export type ScopeType = "All" | WeaponType
export type StatType =
	"AttackSpeedPct"
	| "ChargeTimeReducePct"
	| "DamagePct"
	| "DodgeCooldownReducePct"
	| "CriRateAdd"
	| "GaugeGainPct"

export type SkillNodeConfig = {
	id: number,
	weaponType: ScopeType,
	statType: StatType,
	valuePerRank: number,
	maxRank: number,
	prereqNodeId: number,
	costType: "Gold" | "SkillPoint",
	baseCost: number,
	costGrowth: number,
}

export type SkillTreeState = {
	skillPoints: number,
	gold: number,
	ranks: { [number]: number },
}

export type CombatModifiers = {
	attackSpeedMult: number,
	chargeTimeMult: number,
	damageMult: number,
	dodgeCooldownMult: number,
	criRateAdd: number,
	gaugeGainMult: number,
}

local STAT_TYPES: { [string]: boolean } = {
	AttackSpeedPct = true,
	ChargeTimeReducePct = true,
	DamagePct = true,
	DodgeCooldownReducePct = true,
	CriRateAdd = true,
	GaugeGainPct = true,
}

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
	weaponType: WeaponType
): CombatModifiers
	local sums: { [string]: number } = {
		AttackSpeedPct = 0,
		ChargeTimeReducePct = 0,
		DamagePct = 0,
		DodgeCooldownReducePct = 0,
		CriRateAdd = 0,
		GaugeGainPct = 0,
	}

	for _, node in nodes do
		if node.weaponType == "All" or node.weaponType == weaponType then
			if STAT_TYPES[node.statType] then
				local rank = ranks[node.id] or 0
				if rank < 0 then
					rank = 0
				elseif rank > node.maxRank then
					rank = node.maxRank
				end
				sums[node.statType] += node.valuePerRank * rank
			end
		end
	end

	return {
		attackSpeedMult = math.max(0.5, 1 + sums.AttackSpeedPct),
		chargeTimeMult = math.max(0.25, 1 - sums.ChargeTimeReducePct),
		damageMult = 1 + sums.DamagePct,
		dodgeCooldownMult = math.max(0.30, 1 - sums.DodgeCooldownReducePct),
		criRateAdd = sums.CriRateAdd,
		gaugeGainMult = 1 + sums.GaugeGainPct,
	}
end

return SkillTreeRules
