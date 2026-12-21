--!strict

local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local EnvironmentProfiles = require("../../src/ReplicatedStorage/Shared/Config/EnvironmentProfiles")
local LobbyLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules")
local SceneryBoxRules = require("../../src/ReplicatedStorage/Shared/Rules/SceneryBoxRules")

return function(t: any)
	local assert = t.assert
	local rules = SceneryBoxRules :: any
	local nan = 0 / 0

	local function solid(x: number, z: number, w: number, d: number, yaw: number, y: number?): SceneryBoxRules.Box
		return {
			x = x,
			y = y or 0,
			z = z,
			w = w,
			h = 4,
			d = d,
			yaw = yaw,
		}
	end

	local function profile(boxes: { SceneryBoxRules.Box }): EnvironmentProfiles.Profile
		return { boxes = boxes }
	end

	t.test("scales, rotates, and shifts box centers including a negative pose", function()
		local source = profile({
			{
				x = 4,
				y = -2,
				z = 2,
				w = 10,
				h = 6,
				d = 2,
				yaw = 0.2,
			},
		})
		local half = SceneryBoxRules.worldBoxes(source, { x = -20, y = 5, z = -4, yaw = 0, scale = 0.5 })
		assert.equal(#half, 1)
		assert.near(half[1].x, -18, 1e-9)
		assert.near(half[1].y, 4, 1e-9)
		assert.near(half[1].z, -3, 1e-9)
		assert.near(half[1].w, 5, 1e-9)
		assert.near(half[1].h, 3, 1e-9)
		assert.near(half[1].d, 1, 1e-9)
		assert.near(half[1].yaw, 0.2, 1e-9)

		local grown = SceneryBoxRules.worldBoxes(source, { x = -20, y = 5, z = -4, yaw = 0, scale = 1.5 })
		assert.equal(#grown, 1)
		assert.near(grown[1].x, -14, 1e-9)
		assert.near(grown[1].y, 2, 1e-9)
		assert.near(grown[1].z, -1, 1e-9)
		assert.near(grown[1].w, 15, 1e-9)
		assert.near(grown[1].h, 9, 1e-9)
		assert.near(grown[1].d, 3, 1e-9)

		local diagonal = math.pi * 0.25
		local turned = SceneryBoxRules.worldBoxes(source, { x = -10, y = -3, z = 8, yaw = diagonal, scale = 1 })
		local cosine = math.cos(diagonal)
		assert.equal(#turned, 1)
		assert.near(turned[1].x, -10 + 6 * cosine, 1e-9)
		assert.near(turned[1].y, -5, 1e-9)
		assert.near(turned[1].z, 8 - 2 * cosine, 1e-9)
		assert.near(turned[1].yaw, diagonal + 0.2, 1e-9)

		local right = SceneryBoxRules.worldBoxes(source, { x = 1, y = -6, z = 3, yaw = math.pi * 0.5, scale = 1.5 })
		assert.equal(#right, 1)
		assert.near(right[1].x, 1 + 3, 1e-9)
		assert.near(right[1].y, -6 + -2 * 1.5, 1e-9)
		assert.near(right[1].z, 3 - 6, 1e-9)
		assert.near(right[1].w, 15, 1e-9)
		assert.near(right[1].d, 3, 1e-9)
		assert.near(right[1].yaw, math.pi * 0.5 + 0.2, 1e-9)

		local slim = SceneryBoxRules.worldBoxes(profile({ solid(0, 0, 2, 10, 0) }), {
			x = 0,
			y = 0,
			z = 0,
			yaw = math.pi * 0.5,
			scale = 1,
		})
		assert.truthy(SceneryBoxRules.overlaps(slim[1], solid(4, 0, 2, 2, 0), 0))
		assert.falsy(SceneryBoxRules.overlaps(slim[1], solid(0, 4, 2, 2, 0), 0))
	end)

	t.test("treats exact clearance contact as clear and a 0.01 step as a hit", function()
		local left = solid(0, 0, 2, 2, 0)
		local touching = solid(4, 0, 2, 2, 0)
		local intruding = solid(3.99, 0, 2, 2, 0)
		assert.falsy(SceneryBoxRules.overlaps(left, touching, 2))
		assert.truthy(SceneryBoxRules.overlaps(left, intruding, 2))
		assert.truthy(SceneryBoxRules.allowed({ left }, { touching }, 2))
		assert.falsy(SceneryBoxRules.allowed({ left }, { intruding }, 2))
		assert.truthy(SceneryBoxRules.overlaps(left, solid(0, 0, 2, 2, 0, 30), 0))
	end)

	t.test("keeps the gate, rail, and canopy gaps open and ignores aabb-only hits", function()
		local gate = EnvironmentProfiles.get("Env_BossGate_Zone2_Mire")
		local bridge = EnvironmentProfiles.get("Env_Bridge_Zone1_Timber")
		local tree = EnvironmentProfiles.get("Env_PineTree_A")
		assert.truthy(gate and bridge and tree)
		local identity = { x = 0, y = 0, z = 0, yaw = 0, scale = 1 }
		local pillars = SceneryBoxRules.worldBoxes(gate, identity)
		local rails = SceneryBoxRules.worldBoxes(bridge, identity)
		local trunk = SceneryBoxRules.worldBoxes(tree, identity)
		assert.equal(#pillars, 2)
		assert.equal(#rails, 2)
		assert.equal(#trunk, 1)

		local passage = solid(0, 0, 4, 4, 0)
		assert.falsy(SceneryBoxRules.overlaps(passage, pillars[1], 2))
		assert.falsy(SceneryBoxRules.overlaps(passage, pillars[2], 2))
		assert.truthy(SceneryBoxRules.allowed({ passage }, pillars, 2))
		assert.near(pillars[1].x, -13, 1e-6)
		assert.near(pillars[2].x, 13, 1e-6)
		assert.falsy(SceneryBoxRules.allowed(pillars, { solid(13, 0, 4, 4, 0) }, 2))
		assert.truthy(SceneryBoxRules.allowed({ pillars[1] }, { solid(13, 0, 2, 2, 0) }, 2))

		local walker = solid(0, 0, 3, 4, 0)
		assert.falsy(SceneryBoxRules.overlaps(walker, rails[1], 2))
		assert.falsy(SceneryBoxRules.overlaps(walker, rails[2], 2))
		assert.truthy(SceneryBoxRules.overlaps(solid(0, 0, 8, 4, 0), rails[1], 2))

		assert.falsy(SceneryBoxRules.overlaps(solid(8, 0, 2, 2, 0, 0), trunk[1], 2))
		assert.truthy(SceneryBoxRules.overlaps(solid(trunk[1].x, trunk[1].z, 1, 1, 0, 0), trunk[1], 0))

		local diamond = solid(1.8, 1.8, 2, 2, math.pi * 0.25)
		local block = solid(0, 0, 2, 2, 0)
		local extent = math.sqrt(2)
		assert.truthy(1.8 - extent < 1 and 1.8 + extent > -1)
		assert.falsy(SceneryBoxRules.overlaps(block, diamond, 0))
		assert.truthy(SceneryBoxRules.overlaps(block, solid(1.2, 1.2, 2, 2, math.pi * 0.25), 0))
		assert.truthy(SceneryBoxRules.allowed({ diamond }, { block }, 0))
	end)

	t.test("rejects an empty solid, a bad margin, and reserved doors or pens", function()
		local good = solid(0, 0, 2, 2, 0)
		assert.falsy(SceneryBoxRules.allowed({}, { good }, 2))
		assert.falsy(SceneryBoxRules.allowed({ good }, { good }, -0.01))
		assert.falsy(rules.allowed({ good }, {}, nan))
		assert.falsy(rules.allowed({ good }, {}, math.huge))
		assert.truthy(SceneryBoxRules.overlaps(good, good, nan))
		assert.truthy(SceneryBoxRules.overlaps(solid(0, 0, 0, 2, 0), good, 0))
		assert.equal(#SceneryBoxRules.worldBoxes(nil, { x = 0, y = 0, z = 0, yaw = 0, scale = 1 }), 0)
		assert.equal(#rules.worldBoxes(profile({ good }), { x = 0, y = 0, z = 0, yaw = 0, scale = 0 }), 0)
		assert.equal(#rules.worldBoxes(profile({ good }), { x = nan, y = 0, z = 0, yaw = 0, scale = 1 }), 0)
		assert.equal(
			#rules.worldBoxes(profile({ solid(0, 0, -1, 2, 0) }), { x = 0, y = 0, z = 0, yaw = 0, scale = 1 }),
			0
		)
		assert.equal(#SceneryBoxRules.worldBoxes(profile({ good, solid(3, 0, 0, 2, 0) }), {
			x = 0,
			y = 0,
			z = 0,
			yaw = 0,
			scale = 1,
		}), 0)

		local layout = DungeonLayoutRules.computeFloorLayout(1, -500, 500)
		local south = layout.bossDoorways[1]
		assert.equal(south.id, "South")
		local doorway = solid(south.center.x, south.center.z, south.widthStuds, 8, south.angleRad, south.center.y)
		local blocking = solid(south.center.x, south.center.z, 4, 4, 0, -500)
		local aside = solid(south.center.x + 40, south.center.z, 4, 4, 0, -500)
		assert.falsy(SceneryBoxRules.allowed({ blocking }, { doorway }, 2))
		assert.truthy(SceneryBoxRules.allowed({ aside }, { doorway }, 2))

		local plots = LobbyLayoutRules.computeAllPlots({
			maxPlayers = 12,
			plotCenterDist = 180,
			plotSideLength = 36,
			dummyOffset = 8,
		})
		local plot = plots[1]
		local pen = {
			x = plot.plotCenter.x,
			y = plot.plotCenter.y,
			z = plot.plotCenter.z,
			w = plot.penInnerHalfWidth * 2,
			h = 6,
			d = plot.penInnerHalfDepth * 2,
			yaw = plot.angleRad,
		}
		local tree = EnvironmentProfiles.get("Env_PineTree_A")
		local onPen = SceneryBoxRules.worldBoxes(tree, {
			x = plot.plotCenter.x,
			y = plot.plotCenter.y,
			z = plot.plotCenter.z,
			yaw = 0,
			scale = 1,
		})
		local outside = SceneryBoxRules.worldBoxes(tree, { x = 0, y = -20, z = 0, yaw = 0, scale = 1 })
		assert.falsy(SceneryBoxRules.allowed(onPen, { pen }, 2))
		assert.truthy(SceneryBoxRules.allowed(outside, { pen }, 2))
	end)
end
