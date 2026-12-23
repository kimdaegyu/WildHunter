--!strict

local fs = require("@lune/fs")
local PenCollisionRules = require("../../src/ReplicatedStorage/Shared/Rules/PenCollisionRules")

type Body = PenCollisionRules.Body
type Zone = PenCollisionRules.Zone

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

local function makeBody(
	x: number,
	z: number,
	radius: number,
	fixed: boolean?,
	minX: number?,
	maxX: number?,
	minZ: number?,
	maxZ: number?,
	zone: number?
): Body
	return {
		x = x,
		z = z,
		radius = radius,
		fixed = fixed == true,
		minX = minX or -40,
		maxX = maxX or 40,
		minZ = minZ or -40,
		maxZ = maxZ or 40,
		zone = zone,
	}
end

local function snapshot(bodies: { Body }): { { x: number, z: number } }
	local copy: { { x: number, z: number } } = {}
	for _, body in bodies do
		table.insert(copy, { x = body.x, z = body.z })
	end
	return copy
end

local function pairMinDist(a: Body, b: Body): number
	return PenCollisionRules.SOFT_FACTOR * (a.radius + b.radius)
end

return function(t: any)
	local assert = t.assert

	t.test("exports a deterministic 2-4 pass solver and 0.75 soft factor", function()
		assert.equal(PenCollisionRules.SOFT_FACTOR, 0.75)
		assert.truthy(PenCollisionRules.SOLVER_PASSES >= 2)
		assert.truthy(PenCollisionRules.SOLVER_PASSES <= 4)
	end)

	t.test("separates overlapping movable bodies with equal correction", function()
		local a = makeBody(0, 0, 1)
		local b = makeBody(1, 0, 1)
		local bodies = { a, b }
		local minDist = pairMinDist(a, b)
		assert.near(minDist, 1.5, 1e-9)

		PenCollisionRules.resolve(bodies, {})

		assert.near(dist(a.x, a.z, b.x, b.z), minDist, 1e-6)
		assert.near(a.x, -0.25, 1e-6)
		assert.near(b.x, 1.25, 1e-6)
		assert.near(a.z, 0, 1e-9)
		assert.near(b.z, 0, 1e-9)
	end)

	t.test("applies full correction when the other body is fixed and never moves workouts", function()
		local workout = makeBody(0, 0, 1.2, true)
		local walker = makeBody(0.4, 0, 1.2, false)
		local bodies = { workout, walker }
		local minDist = pairMinDist(workout, walker)

		PenCollisionRules.resolve(bodies, {})

		assert.equal(workout.x, 0)
		assert.equal(workout.z, 0)
		assert.near(dist(workout.x, workout.z, walker.x, walker.z), minDist, 1e-6)
		assert.truthy(walker.x > 0.4)
	end)

	t.test("leaves two overlapping fixed bodies unmoved", function()
		local a = makeBody(0, 0, 2, true)
		local b = makeBody(0.2, 0, 2, true)
		PenCollisionRules.resolve({ a, b }, {})
		assert.equal(a.x, 0)
		assert.equal(a.z, 0)
		assert.equal(b.x, 0.2)
		assert.equal(b.z, 0)
	end)

	t.test("clamps movable centers to supplied bounds at the edges", function()
		local body = makeBody(9.5, -9.5, 1, false, -8, 8, -8, 8)
		PenCollisionRules.resolve({ body }, {})
		assert.equal(body.x, 8)
		assert.equal(body.z, -8)

		local pinned = makeBody(0, 0, 1, true, -1, 1, -1, 1)
		local edge = makeBody(0.2, 0, 1, false, -2, 0.4, -2, 2)
		PenCollisionRules.resolve({ pinned, edge }, {})
		assert.equal(pinned.x, 0)
		assert.equal(pinned.z, 0)
		assert.truthy(edge.x <= 0.4 + 1e-9)
		assert.truthy(edge.x >= -2 - 1e-9)
		assert.truthy(edge.z >= -2 - 1e-9)
		assert.truthy(edge.z <= 2 + 1e-9)
	end)

	t.test("excludes zones by radius plus 0.75 body radius except the assigned 1-based zone", function()
		local zones: { Zone } = {
			{ x = 0, z = 0, radius = 4 },
			{ x = 12, z = 0, radius = 3 },
		}

		local outsider = makeBody(1, 0, 2)
		PenCollisionRules.resolve({ outsider }, zones)
		assert.near(dist(outsider.x, outsider.z, 0, 0), 4 + 0.75 * 2, 1e-6)

		local assigned = makeBody(1, 0, 2, false, -40, 40, -40, 40, 1)
		PenCollisionRules.resolve({ assigned }, zones)
		assert.near(assigned.x, 1, 1e-9)
		assert.near(assigned.z, 0, 1e-9)

		local otherZone = makeBody(12.2, 0, 2, false, -40, 40, -40, 40, 1)
		PenCollisionRules.resolve({ otherZone }, zones)
		assert.near(dist(otherZone.x, otherZone.z, 12, 0), 3 + 0.75 * 2, 1e-6)
		assert.truthy(dist(otherZone.x, otherZone.z, 0, 0) >= 4 + 0.75 * 2 - 1e-6)
	end)

	t.test("resolves coincident centers deterministically", function()
		local first = { makeBody(3, 4, 1), makeBody(3, 4, 1) }
		local second = { makeBody(3, 4, 1), makeBody(3, 4, 1) }
		PenCollisionRules.resolve(first, {})
		PenCollisionRules.resolve(second, {})
		assert.deepEqual(snapshot(first), snapshot(second))
		assert.near(dist(first[1].x, first[1].z, first[2].x, first[2].z), 1.5, 1e-6)
		assert.near(first[1].x, 3, 1e-9)
		assert.near(first[2].x, 3, 1e-9)
		assert.truthy(first[1].z ~= first[2].z)

		local zoneHit = makeBody(0, 0, 2)
		PenCollisionRules.resolve({ zoneHit }, { { x = 0, z = 0, radius = 4 } })
		assert.near(zoneHit.x, 0, 1e-9)
		assert.near(zoneHit.z, 4 + 0.75 * 2, 1e-6)
	end)

	t.test("keeps 13 agents inside bounds, separated, and deterministic", function()
		local function pack(): { Body }
			local bodies: { Body } = {}
			for index = 1, 13 do
				local col = (index - 1) % 4
				local row = math.floor((index - 1) / 4)
				table.insert(bodies, makeBody(col * 0.8, row * 0.8, 1.1, false, -16, 16, -16, 16))
			end
			return bodies
		end

		local a = pack()
		local b = pack()
		PenCollisionRules.resolve(a, {})
		PenCollisionRules.resolve(b, {})
		assert.deepEqual(snapshot(a), snapshot(b))

		for _, body in a do
			assert.truthy(body.x >= -16 - 1e-9 and body.x <= 16 + 1e-9)
			assert.truthy(body.z >= -16 - 1e-9 and body.z <= 16 + 1e-9)
			assert.truthy(body.x == body.x and body.z == body.z)
		end

		for i = 1, 13 do
			for j = i + 1, 13 do
				assert.truthy(dist(a[i].x, a[i].z, a[j].x, a[j].z) >= pairMinDist(a[i], a[j]) - 1e-3)
			end
		end
	end)

	t.test("does not mutate zones and ignores empty or already separated inputs", function()
		local zones: { Zone } = { { x = 0, z = 0, radius = 2 } }
		local zoneBefore = { x = zones[1].x, z = zones[1].z, radius = zones[1].radius }
		local farA = makeBody(-10, 0, 1)
		local farB = makeBody(10, 0, 1)
		PenCollisionRules.resolve({ farA, farB }, zones)
		assert.equal(farA.x, -10)
		assert.equal(farB.x, 10)
		assert.deepEqual(zones[1], zoneBefore)

		PenCollisionRules.resolve({}, zones)
		PenCollisionRules.resolve({ makeBody(0, 0, 1) }, {})
	end)

	t.test("larger monster pushes past smaller monster without being deflected", function()
		local big = makeBody(0, 0, 2.0)
		big.size = 6.0
		big.order = 5
		local small = makeBody(1.0, 0, 1.0)
		small.size = 4.0
		small.order = 1

		PenCollisionRules.resolve({ big, small }, {})

		assert.near(big.x, 0, 1e-6)
		assert.near(big.z, 0, 1e-6)
		assert.near(dist(big.x, big.z, small.x, small.z), pairMinDist(big, small), 1e-6)
		assert.truthy(small.x > 1.0)
	end)

	t.test("equal-size monsters give priority to the earlier-created monster", function()
		local older = makeBody(0, 0, 2.0)
		older.size = 5.0
		older.order = 1
		local newer = makeBody(1.0, 0, 2.0)
		newer.size = 5.0
		newer.order = 2

		PenCollisionRules.resolve({ older, newer }, {})

		assert.near(older.x, 0, 1e-6)
		assert.near(older.z, 0, 1e-6)
		assert.near(dist(older.x, older.z, newer.x, newer.z), pairMinDist(older, newer), 1e-6)
		assert.truthy(newer.x > 1.0)
	end)

	t.test("smooth per-frame yielding lets a moving dominant monster slide past without jitter", function()
		local dominant = makeBody(0, 0, 2.0)
		dominant.size = 6.0
		dominant.order = 1
		dominant.dirX = 0
		dominant.dirZ = 1
		dominant.moving = true

		local yielding = makeBody(0.05, 2.5, 1.5)
		yielding.size = 4.0
		yielding.order = 2

		local dt = 1 / 60
		local prevDist = dist(dominant.x, dominant.z, yielding.x, yielding.z)
		local lateralShift = 0
		for _ = 1, 60 do
			dominant.z += 4.0 * dt
			local beforeX = yielding.x
			PenCollisionRules.resolveSmooth({ dominant, yielding }, {}, dt)
			lateralShift += math.abs(yielding.x - beforeX)
			-- Dominant monster keeps straight line untouched.
			assert.near(dominant.x, 0, 1e-6)
			-- Yielding step per frame is bounded (no sudden teleport pop).
			assert.truthy(math.abs(yielding.x - beforeX) <= PenCollisionRules.MAX_SMOOTH_SPEED * dt + 1e-5)
		end
		-- Yielding monster glided sideways out of the lane while dominant passed cleanly.
		assert.truthy(lateralShift > 0.5)
		assert.truthy(dominant.z > yielding.z)
		assert.truthy(prevDist > 0)
	end)

	t.test("smooth solver slides out of workout zones instead of popping", function()
		local zones: { Zone } = {
			{ x = 0, z = 0, radius = 4 },
		}
		local walker = makeBody(0.2, 0, 2)
		local dt = 1 / 60
		local beforeX, beforeZ = walker.x, walker.z
		PenCollisionRules.resolveSmooth({ walker }, zones, dt)
		local moved = dist(walker.x, walker.z, beforeX, beforeZ)
		assert.truthy(moved > 0)
		assert.truthy(moved <= PenCollisionRules.MAX_SMOOTH_SPEED * dt + 1e-5)
		assert.truthy(dist(walker.x, walker.z, 0, 0) < 4 + 0.75 * 2)
	end)

	t.test("smooth solver never allows bodies to escape fence bounds", function()
		local fixedBoss = makeBody(9, 0, 4)
		fixedBoss.fixed = true
		local walker = makeBody(9.5, 0, 2)
		walker.minX = -10
		walker.maxX = 10
		walker.minZ = -10
		walker.maxZ = 10
		for _ = 1, 30 do
			PenCollisionRules.resolveSmooth({ fixedBoss, walker }, {}, 1 / 60)
			assert.truthy(walker.x >= walker.minX and walker.x <= walker.maxX)
			assert.truthy(walker.z >= walker.minZ and walker.z <= walker.maxZ)
		end
	end)

	t.test("steerTarget routes lower-priority walkers around higher-priority monsters only", function()
		local big = makeBody(0, 5, 2.0)
		big.size = 6.0
		big.order = 1
		local small = makeBody(0, 0, 1.5)
		small.size = 4.0
		small.order = 2

		-- Small walking straight through big gets steered laterally around big.
		local sx, _ = PenCollisionRules.steerTarget(2, { big, small }, {}, 0, 12)
		assert.truthy(math.abs(sx) > 1.5)

		-- Big walking straight through small keeps its direct target.
		local bx, bz = PenCollisionRules.steerTarget(1, { big, small }, {}, 0, -5)
		assert.near(bx, 0, 1e-6)
		assert.near(bz, -5, 1e-6)
	end)

	t.test("rules module stays pure Luau with strict mode and no Roblox globals", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Rules/PenCollisionRules.luau") :: string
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
