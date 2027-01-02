--!strict
-- Presentation only. The server trajectory and collision clock never change.
local FieldShotRules = {}
local launch = { [3] = "FieldWandCast", [4] = "FieldKettleThrow", [6] = "FieldCrossbowFire" }
local damage = { [3] = "FieldWandHit", [4] = "FieldKettleHit", [6] = "FieldCrossbowHit" }

function FieldShotRules.launchSound(weaponId: number?): string?
	return if weaponId then launch[weaponId] else nil
end

function FieldShotRules.damageSound(weaponId: number?): string?
	return if weaponId then damage[weaponId] else nil
end

-- One velocity for the full flight, including misses beyond the original aim point.
-- Offsets are the muzzle relative to the server spawn. Compensate for transit
-- once at launch, bounded for late packets or point-blank shots.
function FieldShotRules.wandVelocity(
	vx: number,
	vz: number,
	aimDistance: number?,
	ox: number,
	oy: number,
	oz: number,
	latency: number
): (number, number, number)
	local speed = math.sqrt(vx * vx + vz * vz)
	if not aimDistance or aimDistance <= 0 or speed <= 0 then
		return vx, 0, vz
	end
	local duration = aimDistance / speed
	local dx, dy, dz = vx * duration - ox, -oy, vz * duration - oz
	local length = math.sqrt(dx * dx + dy * dy + dz * dz)
	if length < 1e-5 then
		return vx, 0, vz
	end
	local time = math.max(duration - math.max(0, latency), length / (speed * 1.5))
	return dx / time, dy / time, dz / time
end

-- Crossbow only.
function FieldShotRules.muzzleWeight(elapsed: number, remainingAtLaunch: number, speed: number): number
	if remainingAtLaunch <= 0 or speed <= 0 then
		return 0
	end
	return math.clamp(1 - elapsed / math.min(remainingAtLaunch, 8 / speed), 0, 1)
end
return FieldShotRules
