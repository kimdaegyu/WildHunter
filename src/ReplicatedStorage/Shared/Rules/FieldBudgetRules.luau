--!strict
-- Soft room budgets for authored field packs. Pure and deterministic.

local FieldBudgetRules = {}

export type PartyBudget = {
	engaged: number,
	shots: number,
}

export type Hunter = {
	userId: number,
	x: number,
	z: number,
}

export type PackView = {
	packId: number,
	lane: string,
	x: number,
	z: number,
	triggerRadius: number,
	lifecycle: string,
	waitSince: number,
	spawnCount: number,
}

export type AttackCandidate = {
	mobId: number,
	distance: number,
	waitSince: number,
	wantsShot: boolean,
}

FieldBudgetRules.IMMEDIATE_AGGRO_STUDS = 55
FieldBudgetRules.SPLIT_GROUP_STUDS = 80

local ENGAGED = { 16, 22, 26, 32 }
local SHOTS = { 16, 24, 32, 40 }

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function clampParty(players: number): number
	if not isFinite(players) then
		return 1
	end
	local n = math.floor(players)
	if n < 1 then
		return 1
	end
	if n > 4 then
		return 4
	end
	return n
end

function FieldBudgetRules.forParty(players: number): PartyBudget
	local n = clampParty(players)
	return {
		engaged = ENGAGED[n],
		shots = SHOTS[n],
	}
end

function FieldBudgetRules.uniqueCount(userIds: { number }): number
	local seen: { [number]: boolean } = {}
	local count = 0
	for _, userId in userIds do
		if isFinite(userId) and seen[userId] ~= true then
			seen[userId] = true
			count += 1
		end
	end
	return count
end

