--!strict

local GroundPatchRules = require("../../src/ReplicatedStorage/Shared/Rules/GroundPatchRules")

return function(t: any)
	local assert = t.assert
	local rules = GroundPatchRules :: any
	local nan = 0 / 0

	local function span(p: { x: number, z: number }, q: { x: number, z: number }): number
		local dx = p.x - q.x
		local dz = p.z - q.z
		return math.sqrt(dx * dx + dz * dz)
	end

	local function assertEnds(patch: any, a: { x: number, z: number }, b: { x: number, z: number })
		local half = patch.d * 0.5
		local dirX = math.sin(patch.yaw)
		local dirZ = math.cos(patch.yaw)
		local restoredA = { x = patch.x - dirX * half, z = patch.z - dirZ * half }
		local restoredB = { x = patch.x + dirX * half, z = patch.z + dirZ * half }
		assert.truthy(span(restoredA, a) <= 0.001, "centerline start")
		assert.truthy(span(restoredB, b) <= 0.001, "centerline end")

		local outline = GroundPatchRules.footprint(patch)
		assert.equal(#outline, 4)
		local midA = { x = (outline[1].x + outline[2].x) * 0.5, z = (outline[1].z + outline[2].z) * 0.5 }
		local midB = { x = (outline[3].x + outline[4].x) * 0.5, z = (outline[3].z + outline[4].z) * 0.5 }
		assert.truthy(span(midA, a) <= 0.001, "footprint start")
		assert.truthy(span(midB, b) <= 0.001, "footprint end")
		assert.near(span(outline[1], outline[2]), patch.w, 1e-6)
	end

	t.test("restores straight, diagonal, reverse, and 90 degree strip ends", function()
		local straightA = { x = -4, z = 2 }
		local straightB = { x = -4, z = 20 }
		local straight = GroundPatchRules.segment(straightA, straightB, 3, -0.22, 1, "Path")
		assert.truthy(straight)
		assert.equal(straight.shape, "Strip")
		assert.equal(straight.role, "Path")
		assert.near(straight.yaw, 0, 1e-9)
		assert.near(straight.d, 18, 1e-9)
		assertEnds(straight, straightA, straightB)

		local diagA = { x = 0, z = 0 }
		local diagB = { x = 3, z = 4 }
		local diagonal = GroundPatchRules.segment(diagA, diagB, 2, -0.05, 2, "Rim")
		assert.truthy(diagonal)
		assert.near(diagonal.d, 5, 1e-9)
		assert.near(diagonal.yaw, math.atan2(3, 4), 1e-9)
		assert.equal(diagonal.x, 1.5)
		assert.equal(diagonal.z, 2)
		assertEnds(diagonal, diagA, diagB)

		local backA = { x = 8, z = -2 }
		local backB = { x = 1, z = 5 }
		local reverse = GroundPatchRules.segment(backA, backB, 1.5, 0, 3, "Patch")
		assert.truthy(reverse)
		assert.near(reverse.yaw, math.atan2(-7, 7), 1e-9)
		assertEnds(reverse, backA, backB)

		local axisA = { x = 0, z = 0 }
		local axisB = { x = 8, z = 0 }
		local rightAngle = GroundPatchRules.segment(axisA, axisB, 2, -0.3, 1, "Path")
		assert.truthy(rightAngle)
		assert.near(rightAngle.yaw, math.pi * 0.5, 1e-9)
		assertEnds(rightAngle, axisA, axisB)
	end)

	t.test("keeps the same relative height on negative floors and the lobby", function()
		local bases = { -100.22, -0.22, -0.3, -0.05, 0 }
		local lobbyLift = {}
		for _, baseY in bases do
			local lifts = {}
			local tops = {}
			for layer = 1, 3 do
				local patch = GroundPatchRules.cap({ x = 4, z = -6 }, 5, baseY, layer, "Rim")
				assert.truthy(patch)
				local lift = patch.topY - baseY
				assert.near(lift, 0.035 * layer, 1e-9)
				assert.equal(patch.thickness, 0.05)
				lifts[layer] = lift
				tops[layer] = patch.topY
			end
			assert.truthy(tops[1] ~= tops[2] and tops[2] ~= tops[3] and tops[1] ~= tops[3])
			if baseY == 0 then
				lobbyLift = lifts
			end
		end
		local buried = GroundPatchRules.segment({ x = 0, z = 0 }, { x = 0, z = 12 }, 4, -100.22, 2, "Path")
		local plaza = GroundPatchRules.segment({ x = 0, z = 0 }, { x = 0, z = 12 }, 4, 0, 2, "Path")
		assert.truthy(buried and plaza)
		assert.near(buried.topY - -100.22, plaza.topY - 0, 1e-9)
		assert.near(buried.topY - -100.22, lobbyLift[2], 1e-9)
		assert.near(plaza.topY, 0.07, 1e-9)
	end)

	t.test("rejects non-finite input, duplicate points, non-positive size, and bad layers", function()
		local a = { x = 0, z = 0 }
		local b = { x = 0, z = 4 }
		assert.equal(rules.segment({ x = nan, z = 0 }, b, 1, 0, 1, "Path"), nil)
		assert.equal(rules.segment(a, { x = 0, z = math.huge }, 1, 0, 1, "Path"), nil)
		assert.equal(rules.segment(a, { x = -math.huge, z = 1 }, 1, 0, 1, "Path"), nil)
		assert.equal(rules.segment(a, b, nan, 0, 1, "Path"), nil)
		assert.equal(rules.segment(a, b, math.huge, 0, 1, "Path"), nil)
		assert.equal(rules.segment(a, b, 1, nan, 1, "Path"), nil)
		assert.equal(rules.segment(a, b, 1, -math.huge, 1, "Path"), nil)
		assert.equal(rules.segment(a, b, 1, 0, nan, "Path"), nil)
		assert.equal(rules.segment(a, b, 1, 0, math.huge, "Path"), nil)
		assert.equal(rules.segment({ x = 2, z = 3 }, { x = 2, z = 3 }, 2, 0, 1, "Patch"), nil)
		assert.equal(rules.segment(a, { x = 0.099, z = 0 }, 1, 0, 1, "Path"), nil)
		assert.equal(rules.segment(a, b, 0, 0, 1, "Path"), nil)
		assert.equal(rules.segment(a, b, -2, 0, 1, "Path"), nil)
		assert.equal(rules.segment(a, b, 1, 0, 0, "Path"), nil)
		assert.equal(rules.segment(a, b, 1, 0, 4, "Path"), nil)
		assert.equal(rules.segment(a, b, 1, 0, -1, "Path"), nil)
		assert.equal(rules.segment(a, b, 1, 0, 1.5, "Path"), nil)
		assert.equal(rules.segment(a, b, 1, 0, 1, "Nope"), nil)
		assert.equal(rules.cap({ x = nan, z = 0 }, 2, 0, 1, "Path"), nil)
		assert.equal(rules.cap(a, 0, 0, 1, "Path"), nil)
		assert.equal(rules.cap(a, -4, 0, 1, "Path"), nil)
		assert.equal(rules.cap(a, math.huge, -0.3, 2, "Rim"), nil)
		assert.equal(rules.corner(a, nan, 2, 0, 0, 1, "Path"), nil)
		assert.equal(rules.corner(a, 2, 0, 0, 0, 1, "Path"), nil)
		assert.equal(rules.corner(a, -1, 2, math.pi, 0, 1, "Patch"), nil)
		assert.equal(rules.corner(a, 2, 2, math.huge, 0, 1, "Path"), nil)
		assert.equal(rules.corner({ x = 0, z = nan }, 2, 2, 0, 0, 1, "Path"), nil)

		local shortest = GroundPatchRules.segment(a, { x = 0.1, z = 0 }, 1, -0.22, 1, "Rim")
		assert.truthy(shortest)
		assert.near(shortest.d, 0.1, 1e-9)
	end)

	t.test("places a flat right triangle and a 16-point disc radius", function()
		local wedge = GroundPatchRules.corner({ x = 10, z = 20 }, 4, 6, math.pi * 0.5, -0.05, 2, "Rim")
		assert.truthy(wedge)
		assert.equal(wedge.shape, "Wedge")
		assert.equal(wedge.role, "Rim")
		assert.equal(wedge.w, 4)
		assert.equal(wedge.d, 6)
		assert.near(wedge.topY, -0.05 + 0.07, 1e-9)
		assert.equal(wedge.thickness, 0.05)

		local outline = GroundPatchRules.footprint(wedge)
		assert.equal(#outline, 3)
		assert.near(outline[1].x, 7, 1e-9)
		assert.near(outline[1].z, 22, 1e-9)
		assert.near(outline[2].x, 7, 1e-9)
		assert.near(outline[2].z, 18, 1e-9)
		assert.near(outline[3].x, 13, 1e-9)
		assert.near(outline[3].z, 22, 1e-9)
		local legX = outline[2].x - outline[1].x
		local legZ = outline[2].z - outline[1].z
		local otherX = outline[3].x - outline[1].x
		local otherZ = outline[3].z - outline[1].z
		assert.near(legX * otherX + legZ * otherZ, 0, 1e-6)
		assert.near(math.sqrt(legX * legX + legZ * legZ), 4, 1e-6)
		assert.near(math.sqrt(otherX * otherX + otherZ * otherZ), 6, 1e-6)

		local flat = GroundPatchRules.corner({ x = 0, z = 0 }, 4, 6, 0, 0, 1, "Patch")
		assert.truthy(flat)
		local flatOutline = GroundPatchRules.footprint(flat)
		assert.near(flatOutline[1].x, -2, 1e-9)
		assert.near(flatOutline[1].z, -3, 1e-9)
		assert.near(flatOutline[2].x, 2, 1e-9)
		assert.near(flatOutline[2].z, -3, 1e-9)
		assert.near(flatOutline[3].x, -2, 1e-9)
		assert.near(flatOutline[3].z, 3, 1e-9)

		local diameter = 6.5
		local disc = GroundPatchRules.cap({ x = 2, z = -3 }, diameter, -0.22, 3, "Patch")
		assert.truthy(disc)
		assert.equal(disc.shape, "Disc")
		assert.equal(disc.w, diameter)
		assert.equal(disc.d, diameter)
		assert.equal(disc.yaw, 0)
		assert.near(disc.topY, -0.22 + 0.105, 1e-9)
		local ring = GroundPatchRules.footprint(disc)
		assert.equal(#ring, 16)
		local radius = diameter * 0.5
		for index = 1, #ring do
			local point = ring[index]
			assert.near(span(point, { x = 2, z = -3 }), radius, 1e-6)
			local theta = (index - 1) * (2 * math.pi / 16)
			assert.near(point.x, 2 + radius * math.cos(theta), 1e-6)
			assert.near(point.z, -3 + radius * math.sin(theta), 1e-6)
		end
	end)
end
