--!strict

local fs = require("@lune/fs")
local MobCollisionRules = require("../../src/ReplicatedStorage/Shared/Rules/MobCollisionRules")

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

local function copyPlayers(players: { MobCollisionRules.PlayerCircle }): { MobCollisionRules.PlayerCircle }
	local copy: { MobCollisionRules.PlayerCircle } = {}
	for _, player in players do
		table.insert(copy, { x = player.x, z = player.z, alive = player.alive })
	end
	return copy
end

return function(t: any)
	local assert = t.assert

	t.test("resolveMobCollisionRadius handles explicit radius, height, clamps, and invalid inputs", function()
		assert.equal(MobCollisionRules.PLAYER_RADIUS, 1.35)
		assert.equal(MobCollisionRules.DEFAULT_MOB_RADIUS, 1.45)
		assert.equal(MobCollisionRules.MAX_SOLVER_NEIGHBORS, 8)
		assert.equal(MobCollisionRules.MAX_PUSH_PER_STEP, 1.8)
		assert.equal(MobCollisionRules.CLIENT_QUERY_PADDING, 6.0)
		assert.equal(MobCollisionRules.CLIENT_MAX_DY, 6.5)

		assert.equal(MobCollisionRules.resolveMobCollisionRadius(1.6, 9), 1.6)
		assert.equal(MobCollisionRules.resolveMobCollisionRadius(0.1, nil), 0.8)
		assert.equal(MobCollisionRules.resolveMobCollisionRadius(9, nil), 4.0)
		assert.near(MobCollisionRules.resolveMobCollisionRadius(nil, 2.6), 1.43, 1e-6)
		assert.equal(MobCollisionRules.resolveMobCollisionRadius(nil, 2.0), 1.25)
		assert.equal(MobCollisionRules.resolveMobCollisionRadius(nil, 8.0), 2.8)
		assert.equal(MobCollisionRules.resolveMobCollisionRadius(nil, nil), 1.45)
		assert.near(MobCollisionRules.resolveMobCollisionRadius(0, 2.6), 1.43, 1e-6)
		assert.equal(MobCollisionRules.resolveMobCollisionRadius(-2, nil), 1.45)
		assert.near(MobCollisionRules.resolveMobCollisionRadius(0 / 0, 2.6), 1.43, 1e-6)
		assert.equal(MobCollisionRules.resolveMobCollisionRadius(math.huge, nil), 1.45)
		assert.equal(MobCollisionRules.resolveMobCollisionRadius(nil, 0 / 0), 1.45)
		assert.equal(MobCollisionRules.resolveMobCollisionRadius(nil, -3), 1.45)
		assert.equal(MobCollisionRules.resolveMobCollisionRadius(nil, 0), 1.45)
	end)

	t.test("resolveMobAgainstPlayers keeps a mob outside 1 and 4 players without mutating inputs", function()
		local minDist = 1.45 + 1.35
		local one = { { x = 0, z = 0, alive = true } }
		local oneBefore = copyPlayers(one)
		local nx, nz, pushed = MobCollisionRules.resolveMobAgainstPlayers(0.4, 0.1, 1.45, one)
		assert.truthy(pushed)
		assert.truthy(dist(nx, nz, 0, 0) >= minDist - 1e-9)
		assert.deepEqual(one, oneBefore)

		local farX, farZ, farPushed = MobCollisionRules.resolveMobAgainstPlayers(10, 0, 1.45, one)
		assert.falsy(farPushed)
		assert.equal(farX, 10)
		assert.equal(farZ, 0)

		local four = {
			{ x = 0, z = 0, alive = true },
			{ x = 8, z = 0, alive = true },
			{ x = 0, z = 8, alive = true },
			{ x = 8, z = 8, alive = true },
		}
		local fourBefore = copyPlayers(four)
		local px, pz, fourPushed = MobCollisionRules.resolveMobAgainstPlayers(0.2, 0.1, 1.45, four)
		assert.truthy(fourPushed)
		for _, player in four do
			assert.truthy(dist(px, pz, player.x, player.z) >= minDist - 1e-6)
		end
		assert.deepEqual(four, fourBefore)

		local mixed = {
			{ x = 0, z = 0, alive = false },
			{ x = 20, z = 0, alive = true },
			{ x = 0 / 0, z = 0, alive = true },
			{ x = 0, z = math.huge, alive = true },
		}
		local mx, mz, mixedPushed = MobCollisionRules.resolveMobAgainstPlayers(0, 0, 1.45, mixed)
		assert.falsy(mixedPushed)
		assert.equal(mx, 0)
		assert.equal(mz, 0)

		local cx, cz, coincident = MobCollisionRules.resolveMobAgainstPlayers(3, 4, 1.45, {
			{ x = 3, z = 4, alive = true },
		})
		assert.truthy(coincident)
		assert.near(cx, 3, 1e-9)
		assert.near(cz, 4 + minDist, 1e-9)

		local nanX, nanZ, nanPushed = MobCollisionRules.resolveMobAgainstPlayers(0 / 0, 1, 1.45, one)
		assert.falsy(nanPushed)
		assert.truthy(nanX ~= nanX)
		assert.equal(nanZ, 1)
	end)

	t.test("resolvePlayerMobPushout slides, clamps, honors dodge pass-through, and stays finite", function()
		local minDist = 1.45 + 1.35
		local oneMob = { { x = 0, z = 0, radius = 1.45 } }
		local nextX, nextZ, pushed, nx, nz = MobCollisionRules.resolvePlayerMobPushout(1.5, 0, oneMob, 1, 1.35, false)
		assert.truthy(pushed)
		assert.truthy(dist(nextX, nextZ, 0, 0) >= minDist - 1e-9)
		assert.near(math.sqrt(nx * nx + nz * nz), 1, 1e-9)
		assert.truthy(nx > 0)

		local ring: { MobCollisionRules.MobCircle } = {}
		for index = 1, 8 do
			local angle = ((index - 1) / 8) * math.pi * 2
			table.insert(ring, {
				x = math.cos(angle) * 1.2,
				z = math.sin(angle) * 1.2,
				radius = 1.45,
			})
		end
		local ringX, ringZ, ringPushed, ringNx, ringNz =
			MobCollisionRules.resolvePlayerMobPushout(0, 0, ring, 8, 1.35, false)
		assert.truthy(ringPushed)
		local ringDisp = dist(ringX, ringZ, 0, 0)
		assert.truthy(ringDisp <= MobCollisionRules.MAX_PUSH_PER_STEP + 1e-9)
		assert.near(math.sqrt(ringNx * ringNx + ringNz * ringNz), 1, 1e-9)

		local clampX, clampZ, clampPushed =
			MobCollisionRules.resolvePlayerMobPushout(0, 0, { { x = 0, z = 0, radius = 1.45 } }, 1, 1.35, false)
		assert.truthy(clampPushed)
		assert.near(dist(clampX, clampZ, 0, 0), MobCollisionRules.MAX_PUSH_PER_STEP, 1e-9)
		assert.near(clampX, 0, 1e-9)
		assert.truthy(clampZ > 0)

		local passX, passZ, passPushed, passNx, passNz =
			MobCollisionRules.resolvePlayerMobPushout(1.5, 0, oneMob, 1, 1.35, true)
		assert.falsy(passPushed)
		assert.equal(passX, 1.5)
		assert.equal(passZ, 0)
		assert.equal(passNx, 0)
		assert.equal(passNz, 0)

		local many: { MobCollisionRules.MobCircle } = {
			{ x = 1.6, z = 0, radius = 1.45 },
			{ x = 40, z = 0, radius = 1.45 },
			{ x = 0, z = 40, radius = 1.45 },
			{ x = -40, z = 0, radius = 1.45 },
			{ x = 0, z = -40, radius = 1.45 },
			{ x = 30, z = 30, radius = 1.45 },
			{ x = -30, z = 30, radius = 1.45 },
			{ x = 30, z = -30, radius = 1.45 },
			{ x = 0.1, z = 0.1, radius = 1.45 },
		}
		local limitedX, limitedZ, limitedPushed =
			MobCollisionRules.resolvePlayerMobPushout(3.0, 0, many, 1, 1.35, false)
		assert.truthy(limitedPushed)
		assert.truthy(dist(limitedX, limitedZ, 1.6, 0) >= minDist - 1e-6)

		local ignoredX, ignoredZ, ignoredPushed =
			MobCollisionRules.resolvePlayerMobPushout(3.0, 0, many, 0, 1.35, false)
		assert.falsy(ignoredPushed)
		assert.equal(ignoredX, 3.0)
		assert.equal(ignoredZ, 0)

		local nanX, nanZ, nanPushed, nanNx, nanNz =
			MobCollisionRules.resolvePlayerMobPushout(0 / 0, 1, oneMob, 1, 1.35, false)
		assert.falsy(nanPushed)
		assert.truthy(nanX ~= nanX)
		assert.equal(nanZ, 1)
		assert.equal(nanNx, 0)
		assert.equal(nanNz, 0)

		local infX, infZ, infPushed = MobCollisionRules.resolvePlayerMobPushout(math.huge, 0, oneMob, 1, 1.35, false)
		assert.falsy(infPushed)
		assert.equal(infX, math.huge)
		assert.equal(infZ, 0)

		local emptyX, emptyZ, emptyPushed = MobCollisionRules.resolvePlayerMobPushout(1, 2, {}, 0, 1.35, false)
		assert.falsy(emptyPushed)
		assert.equal(emptyX, 1)
		assert.equal(emptyZ, 2)
	end)

	t.test("stripInwardVelocity removes inward motion and preserves tangent or outward slide", function()
		local vx, vz = MobCollisionRules.stripInwardVelocity(-4, 3, 1, 0)
		assert.near(vx, 0, 1e-9)
		assert.near(vz, 3, 1e-9)

		local outX, outZ = MobCollisionRules.stripInwardVelocity(5, 2, 1, 0)
		assert.equal(outX, 5)
		assert.equal(outZ, 2)

		local tanX, tanZ = MobCollisionRules.stripInwardVelocity(0, 4, 1, 0)
		assert.equal(tanX, 0)
		assert.equal(tanZ, 4)

		local safeX, safeZ = MobCollisionRules.stripInwardVelocity(0 / 0, 2, 1, 0)
		assert.truthy(safeX ~= safeX)
		assert.equal(safeZ, 2)

		local zeroX, zeroZ = MobCollisionRules.stripInwardVelocity(3, -1, 0, 0)
		assert.equal(zeroX, 3)
		assert.equal(zeroZ, -1)

		local nanNx, nanNz = MobCollisionRules.stripInwardVelocity(3, -1, 0 / 0, 1)
		assert.equal(nanNx, 3)
		assert.equal(nanNz, -1)
	end)

	t.test("rules module stays pure Luau with strict mode and no Roblox globals", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Rules/MobCollisionRules.luau") :: string
		assert.equal(string.sub(source, 1, 9), "--!strict")
		local code = string.gsub(source, "%-%-[^\n]*", "")
		for _, banned in ipairs({
			"game",
			"workspace",
			"script",
			"RunService",
			"Players",
			"Instance",
			"task",
			"tick",
			"os",
			"Random",
			"Enum",
			"Vector3",
			"CFrame",
			"require",
		}) do
			assert.falsy(string.find(code, "%f[%w_]" .. banned .. "%f[^%w_]"), "forbidden global " .. banned)
		end
	end)
end
