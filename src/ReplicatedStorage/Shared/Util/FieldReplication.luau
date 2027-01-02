--!strict
-- Reliable shot batches. Header: version, floor, count, f64 server time.
-- Record: u32 ID, u16 monster (0=expire, 65535=hit). Spawn extends this
-- with XZ in 1/64 stud, Y f32, velocity XZ f32, range in 1/64 stud, then u16 firing mob ID (v2).
local R = {}
-- v3 adds u16 distance to the locked aim point in 1/64 stud (zero if absent).
local VERSION = 3
local HIT = 65535
type Event = {
	kind: string,
	projectileId: number,
	monsterId: number?,
	mobId: number?,
	aimDistance: number?,
	x: number?,
	y: number?,
	z: number?,
	vx: number?,
	vz: number?,
	maxRange: number?,
	natural: boolean?,
}
local function finite(n: number): boolean
	return n == n and math.abs(n) < math.huge
end

function R.encode(floor: number, now: number, events: { Event }): buffer?
	local bytes, count = 12, 0
	for _, e in events do
		if not e.natural then
			count += 1
			bytes += if e.kind == "Spawn" then 28 else 6
		end
	end
	if count == 0 then
		return nil
	end
	local b = buffer.create(bytes)
	buffer.writeu8(b, 0, VERSION)
	buffer.writeu8(b, 1, floor)
	buffer.writeu16(b, 2, count)
	buffer.writef64(b, 4, now)
	local i = 12
	for _, e in events do
		if e.natural then
			continue
		end
		buffer.writeu32(b, i, e.projectileId)
		if e.kind == "Spawn" then
			buffer.writeu16(b, i + 4, e.monsterId :: number)
			buffer.writei16(b, i + 6, math.round((e.x :: number) * 64))
			buffer.writei16(b, i + 8, math.round((e.z :: number) * 64))
			buffer.writef32(b, i + 10, e.y :: number)
			buffer.writef32(b, i + 14, e.vx :: number)
			buffer.writef32(b, i + 18, e.vz :: number)
			buffer.writeu16(b, i + 22, math.round((e.maxRange :: number) * 64))
			local shooter = e.mobId or 0
			buffer.writeu16(b, i + 24, if shooter >= 1 and shooter <= 65535 and shooter % 1 == 0 then shooter else 0)
			local aim = e.aimDistance or 0
			buffer.writeu16(
				b,
				i + 26,
				if finite(aim) and aim > 0 then math.clamp(math.round(aim * 64), 1, 65535) else 0
			)
			i += 28
		else
			buffer.writeu16(b, i + 4, if e.kind == "Hit" then HIT else 0)
			i += 6
		end
	end
	return b
end

function R.decode(b: buffer): { floor: number, serverTime: number, events: { Event } }?
	local size = buffer.len(b)
	if size < 12 then
		return nil
	end
	local version = buffer.readu8(b, 0)
	if version ~= VERSION and version ~= 2 and version ~= 1 then
		return nil
	end
	local spawnBytes = if version == 1 then 24 elseif version == 2 then 26 else 28
	local floor, count, now = buffer.readu8(b, 1), buffer.readu16(b, 2), buffer.readf64(b, 4)
	if floor < 1 or floor > 15 or not finite(now) or count < 1 or size < 12 + count * 6 then
		return nil
	end
	local events: { Event } = {}
	local i = 12
	for _ = 1, count do
		if i + 6 > size then
			return nil
		end
		local id, tag = buffer.readu32(b, i), buffer.readu16(b, i + 4)
		if id == 0 then
			return nil
		end
		if tag == 0 or tag == HIT then
			table.insert(events, { kind = if tag == HIT then "Hit" else "Expire", projectileId = id })
			i += 6
		else
			if i + spawnBytes > size then
				return nil
			end
			local y, vx, vz = buffer.readf32(b, i + 10), buffer.readf32(b, i + 14), buffer.readf32(b, i + 18)
			local range = buffer.readu16(b, i + 22) / 64
			if not finite(y) or not finite(vx) or not finite(vz) or range <= 0 or vx * vx + vz * vz <= 0 then
				return nil
			end
			table.insert(events, {
				kind = "Spawn",
				projectileId = id,
				monsterId = tag,
				aimDistance = if version < 3 or buffer.readu16(b, i + 26) == 0
					then nil
					else buffer.readu16(b, i + 26) / 64,
				mobId = if version == 1 or buffer.readu16(b, i + 24) == 0 then nil else buffer.readu16(b, i + 24),
				x = buffer.readi16(b, i + 6) / 64,
				z = buffer.readi16(b, i + 8) / 64,
				y = y,
				vx = vx,
				vz = vz,
				maxRange = range,
			})
			i += spawnBytes
		end
	end
	if i ~= size then
		return nil
	end
	return { floor = floor, serverTime = now, events = events }
end

function R.due(tick: number, viewX: number, viewZ: number, x: number, z: number, state: string): boolean
	if state == "Attack" or state == "Dead" then
		return true
	end
	local d = (x - viewX) ^ 2 + (z - viewZ) ^ 2
	return d <= 75 ^ 2 or tick % (if d <= 140 ^ 2 then 2 else 3) == 0
end
return R
