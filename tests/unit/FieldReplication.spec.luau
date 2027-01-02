--!strict
local R = require("../../src/ReplicatedStorage/Shared/Util/FieldReplication")
return function(t)
	local assert = t.assert
	t.test("reliable shots encode a 28-byte spawn with shooter identity and compact early stops", function()
		local events = {
			{
				kind = "Spawn",
				projectileId = 512,
				monsterId = 1503,
				mobId = 324,
				aimDistance = 18.25,
				x = -129.25,
				y = -7350.5,
				z = 211.125,
				vx = -30.5,
				vz = 15,
				maxRange = 34,
			},
			{ kind = "Hit", projectileId = 511 },
			{ kind = "Expire", projectileId = 510 },
			{ kind = "Expire", projectileId = 509, natural = true },
		}
		local packet = R.encode(15, 513.25, events)
		assert.equal(buffer.len(packet), 12 + 28 + 6 + 6)
		local body = R.decode(packet)
		assert.equal(body.floor, 15)
		assert.equal(body.serverTime, 513.25)
		assert.equal(#body.events, 3)
		assert.deepEqual(body.events[1], events[1])
		assert.equal(body.events[2].kind, "Hit")
		assert.equal(body.events[3].kind, "Expire")
		assert.equal(R.encode(1, 0, { events[4] }), nil)
		for n = 0, buffer.len(packet) - 1 do
			local cut = buffer.create(n)
			buffer.copy(cut, 0, packet, 0, n)
			assert.equal(R.decode(cut), nil)
		end
		local second = table.clone(events[1])
		second.mobId = 325
		second.projectileId = 513
		local pair = R.decode(R.encode(15, 513.25, { events[1], second }))
		assert.equal(pair.events[1].mobId, 324)
		assert.equal(pair.events[2].mobId, 325)
		local legacy = buffer.create(36)
		buffer.copy(legacy, 0, packet, 0, 36)
		buffer.writeu8(legacy, 0, 1)
		buffer.writeu16(legacy, 2, 1)
		assert.equal(R.decode(legacy).events[1].mobId, nil)
		local v2 = buffer.create(38)
		buffer.copy(v2, 0, packet, 0, 38)
		buffer.writeu8(v2, 0, 2)
		buffer.writeu16(v2, 2, 1)
		local old = R.decode(v2).events[1]
		assert.equal(old.mobId, 324)
		assert.equal(old.aimDistance, nil)
		buffer.writeu8(legacy, 0, 4)
		assert.equal(R.decode(legacy), nil)
		buffer.writef32(packet, 26, 0 / 0)
		assert.equal(R.decode(packet), nil)
	end)
	t.test("idle distance reduces updates while threats and death keep cadence", function()
		local function count(z, state)
			local n = 0
			for tick = 1, 30 do
				if R.due(tick, 0, 0, 0, z, state) then
					n += 1
				end
			end
			return n
		end
		assert.equal(count(60, "Idle"), 30)
		assert.equal(count(95, "Chase"), 15)
		assert.equal(count(170, "Idle"), 10)
		assert.equal(count(170, "Attack"), 30)
		assert.equal(count(170, "Dead"), 30)
	end)
end
