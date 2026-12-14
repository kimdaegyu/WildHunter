--!strict
-- Pure 2D circular collision for 100+ field mobs vs 1-4 players.
-- Zero Roblox engine globals. Callers own buffers and apply the returned XZ results.

local MobCollisionRules = {}

export type MobCircle = {
	x: number,
	z: number,
	radius: number,
}

export type PlayerCircle = {
	x: number,
	z: number,
	alive: boolean?,
}

MobCollisionRules.PLAYER_RADIUS = 1.35
MobCollisionRules.DEFAULT_MOB_RADIUS = 1.45
MobCollisionRules.MAX_SOLVER_NEIGHBORS = 8
MobCollisionRules.MAX_PUSH_PER_STEP = 1.8
MobCollisionRules.CLIENT_QUERY_PADDING = 6.0
MobCollisionRules.CLIENT_MAX_DY = 6.5

local MIN_MOB_RADIUS = 0.8
local MAX_MOB_RADIUS = 4.0
local MIN_HEIGHT_RADIUS = 1.25
local MAX_HEIGHT_RADIUS = 2.8
local HEIGHT_RADIUS_SCALE = 0.55
local COINCIDENT_DIST_SQ = 1e-8
local SOLVER_PASSES = 2

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function resolvePlayerRadius(playerRadius: number?): number
	if playerRadius ~= nil and isFinite(playerRadius) and playerRadius > 0 then
		return playerRadius
	end
	return MobCollisionRules.PLAYER_RADIUS
end

local function isAlivePlayer(player: PlayerCircle?): boolean
	if type(player) ~= "table" then
		return false
	end
	if player.alive == false then
		return false
	end
	return isFinite(player.x) and isFinite(player.z)
end

local function isValidMobCircle(circle: MobCircle?): boolean
	if type(circle) ~= "table" then
		return false
	end
	return isFinite(circle.x) and isFinite(circle.z) and isFinite(circle.radius) and circle.radius > 0
end

local function unitOrFallback(dx: number, dz: number): (number, number)
	local distSq = dx * dx + dz * dz
	if distSq < COINCIDENT_DIST_SQ then
		return 0, 1
	end
	local dist = math.sqrt(distSq)
	return dx / dist, dz / dist
end

-- Resolves a field-mob collision radius from an explicit override or HeadHitHeightStuds.
function MobCollisionRules.resolveMobCollisionRadius(explicitRadius: number?, headHitHeightStuds: number?): number
	if explicitRadius ~= nil and isFinite(explicitRadius) and explicitRadius > 0 then
		return math.clamp(explicitRadius, MIN_MOB_RADIUS, MAX_MOB_RADIUS)
	end
	if headHitHeightStuds ~= nil and isFinite(headHitHeightStuds) and headHitHeightStuds > 0 then
		return math.clamp(headHitHeightStuds * HEIGHT_RADIUS_SCALE, MIN_HEIGHT_RADIUS, MAX_HEIGHT_RADIUS)
	end
	return MobCollisionRules.DEFAULT_MOB_RADIUS
end

-- Projects a single mob outside every alive player circle over 2 passes. Never mutates inputs.
function MobCollisionRules.resolveMobAgainstPlayers(
	mobX: number,
	mobZ: number,
	mobRadius: number,
	players: { PlayerCircle },
	playerRadius: number?
): (number, number, boolean)
	if not isFinite(mobX) or not isFinite(mobZ) or type(players) ~= "table" then
		return mobX, mobZ, false
	end
	local mobRad = if isFinite(mobRadius) and mobRadius > 0 then mobRadius else MobCollisionRules.DEFAULT_MOB_RADIUS
	local pRad = resolvePlayerRadius(playerRadius)
	local minDist = mobRad + pRad
	local minSq = minDist * minDist
	local nextX = mobX
	local nextZ = mobZ
	local wasPushed = false
	for _ = 1, SOLVER_PASSES do
		for _, player in players do
			if isAlivePlayer(player) then
				local dx = nextX - player.x
				local dz = nextZ - player.z
				local distSq = dx * dx + dz * dz
				if distSq < minSq then
					wasPushed = true
					local nx, nz = unitOrFallback(dx, dz)
					nextX = player.x + nx * minDist
					nextZ = player.z + nz * minDist
				end
			end
		end
	end
	return nextX, nextZ, wasPushed
end

-- Pushes a player out of nearby mob circles. Returns (nextX, nextZ, wasPushed, normalX, normalZ).
function MobCollisionRules.resolvePlayerMobPushout(
	playerX: number,
	playerZ: number,
	nearbyMobs: { MobCircle },
	count: number?,
	playerRadius: number?,
	allowPassThrough: boolean?
): (number, number, boolean, number, number)
	if allowPassThrough == true or not isFinite(playerX) or not isFinite(playerZ) or type(nearbyMobs) ~= "table" then
		return playerX, playerZ, false, 0, 0
	end
	local available = #nearbyMobs
	if available <= 0 then
		return playerX, playerZ, false, 0, 0
	end
	local requested = available
	if count ~= nil and isFinite(count) then
		requested = math.max(0, math.floor(count))
	end
	local limit = math.min(requested, MobCollisionRules.MAX_SOLVER_NEIGHBORS, available)
	if limit <= 0 then
		return playerX, playerZ, false, 0, 0
	end

	local pRad = resolvePlayerRadius(playerRadius)
	local nextX = playerX
	local nextZ = playerZ
	local wasPushed = false
	local deepest = 0
	local normalX = 0
	local normalZ = 0

	for _ = 1, SOLVER_PASSES do
		for index = 1, limit do
			local circle = nearbyMobs[index]
			if isValidMobCircle(circle) then
				local minDist = circle.radius + pRad
				local dx = nextX - circle.x
				local dz = nextZ - circle.z
				local distSq = dx * dx + dz * dz
				if distSq < minDist * minDist then
					local dist = if distSq < COINCIDENT_DIST_SQ then 0 else math.sqrt(distSq)
					local penetration = minDist - dist
					local nx, nz = unitOrFallback(dx, dz)
					if penetration > deepest then
						deepest = penetration
						normalX = nx
						normalZ = nz
					end
					nextX = circle.x + nx * minDist
					nextZ = circle.z + nz * minDist
					wasPushed = true
				end
			end
		end
	end

	if not wasPushed then
		return playerX, playerZ, false, 0, 0
	end

	local pushX = nextX - playerX
	local pushZ = nextZ - playerZ
	local pushMag = math.sqrt(pushX * pushX + pushZ * pushZ)
	if pushMag > MobCollisionRules.MAX_PUSH_PER_STEP then
		local scale = MobCollisionRules.MAX_PUSH_PER_STEP / pushMag
		nextX = playerX + pushX * scale
		nextZ = playerZ + pushZ * scale
	end
	return nextX, nextZ, true, normalX, normalZ
end

-- Strips only the inward XZ velocity component along an outward contact normal.
function MobCollisionRules.stripInwardVelocity(
	vx: number,
	vz: number,
	normalX: number,
	normalZ: number
): (number, number)
	if not isFinite(vx) or not isFinite(vz) then
		return vx, vz
	end
	if not isFinite(normalX) or not isFinite(normalZ) then
		return vx, vz
	end
	local nx, nz = unitOrFallback(normalX, normalZ)
	if math.abs(normalX) < 1e-12 and math.abs(normalZ) < 1e-12 then
		return vx, vz
	end
	local dot = vx * nx + vz * nz
	if dot < 0 then
		return vx - dot * nx, vz - dot * nz
	end
	return vx, vz
end

return MobCollisionRules
