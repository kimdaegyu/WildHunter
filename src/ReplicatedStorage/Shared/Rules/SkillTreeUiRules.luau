--!strict
-- Draft state, constellation geometry, and spendable-point checks for the fixed skill board.
-- Pure Luau: no Roblox globals. Rank changes return a new session and do not mutate the input.

local loadModule = require :: any
local SkillTreeRules = if script then require((script.Parent :: any).SkillTreeRules) else loadModule("./SkillTreeRules")
local HunterLevelRules = if script
	then require((script.Parent :: any).HunterLevelRules)
	else loadModule("./HunterLevelRules")

local SkillTreeUiRules = {}

export type DraftSession = {
	hunterLevel: number,
	totalEarnedPoints: number,
	committedRanks: { [number]: number },
	draftRanks: { [number]: number },
	selectedNodeId: number?,
	inDungeon: boolean,
}

export type DraftSummary = {
	usedCommitted: number,
	usedDraft: number,
	freePoints: number,
	pendingAdded: number,
	pendingChangedCount: number,
	isDirty: boolean,
	canApply: boolean,
	canReset: boolean,
}

export type NodeVisualState = "Locked" | "Available" | "Invested" | "Maxed"

export type NodeViewModel = {
	nodeId: number,
	committedRank: number,
	draftRank: number,
	maxRank: number,
	delta: number,
	unlockHunterLv: number,
	unlocked: boolean,
	visualState: NodeVisualState,
	canIncrement: boolean,
	canDecrement: boolean,
	currentEffectPct: number,
	draftEffectPct: number,
	nextEffectPct: number?,
	nextCost: number,
}

export type HubModel = {
	tier: number,
	unlockHunterLv: number,
	posX: number,
	posY: number,
	unlocked: boolean,
}

