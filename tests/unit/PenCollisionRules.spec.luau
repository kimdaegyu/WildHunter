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
