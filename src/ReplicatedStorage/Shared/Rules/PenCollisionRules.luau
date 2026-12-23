--!strict
-- Pure XZ soft collision and smooth priority yielding for 1F Pen companions, workouts, and zones.
-- Callers own the body array; solvers mutate x/z in place and never move fixed bodies.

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
	size: number?,
	order: number?,
	dirX: number?,
	dirZ: number?,
	moving: boolean?,
}

export type Zone = {
	x: number,
	z: number,
	radius: number,
}

PenCollisionRules.SOFT_FACTOR = 0.75
PenCollisionRules.SOLVER_PASSES = 4
PenCollisionRules.SMOOTH_RESPONSE_RATE = 8.0
PenCollisionRules.MAX_SMOOTH_SPEED = 6.0

local COINCIDENT_DIST_SQ = 1e-8
local PAIR_SWEEPS_PER_PASS = 6
local SIZE_EPSILON = 1e-4
local LATERAL_SLIDE_WEIGHT = 0.85

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function bodyRadius(body: Body): number
	if isFinite(body.radius) and body.radius > 0 then
		return body.radius
	end
	return 0
end

local function bodySize(body: Body): number
	if isFinite(body.size) and (body.size :: number) > 0 then
		return body.size :: number
	end
	return bodyRadius(body)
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

local function clampBody(body: Body, maxStep: number?)
	if not isMovable(body) then
		return
	end
	local targetX = body.x
	local targetZ = body.z
	if isFinite(body.minX) and isFinite(body.maxX) then
		targetX = clampAxis(body.x, body.minX, body.maxX)
	end
	if isFinite(body.minZ) and isFinite(body.maxZ) then
		targetZ = clampAxis(body.z, body.minZ, body.maxZ)
	end
	if maxStep ~= nil and maxStep > 0 then
		local dx, dz = targetX - body.x, targetZ - body.z
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist > maxStep then
			local scale = maxStep / dist
			body.x += dx * scale
			body.z += dz * scale
			return
		end
	end
	body.x = targetX
	body.z = targetZ
end

-- Returns > 0 if `a` has higher right-of-way than `b`, < 0 if `b` has higher right-of-way, 0 if tied.
-- Rule: fixed > larger size > earlier creation order (lower `order`).
function PenCollisionRules.comparePriority(a: Body, b: Body): number
	local aFixed = a.fixed == true
	local bFixed = b.fixed == true
	if aFixed ~= bFixed then
		return if aFixed then 1 else -1
	end
	if aFixed and bFixed then
		return 0
	end

	local sizeDiff = bodySize(a) - bodySize(b)
	if math.abs(sizeDiff) > SIZE_EPSILON then
		return if sizeDiff > 0 then 1 else -1
	end

	local aOrder = a.order
	local bOrder = b.order
	if isFinite(aOrder) and isFinite(bOrder) and aOrder ~= bOrder then
		return if (aOrder :: number) < (bOrder :: number) then 1 else -1
	end

	return 0
end

local function resolveYieldDirection(dominant: Body, nx: number, nz: number, allowSlide: boolean): (number, number)
	if not allowSlide then
		return nx, nz
	end
	local vx = dominant.dirX
	local vz = dominant.dirZ
	if not isFinite(vx) or not isFinite(vz) then
		return nx, nz
	end
	local vLenSq = (vx :: number) * (vx :: number) + (vz :: number) * (vz :: number)
	if vLenSq < 1e-6 then
		return nx, nz
	end
	local invLen = 1 / math.sqrt(vLenSq)
	local ux = (vx :: number) * invLen
	local uz = (vz :: number) * invLen
	local forwardDot = nx * ux + nz * uz
	if forwardDot <= 0.25 then
		return nx, nz
	end

	-- Perpendicular to dominant travel direction; redirect head-on push into a smooth lateral sidestep
	-- so the dominant monster glides past instead of bulldozing the yielding monster straight ahead.
	local tx = -uz
	local tz = ux
	local sideDot = nx * tx + nz * tz
	local sign = if sideDot < -1e-4 then -1 else 1
	local headOn = math.clamp((forwardDot - 0.15) / 0.85, 0, 1)
	local forwardScale = 1 - 0.8 * headOn
	local lateralBoost = math.abs(sideDot) + LATERAL_SLIDE_WEIGHT * headOn
	local bx = ux * (forwardDot * forwardScale) + tx * (sign * lateralBoost)
	local bz = uz * (forwardDot * forwardScale) + tz * (sign * lateralBoost)
	local bLenSq = bx * bx + bz * bz
	if bLenSq < COINCIDENT_DIST_SQ then
		return nx, nz
	end
	local invB = 1 / math.sqrt(bLenSq)
	return bx * invB, bz * invB