export type BranchSegment = {
	fromX: number,
	fromY: number,
	toX: number,
	toY: number,
	lit: boolean,
	kind: "Spine" | "Branch",
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function wholeLevel(value: any): number
	if not isFinite(value) or value <= 0 then
		return 1
	end
	return math.max(1, math.floor(value))
end

local function wholePoints(value: any): number
	if not isFinite(value) or value <= 0 then
		return 0
	end
	return math.floor(value)
end

local function wholeRank(value: any): number
	if not isFinite(value) or value <= 0 then
		return 0
	end
	return math.floor(value)
end

local function nodeTier(node: any): number
	local tier = node.tier
	if not isFinite(tier) then
		return 1
	end
	return math.max(1, math.floor(tier))
end

local function nodeUnlock(node: any): number
	local level = node.unlockHunterLv
	if not isFinite(level) or level <= 0 then
		return 1
	end
	return math.floor(level)
end

local function nodeMax(node: any): number
	local maxRank = node.maxRank
	if not isFinite(maxRank) or maxRank <= 0 then
		return 0
	end
	return math.floor(maxRank)
end

local function nodePos(node: any, key: string, fallback: number): number
	local value = node[key]
	if not isFinite(value) then
		return fallback
	end
	return value
end

local function upgradeCost(node: any, rank: number): number
	if not isFinite(node.baseCost) or not isFinite(node.costGrowth) then
		return 0
	end
	local cost = SkillTreeRules.getUpgradeCost(node :: any, rank)
	if not isFinite(cost) or cost <= 0 then
		return 0
	end
	return math.floor(cost)
end

local function rankCost(node: any, rank: number): number
	local total = 0
	local steps = wholeRank(rank)
	local maxRank = nodeMax(node)
	if maxRank > 0 and steps > maxRank then
		steps = maxRank
	end
	for step = 0, steps - 1 do
		total += upgradeCost(node, step)
	end
	return total
end

local function cloneRanks(ranks: any): { [number]: number }
	local copy: { [number]: number } = {}
	if type(ranks) ~= "table" then
		return copy
	end
	for key, rank in ranks :: { [any]: any } do
		if type(key) == "number" then
			local whole = wholeRank(rank)
			if whole > 0 then
				copy[key] = whole
			end
		end
	end
	return copy
end

local function cloneSession(session: DraftSession): DraftSession
	return {
		hunterLevel = session.hunterLevel,
		totalEarnedPoints = session.totalEarnedPoints,
		committedRanks = cloneRanks(session.committedRanks),
		draftRanks = cloneRanks(session.draftRanks),
		selectedNodeId = session.selectedNodeId,
		inDungeon = session.inDungeon,
	}
end

local function eachNode(nodes: { [number]: any }, visit: (number, any) -> ())
	for key, node in nodes do
		if type(key) == "number" and type(node) == "table" then
			visit(key, node)
		end
	end
end

local function spentPoints(ranks: { [number]: number }, nodes: { [number]: any }): number
	local total = 0
	eachNode(nodes, function(nodeId: number, node: any)
		total += rankCost(node, ranks[nodeId] or 0)
	end)
	return total
end

local function lowestTierNodeId(nodes: { [number]: any }): number?
	local bestId: number? = nil
	local bestTier = math.huge
	eachNode(nodes, function(nodeId: number, node: any)
		local tier = nodeTier(node)
		if bestId == nil or tier < bestTier or (tier == bestTier and nodeId < (bestId :: number)) then
			bestTier = tier
			bestId = nodeId
		end
	end)
	return bestId
end

local function cappedRank(node: any, rank: number): number
	local whole = wholeRank(rank)
	local maxRank = nodeMax(node)
	if maxRank > 0 and whole > maxRank then
		return maxRank
	end
	return whole
end

function SkillTreeUiRules.createDraft(
	hunterLevel: number,
	totalEarnedPoints: number,
	committedRanks: { [number]: number },
	nodes: { [number]: any },
	inDungeon: boolean,
	preferredSelectedId: number?
): DraftSession
	local committed = cloneRanks(committedRanks)
	local selected = preferredSelectedId
	if type(selected) ~= "number" or nodes[selected] == nil then
		selected = lowestTierNodeId(nodes)
	end
	return {
		hunterLevel = wholeLevel(hunterLevel),
		totalEarnedPoints = wholePoints(totalEarnedPoints),
		committedRanks = committed,
		draftRanks = cloneRanks(committed),
		selectedNodeId = selected,
		inDungeon = inDungeon == true,
	}
end

local function freePointsOf(session: DraftSession, nodes: { [number]: any }): number
	return math.max(0, wholePoints(session.totalEarnedPoints) - spentPoints(session.draftRanks, nodes))
end

function SkillTreeUiRules.increment(session: DraftSession, nodes: { [number]: any }, nodeId: number): DraftSession
	local node = nodes[nodeId]
	if type(node) ~= "table" or session.inDungeon then
		return session
	end
	if session.hunterLevel < nodeUnlock(node) then
		return session
	end
	local draft = cappedRank(node, session.draftRanks[nodeId] or 0)
	if draft >= nodeMax(node) then
		return session
	end
	if freePointsOf(session, nodes) < upgradeCost(node, draft) then
		return session
	end
	local nextSession = cloneSession(session)
	nextSession.draftRanks[nodeId] = draft + 1
	return nextSession
end

function SkillTreeUiRules.decrement(session: DraftSession, nodes: { [number]: any }, nodeId: number): DraftSession
	local node = nodes[nodeId]
	if type(node) ~= "table" or session.inDungeon then
		return session
	end
	local draft = cappedRank(node, session.draftRanks[nodeId] or 0)
	if draft <= 0 then
		return session
	end
	local nextSession = cloneSession(session)
	local nextRank = draft - 1
	if nextRank > 0 then
		nextSession.draftRanks[nodeId] = nextRank
	else
		nextSession.draftRanks[nodeId] = nil
	end
	return nextSession
end

function SkillTreeUiRules.discardDraft(session: DraftSession): DraftSession
	local nextSession = cloneSession(session)
	nextSession.draftRanks = cloneRanks(session.committedRanks)
	return nextSession
end

function SkillTreeUiRules.summarize(session: DraftSession, nodes: { [number]: any }): DraftSummary
	local usedCommitted = spentPoints(session.committedRanks, nodes)
	local usedDraft = spentPoints(session.draftRanks, nodes)
	local pendingAdded = 0
	local pendingChangedCount = 0
	eachNode(nodes, function(nodeId: number, node: any)
		local committed = cappedRank(node, session.committedRanks[nodeId] or 0)
		local draft = cappedRank(node, session.draftRanks[nodeId] or 0)
		local delta = draft - committed
		if delta > 0 then
			pendingAdded += delta
		end
		local changed = delta
		if changed < 0 then
			changed = -changed
		end
		pendingChangedCount += changed
	end)
	local isDirty = pendingChangedCount > 0
	return {
		usedCommitted = usedCommitted,
		usedDraft = usedDraft,
		freePoints = math.max(0, wholePoints(session.totalEarnedPoints) - usedDraft),
		pendingAdded = pendingAdded,
		pendingChangedCount = pendingChangedCount,
		isDirty = isDirty,
		canApply = not session.inDungeon and isDirty,
		canReset = not session.inDungeon and usedCommitted > 0,
	}
end

function SkillTreeUiRules.getNodeViewModel(
	session: DraftSession,
	nodes: { [number]: any },
	nodeId: number
): NodeViewModel?
	local node = nodes[nodeId]
	if type(node) ~= "table" then
		return nil
	end
	local maxRank = nodeMax(node)
	local committed = cappedRank(node, session.committedRanks[nodeId] or 0)
	local draft = cappedRank(node, session.draftRanks[nodeId] or 0)
	local unlockHunterLv = nodeUnlock(node)
	local unlocked = session.hunterLevel >= unlockHunterLv
	local valuePerRank = node.valuePerRank
	if not isFinite(valuePerRank) then
		valuePerRank = 0
	end
	local visualState: NodeVisualState = "Available"
	if not unlocked then
		visualState = "Locked"
	elseif maxRank > 0 and draft >= maxRank then
		visualState = "Maxed"
	elseif draft > 0 then
		visualState = "Invested"
	end
	local freePoints = freePointsOf(session, nodes)
	local nextCost = if draft < maxRank then upgradeCost(node, draft) else 0
	local nextEffectPct = if draft < maxRank then (draft + 1) * valuePerRank * 100 else nil
	return {
		nodeId = nodeId,
		committedRank = committed,
		draftRank = draft,
		maxRank = maxRank,
		delta = draft - committed,
		unlockHunterLv = unlockHunterLv,
		unlocked = unlocked,
		visualState = visualState,
		canIncrement = not session.inDungeon and unlocked and draft < maxRank and freePoints >= nextCost,
		canDecrement = not session.inDungeon and draft > 0,
		currentEffectPct = committed * valuePerRank * 100,
		draftEffectPct = draft * valuePerRank * 100,
		nextEffectPct = nextEffectPct,
		nextCost = if draft < maxRank then nextCost else 0,
	}
end

-- Mobile Y bands keep every node and label above the floating inspect drawer (which starts at Y >= 0.78).
SkillTreeUiRules.MOBILE_TOP_Y = 0.18
SkillTreeUiRules.MOBILE_SPINE_Y = 0.43
SkillTreeUiRules.MOBILE_BOTTOM_Y = 0.66
SkillTreeUiRules.MOBILE_DRAWER_TOP_Y = 0.78
SkillTreeUiRules.SCROLL_BAR_THICKNESS = 0

function SkillTreeUiRules.computeBoardCanvasScale(hubCount: number, isMobile: boolean): number
	local count = if isFinite(hubCount) then math.max(1, math.floor(hubCount)) else 1
	if count <= 5 then
		return 1.0
	end
	local perHub = if isMobile then 0.21 else 0.195
	return math.max(1.0, math.floor(count * perHub * 100 + 0.5) / 100)
end

local function remapMobileY(posY: number): number
	if posY < 0.5 - 1e-6 then
		return SkillTreeUiRules.MOBILE_TOP_Y
	elseif posY > 0.5 + 1e-6 then
		return SkillTreeUiRules.MOBILE_BOTTOM_Y
	end
	return SkillTreeUiRules.MOBILE_SPINE_Y
end

function SkillTreeUiRules.getLayoutPos(node: any, isMobile: boolean): (number, number)
	local posX = nodePos(node, "posX", 0.5)
	local posY = nodePos(node, "posY", 0.5)
	if isMobile then
		return posX, remapMobileY(posY)
	end
	return posX, posY
end

-- Total SP ever earned. A fresh or un-reconciled snapshot (free 0, used 0) must never show 0 at Hunter Lv 1+.
function SkillTreeUiRules.resolveTotalEarnedPoints(
	hunterLevel: number,
	snapshotSkillPoints: number,
	usedCommitted: number,
	hunterLevelsByLevel: { [number]: any }?
): number
	local level = wholeLevel(hunterLevel)
	local fromSnapshot = wholePoints(snapshotSkillPoints) + wholePoints(usedCommitted)
	if fromSnapshot > 0 then
		return fromSnapshot
	end
	local fromTable = level
	if type(hunterLevelsByLevel) == "table" and next(hunterLevelsByLevel) ~= nil then
		fromTable = HunterLevelRules.getTotalEarnedSkillPoints(level, hunterLevelsByLevel :: any)
	end
	return math.max(1, fromSnapshot, fromTable)
end

function SkillTreeUiRules.buildConstellation(
	nodes: { [number]: any },
	hunterLevel: number,
	draftRanks: { [number]: number },
	isMobile: boolean?
): ({ HubModel }, { BranchSegment })
	local mobile = isMobile == true
	local level = wholeLevel(hunterLevel)
	local groups: { [number]: { any } } = {}
	local tiers: { number } = {}
	eachNode(nodes, function(_nodeId: number, node: any)
		local tier = nodeTier(node)
		local bucket = groups[tier]
		if bucket == nil then
			bucket = {}
			groups[tier] = bucket
			table.insert(tiers, tier)
		end
		table.insert(bucket, node)
	end)
	table.sort(tiers)

	local hubs: { HubModel } = {}
	for _, tier in tiers do
		local bucket = groups[tier]
		local sumX = 0
		local minUnlock = math.huge
		for _, node in bucket do
			sumX += nodePos(node, "posX", 0.5)
			local unlock = nodeUnlock(node)
			if unlock < minUnlock then
				minUnlock = unlock
			end
		end
		if minUnlock == math.huge then
			minUnlock = 1
		end
		table.insert(hubs, {
			tier = tier,
			unlockHunterLv = minUnlock,
			posX = if #bucket > 0 then sumX / #bucket else 0.5,
			posY = if mobile then SkillTreeUiRules.MOBILE_SPINE_Y else 0.50,
			unlocked = level >= minUnlock,
		})
	end

	local segments: { BranchSegment } = {}
	for index = 1, #hubs - 1 do
		local fromHub = hubs[index]
		local toHub = hubs[index + 1]
		table.insert(segments, {
			fromX = fromHub.posX,
			fromY = fromHub.posY,
			toX = toHub.posX,
			toY = toHub.posY,
			lit = toHub.unlocked,
			kind = "Spine",
		})
	end

	for hubIndex, tier in tiers do
		local hub = hubs[hubIndex]
		local bucket = groups[tier]
		table.sort(bucket, function(a: any, b: any)
			local aId = if type(a.id) == "number" then a.id else 0
			local bId = if type(b.id) == "number" then b.id else 0
			return aId < bId
		end)
		for _, node in bucket do
			local rank = 0
			if type(draftRanks) == "table" then
				rank = wholeRank(draftRanks[node.id])
			end
			local nodeX, nodeY = SkillTreeUiRules.getLayoutPos(node, mobile)
			table.insert(segments, {
				fromX = hub.posX,
				fromY = hub.posY,
				toX = nodeX,
				toY = nodeY,
				lit = rank > 0,
				kind = "Branch",
			})
		end
	end

	return hubs, segments
end

function SkillTreeUiRules.hasSpendablePoints(
	hunterLevel: number,
	freePoints: number,
	committedRanks: { [number]: number },
	nodes: { [number]: any }
): boolean
	local points = wholePoints(freePoints)
	if points <= 0 then
		return false
	end
	local level = wholeLevel(hunterLevel)
	local ranks = if type(committedRanks) == "table" then committedRanks else {}
	local found = false
	eachNode(nodes, function(nodeId: number, node: any)
		if found then
			return
		end
		local rank = cappedRank(node, ranks[nodeId] or 0)
		if level >= nodeUnlock(node) and rank < nodeMax(node) and points >= upgradeCost(node, rank) then
			found = true
		end
	end)
	return found
end

function SkillTreeUiRules.toApplyPayload(session: DraftSession): { [string]: number }
	local payload: { [string]: number } = {}
	for nodeId, rank in session.draftRanks do
		local whole = wholeRank(rank)
		if type(nodeId) == "number" and whole > 0 then
			payload[tostring(nodeId)] = whole
		end
	end
	return payload
end

return SkillTreeUiRules
