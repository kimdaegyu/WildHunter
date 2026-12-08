--!strict

local SoftAimRules = require("../../src/ReplicatedStorage/Shared/Rules/SoftAimRules")

local ORIGIN = { x = 0, z = 0 }
local NORTH = { x = 0, z = 1 }

local function polar(degrees: number, dist: number): { x: number, z: number }
	local radians = math.rad(degrees)
	return { x = math.sin(radians) * dist, z = math.cos(radians) * dist }
end

local function angleBetween(a: { x: number, z: number }, b: { x: number, z: number }): number
	local dot = math.clamp(a.x * b.x + a.z * b.z, -1, 1)
	return math.deg(math.acos(dot))
end

return function(t: any)
	local assert = t.assert

	t.test("normalizes vectors and falls back when the input has no length", function()
		local north = SoftAimRules.normalize({ x = 0, z = 5 })
		assert.near(north.x, 0)
		assert.near(north.z, 1)
		local east = SoftAimRules.normalize({ x = 0, z = 0 }, { x = 3, z = 0 })
		assert.near(east.x, 1)
		assert.near(east.z, 0)
		local fallback = SoftAimRules.normalize({ x = 0, z = 0 })
		assert.near(fallback.x, 0)
		assert.near(fallback.z, 1)
	end)

	t.test("ignores targets outside the cone, outside range, or already dead", function()
		local result = SoftAimRules.resolveAim(ORIGIN, NORTH, {
			{ id = "wide", pos = polar(31, 8), alive = true },
			{ id = "far", pos = polar(0, 18.01), alive = true },
			{ id = "dead", pos = polar(0, 6), alive = false },
			{ id = "origin", pos = { x = 0, z = 0 }, alive = true },
		}, 30, 18, 0.65)
		assert.falsy(result.assisted)
		assert.equal(result.targetId, nil)
		assert.near(result.dir.x, 0)
		assert.near(result.dir.z, 1)
	end)

	t.test("accepts the cone and range boundary and pulls toward the centered target", function()
		local edge = SoftAimRules.resolveAim(ORIGIN, NORTH, {
			{ id = "edge", pos = polar(30, 18), alive = true },
		}, 30, 18, nil)
		assert.truthy(edge.assisted)
		assert.equal(edge.targetId, "edge")

		local explicit = SoftAimRules.resolveAim(ORIGIN, NORTH, {
			{ id = "edge", pos = polar(30, 18) },
		}, 30, 18, 0.65)
		assert.near(edge.dir.x, explicit.dir.x)
		assert.near(edge.dir.z, explicit.dir.z)

		local targetDir = SoftAimRules.normalize(polar(20, 10))
		local pulled = SoftAimRules.resolveAim(ORIGIN, NORTH, {
			{ id = "mob", pos = polar(20, 10), alive = true },
		}, 30, 18, 0.65)
		assert.truthy(pulled.assisted)
		assert.equal(pulled.targetId, "mob")
		local desiredAngle = angleBetween(NORTH, targetDir)
		local resultAngle = angleBetween(pulled.dir, targetDir)
		local drift = angleBetween(pulled.dir, NORTH)
		assert.truthy(resultAngle < desiredAngle, "aim moves closer to the target")
		assert.truthy(drift > 0 and drift < desiredAngle, "aim does not fully snap")
	end)

	t.test("prefers the smaller angle and breaks remaining ties by distance", function()
		local byAngle = SoftAimRules.resolveAim(ORIGIN, NORTH, {
			{ id = "close-wide", pos = polar(20, 4), alive = true },
			{ id = "far-centered", pos = polar(5, 12), alive = true },
		}, 30, 18, 0.65)
		assert.equal(byAngle.targetId, "far-centered")

		local byDistance = SoftAimRules.resolveAim(ORIGIN, NORTH, {
			{ id = "far", pos = polar(10, 12), alive = true },
			{ id = "near", pos = polar(10, 8), alive = true },
		}, 30, 18, 1)
		assert.equal(byDistance.targetId, "near")
		local nearDir = SoftAimRules.normalize(polar(10, 8))
		assert.near(byDistance.dir.x, nearDir.x, 1e-4)
		assert.near(byDistance.dir.z, nearDir.z, 1e-4)

		local unassisted = SoftAimRules.resolveAim(ORIGIN, { x = 3, z = 4 }, {}, 30, 18, -1)
		assert.falsy(unassisted.assisted)
		assert.near(unassisted.dir.x, 0.6)
		assert.near(unassisted.dir.z, 0.8)
	end)
end
