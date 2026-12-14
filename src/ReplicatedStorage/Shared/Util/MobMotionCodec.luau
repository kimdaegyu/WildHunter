--!strict
-- Loss-tolerant absolute mob snapshot. A dropped packet heals on the next one.
-- Header is 16 bytes and each mob is a fixed 24-byte stride (24 mobs = 592 bytes).

local MobMotionCodec = {}

export type MobVisualState = "Dead" | "Idle" | "Chase" | "Attack"

export type MobMotionEntry = {
	mobId: number,
	monsterId: number,
	x: number,
	y: number,
	z: number,
	yawRad: number,
	hpRatio: number,
	state: MobVisualState,
	attackSeq: number?,
}

MobMotionCodec.MAGIC = 0x57484D01
MobMotionCodec.HEADER_BYTES = 16
MobMotionCodec.STRIDE_BYTES = 24
MobMotionCodec.MAX_ENTRIES_PER_PACKET = 35

local MAGIC = MobMotionCodec.MAGIC
local HEADER_BYTES = MobMotionCodec.HEADER_BYTES
local STRIDE_BYTES = MobMotionCodec.STRIDE_BYTES
local MAX_ENTRIES_PER_PACKET = MobMotionCodec.MAX_ENTRIES_PER_PACKET
local U16_MAX = 65535
local U32_MAX = 4294967295
local U8_MAX = 255
local YAW_MIN = -32768
local YAW_MAX = 32767

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function wrapDegrees(degrees: number): number
	return (degrees + 180) % 360 - 180
end

local function packU32(value: number): number
	if not isFinite(value) then
		return 0
	end
	local whole = math.floor(value)
	if whole < 0 then
		return 0
	end
	if whole > U32_MAX then
		return U32_MAX
	end
	return whole
end

local function packU16(value: number): number
	if not isFinite(value) then
		return 0
	end
	local whole = math.floor(value)
	if whole < 0 then
		return 0
	end
	if whole > U16_MAX then
		return U16_MAX
	end
	return whole
end

local function packU8(value: number?): number
	if value == nil or not isFinite(value) then
		return 0
	end
	local whole = math.floor(value)
	if whole < 0 then
		return 0
	end
	if whole > U8_MAX then
		return U8_MAX
	end
	return whole
end

local function packF32(value: number): number
	if not isFinite(value) then
		return 0
	end
	return value
end

local function packYawCenti(yawRad: number): number
	if not isFinite(yawRad) then
		return 0
	end
	local centi = math.floor(wrapDegrees(math.deg(yawRad)) * 100 + 0.5)
	return math.clamp(centi, YAW_MIN, YAW_MAX)
end

local function packHpRatio(hpRatio: number): number
	if not isFinite(hpRatio) then
		return 0
	end
	local clamped = math.clamp(hpRatio, 0, 1)
	return math.clamp(math.floor(clamped * U16_MAX + 0.5), 0, U16_MAX)
end

local function packState(state: MobVisualState): number
	if state == "Idle" then
		return 1
	end
	if state == "Chase" then
		return 2
	end
	if state == "Attack" then
		return 3
	end
	return 0
end

local function unpackState(code: number): MobVisualState
	if code == 1 then
		return "Idle"
	end
	if code == 2 then
		return "Chase"
	end
	if code == 3 then
		return "Attack"
	end
	return "Dead"
end

function MobMotionCodec.encode(floor: number, serverTime: number, entries: { MobMotionEntry }): buffer
	local packet = buffer.create(HEADER_BYTES + #entries * STRIDE_BYTES)
	buffer.writeu32(packet, 0, MAGIC)
	buffer.writeu32(packet, 4, packU32(floor))
	buffer.writef64(packet, 8, if isFinite(serverTime) then serverTime else 0)
	for index, entry in entries do
		local offset = HEADER_BYTES + (index - 1) * STRIDE_BYTES
		buffer.writeu16(packet, offset, packU16(entry.mobId))
		buffer.writeu16(packet, offset + 2, packU16(entry.monsterId))
		buffer.writef32(packet, offset + 4, packF32(entry.x))
		buffer.writef32(packet, offset + 8, packF32(entry.y))
		buffer.writef32(packet, offset + 12, packF32(entry.z))
		buffer.writei16(packet, offset + 16, packYawCenti(entry.yawRad))
		buffer.writeu16(packet, offset + 18, packHpRatio(entry.hpRatio))
		buffer.writeu8(packet, offset + 20, packState(entry.state))
		buffer.writeu8(packet, offset + 21, packU8(entry.attackSeq))
		buffer.writeu16(packet, offset + 22, 0)
	end
	return packet
end

function MobMotionCodec.decode(packet: buffer): (number?, number?, { MobMotionEntry }?)
	local length = buffer.len(packet)
	if length < HEADER_BYTES or (length - HEADER_BYTES) % STRIDE_BYTES ~= 0 then
		return nil, nil, nil
	end
	if buffer.readu32(packet, 0) ~= MAGIC then
		return nil, nil, nil
	end

	local floor = buffer.readu32(packet, 4)
	local serverTime = buffer.readf64(packet, 8)
	local entries: { MobMotionEntry } = {}
	local count = (length - HEADER_BYTES) / STRIDE_BYTES
	for index = 0, count - 1 do
		local offset = HEADER_BYTES + index * STRIDE_BYTES
		local centi = buffer.readi16(packet, offset + 16)
		table.insert(entries, {
			mobId = buffer.readu16(packet, offset),
			monsterId = buffer.readu16(packet, offset + 2),
			x = buffer.readf32(packet, offset + 4),
			y = buffer.readf32(packet, offset + 8),
			z = buffer.readf32(packet, offset + 12),
			yawRad = math.rad(centi / 100),
			hpRatio = buffer.readu16(packet, offset + 18) / U16_MAX,
			state = unpackState(buffer.readu8(packet, offset + 20)),
			attackSeq = buffer.readu8(packet, offset + 21),
		})
	end
	return floor, serverTime, entries
end

function MobMotionCodec.encodeChunked(
	floor: number,
	serverTime: number,
	entries: { MobMotionEntry },
	maxEntriesPerPacket: number?
): { buffer }
	if #entries == 0 then
		return {}
	end
	local maxPer = MAX_ENTRIES_PER_PACKET
	if maxEntriesPerPacket ~= nil and isFinite(maxEntriesPerPacket) then
		maxPer = math.clamp(math.floor(maxEntriesPerPacket), 1, MAX_ENTRIES_PER_PACKET)
	end
	local packets: { buffer } = {}
	local index = 1
	while index <= #entries do
		local chunk: { MobMotionEntry } = {}
		for _ = 1, maxPer do
			local entry = entries[index]
			if entry == nil then
				break
			end
			table.insert(chunk, entry)
			index += 1
		end
		table.insert(packets, MobMotionCodec.encode(floor, serverTime, chunk))
	end
	return packets
end

return MobMotionCodec
