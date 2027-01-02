--!strict
-- Per-target approach slots for authored field packs. Pure and deterministic.

export type Candidate = {
	mobId: number,
	targetId: number,
	weaponId: number,
	distance: number,
	range: number,
	wasAttacking: boolean,
	bearing: number?,
	ready: boolean?,
	waitSince: number?,
}

export type Slot = {
	angle: number,
	radius: number,
	canStart: boolean,
}

local FieldFormationRules = {}

local DESIRED: { [number]: number } = {
	[1] = 5,
	[2] = 6,
	[3] = 22,
	[4] = 23,
	[5] = 10,
	[6] = 28,
	[7] = 10,
}
local MELEE: { [number]: boolean } = {
	[1] = true,
	[2] = true,
	[5] = true,
	[7] = true,
}
local MELEE_SLOTS = 4
local RANGED_SLOTS = 3
local SPACING = 4.5

function FieldFormationRules.isMelee(weaponId: number): boolean
	return MELEE[weaponId] == true
end

function FieldFormationRules.desiredRadius(weaponId: number, range: number): number
	local desired = DESIRED[weaponId] or 5
	local cap = if range == range and range > 0.5 then range - 0.5 else desired
	return math.min(cap, desired)
end

local function nearer(a: Candidate, b: Candidate): boolean
	if a.distance ~= b.distance then
		return a.distance < b.distance
	end
	return a.mobId < b.mobId
end

local function priorityTime(candidate: Candidate): number
	local t = candidate.waitSince
	return if t ~= nil and math.abs(t) < math.huge then t else math.huge
end

local function older(a: Candidate, b: Candidate): boolean
	local ta, tb = priorityTime(a), priorityTime(b)
	return if ta == tb then nearer(a, b) else ta < tb
end

-- Reserve the closest sector on the approach side. Never send overflow to the far side.
local function nearSector(candidate: Candidate, sectors: number, used: { [number]: boolean }): number
	local bearing = candidate.bearing :: number
	local pitch = 2 * math.pi / sectors
	local nearest = math.round(bearing / pitch)
	local side = if bearing >= nearest * pitch then 1 else -1
	for i = 0, 2 do
		local index = nearest + (if i == 0 then 0 elseif i == 1 then side else -side)
		local angle = index * pitch
		local key = index % sectors
		if not used[key] and math.abs(angle - bearing) <= math.pi / 3 then
			used[key] = true
			return angle
		end
	end
	return bearing
end

function FieldFormationRules.plan(candidates: { Candidate }): { [number]: Slot }
	local grouped: { [number]: { Candidate } } = {}
	for _, candidate in candidates do
		local list = grouped[candidate.targetId]
		if list == nil then
			list = {}
			grouped[candidate.targetId] = list
		end
		table.insert(list, candidate)
	end

	local slots: { [number]: Slot } = {}
	for _, list in grouped do
		-- Queue rotation must not rotate the approach points.
		table.sort(list, nearer)
		local ready: { Candidate } = {}
		local hasWaiter = false
		local meleeUsed = 0
		local rangedUsed = 0
		local slotIndex = 0
		local occupied: { [number]: { [number]: boolean } } = {}
		for _, candidate in list do
			local melee = FieldFormationRules.isMelee(candidate.weaponId)
			if candidate.wasAttacking then
				if melee then
					meleeUsed += 1
				else
					rangedUsed += 1
				end
			elseif candidate.ready ~= false then
				table.insert(ready, candidate)
				hasWaiter = hasWaiter or candidate.waitSince ~= nil
			end
			local radius = FieldFormationRules.desiredRadius(candidate.weaponId, candidate.range)
			local sectors = math.max(1, math.floor((2 * math.pi * math.max(radius, SPACING)) / SPACING))
			local ring = math.floor(slotIndex / sectors)
			local sector = slotIndex % sectors
			local angle = sector * ((2 * math.pi) / sectors)
			if candidate.bearing ~= nil then
				ring = 0
				if candidate.distance <= candidate.range then
					local used = occupied[sectors]
					if not used then
						used = {}
						occupied[sectors] = used
					end
					angle = nearSector(candidate, sectors, used)
				end
			end
			slots[candidate.mobId] = {
				angle = angle,
				radius = radius + ring * SPACING,
				canStart = candidate.wasAttacking,
			}
			slotIndex += 1
		end
		if hasWaiter then
			table.sort(ready, older)
		end
		for _, candidate in ready do
			if FieldFormationRules.isMelee(candidate.weaponId) then
				if meleeUsed >= MELEE_SLOTS then
					continue
				end
				meleeUsed += 1
			else
				if rangedUsed >= RANGED_SLOTS then
					continue
				end
				rangedUsed += 1
			end
			slots[candidate.mobId].canStart = true
		end
	end
	return slots
end

return FieldFormationRules
