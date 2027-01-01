--!strict
-- Per-target approach slots for authored field packs. Pure and deterministic.

export type Candidate = {
	mobId: number,
	targetId: number,
	weaponId: number,
	distance: number,
	range: number,
	wasAttacking: boolean,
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
		table.sort(list, function(a, b)
			if a.wasAttacking ~= b.wasAttacking then
				return a.wasAttacking
			end
			if a.distance ~= b.distance then
				return a.distance < b.distance
			end
			return a.mobId < b.mobId
		end)
		local meleeUsed = 0
		local rangedUsed = 0
		local slotIndex = 0
		for _, candidate in list do
			local melee = FieldFormationRules.isMelee(candidate.weaponId)
			local used = if melee then meleeUsed else rangedUsed
			local cap = if melee then MELEE_SLOTS else RANGED_SLOTS
			local canStart = candidate.wasAttacking or used < cap
			if canStart then
				if melee then
					meleeUsed += 1
				else
					rangedUsed += 1
				end
			end
			local radius = FieldFormationRules.desiredRadius(candidate.weaponId, candidate.range)
			local sectors = math.max(1, math.floor((2 * math.pi * math.max(radius, SPACING)) / SPACING))
			local ring = math.floor(slotIndex / sectors)
			local sector = slotIndex % sectors
			local angle = sector * ((2 * math.pi) / sectors)
			slots[candidate.mobId] = {
				angle = angle,
				radius = radius + ring * SPACING,
				canStart = canStart,
			}
			slotIndex += 1
		end
	end
	return slots
end

return FieldFormationRules
