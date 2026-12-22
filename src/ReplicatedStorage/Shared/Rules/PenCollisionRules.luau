--!strict
-- Pure XZ soft collision for 1F Pen companions, workouts, and assigned zones.
-- Callers own the body array; resolve mutates x/z in place and never moves fixed bodies.

local PenCollisionRules = {}

export type Body = {
	x: number,
	z: number,
	radius: number,
	fixed: boolean,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	zone: number?,
}

export type Zone = {
	x: number,
	z: number,
	radius: number,
}

PenCollisionRules.SOFT_FACTOR = 0.75
PenCollisionRules.SOLVER_PASSES = 4

local COINCIDENT_DIST_SQ = 1e-8
local PAIR_SWEEPS_PER_PASS = 6

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function bodyRadius(body: Body): number
	if isFinite(body.radius) and body.radius > 0 then
		return body.radius
	end
	return 0
end

local function isMovable(body: Body?): boolean
	if type(body) ~= "table" then
		return false
	end
	if body.fixed == true then
		return false
	end
	return isFinite(body.x) and isFinite(body.z)
end

local function unitOrFallback(dx: number, dz: number): (number, number)
	local distSq = dx * dx + dz * dz
	if distSq < COINCIDENT_DIST_SQ then
		return 0, 1
	end
	local dist = math.sqrt(distSq)
	return dx / dist, dz / dist
end

local function clampAxis(value: number, minValue: number, maxValue: number): number
	local lo = minValue
	local hi = maxValue
	if lo > hi then
		lo, hi = hi, lo
	end
	return math.clamp(value, lo, hi)
end

local function clampBody(body: Body)
	if not isMovable(body) then
		return
	end
	if isFinite(body.minX) and isFinite(body.maxX) then
		body.x = clampAxis(body.x, body.minX, body.maxX)
	end
	if isFinite(body.minZ) and isFinite(body.maxZ) then
		body.z = clampAxis(body.z, body.minZ, body.maxZ)
	end
end

local function separatePair(a: Body, b: Body)
	if type(a) ~= "table" or type(b) ~= "table" then
		return
	end
	if not isFinite(a.x) or not isFinite(a.z) or not isFinite(b.x) or not isFinite(b.z) then
		return
	end

	local aFixed = a.fixed == true
	local bFixed = b.fixed == true
	if aFixed and bFixed then
		return
	end

	local minDist = PenCollisionRules.SOFT_FACTOR * (bodyRadius(a) + bodyRadius(b))
	if minDist <= 0 then
		return
	end

	local dx = b.x - a.x
	local dz = b.z - a.z
	local distSq = dx * dx + dz * dz
	if distSq >= minDist * minDist then
		return
	end

	local dist = if distSq < COINCIDENT_DIST_SQ then 0 else math.sqrt(distSq)
	local overlap = minDist - dist
	local nx, nz = unitOrFallback(dx, dz)

	if aFixed then
		b.x += nx * overlap
		b.z += nz * overlap
	elseif bFixed then
		a.x -= nx * overlap
		a.z -= nz * overlap
	else
		local half = overlap * 0.5
		a.x -= nx * half
		a.z -= nz * half
		b.x += nx * half
		b.z += nz * half
	end
end

local function excludeZones(body: Body, zones: { Zone })
	if not isMovable(body) then
		return
	end

	local ownZone = body.zone
	local minBody = PenCollisionRules.SOFT_FACTOR * bodyRadius(body)
	for index, zone in zones do
		if type(zone) == "table" and isFinite(zone.x) and isFinite(zone.z) and isFinite(zone.radius) then
			if ownZone ~= index then
				local zoneRadius = if zone.radius > 0 then zone.radius else 0
				local minDist = zoneRadius + minBody
				if minDist > 0 then
					local dx = body.x - zone.x
					local dz = body.z - zone.z
					local distSq = dx * dx + dz * dz
					if distSq < minDist * minDist then
						local nx, nz = unitOrFallback(dx, dz)
						body.x = zone.x + nx * minDist
						body.z = zone.z + nz * minDist
					end
				end
			end
		end
	end
end

-- Mutates caller-owned body XZ over a fixed number of deterministic passes.
function PenCollisionRules.resolve(bodies: { Body }, zones: { Zone })
	if type(bodies) ~= "table" then
		return
	end

	local zoneList: { Zone } = if type(zones) == "table" then zones else {}
	local count = #bodies

	for pass = 1, PenCollisionRules.SOLVER_PASSES do
		for sweep = 1, PAIR_SWEEPS_PER_PASS do
			if (pass + sweep) % 2 == 0 then
				for i = 1, count do
					for j = i + 1, count do
						separatePair(bodies[i], bodies[j])
					end
				end
			else
				for i = count, 1, -1 do
					for j = i - 1, 1, -1 do
						separatePair(bodies[j], bodies[i])
					end
				end
			end
		end

		for i = 1, count do
			excludeZones(bodies[i], zoneList)
		end

		for i = 1, count do
			clampBody(bodies[i])
		end
	end
end

return PenCollisionRules
