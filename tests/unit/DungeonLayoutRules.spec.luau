--!strict

local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")

local function insideFootprint(point: DungeonLayoutRules.Vec3, half: number): boolean
	return math.abs(point.x) <= half and math.abs(point.z) <= half
end

return function(t: any)
	local assert = t.assert

	t.test("arena faces share an apothem and leave all three openings clear", function()
		local rules = DungeonLayoutRules
		assert.equal(rules.normalizeArenaShape(nil), "Circle")
		assert.equal(rules.normalizeArenaShape("octagon"), "Circle")
		assert.equal(rules.normalizeArenaShape(" "), "Circle")
		for _, shape in { "Circle", "SquareCourt", "Octagon" } do
			assert.equal(rules.normalizeArenaShape(" " .. shape .. " "), shape)
			local layout = rules.computeFloorLayout(1, 0, 500, { arenaShape = shape })
			assert.equal(layout.bossArenaShape, shape)
			local z = layout.bossArenaCenter.z
			local r = layout.bossArenaRadius - 1
			assert.truthy(rules.isInsideBossArena(r, z, layout))
			assert.truthy(rules.isInsideBossArena(0.7 * r, z + 0.7 * r, layout))
			assert.equal(rules.isInsideBossArena(r, z + r, layout), shape == "SquareCourt")
			assert.equal(rules.isInsideBossArena(r, z + 0.4 * r, layout), shape ~= "Circle")
			assert.falsy(rules.isInsideBossArena(r + 1, z, layout))
			assert.falsy(rules.isInsideBossArena(0 / 0, z, layout))
			local segments = rules.computeArenaPerimeterSegments(layout, 36, 22)
			local walls, doors, angle = 0, 0, -1
			for _, seg in segments do
				assert.truthy(seg.angleRad >= angle)
				angle = seg.angleRad
				assert.truthy(seg.sizeX > 0)
				if seg.kind == "Wall" then
					walls += 1
					assert.equal(seg.name, string.format("ArenaWall_%02d", walls))
				else
					doors += 1
				end
			end
			assert.equal(doors, 3)
			assert.equal(walls, if shape == "Circle" then 33 elseif shape == "Octagon" then 11 else 7)
			for _, door in layout.bossDoorways do
				local found = false
				local halves = 0
				for _, seg in segments do
					if seg.name == "ArenaDoor_" .. door.id then
						found = true
						assert.near(seg.sizeX, door.widthStuds + 1.5)
					elseif seg.kind == "Wall" and seg.angleRad == door.angleRad then
						local offset = math.abs(
							(seg.center.z - door.center.z) * math.cos(door.angleRad)
								- (seg.center.x - door.center.x) * math.sin(door.angleRad)
						)
						assert.near(offset - seg.sizeX / 2, door.widthStuds / 2, 1e-6)
						halves += 1
					end
				end
				assert.truthy(found)
				if shape ~= "Circle" then
					assert.equal(halves, 2)
				end
			end
			if shape ~= "Circle" then
				layout.bossArenaRadius = 5
				assert.equal(#rules.computeArenaPerimeterSegments(layout), if shape == "Octagon" then 8 else 4)
			end
			layout.bossArenaRadius = 0 / 0
			assert.equal(#rules.computeArenaPerimeterSegments(layout), 0)
		end
	end)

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

	local function xzDistance(ax: number, az: number, bx: number, bz: number): number
		local dx = ax - bx
		local dz = az - bz
		return math.sqrt(dx * dx + dz * dz)
	end

	local function angleDelta(a: number, b: number): number
		local tau = math.pi * 2
		local delta = math.abs(a - b) % tau
		if delta > math.pi then
			delta = tau - delta
		end
		return delta
	end

	local function pathProgress(points: { DungeonLayoutRules.Vec3 }, point: DungeonLayoutRules.Vec3): (number, number)
		local best = 0
		local bestDist = math.huge
		local acc = 0
		for index = 1, #points - 1 do
			local fromPoint = points[index]
			local toPoint = points[index + 1]
			local dx = toPoint.x - fromPoint.x
			local dz = toPoint.z - fromPoint.z
			local lenSq = dx * dx + dz * dz
			local len = math.sqrt(lenSq)
			local along = 0
			if lenSq > 1e-8 then
				along = math.clamp(((point.x - fromPoint.x) * dx + (point.z - fromPoint.z) * dz) / lenSq, 0, 1)
			end
			local px = fromPoint.x + dx * along
			local pz = fromPoint.z + dz * along
			local err = (point.x - px) * (point.x - px) + (point.z - pz) * (point.z - pz)
			if err < bestDist then
				bestDist = err
				best = acc + len * along
			end
			acc += len
		end
		return best, bestDist
	end

	t.test("places South, West, and East doorways on the arena rim", function()
		local layout = DungeonLayoutRules.computeFloorLayout(1, -500, 500)
		assert.equal(layout.bossEntrance.z, 30)
		assert.equal(layout.dungeonEntrance.z, 210)
		assert.equal(layout.bossArenaCenter.z, -84)
		assert.equal(layout.bossArenaRadius, 100)
		assert.equal(#layout.bossDoorways, 3)
		assert.equal(layout.bossDoorways[1].id, "South")
		assert.equal(layout.bossDoorways[2].id, "West")
		assert.equal(layout.bossDoorways[3].id, "East")

		local expected = {
			South = { lane = "Center", angle = math.pi * 0.5, cos = 0, sin = 1 },
			West = { lane = "Left", angle = math.pi, cos = -1, sin = 0 },
			East = { lane = "Right", angle = 0, cos = 1, sin = 0 },
		}
		local center = layout.bossArenaCenter
		local radius = layout.bossArenaRadius
		for _, door in layout.bossDoorways do
			local spec = expected[door.id]
			assert.equal(door.lane, spec.lane)
			assert.equal(door.widthStuds, 16)
			assert.near(door.angleRad, spec.angle, 1e-9)
			assert.near(door.center.x, center.x + spec.cos * radius, 1e-6)
			assert.equal(door.center.y, layout.originY)
			assert.near(door.center.z, center.z + spec.sin * radius, 1e-6)
			assert.near(door.outsidePos.x, center.x + spec.cos * (radius + 14), 1e-6)
			assert.equal(door.outsidePos.y, layout.originY + 4)
			assert.near(door.outsidePos.z, center.z + spec.sin * (radius + 14), 1e-6)
			assert.near(xzDistance(door.center.x, door.center.z, center.x, center.z), radius, 1e-4)
			assert.truthy(xzDistance(door.outsidePos.x, door.outsidePos.z, center.x, center.z) > radius + 10)
		end

		local south = layout.bossDoorways[1]
		assert.truthy(DungeonLayoutRules.isNearBossDoorway(south.center.x, south.center.z, layout))
		assert.truthy(DungeonLayoutRules.isNearBossDoorway(south.outsidePos.x, south.outsidePos.z, layout))
		assert.falsy(DungeonLayoutRules.isNearBossDoorway(0, 0, layout))
		assert.falsy(DungeonLayoutRules.isNearBossDoorway(0, south.outsidePos.z + 30, layout, 0))
		assert.falsy(DungeonLayoutRules.isNearBossDoorway(0 / 0, 0, layout))
	end)

	t.test("splits the arena ring into solid walls and three doorway seals", function()
		local layout = DungeonLayoutRules.computeFloorLayout(1, -500, 500)
		local segments = DungeonLayoutRules.computeArenaPerimeter(layout, 36, 22)
		local defaults = DungeonLayoutRules.computeArenaPerimeter(layout)
		assert.equal(defaults[1].sizeY, 22)
		local doors = {}
		local walls = {}
		for _, segment in segments do
			assert.truthy(segment.sizeY >= 20)
			assert.near(segment.center.y, layout.originY + 11, 1e-6)
			local rim =
				xzDistance(segment.center.x, segment.center.z, layout.bossArenaCenter.x, layout.bossArenaCenter.z)
			assert.near(rim, layout.bossArenaRadius, 1e-3)
			if segment.kind == "Door" then
				table.insert(doors, segment)
			else
				assert.equal(segment.kind, "Wall")
				assert.equal(segment.doorwayId, nil)
				assert.equal(segment.sizeY, 22)
				assert.equal(segment.sizeZ, 3)
				table.insert(walls, segment)
			end
		end
		assert.equal(#doors, 3)
		assert.equal(#walls, 33)
		local seen: { [string]: boolean } = {}
		for _, door in doors do
			seen[door.doorwayId or ""] = true
			assert.equal(door.sizeX, 17.5)
			assert.near(door.sizeZ, 2.2, 1e-9)
			assert.equal(door.sizeY, 22)
		end
		assert.truthy(seen.South)
		assert.truthy(seen.West)
		assert.truthy(seen.East)

		local radius = layout.bossArenaRadius
		local doorHalf = math.asin(math.clamp((16 * 0.5) / radius, 0, 0.9))
		local function wallHalf(segment: DungeonLayoutRules.ArenaPerimeterSegment): number
			return math.atan((segment.sizeX * 0.5) / radius)
		end
		local function covered(angle: number): boolean
			for _, wall in walls do
				if angleDelta(angle, wall.angleRad) <= wallHalf(wall) + 1e-5 then
					return true
				end
			end
			return false
		end
		for _, wall in walls do
			for _, door in layout.bossDoorways do
				local gap = angleDelta(wall.angleRad, door.angleRad) - wallHalf(wall)
				assert.truthy(gap >= doorHalf - 1e-4)
			end
		end
		for sample = 0, 719 do
			local angle = (sample + 0.5) * math.pi * 2 / 720
			local nearestGap = math.huge
			for _, door in layout.bossDoorways do
				nearestGap = math.min(nearestGap, angleDelta(angle, door.angleRad))
			end
			if nearestGap < doorHalf - 1e-3 then
				assert.falsy(covered(angle))
			elseif nearestGap > doorHalf + 1e-3 then
				assert.truthy(covered(angle))
			end
		end
	end)

	t.test("samples Center, Left, and Right lanes by arc length inside the deck", function()
		local layout = DungeonLayoutRules.computeFloorLayout(1, -500, 500)
		local y = layout.originY
		local centerLane = layout.laneWaypoints.Center
		local leftLane = layout.laneWaypoints.Left
		local rightLane = layout.laneWaypoints.Right
		assert.equal(#centerLane, 2)
		assert.equal(#leftLane, 5)
		assert.equal(#rightLane, 5)
		assert.equal(centerLane[1].x, 0)
		assert.equal(centerLane[1].y, y)
		assert.equal(centerLane[1].z, 182)
		assert.equal(centerLane[2].x, 0)
		assert.equal(centerLane[2].z, 48)
		assert.equal(leftLane[1].x, -28)
		assert.equal(leftLane[1].z, 196)
		assert.equal(leftLane[2].x, -165)
		assert.equal(leftLane[2].z, 210)
		assert.equal(leftLane[3].x, -175)
		assert.equal(leftLane[3].z, 63)
		assert.equal(leftLane[4].x, -165)
		assert.equal(leftLane[4].z, -84)
		assert.equal(leftLane[5].x, -124)
		assert.equal(leftLane[5].z, -84)
		for index = 1, #leftLane do
			assert.equal(leftLane[index].y, y)
			assert.equal(rightLane[index].x, -leftLane[index].x)
			assert.equal(rightLane[index].y, y)
			assert.equal(rightLane[index].z, leftLane[index].z)
		end

		local halfLimit = layout.sizeStuds * 0.5 - 24
		local radiusSq = layout.bossArenaRadius * layout.bossArenaRadius
		local lanes = { "Center", "Left", "Right" }
		local samples = { 0, 0.25, 0.5, 0.75, 1 }
		for _, lane in lanes do
			local points = layout.laneWaypoints[lane]
			local previous = -1
			for _, t in samples do
				local point = DungeonLayoutRules.sampleLanePoint(layout, lane, t)
				assert.equal(point.y, y)
				assert.truthy(math.abs(point.x) <= halfLimit + 1e-6)
				assert.truthy(math.abs(point.z) <= halfLimit + 1e-6)
				local dx = point.x - layout.bossArenaCenter.x
				local dz = point.z - layout.bossArenaCenter.z
				assert.truthy(dx * dx + dz * dz > radiusSq)
				local progress, err = pathProgress(points, point)
				assert.truthy(err < 1e-6)
				assert.truthy(progress >= previous - 1e-4)
				previous = progress
			end
			local startPoint = DungeonLayoutRules.sampleLanePoint(layout, lane, 0)
			local endPoint = DungeonLayoutRules.sampleLanePoint(layout, lane, 1)
			assert.equal(startPoint.x, points[1].x)
			assert.equal(startPoint.z, points[1].z)
			assert.equal(endPoint.x, points[#points].x)
			assert.equal(endPoint.z, points[#points].z)
		end

		local mid = DungeonLayoutRules.sampleLanePoint(layout, "Center", 0.5)
		assert.equal(mid.x, 0)
		assert.equal(mid.y, y)
		assert.equal(mid.z, 115)
		local nan = 0 / 0
		local nanPoint = DungeonLayoutRules.sampleLanePoint(layout, "Center", nan)
		local infPoint = DungeonLayoutRules.sampleLanePoint(layout, "Left", math.huge)
		local leftMid = DungeonLayoutRules.sampleLanePoint(layout, "Left", 0.5)
		assert.equal(nanPoint.x, mid.x)
		assert.equal(nanPoint.z, mid.z)
		assert.near(infPoint.x, leftMid.x, 1e-6)
		assert.near(infPoint.z, leftMid.z, 1e-6)
		local before = DungeonLayoutRules.sampleLanePoint(layout, "Right", -4)
		local after = DungeonLayoutRules.sampleLanePoint(layout, "Right", 9)
		assert.equal(before.x, rightLane[1].x)
		assert.equal(before.z, rightLane[1].z)
		assert.equal(after.x, rightLane[#rightLane].x)
		assert.equal(after.z, rightLane[#rightLane].z)

		assert.near(layout.leftElitePos.x, leftMid.x, 1e-6)
		assert.equal(layout.leftElitePos.y, y)
		assert.near(layout.leftElitePos.z, leftMid.z, 1e-6)
		assert.near(layout.rightShrinePos.x, -layout.leftElitePos.x, 1e-4)
		assert.near(layout.rightShrinePos.z, layout.leftElitePos.z, 1e-4)
		local saved = leftLane[1].x
		local shifted = DungeonLayoutRules.sampleLanePoint(layout, "Center", 0.5, 10)
		assert.equal(shifted.x, 10)
		assert.equal(shifted.z, 115)
		assert.equal(leftLane[1].x, saved)
		local zero = DungeonLayoutRules.sampleLanePoint(layout, "Center", 0.5, 0)
		local nanOffset = DungeonLayoutRules.sampleLanePoint(layout, "Center", 0.5, nan)
		assert.equal(zero.x, 0)
		assert.equal(nanOffset.x, 0)
		local clamped = DungeonLayoutRules.sampleLanePoint(layout, "Center", 0.5, 10000)
		assert.equal(clamped.x, layout.sizeStuds * 0.5 - 16)
		assert.equal(clamped.z, 115)
		local pushed = DungeonLayoutRules.sampleLanePoint(layout, "Left", 1, 80)
		local pushedDx = pushed.x - layout.bossArenaCenter.x
		local pushedDz = pushed.z - layout.bossArenaCenter.z
		local clear = layout.bossArenaRadius + 12
		assert.truthy(pushedDx * pushedDx + pushedDz * pushedDz >= clear * clear - 1e-3)
		assert.truthy(math.abs(pushed.x) <= layout.sizeStuds * 0.5 - 16 + 1e-4)
		assert.truthy(math.abs(pushed.z) <= layout.sizeStuds * 0.5 - 16 + 1e-4)

		local tuned = DungeonLayoutRules.computeFloorLayout(1, -500, 500, {
			bossArenaDiameter = 150,
			portalToBossDist = 180,
		})
		assert.equal(tuned.bossArenaRadius, 75)
		assert.equal(tuned.bossArenaCenter.z, -59)
		assert.equal(tuned.bossEntrance.z, 30)
		assert.equal(tuned.laneWaypoints.Left[2].x, -145)
		assert.equal(tuned.laneWaypoints.Right[2].x, 145)
		assert.near(tuned.laneWaypoints.Left[3].z, 75.5, 1e-6)
		assert.equal(tuned.laneWaypoints.Left[5].x, -99)
		assert.equal(tuned.laneWaypoints.Left[5].z, -59)
	end)

	t.test("snaps a hunter to the nearest doorway outside the arena", function()
		local layout = DungeonLayoutRules.computeFloorLayout(1, -500, 500)
		local south = layout.bossDoorways[1]
		local west = layout.bossDoorways[2]
		local east = layout.bossDoorways[3]
		local westSnap = DungeonLayoutRules.nearestDoorOutsidePos(west.outsidePos.x - 40, west.outsidePos.z, layout)
		local eastSnap = DungeonLayoutRules.nearestDoorOutsidePos(east.outsidePos.x + 40, east.outsidePos.z, layout)
		local southSnap = DungeonLayoutRules.nearestDoorOutsidePos(south.outsidePos.x, south.outsidePos.z + 40, layout)
		assert.near(westSnap.x, west.outsidePos.x, 1e-6)
		assert.near(westSnap.y, west.outsidePos.y, 1e-6)
		assert.near(westSnap.z, west.outsidePos.z, 1e-6)
		assert.near(eastSnap.x, east.outsidePos.x, 1e-6)
		assert.near(eastSnap.z, east.outsidePos.z, 1e-6)
		assert.near(southSnap.x, south.outsidePos.x, 1e-6)
		assert.near(southSnap.z, south.outsidePos.z, 1e-6)
		local fallback = DungeonLayoutRules.nearestDoorOutsidePos(0 / 0, 0, layout)
		assert.equal(fallback.x, layout.bossEntrance.x)
		assert.equal(fallback.y, layout.bossEntrance.y)
		assert.equal(fallback.z, layout.bossEntrance.z)
		local infinite = DungeonLayoutRules.nearestDoorOutsidePos(math.huge, -math.huge, layout)
		assert.equal(infinite.x, layout.bossEntrance.x)
		assert.equal(infinite.z, layout.bossEntrance.z)
	end)

	t.test("places the warp gate behind spawn and inside the StartPlaza back edge", function()
		local layout = DungeonLayoutRules.computeFloorLayout(1, -500, 500)
		local gatePos = DungeonLayoutRules.computeWarpGatePos(layout)
		assert.equal(DungeonLayoutRules.WARP_GATE_BACK_OFFSET_STUDS, 11)
		assert.equal(gatePos.x, layout.dungeonEntrance.x)
		assert.equal(gatePos.y, layout.originY)
		assert.near(gatePos.z, layout.dungeonEntrance.z + 11, 1e-6)
		assert.truthy(gatePos.z > layout.dungeonEntrance.z + 6.5)
		assert.truthy(gatePos.z - 6.5 > layout.dungeonEntrance.z)
		assert.truthy(gatePos.z + 6.5 <= layout.dungeonEntrance.z + LegoTerrainRules.PLAZA_BACK)
		local broken = DungeonLayoutRules.computeWarpGatePos({
			originY = 0 / 0,
			dungeonEntrance = { x = math.huge, y = 0, z = -math.huge },
		} :: any)
		assert.equal(broken.x, 0)
		assert.equal(broken.y, 0)
		assert.equal(broken.z, 11)
	end)

	t.test("clamps knocked-out positions to the boss arena edge for Circle, SquareCourt, and Octagon", function()
		assert.near(DungeonLayoutRules.ARENA_EDGE_CLAMP_INSET, 2.5, 1e-6)

		-- 1) Circle arena
		local circle = DungeonLayoutRules.computeFloorLayout(1, -500, 500, { arenaShape = "Circle" })
		local cx, cz = circle.bossArenaCenter.x, circle.bossArenaCenter.z
		local r = circle.bossArenaRadius
		local safeR = r - DungeonLayoutRules.ARENA_EDGE_CLAMP_INSET

		local alreadyInside = DungeonLayoutRules.clampInsideBossArena(cx + 20, cz - 15, circle)
		assert.near(alreadyInside.x, cx + 20, 1e-6)
		assert.near(alreadyInside.z, cz - 15, 1e-6)
		assert.equal(alreadyInside.y, circle.originY)

		local pushedEast = DungeonLayoutRules.clampInsideBossArena(cx + r + 14, cz, circle)
		assert.near(pushedEast.x, cx + safeR, 1e-4)
		assert.near(pushedEast.z, cz, 1e-4)
		assert.truthy(DungeonLayoutRules.isInsideBossArena(pushedEast.x, pushedEast.z, circle))

		local pushedDiag = DungeonLayoutRules.clampInsideBossArena(cx - 120, cz + 120, circle)
		assert.near(xzDistance(pushedDiag.x, pushedDiag.z, cx, cz), safeR, 1e-4)
		assert.truthy(pushedDiag.x < cx and pushedDiag.z > cz)
		assert.truthy(DungeonLayoutRules.isInsideBossArena(pushedDiag.x, pushedDiag.z, circle))

		local customInset = DungeonLayoutRules.clampInsideBossArena(cx + r + 10, cz, circle, 5)
		assert.near(customInset.x, cx + r - 5, 1e-4)

		-- 2) SquareCourt arena
		local square = DungeonLayoutRules.computeFloorLayout(1, -500, 500, { arenaShape = "SquareCourt" })
		local sqEdge = DungeonLayoutRules.clampInsideBossArena(
			square.bossArenaCenter.x + r + 25,
			square.bossArenaCenter.z - 30,
			square
		)
		assert.near(sqEdge.x, square.bossArenaCenter.x + safeR, 1e-4)
		assert.near(sqEdge.z, square.bossArenaCenter.z - 30, 1e-4)
		assert.truthy(DungeonLayoutRules.isInsideBossArena(sqEdge.x, sqEdge.z, square))

		local sqCorner = DungeonLayoutRules.clampInsideBossArena(
			square.bossArenaCenter.x - r - 20,
			square.bossArenaCenter.z + r + 20,
			square
		)
		assert.near(sqCorner.x, square.bossArenaCenter.x - safeR, 1e-4)
		assert.near(sqCorner.z, square.bossArenaCenter.z + safeR, 1e-4)
		assert.truthy(DungeonLayoutRules.isInsideBossArena(sqCorner.x, sqCorner.z, square))

		-- 3) Octagon arena (flat edge, diagonal face, and corner vertex clamping)
		local oct = DungeonLayoutRules.computeFloorLayout(1, -500, 500, { arenaShape = "Octagon" })
		local octFlat =
			DungeonLayoutRules.clampInsideBossArena(oct.bossArenaCenter.x + r + 20, oct.bossArenaCenter.z + 10, oct)
		assert.near(octFlat.x, oct.bossArenaCenter.x + safeR, 1e-4)
		assert.near(octFlat.z, oct.bossArenaCenter.z + 10, 1e-4)
		assert.truthy(DungeonLayoutRules.isInsideBossArena(octFlat.x, octFlat.z, oct))

		local octDiag =
			DungeonLayoutRules.clampInsideBossArena(oct.bossArenaCenter.x + r, oct.bossArenaCenter.z + r, oct)
		local octDx = math.abs(octDiag.x - oct.bossArenaCenter.x)
		local octDz = math.abs(octDiag.z - oct.bossArenaCenter.z)
		assert.near(octDx, octDz, 1e-4)
		assert.truthy((octDx + octDz) * 0.7071067811865476 <= safeR + 1e-5)
		assert.truthy(DungeonLayoutRules.isInsideBossArena(octDiag.x, octDiag.z, oct))

		-- Extreme off-axis outside diagonal clamps to octagon vertex (safeR, diagLimit - safeR)
		local octVertex =
			DungeonLayoutRules.clampInsideBossArena(oct.bossArenaCenter.x + 1000, oct.bossArenaCenter.z + 100, oct)
		assert.near(octVertex.x, oct.bossArenaCenter.x + safeR, 1e-3)
		assert.truthy(DungeonLayoutRules.isInsideBossArena(octVertex.x, octVertex.z, oct))

		-- 4) Invalid inputs fall back safely to arena center
		local nanClamp = DungeonLayoutRules.clampInsideBossArena(0 / 0, math.huge, circle)
		assert.near(nanClamp.x, cx, 1e-6)
		assert.near(nanClamp.z, cz, 1e-6)
		assert.equal(nanClamp.y, circle.originY)
	end)
end
