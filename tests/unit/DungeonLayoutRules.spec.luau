--!strict

local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")

local function insideFootprint(point: DungeonLayoutRules.Vec3, half: number): boolean
	return math.abs(point.x) <= half and math.abs(point.z) <= half
end

return function(t: any)
	local assert = t.assert

	t.test("places B1F entrances and the AshWyvern arena inside the 500-stud deck", function()
		local layout = DungeonLayoutRules.computeFloorLayout(1, -500, 500)
		local half = layout.sizeStuds * 0.5
		assert.equal(layout.floor, 1)
		assert.equal(layout.originY, -500)
		assert.equal(layout.sizeStuds, 500)
		assert.equal(layout.bossArenaRadius, 100)
		assert.equal(layout.deckCenter.y, -500)
		assert.equal(layout.bossArenaCenter.x, 0)
		assert.equal(layout.bossArenaCenter.y, -500)
		assert.equal(layout.bossArenaCenter.z, -84)
		assert.equal(layout.dungeonEntrance.x, 0)
		assert.equal(layout.dungeonEntrance.y, -496)
		assert.equal(layout.dungeonEntrance.z, 210)
		assert.equal(layout.bossEntrance.y, -496)
		assert.equal(layout.bossEntrance.z, 30)
		assert.equal(layout.bossSpawn.y, -496)
		assert.equal(layout.bossSpawn.z, -98)

		assert.truthy(insideFootprint(layout.dungeonEntrance, half))
		assert.truthy(insideFootprint(layout.bossEntrance, half))
		assert.truthy(insideFootprint(layout.bossSpawn, half))
		assert.truthy(insideFootprint(layout.bossArenaCenter, half))
		assert.truthy(insideFootprint(layout.deckCenter, half))

		assert.equal(DungeonLayoutRules.originYForSlot(1), -500)
		assert.equal(DungeonLayoutRules.originYForSlot(3), -1500)
		assert.equal(DungeonLayoutRules.originYForSlot(12), -6000)
		assert.equal(DungeonLayoutRules.originYForSlot(0), nil)
		assert.equal(DungeonLayoutRules.originYForSlot(1.5), nil)

		local walls = DungeonLayoutRules.computeBorderWalls(layout)
		assert.equal(#walls, 4)
		assert.equal(walls[1].name, "BorderNorth")
		assert.equal(walls[1].sizeY, 30)
		assert.equal(walls[1].center.y, -485)
		assert.equal(walls[2].name, "BorderSouth")
		assert.equal(walls[3].name, "BorderEast")
		assert.equal(walls[4].name, "BorderWest")
		assert.equal(walls[3].sizeX, 10)
		assert.equal(walls[1].sizeX, 520)
	end)

	t.test("keeps the boss entrance outside the arena and the spawn inside it", function()
		local layout = DungeonLayoutRules.computeFloorLayout(1, -500, 500)
		assert.falsy(DungeonLayoutRules.isInsideBossArena(layout.bossEntrance.x, layout.bossEntrance.z, layout))
		assert.truthy(DungeonLayoutRules.isInsideBossArena(layout.bossSpawn.x, layout.bossSpawn.z, layout))
		assert.truthy(DungeonLayoutRules.isInsideBossArena(layout.bossArenaCenter.x, layout.bossArenaCenter.z, layout))

		local inner = layout.bossArenaRadius - 1
		assert.truthy(DungeonLayoutRules.isInsideBossArena(0, layout.bossArenaCenter.z + inner, layout))
		assert.falsy(DungeonLayoutRules.isInsideBossArena(0, layout.bossArenaCenter.z + inner + 0.05, layout))
	end)

	t.test("rejects NaN and infinite arena and telegraph queries", function()
		local layout = DungeonLayoutRules.computeFloorLayout(1, -500, 500)
		local spec = DungeonLayoutRules.getTelegraphSpec("TailSweep")
		local nan = 0 / 0
		local inf = math.huge
		assert.falsy(DungeonLayoutRules.isInsideBossArena(nan, 0, layout))
		assert.falsy(DungeonLayoutRules.isInsideBossArena(0, inf, layout))
		assert.falsy(DungeonLayoutRules.isInsideBossArena(-inf, 0, layout))
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(nan, 0, 0, 1, 1, 0, spec))
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(0, 0, inf, 0, 1, 0, spec))
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, nan, 0, spec))
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 0, -inf, spec))
	end)

	t.test("hits inside each AshWyvern pattern and misses outside or behind the cone", function()
		local claw = DungeonLayoutRules.getTelegraphSpec("ClawSwipe")
		assert.equal(claw.shape, "Cone")
		assert.equal(claw.radius, 16)
		assert.equal(claw.halfAngleDeg, 55)
		assert.truthy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 0, 10, claw))
		local wideX = math.sin(math.rad(80)) * 10
		local wideZ = math.cos(math.rad(80)) * 10
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, wideX, wideZ, claw))
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 0, -4, claw))
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 0, 18, claw))

		local tail = DungeonLayoutRules.getTelegraphSpec("TailSweep")
		assert.equal(tail.shape, "Circle")
		assert.truthy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 0, 22, tail))
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 0, 22.5, tail))

		local bite = DungeonLayoutRules.getTelegraphSpec("LungingBite")
		assert.equal(bite.shape, "Rect")
		assert.truthy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 5, 20, bite))
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 7, 10, bite))
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 0, 40, bite))
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 0, -1, bite))

		local roar = DungeonLayoutRules.getTelegraphSpec("AshRoarSlam")
		assert.equal(roar.shape, "Circle")
		assert.equal(roar.radius, 26)
		assert.truthy(DungeonLayoutRules.isPointInTelegraph(2, -4, 1, 0, 2, 22, roar))
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(2, -4, 1, 0, 2, 23, roar))
	end)

	t.test("falls unknown pattern codes back to a safe circle", function()
		local unknown = DungeonLayoutRules.getTelegraphSpec("NotAPattern")
		assert.equal(unknown.patternCode, "NotAPattern")
		assert.equal(unknown.shape, "Circle")
		assert.truthy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 0, unknown.radius * 0.5, unknown))
		assert.falsy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 0, unknown.radius + 1, unknown))
	end)
end
