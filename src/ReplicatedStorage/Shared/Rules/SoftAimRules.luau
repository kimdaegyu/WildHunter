--!strict
-- XZ-plane soft aim. Picks the best target inside a cone and blends toward it.

local SoftAimRules = {}

export type Vec2 = { x: number, z: number }

export type AimTarget = {
	id: string,
	pos: Vec2,
	alive: boolean?,
}

export type AimResult = {
	dir: Vec2,
	targetId: string?,
	assisted: boolean,
}

local DEFAULT_DIR: Vec2 = { x = 0, z = 1 }
local LENGTH_EPSILON = 1e-8
local ANGLE_EPSILON = 1e-4

local function finite(value: number?): number
	if value == nil or value ~= value or value == math.huge or value == -math.huge then
		return 0
	end
	return value
end

local function unitOrNil(v: Vec2?): Vec2?
	if v == nil then
		return nil
	end
	local x = finite(v.x)
	local z = finite(v.z)
	local length = math.sqrt(x * x + z * z)
	if length <= LENGTH_EPSILON then
		return nil
	end
	return { x = x / length, z = z / length }
end

function SoftAimRules.normalize(v: Vec2, fallback: Vec2?): Vec2
	local direct = unitOrNil(v)
	if direct ~= nil then
		return direct
	end
	local fallbackDir = unitOrNil(fallback)
	if fallbackDir ~= nil then
		return fallbackDir
	end
	return { x = DEFAULT_DIR.x, z = DEFAULT_DIR.z }
end

function SoftAimRules.resolveAim(
	origin: Vec2,
	desiredDir: Vec2,
	targets: { AimTarget },
	maxAngleDeg: number,
	maxDist: number,
	assistStrength: number?
): AimResult
	local desired = SoftAimRules.normalize(desiredDir, DEFAULT_DIR)
	local strength = assistStrength
	if strength == nil or strength ~= strength then
		strength = 0.65
	end
	strength = math.clamp(strength, 0, 1)

	local originX = finite(origin.x)
	local originZ = finite(origin.z)
	local bestId: string? = nil
	local bestDir: Vec2? = nil
	local bestAngle = math.huge
	local bestDist = math.huge

	for _, target in targets do
		local alive = target.alive ~= false
		local pos = target.pos
		if alive and pos ~= nil then
			local dx = finite(pos.x) - originX
			local dz = finite(pos.z) - originZ
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist > LENGTH_EPSILON and dist <= maxDist then
				local dir = { x = dx / dist, z = dz / dist }
				local dot = math.clamp(desired.x * dir.x + desired.z * dir.z, -1, 1)
				local angle = math.deg(math.acos(dot))
				if angle <= maxAngleDeg + ANGLE_EPSILON then
					local closerAngle = angle < bestAngle - 1e-6
					local sameAngle = math.abs(angle - bestAngle) <= 1e-6 and dist < bestDist
					if closerAngle or sameAngle then
						bestAngle = angle
						bestDist = dist
						bestId = target.id
						bestDir = dir
					end
				end
			end
		end
	end

	if bestDir == nil or bestId == nil then
		return {
			dir = desired,
			targetId = nil,
			assisted = false,
		}
	end

	local blended = SoftAimRules.normalize({
		x = desired.x + (bestDir.x - desired.x) * strength,
		z = desired.z + (bestDir.z - desired.z) * strength,
	}, desired)

	return {
		dir = blended,
		targetId = bestId,
		assisted = true,
	}
end

return SoftAimRules