local function distanceSquared(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return dx * dx + dz * dz
end

local function hunterDistance(pack: PackView, hunters: { Hunter }): number
	local best = math.huge
	for _, hunter in hunters do
		local distSq = distanceSquared(pack.x, pack.z, hunter.x, hunter.z)
		if distSq < best then
			best = distSq
		end
	end
	if best == math.huge then
		return math.huge
	end
	return math.sqrt(best)
end

local function within(pack: PackView, hunters: { Hunter }, radius: number): boolean
	if not isFinite(radius) or radius < 0 then
		return false
	end
	local limit = radius * radius
	for _, hunter in hunters do
		if distanceSquared(pack.x, pack.z, hunter.x, hunter.z) <= limit then
			return true
		end
	end
	return false
end

local function nearerPack(a: PackView, b: PackView, hunters: { Hunter }): boolean
	local da = hunterDistance(a, hunters)
	local db = hunterDistance(b, hunters)
	if da ~= db then
		return da < db
	end
	if a.waitSince ~= b.waitSince then
		return a.waitSince < b.waitSince
	end
	return a.packId < b.packId
end

local function sortPacks(list: { PackView }, hunters: { Hunter })
	table.sort(list, function(a, b)
		return nearerPack(a, b, hunters)
	end)
end

local function clusterHunters(hunters: { Hunter }): { { Hunter } }
	local parent: { number } = {}
	for i = 1, #hunters do
		parent[i] = i
	end
	local function find(i: number): number
		local cursor = i
		while parent[cursor] ~= cursor do
			parent[cursor] = parent[parent[cursor]]
			cursor = parent[cursor]
		end
		return cursor
	end
	local limit = FieldBudgetRules.SPLIT_GROUP_STUDS * FieldBudgetRules.SPLIT_GROUP_STUDS
	for i = 1, #hunters - 1 do
		for j = i + 1, #hunters do
			if distanceSquared(hunters[i].x, hunters[i].z, hunters[j].x, hunters[j].z) <= limit then
				local a = find(i)
				local b = find(j)
				if a ~= b then
					parent[b] = a
				end
			end
		end
	end
	local grouped: { [number]: { Hunter } } = {}
	local order: { number } = {}
	for i, hunter in hunters do
		local root = find(i)
		local list = grouped[root]
		if list == nil then
			list = {}
			grouped[root] = list
			table.insert(order, root)
		end
		table.insert(list, hunter)
	end
	local groups: { { Hunter } } = {}
	for _, root in order do
		table.insert(groups, grouped[root])
	end
	return groups
end

local function nearestLane(hunter: Hunter, packs: { PackView }): string?
	local bestLane: string? = nil
	local bestDist = math.huge
	local bestId = math.huge
	for _, pack in packs do
		if pack.lifecycle ~= "Cleared" then
			local distSq = distanceSquared(pack.x, pack.z, hunter.x, hunter.z)
			if distSq < bestDist or (distSq == bestDist and pack.packId < bestId) then
				bestDist = distSq
				bestId = pack.packId
				bestLane = pack.lane
			end
		end
	end
	return bestLane
end

function FieldBudgetRules.selectStarts(
	packs: { PackView },
	hunters: { Hunter },
	liveAwake: number,
	engagedBudget: number,
	_now: number
): { number }
	local starts: { number } = {}
	if #hunters == 0 or #packs == 0 then
		return starts
	end

	local candidates: { PackView } = {}
	local activeByLane: { [string]: boolean } = {}
	for _, pack in packs do
		if pack.lifecycle == "Active" then
			activeByLane[pack.lane] = true
		elseif
			(pack.lifecycle == "Pending" or pack.lifecycle == "Sleeping")
			and within(pack, hunters, pack.triggerRadius)
		then
			table.insert(candidates, pack)
		end
	end
	if #candidates == 0 then
		return starts
	end

	local required: { [number]: boolean } = {}
	for _, pack in candidates do
		if within(pack, hunters, FieldBudgetRules.IMMEDIATE_AGGRO_STUDS) then
			required[pack.packId] = true
		end
	end

	local huntersByLane: { [string]: { Hunter } } = {}
	for _, hunter in hunters do
		local lane = nearestLane(hunter, packs)
		if lane ~= nil then
			local list = huntersByLane[lane]
			if list == nil then
				list = {}
				huntersByLane[lane] = list
			end
			table.insert(list, hunter)
		end
	end
	for lane, laneHunters in huntersByLane do
		if activeByLane[lane] ~= true then
			local best: PackView? = nil
			for _, pack in candidates do
				if pack.lane == lane and (best == nil or nearerPack(pack, best, laneHunters)) then
					best = pack
				end
			end
			if best ~= nil then
				required[best.packId] = true
			end
		end
	end

	for _, group in clusterHunters(hunters) do
		local covered = false
		for _, pack in packs do
			if pack.lifecycle == "Active" and within(pack, group, pack.triggerRadius) then
				covered = true
				break
			end
		end
		if not covered then
			local best: PackView? = nil
			for _, pack in candidates do
				if within(pack, group, pack.triggerRadius) and (best == nil or nearerPack(pack, best, group)) then
					best = pack
				end
			end
			if best ~= nil then
				required[best.packId] = true
			end
		end
	end

	local requiredList: { PackView } = {}
	local optional: { PackView } = {}
	for _, pack in candidates do
		if required[pack.packId] == true then
			table.insert(requiredList, pack)
		else
			table.insert(optional, pack)
		end
	end
	sortPacks(requiredList, hunters)
	sortPacks(optional, hunters)

	local started: { [number]: boolean } = {}
	for _, pack in requiredList do
		if started[pack.packId] ~= true then
			started[pack.packId] = true
			table.insert(starts, pack.packId)
		end
	end

	local live = if isFinite(liveAwake) and liveAwake > 0 then math.floor(liveAwake) else 0
	local cap = if isFinite(engagedBudget) and engagedBudget > 0 then math.floor(engagedBudget) else 16
	for _, pack in requiredList do
		live += math.max(0, math.floor(pack.spawnCount))
	end
	for _, pack in optional do
		if live < cap then
			table.insert(starts, pack.packId)
			live += math.max(0, math.floor(pack.spawnCount))
		end
	end
	return starts
end

function FieldBudgetRules.grantAttacks(
	candidates: { AttackCandidate },
	engagedCount: number,
	reservedShots: number,
	inFlight: number,
	budget: PartyBudget
): { [number]: boolean }
	local granted: { [number]: boolean } = {}
	local ordered = table.clone(candidates)
	table.sort(ordered, function(a, b)
		if a.waitSince ~= b.waitSince then
			return a.waitSince < b.waitSince
		end
		if a.distance ~= b.distance then
			return a.distance < b.distance
		end
		return a.mobId < b.mobId
	end)

	local engaged = if isFinite(engagedCount) and engagedCount > 0 then math.floor(engagedCount) else 0
	local reserved = if isFinite(reservedShots) and reservedShots > 0 then math.floor(reservedShots) else 0
	local flying = if isFinite(inFlight) and inFlight > 0 then math.floor(inFlight) else 0
	local engagedCap = if isFinite(budget.engaged) then budget.engaged else 16
	local shotCap = if isFinite(budget.shots) then budget.shots else 16

	for _, candidate in ordered do
		if engaged < engagedCap then
			local shotOk = true
			if candidate.wantsShot then
				shotOk = flying + reserved < shotCap
			end
			if shotOk then
				granted[candidate.mobId] = true
				engaged += 1
				if candidate.wantsShot then
					reserved += 1
				end
			end
		end
	end
	return granted
end

return FieldBudgetRules