end

local function separatePair(a: Body, b: Body, stepFactor: number, maxStep: number?, allowSlide: boolean)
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
	local overlap = (minDist - dist) * stepFactor
	if maxStep ~= nil and overlap > maxStep then
		overlap = maxStep
	end
	if overlap <= 0 then
		return
	end

	local nx, nz = unitOrFallback(dx, dz)
	local priority = PenCollisionRules.comparePriority(a, b)

	if priority > 0 then
		-- `a` pushes past; `b` yields smoothly.
		local px, pz = resolveYieldDirection(a, nx, nz, allowSlide and not aFixed)
		b.x += px * overlap
		b.z += pz * overlap
	elseif priority < 0 then
		-- `b` pushes past; `a` yields smoothly.
		local px, pz = resolveYieldDirection(b, -nx, -nz, allowSlide and not bFixed)
		a.x += px * overlap
		a.z += pz * overlap
	else
		local half = overlap * 0.5
		a.x -= nx * half
		a.z -= nz * half
		b.x += nx * half
		b.z += nz * half
	end
end

local function excludeZones(body: Body, zones: { Zone }, maxStep: number?)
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
						local targetX = zone.x + nx * minDist
						local targetZ = zone.z + nz * minDist
						if maxStep ~= nil and maxStep > 0 then
							local mx, mz = targetX - body.x, targetZ - body.z
							local moveDist = math.sqrt(mx * mx + mz * mz)
							if moveDist > maxStep then
								local scale = maxStep / moveDist
								body.x += mx * scale
								body.z += mz * scale
							else
								body.x = targetX
								body.z = targetZ
							end
						else
							body.x = targetX
							body.z = targetZ
						end
					end
				end
			end
		end
	end
end

-- Mutates caller-owned body XZ over a fixed number of deterministic passes (full separation).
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
						separatePair(bodies[i], bodies[j], 1, nil, false)
					end
				end
			else
				for i = count, 1, -1 do
					for j = i - 1, 1, -1 do
						separatePair(bodies[j], bodies[i], 1, nil, false)
					end
				end
			end
		end

		for i = 1, count do
			excludeZones(bodies[i], zoneList, nil)
		end

		for i = 1, count do
			clampBody(bodies[i], nil)
		end
	end
end

-- Smooth per-frame solver: gently slides lower-priority bodies out of higher-priority paths
-- without discrete 10 Hz pop/jitter while keeping zones and pen bounds strictly enforced.
function PenCollisionRules.resolveSmooth(bodies: { Body }, zones: { Zone }, dt: number)
	if type(bodies) ~= "table" then
		return
	end
	local safeDt = if isFinite(dt) and dt > 0 then math.min(dt, 0.1) else 0
	if safeDt <= 0 then
		return
	end

	local zoneList: { Zone } = if type(zones) == "table" then zones else {}
	local count = #bodies
	local stepFactor = 1 - math.exp(-PenCollisionRules.SMOOTH_RESPONSE_RATE * safeDt)
	local passCount = 2
	local maxStep = (PenCollisionRules.MAX_SMOOTH_SPEED * safeDt) / passCount

	for _ = 1, passCount do
		for i = 1, count do
			for j = i + 1, count do
				separatePair(bodies[i], bodies[j], stepFactor, maxStep, true)
			end
		end

		for i = 1, count do
			excludeZones(bodies[i], zoneList, maxStep)
		end

		for i = 1, count do
			clampBody(bodies[i], nil)
		end
	end
