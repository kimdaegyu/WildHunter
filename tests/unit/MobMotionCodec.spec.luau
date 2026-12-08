--!strict

local MobMotionCodec = require("../../src/ReplicatedStorage/Shared/Util/MobMotionCodec")

local STATES = { "Dead", "Idle", "Chase", "Attack" }

local function yawErrorDeg(original: number, decoded: number): number
	local delta = math.deg(decoded - original)
	delta = (delta + 180) % 360 - 180
	return math.abs(delta)
end

local function entry(index: number, state: string, yawDeg: number, hpRatio: number): MobMotionCodec.MobMotionEntry
	return {
		mobId = index,
		monsterId = 100 + index,
		x = index * 3,
		y = -index,
		z = index * 5,
		yawRad = math.rad(yawDeg),
		hpRatio = hpRatio,
		state = state :: MobMotionCodec.MobVisualState,
	}
end

return function(t: any)
	local assert = t.assert

	t.test("roundtrips an empty list, one mob, and a 24-mob swarm", function()
		local emptyPacket = MobMotionCodec.encode(3, 12345.678, {})
		assert.equal(buffer.len(emptyPacket), MobMotionCodec.HEADER_BYTES)
		local emptyFloor, emptyTime, emptyEntries = MobMotionCodec.decode(emptyPacket)
		assert.equal(emptyFloor, 3)
		assert.equal(emptyTime, 12345.678)
		assert.equal(#emptyEntries, 0)

		local single = entry(7, "Attack", 12.345, 0.5)
		local singlePacket = MobMotionCodec.encode(1, 8.25, { single })
		assert.equal(buffer.len(singlePacket), MobMotionCodec.HEADER_BYTES + MobMotionCodec.STRIDE_BYTES)
		local singleFloor, singleTime, singleEntries = MobMotionCodec.decode(singlePacket)
		assert.equal(singleFloor, 1)
		assert.equal(singleTime, 8.25)
		assert.equal(#singleEntries, 1)
		assert.equal(singleEntries[1].mobId, 7)
		assert.equal(singleEntries[1].monsterId, 107)
		assert.equal(singleEntries[1].x, 21)
		assert.equal(singleEntries[1].y, -7)
		assert.equal(singleEntries[1].z, 35)
		assert.equal(singleEntries[1].state, "Attack")
		assert.truthy(yawErrorDeg(single.yawRad, singleEntries[1].yawRad) <= 0.01)
		assert.near(singleEntries[1].hpRatio, 0.5, 1 / 65535 + 1e-6)

		local swarm = {}
		for index = 1, 24 do
			local state = STATES[((index - 1) % 4) + 1]
			local yawDeg = (index * 15) - 180
			table.insert(swarm, entry(index, state, yawDeg, (index - 1) / 23))
		end
		local packet = MobMotionCodec.encode(15, 99.5, swarm)
		assert.equal(buffer.len(packet), 592)
		assert.equal(buffer.len(packet), MobMotionCodec.HEADER_BYTES + MobMotionCodec.STRIDE_BYTES * 24)
		local floor, serverTime, decoded = MobMotionCodec.decode(packet)
		assert.equal(floor, 15)
		assert.equal(serverTime, 99.5)
		assert.equal(#decoded, 24)
		for index, source in swarm do
			local back = decoded[index]
			assert.equal(back.mobId, source.mobId)
			assert.equal(back.monsterId, source.monsterId)
			assert.equal(back.x, source.x)
			assert.equal(back.y, source.y)
			assert.equal(back.z, source.z)
			assert.equal(back.state, source.state)
			assert.truthy(yawErrorDeg(source.yawRad, back.yawRad) <= 0.01)
			assert.near(back.hpRatio, source.hpRatio, 1 / 65535 + 1e-6)
		end
		assert.equal(decoded[1].state, "Dead")
		assert.equal(decoded[2].state, "Idle")
		assert.equal(decoded[3].state, "Chase")
		assert.equal(decoded[4].state, "Attack")
	end)

	t.test("wraps yaw and keeps centi-degree precision", function()
		local samples = { 0, 90, -90, 180, 270, -190, 12.345, -12.349 }
		local entries = {}
		for index, yawDeg in samples do
			table.insert(entries, entry(index, "Idle", yawDeg, 1))
		end
		local _, _, decoded = MobMotionCodec.decode(MobMotionCodec.encode(2, 1, entries))
		assert.equal(#decoded, #samples)
		for index, yawDeg in samples do
			assert.truthy(yawErrorDeg(math.rad(yawDeg), decoded[index].yawRad) <= 0.01)
		end
	end)

	t.test("rejects a short buffer, the wrong magic, and an unaligned length", function()
		local shortFloor, shortTime, shortEntries = MobMotionCodec.decode(buffer.create(15))
		assert.equal(shortFloor, nil)
		assert.equal(shortTime, nil)
		assert.equal(shortEntries, nil)

		local wrongMagic = MobMotionCodec.encode(1, 1, {})
		buffer.writeu32(wrongMagic, 0, 0x11111111)
		local magicFloor, magicTime, magicEntries = MobMotionCodec.decode(wrongMagic)
		assert.equal(magicFloor, nil)
		assert.equal(magicTime, nil)
		assert.equal(magicEntries, nil)

		local unaligned = buffer.create(MobMotionCodec.HEADER_BYTES + 10)
		buffer.writeu32(unaligned, 0, MobMotionCodec.MAGIC)
		local alignFloor, alignTime, alignEntries = MobMotionCodec.decode(unaligned)
		assert.equal(alignFloor, nil)
		assert.equal(alignTime, nil)
		assert.equal(alignEntries, nil)
	end)

	t.test("sanitizes non-finite positions, out-of-range ratios, and unknown state codes", function()
		local packet = MobMotionCodec.encode(4, 6, {
			{
				mobId = 70000,
				monsterId = -8,
				x = 0 / 0,
				y = math.huge,
				z = -math.huge,
				yawRad = 0 / 0,
				hpRatio = -1,
				state = "Chase",
			},
			{
				mobId = 2,
				monsterId = 9,
				x = 1.5,
				y = 2,
				z = 3,
				yawRad = 0,
				hpRatio = 5,
				state = "Idle",
			},
		})
		local floor, _, decoded = MobMotionCodec.decode(packet)
		assert.equal(floor, 4)
		assert.equal(decoded[1].mobId, 65535)
		assert.equal(decoded[1].monsterId, 0)
		assert.equal(decoded[1].x, 0)
		assert.equal(decoded[1].y, 0)
		assert.equal(decoded[1].z, 0)
		assert.equal(decoded[1].hpRatio, 0)
		assert.equal(decoded[1].state, "Chase")
		assert.equal(decoded[2].x, 1.5)
		assert.equal(decoded[2].hpRatio, 1)

		buffer.writeu8(packet, MobMotionCodec.HEADER_BYTES + 20, 9)
		local _, _, unknown = MobMotionCodec.decode(packet)
		assert.equal(unknown[1].state, "Dead")
		assert.equal(unknown[2].state, "Idle")
	end)
end