end

-- Computes a temporary steering target that routes around blocked workout zones and any
-- fixed or strictly higher-priority bodies along the path. Dominant agents keep their direct line.
function PenCollisionRules.steerTarget(
	selfIndex: number,
	bodies: { Body },
	zones: { Zone },
	targetX: number,
	targetZ: number
): (number, number)
	if type(bodies) ~= "table" or not isFinite(targetX) or not isFinite(targetZ) then
		return targetX, targetZ
	end
	local selfBody = bodies[selfIndex]
	if not isMovable(selfBody) then
		return targetX, targetZ
	end

	local ownZone = selfBody.zone
	local selfRadius = bodyRadius(selfBody)
	local outX = targetX
	local outZ = targetZ

	-- First project final destination out of any fixed or higher-priority body so yielding walkers
	-- do not repeatedly press into a stationary larger/older companion.
	for i, other in bodies do
		if i ~= selfIndex and type(other) == "table" and isFinite(other.x) and isFinite(other.z) then
			if PenCollisionRules.comparePriority(other, selfBody) > 0 then
				local gap = PenCollisionRules.SOFT_FACTOR * (selfRadius + bodyRadius(other)) + 0.5
				local tdx = outX - other.x
				local tdz = outZ - other.z
				if tdx * tdx + tdz * tdz < gap * gap then
					local nx, nz = unitOrFallback(tdx, tdz)
					outX = other.x + nx * gap
					outZ = other.z + nz * gap
				end
			end
		end
	end

	local vx = outX - selfBody.x
	local vz = outZ - selfBody.z
	local len = math.sqrt(vx * vx + vz * vz)
	if len < 0.05 then
		return outX, outZ
	end
	local ux = vx / len
	local uz = vz / len

	local nearest = math.huge
	local steerX = outX
	local steerZ = outZ

	local function considerObstacle(ox: number, oz: number, gap: number, preferAisle: boolean)
		local dx = ox - selfBody.x
		local dz = oz - selfBody.z
		local along = dx * ux + dz * uz
		if along <= 0 or along > len + gap or along >= nearest then
			return
		end
		local cross = dx * uz - dz * ux
		if math.abs(cross) >= gap then
			return
		end
		nearest = along
		local side = if cross >= 0 then 1 else -1
		if preferAisle and math.abs(vz) > math.abs(vx) then
			side = if (ox - 4) * vz > 0 then 1 else -1
		end
		steerX = ox - side * uz * gap
		steerZ = oz + side * ux * gap
	end

	if type(zones) == "table" then
		for index, zone in zones do
			if
				index ~= ownZone
				and type(zone) == "table"
				and isFinite(zone.x)
				and isFinite(zone.z)
				and isFinite(zone.radius)
			then
				local zoneRadius = if zone.radius > 0 then zone.radius else 0
				considerObstacle(zone.x, zone.z, zoneRadius + selfRadius * PenCollisionRules.SOFT_FACTOR + 0.6, true)
			end
		end
	end

	for i, other in bodies do
		if i ~= selfIndex and type(other) == "table" and isFinite(other.x) and isFinite(other.z) then
			if PenCollisionRules.comparePriority(other, selfBody) > 0 then
				local gap = PenCollisionRules.SOFT_FACTOR * (selfRadius + bodyRadius(other)) + 0.6
				considerObstacle(other.x, other.z, gap, false)
			end
		end
	end

	if isFinite(selfBody.minX) and isFinite(selfBody.maxX) then
		steerX = clampAxis(steerX, selfBody.minX, selfBody.maxX)
	end
	if isFinite(selfBody.minZ) and isFinite(selfBody.maxZ) then
		steerZ = clampAxis(steerZ, selfBody.minZ, selfBody.maxZ)
	end
	return steerX, steerZ
end

return PenCollisionRules
