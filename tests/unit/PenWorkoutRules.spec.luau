--!strict
local fs = require("@lune/fs")
local Rules = require("../../src/ReplicatedStorage/Shared/Rules/PenWorkoutRules")

local function rotX(v: Rules.Vec3, angle: number): Rules.Vec3
	local c = math.cos(angle)
	local s = math.sin(angle)
	return {
		x = v.x,
		y = v.y * c - v.z * s,
		z = v.y * s + v.z * c,
	}
end

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

return function(t: any)
	t.test(
		"builds 20 unified stations including Lv.15 rear-bottom Barbell (19) and Lv.10 rear Pull-Up Bar (20)",
		function()
			local stations = Rules.buildStations(50, 130)
			t.assert.equal(#stations, 20)
			t.assert.equal(Rules.MAX_STATIONS, 20)
			t.assert.equal(Rules.MAX_ALL_STATIONS, 20)
			t.assert.equal(Rules.STATION_RADIUS, 1.5)
			t.assert.equal(Rules.PULL_UP_BAR_HEIGHT_STUDS, 19.5)
			t.assert.equal(Rules.PULL_UP_BAR_WIDTH_STUDS, 18.0)
			t.assert.equal(Rules.BARBELL_REAR_UNLOCK_PEN_LEVEL, 15)
			t.assert.equal(Rules.PULL_UP_UNLOCK_PEN_LEVEL, 10)

			local topSpecs = {
				{ id = 1, kind = "Dumbbell", z = -0.38 },
				{ id = 3, kind = "Dumbbell", z = -0.24 },
				{ id = 5, kind = "Barbell", z = -0.10 },
				{ id = 7, kind = "Dumbbell", z = 0.04 },
				{ id = 9, kind = "Barbell", z = 0.18 },
				{ id = 11, kind = "Dumbbell", z = 0.32 },
			}
			for _, spec in topSpecs do
				local station = stations[spec.id]
				t.assert.equal(station.id, spec.id)
				t.assert.equal(station.kind, spec.kind)
				t.assert.equal(station.row, "Top")
				t.assert.near(station.x, 15.5)
				t.assert.near(station.z, 130 * spec.z)
				t.assert.near(station.yaw, math.pi / 2)
				t.assert.equal(station.radius, 1.5)
				t.assert.equal(Rules.stationKind(spec.id), spec.kind)
			end

			local bottomSpecs = {
				{ id = 13, kind = "Barbell", z = -0.04 },
				{ id = 15, kind = "Dumbbell", z = 0.10 },
				{ id = 17, kind = "Dumbbell", z = 0.24 },
				{ id = 19, kind = "Barbell", z = 0.38, unlockPenLevel = 15 },
			}
			for _, spec in bottomSpecs do
				local station = stations[spec.id]
				t.assert.equal(station.id, spec.id)
				t.assert.equal(station.kind, spec.kind)
				t.assert.equal(station.row, "Bottom")
				t.assert.near(station.x, -15.5)
				t.assert.near(station.z, 130 * spec.z)
				t.assert.near(station.yaw, -math.pi / 2)
				t.assert.equal(station.radius, 1.5)
				t.assert.equal(station.unlockPenLevel, spec.unlockPenLevel)
				t.assert.equal(Rules.stationKind(spec.id), spec.kind)
			end

			local backStation = stations[20]
			t.assert.equal(backStation.id, 20)
			t.assert.equal(backStation.kind, "PullUp")
			t.assert.equal(backStation.row, "Back")
			t.assert.equal(backStation.propType, "PullUpBar")
			t.assert.equal(backStation.unlockPenLevel, 10)
			t.assert.near(backStation.x, 0)
			t.assert.near(backStation.z, 130 * 0.445)
			t.assert.near(backStation.yaw, math.pi)
			t.assert.equal(Rules.stationKind(20), "PullUp")
			t.assert.equal(Rules.stationUnlockPenLevel(19), 15)
			t.assert.equal(Rules.stationUnlockPenLevel(20), 10)
			t.assert.equal(Rules.stationUnlockPenLevel(1), nil)

			local centerSpecs = {
				{ id = 2, kind = "Squat", z = -0.28 },
				{ id = 4, kind = "Squat", z = -0.21 },
				{ id = 6, kind = "Squat", z = -0.14 },
				{ id = 8, kind = "Squat", z = -0.07 },
				{ id = 10, kind = "Kettlebell", z = 0.21 },
				{ id = 12, kind = "Squat", z = 0.00 },
				{ id = 14, kind = "Squat", z = 0.07 },
				{ id = 16, kind = "Kettlebell", z = 0.14 },
				{ id = 18, kind = "Squat", z = 0.28 },
			}
			for _, spec in centerSpecs do
				local station = stations[spec.id]
				t.assert.equal(station.id, spec.id)
				t.assert.equal(station.kind, spec.kind)
				t.assert.equal(station.row, "Center")
				t.assert.near(station.x, 0)
				t.assert.near(station.z, 130 * spec.z)
				t.assert.equal(station.yaw, 0)
				t.assert.equal(Rules.stationKind(spec.id), spec.kind)
			end

			t.assert.near(stations[2].z, 130 * -0.28)
			t.assert.near(stations[18].z, 130 * 0.28)
			t.assert.near(stations[2].z, -36.4)
			t.assert.near(stations[18].z, 36.4)

			t.assert.equal(Rules.stationKind(0), nil)
			t.assert.equal(Rules.stationKind(21), nil)
			t.assert.equal(Rules.stationKind(27), nil)
			t.assert.equal(Rules.stationKind(1.5), nil)
			t.assert.equal(Rules.stationKind(0 / 0), nil)

			local fallback = Rules.buildStations(0 / 0, -4)
			t.assert.near(fallback[1].x, 15.5)
			t.assert.near(fallback[1].z, 130 * -0.38)
		end
	)

	t.test("swaps rear Barbell to Pen Level 15 and Pull-Up Bar to Pen Level 10", function()
		local v19Lv9, p19Lv9 = Rules.isEquipmentVisibleForStation(19, 12, 15, 9)
		local v20Lv9, p20Lv9 = Rules.isEquipmentVisibleForStation(20, 12, 15, 9)
		t.assert.equal(v19Lv9, false)
		t.assert.equal(p19Lv9, "None")
		t.assert.equal(v20Lv9, false)
		t.assert.equal(p20Lv9, "None")
		t.assert.equal(Rules.isStationSelectable(19, 12, 15, 9), false)
		t.assert.equal(Rules.isStationSelectable(20, 12, 15, 9), false)

		local v20Lv10, p20Lv10 = Rules.isEquipmentVisibleForStation(20, 12, 0, 10)
		local v19Lv10, p19Lv10 = Rules.isEquipmentVisibleForStation(19, 13, 15, 10)
		t.assert.equal(v20Lv10, true)
		t.assert.equal(p20Lv10, "PullUpBar")
		t.assert.equal(Rules.isStationSelectable(20, 12, 0, 10), true)
		t.assert.equal(v19Lv10, false)
		t.assert.equal(p19Lv10, "None")
		t.assert.equal(Rules.isStationSelectable(19, 13, 15, 10), false)

		local v19Lv15, p19Lv15 = Rules.isEquipmentVisibleForStation(19, 13, 0, 15)
		t.assert.equal(v19Lv15, true)
		t.assert.equal(p19Lv15, "Barbell")
		t.assert.equal(Rules.isStationSelectable(19, 13, 0, 15), true)
	end)

	t.test("unlocks stations 1..20 in order and never picks occupied or locked spots", function()
		t.assert.equal(Rules.unlockedStationCount(nil), 0)
		t.assert.equal(Rules.unlockedStationCount(0), 0)
		t.assert.equal(Rules.unlockedStationCount(-3), 0)
		t.assert.equal(Rules.unlockedStationCount(0 / 0), 0)
		t.assert.equal(Rules.unlockedStationCount(math.huge), 0)
		t.assert.equal(Rules.unlockedStationCount(4), 4)
		t.assert.equal(Rules.unlockedStationCount(4.9), 4)
		t.assert.equal(Rules.unlockedStationCount(19), 19)
		t.assert.equal(Rules.unlockedStationCount(20), 20)
		t.assert.equal(Rules.unlockedStationCount(25), 20)

		t.assert.equal(Rules.pickStation(0, nil, 0, 0, 0), nil)
		t.assert.equal(Rules.pickStation(4, { [1] = true, [2] = true, [3] = true, [4] = true }, 0, 0, 0), nil)

		local first = Rules.pickStation(1, nil, 0.99, 0, 0)
		t.assert.equal(first.point, 1)
		t.assert.equal(first.kind, "Dumbbell")
		t.assert.equal(first.situation, "PenDumbbell")

		local occupied = { [1] = true, [2] = true }
		local nextFree = Rules.pickStation(4, occupied, 0, 0, 0)
		t.assert.equal(nextFree.point, 3)
		local lastFree = Rules.pickStation(4, occupied, 0.999, 0.999, 0.999)
		t.assert.equal(lastFree.point, 4)
		t.assert.equal(lastFree.kind, "Squat")
		t.assert.equal(lastFree.situation, "PenSquat")

		local locked = Rules.pickStation(4, nil, 0.999, 0, 0)
		t.assert.truthy(locked.point >= 1 and locked.point <= 4)

		t.assert.equal(Rules.rollDurationSec(0), 90)
		t.assert.equal(Rules.rollDurationSec(0.999), 120)
		t.assert.equal(Rules.rollDurationSec(1), 120)
		t.assert.equal(Rules.rollDurationSec(-2), 90)
		t.assert.equal(Rules.rollDurationSec(0 / 0), 90)
		t.assert.equal(Rules.rollRestSec(0), 30)
		t.assert.equal(Rules.rollRestSec(0.999), 60)
		t.assert.equal(Rules.WORKOUT_MIN_SEC, 90)
		t.assert.equal(Rules.WORKOUT_MAX_SEC, 120)
		t.assert.equal(Rules.REST_MIN_SEC, 30)
		t.assert.equal(Rules.REST_MAX_SEC, 60)

		local plan = Rules.pickStation(8, nil, 0.2, 0, 0.999)
		t.assert.truthy(plan.durationSec >= 90 and plan.durationSec <= 120)
		t.assert.equal(plan.restSec, 60)
		t.assert.equal(plan.durationSec, 90)
	end)

	t.test("phase approaches, loops exercise by duration, then finishes", function()
		t.assert.equal(Rules.phase(99, 100, 2, 10), "Approach")
		t.assert.equal(Rules.phase(100, 100, 2, 10), "Exercise")
		local phase, rep, u = Rules.phase(109, 100, 2, 10)
		t.assert.equal(phase, "Exercise")
		t.assert.equal(rep, 5)
		t.assert.equal(u, 0.5)
		t.assert.equal(Rules.phase(110, 100, 2, 10), "Done")
		t.assert.equal(Rules.phase(121, 100, 0, 10), "Done")
		t.assert.equal(Rules.phase(105, 100, 2, 0), "Done")
		t.assert.equal(Rules.phase(105, 100, 2, -1), "Done")
		t.assert.equal(Rules.phase(0 / 0, 100, 2, 10), "Done")
		t.assert.equal(Rules.phase(105, 100, 0 / 0, 10), "Done")
	end)

	t.test("samples a clockwise yellow patrol loop with station clearance", function()
		local track = Rules.buildPatrolTrack(50, 130)
		t.assert.near(track.laneHalfX, 7.75)
		t.assert.near(track.trackHalfZ, 53.3)
		t.assert.near(track.straightZ, 45.55)
		t.assert.near(track.perimeter, 4 * 45.55 + 2 * math.pi * 7.75)

		local x0, z0 = Rules.samplePatrolTrack(track, 0)
		t.assert.near(x0, 7.75)
		t.assert.near(z0, -45.55)

		local xTop, zTop = Rules.samplePatrolTrack(track, 10)
		t.assert.near(xTop, 7.75)
		t.assert.truthy(zTop > z0)

		local rightStart = 2 * track.straightZ
		local xRight0, zRight0 = Rules.samplePatrolTrack(track, rightStart)
		t.assert.near(xRight0, 7.75)
		t.assert.near(zRight0, 45.55)
		local xRightMid, _ = Rules.samplePatrolTrack(track, rightStart + (math.pi * track.laneHalfX) / 2)
		t.assert.truthy(xRightMid < xRight0)

		local bottomStart = 2 * track.straightZ + math.pi * track.laneHalfX
		local xBot0, zBot0 = Rules.samplePatrolTrack(track, bottomStart)
		t.assert.near(xBot0, -7.75)
		t.assert.near(zBot0, 45.55)
		local _, zBotLater = Rules.samplePatrolTrack(track, bottomStart + 10)
		t.assert.truthy(zBotLater < zBot0)

		local leftStart = 4 * track.straightZ + math.pi * track.laneHalfX
		local xLeft0, zLeft0 = Rules.samplePatrolTrack(track, leftStart)
		t.assert.near(xLeft0, -7.75)
		t.assert.near(zLeft0, -45.55)
		local xLeftMid, _ = Rules.samplePatrolTrack(track, leftStart + (math.pi * track.laneHalfX) / 2)
		t.assert.truthy(xLeftMid > xLeft0)

		t.assert.near(Rules.nearestTrackDistance(track, 0, 0), Rules.nearestTrackDistance(track, 7.75, 0), 1e-6)
		local originS = Rules.nearestTrackDistance(track, 0, 0)
		local originX, originZ = Rules.samplePatrolTrack(track, originS)
		t.assert.near(originX, 7.75)
		t.assert.near(originZ, 0)

		local stations = Rules.buildStations(50, 130)
		for sample = 0, 80 do
			local sx, sz = Rules.samplePatrolTrack(track, track.perimeter * sample / 80)
			for _, station in stations do
				t.assert.truthy(dist(sx, sz, station.x, station.z) > Rules.STATION_RADIUS)
			end
		end

		local fromTopX, fromTopZ = Rules.nextClockwiseTarget(track, 15.5, 130 * -0.38, 9)
		t.assert.truthy(fromTopX == fromTopX and fromTopZ == fromTopZ)
		local fromBotX, fromBotZ = Rules.nextClockwiseTarget(track, -15.5, 130 * 0.38, 9)
		t.assert.truthy(fromBotX == fromBotX and fromBotZ == fromBotZ)
		local fromCenterX, fromCenterZ = Rules.nextClockwiseTarget(track, 0, 0, nil)
		t.assert.truthy(fromCenterX == fromCenterX and fromCenterZ == fromCenterZ)
		t.assert.near(fromCenterX, 7.75)

		local fallback = Rules.buildPatrolTrack(-1, 0 / 0)
		t.assert.near(fallback.laneHalfX, 7.75)
		t.assert.near(fallback.trackHalfZ, 53.3)
		t.assert.equal(Rules.PATROL_LOOKAHEAD, 9.0)

		local frontSquat = stations[2]
		local rearSquat = stations[18]
		local frontApexX, frontApexZ = 0, -track.trackHalfZ
		local rearApexX, rearApexZ = 0, track.trackHalfZ
		t.assert.near(track.trackHalfZ, 0.41 * 130)
		t.assert.truthy(dist(frontSquat.x, frontSquat.z, frontApexX, frontApexZ) >= 15)
		t.assert.truthy(dist(rearSquat.x, rearSquat.z, rearApexX, rearApexZ) >= 15)
		t.assert.near(dist(frontSquat.x, frontSquat.z, frontApexX, frontApexZ), 16.9)
		t.assert.near(dist(rearSquat.x, rearSquat.z, rearApexX, rearApexZ), 16.9)
	end)

	t.test("isVisuallyMoving plays walk for Walk state and collision slides", function()
		t.assert.equal(Rules.UNIFORM_WALK_SPEED, 3.2)
		t.assert.equal(Rules.SLIDE_WALK_MIN_SPEED, 0.35)
		t.assert.falsy(Rules.isVisuallyMoving("Walk", 0, 1 / 60))
		t.assert.truthy(Rules.isVisuallyMoving("Walk", 0.05, 1 / 60))
		t.assert.truthy(Rules.isVisuallyMoving("Walk", nil, nil))
		t.assert.truthy(Rules.isVisuallyMoving("Idle", 0.05, 1 / 60))
		t.assert.falsy(Rules.isVisuallyMoving("Idle", 0, 1 / 60))
		t.assert.falsy(Rules.isVisuallyMoving("Idle", 1e-5, 1 / 60))
		t.assert.falsy(Rules.isVisuallyMoving("Idle", 0.05, 0))
		t.assert.falsy(Rules.isVisuallyMoving("Idle", 0.05, -1 / 60))
		t.assert.falsy(Rules.isVisuallyMoving("Idle", 0 / 0, 1 / 60))
		t.assert.falsy(Rules.isVisuallyMoving("Idle", 0.05, 0 / 0))
		t.assert.falsy(Rules.isVisuallyMoving("Idle", math.huge, 1 / 60))
		t.assert.falsy(Rules.isVisuallyMoving("Idle", 0.05, math.huge))
		t.assert.falsy(Rules.isVisuallyMoving(nil, 0, 1 / 60))
		t.assert.falsy(Rules.isVisuallyMoving("Idle", -0.05, 1 / 60))
	end)

	t.test("squatPose keeps both feet grounded at or above rest Y across the full cycle", function()
		-- Measured rest leg vectors from Stage1.Boss (left and slightly asymmetric right).
		local aL: Rules.Vec3 = { x = -0.53, y = -2.46, z = -0.41 }
		local bL: Rules.Vec3 = { x = -0.06, y = -2.46, z = 1.17 }
		local aR: Rules.Vec3 = { x = 0.53, y = -2.42, z = -0.41 }
		local bR: Rules.Vec3 = { x = 0.06, y = -2.40, z = 1.17 }

		local restFootLY = aL.y + bL.y
		local restFootRY = aR.y + bR.y

		for step = 0, 20 do
			local u = step / 20
			local pose = Rules.squatPose(u, aL, bL, aR, bR)
			t.assert.truthy(pose.hipY <= 1e-9)

			local posedFootLY = pose.hipY + rotX(aL, pose.thighAngle).y + rotX(bL, -pose.shinAngle).y
			local posedFootRY = pose.hipY + rotX(aR, pose.thighAngle).y + rotX(bR, -pose.shinAngle).y

			-- Neither foot ever sinks below its rest-pose ground Y.
			t.assert.truthy(posedFootLY >= restFootLY - 1e-6)
			t.assert.truthy(posedFootRY >= restFootRY - 1e-6)
		end

		-- Mid-squat (u = 0.5) lowers hips noticeably while standing (u = 0 / 1) resets to zero.
		local standing = Rules.squatPose(0, aL, bL, aR, bR)
		local lowest = Rules.squatPose(0.5, aL, bL, aR, bR)
		t.assert.near(standing.hipY, 0, 1e-9)
		t.assert.truthy(lowest.hipY < -1.5)
	end)

	t.test("staggers initial workout delays and builds deterministic patrol lanes", function()
		t.assert.equal(Rules.approach, 18)
		t.assert.equal(Rules.UNIFORM_WALK_SPEED, 3.2)
		t.assert.equal(Rules.SLIDE_WALK_MIN_SPEED, 0.35)
		t.assert.equal(Rules.INITIAL_STAGGER_MIN_SEC, 1)
		t.assert.equal(Rules.INITIAL_STAGGER_MAX_SEC, 15)
		t.assert.equal(Rules.PATROL_LANE_OFFSET_MAX, 1.2)
		t.assert.equal(Rules.BOSS_COLLISION_RADIUS, 3.0)
		t.assert.equal(Rules.MOB_COLLISION_RADIUS, 1.8)
		t.assert.equal(Rules.ENTRY_SWITCH_DIST, 2.0)

		local function constRng(value: number): () -> number
			return function()
				return value
			end
		end

		t.assert.equal(#Rules.computeInitialDelays(0, constRng(0.5)), 0)
		t.assert.equal(#Rules.computeInitialDelays(-4, constRng(0.5)), 0)
		t.assert.equal(#Rules.computeInitialDelays(0 / 0, constRng(0.5)), 0)
		t.assert.equal(#Rules.computeInitialDelays(math.huge, constRng(0.5)), 0)

		local singleLow = Rules.computeInitialDelays(1, constRng(0))
		t.assert.equal(#singleLow, 1)
		t.assert.near(singleLow[1], 1)
		local singleHigh = Rules.computeInitialDelays(1, constRng(1))
		t.assert.equal(#singleHigh, 1)
		t.assert.truthy(singleHigh[1] >= 1 and singleHigh[1] <= 15)
		t.assert.truthy(singleHigh[1] > 14.9)

		local stratified = Rules.computeInitialDelays(10, constRng(0))
		t.assert.equal(#stratified, 10)
		local expected: { number } = {}
		local bucket = 14 / 10
		for i = 1, 10 do
			expected[i] = 1 + (i - 1) * bucket
		end
		local sorted = table.clone(stratified)
		table.sort(sorted)
		for i = 1, 10 do
			t.assert.truthy(stratified[i] >= 1 and stratified[i] <= 15)
			t.assert.near(sorted[i], expected[i])
		end
		t.assert.truthy(sorted[1] < 2)
		t.assert.truthy(sorted[10] > 13)

		local badNan = Rules.computeInitialDelays(10, constRng(0 / 0))
		local badNeg = Rules.computeInitialDelays(4, constRng(-3))
		local badOver = Rules.computeInitialDelays(4, constRng(2))
		for _, delays in { badNan, badNeg, badOver } do
			for _, delay in delays do
				t.assert.truthy(delay >= 1 and delay <= 15)
			end
		end
		t.assert.equal(#badNan, 10)
		t.assert.equal(#badNeg, 4)
		t.assert.equal(#badOver, 4)

		t.assert.equal(Rules.laneOffsetForKey(nil), 0)
		t.assert.equal(Rules.laneOffsetForKey(""), 0)
		t.assert.equal(Rules.laneOffsetForKey(12 :: any), 0)
		local offsetA = Rules.laneOffsetForKey("companion-a")
		local offsetA2 = Rules.laneOffsetForKey("companion-a")
		local offsetB = Rules.laneOffsetForKey("companion-b")
		t.assert.equal(offsetA, offsetA2)
		t.assert.truthy(offsetA >= -1.2 and offsetA <= 1.2)
		t.assert.truthy(offsetB >= -1.2 and offsetB <= 1.2)
		t.assert.truthy(offsetA ~= offsetB)

		local base = Rules.buildPatrolTrack(50, 130)
		local same = Rules.computeLaneTrack(base, 0)
		t.assert.near(same.laneHalfX, base.laneHalfX)
		t.assert.near(same.trackHalfZ, base.trackHalfZ)
		t.assert.near(same.straightZ, base.straightZ)
		t.assert.near(same.perimeter, base.perimeter)
		t.assert.truthy(same.perimeter >= 0)

		local outer = Rules.computeLaneTrack(base, 1.2)
		t.assert.near(outer.laneHalfX, base.laneHalfX + 1.2)
		t.assert.near(outer.trackHalfZ, base.trackHalfZ + 1.2)
		t.assert.truthy(outer.perimeter > base.perimeter)
		local inner = Rules.computeLaneTrack(base, -1.2)
		t.assert.near(inner.laneHalfX, math.max(1.5, base.laneHalfX - 1.2))
		t.assert.truthy(inner.perimeter >= 0)

		local clamped = Rules.computeLaneTrack(base, 9)
		t.assert.near(clamped.laneHalfX, outer.laneHalfX)
		local nanLane = Rules.computeLaneTrack(base, 0 / 0)
		t.assert.near(nanLane.laneHalfX, base.laneHalfX)

		local fallback = Rules.computeLaneTrack(nil :: any, 0)
		t.assert.near(fallback.laneHalfX, base.laneHalfX)
		t.assert.near(fallback.perimeter, base.perimeter)

		local x0, z0 = Rules.samplePatrolTrack(outer, 0)
		t.assert.near(x0, outer.laneHalfX)
		t.assert.near(z0, -outer.straightZ)
		local xLater, zLater = Rules.samplePatrolTrack(outer, 10)
		t.assert.near(xLater, outer.laneHalfX)
		t.assert.truthy(zLater > z0)
		local nextX, nextZ = Rules.nextClockwiseTarget(outer, x0, z0, Rules.PATROL_LOOKAHEAD)
		t.assert.truthy(nextX == nextX and nextZ == nextZ)
		t.assert.truthy(nextZ > z0)
	end)

	t.test("spawnPointOnTrack spaces companions around the clockwise yellow loop", function()
		local track = Rules.buildPatrolTrack(50, 130)
		local n = 8
		local firstX, firstZ, firstYaw = Rules.spawnPointOnTrack(track, 1, n)
		local startX, startZ = Rules.samplePatrolTrack(track, 0)
		t.assert.near(firstX, startX)
		t.assert.near(firstZ, startZ)
		t.assert.truthy(firstYaw == firstYaw)

		local prevS = -1
		for i = 1, n do
			local x, z, yaw = Rules.spawnPointOnTrack(track, i, n)
			t.assert.truthy(x == x and z == z and yaw == yaw)
			local s = ((i - 1) / n) * track.perimeter
			local expectX, expectZ = Rules.samplePatrolTrack(track, s)
			t.assert.near(x, expectX)
			t.assert.near(z, expectZ)
			t.assert.truthy(s > prevS)
			prevS = s

			local nextX, nextZ = Rules.samplePatrolTrack(track, s + 2.0)
			local dx, dz = nextX - x, nextZ - z
			local expectYaw = if dx * dx + dz * dz > 1e-8 then math.atan2(-dx, -dz) else 0
			t.assert.near(yaw, expectYaw)
		end

		local lastX, lastZ = Rules.spawnPointOnTrack(track, n, n)
		local lastExpectX, lastExpectZ = Rules.samplePatrolTrack(track, ((n - 1) / n) * track.perimeter)
		t.assert.near(lastX, lastExpectX)
		t.assert.near(lastZ, lastExpectZ)
		t.assert.truthy(dist(firstX, firstZ, lastX, lastZ) > 4)

		local soloX, soloZ, soloYaw = Rules.spawnPointOnTrack(track, 1, 1)
		t.assert.near(soloX, startX)
		t.assert.near(soloZ, startZ)
		t.assert.truthy(soloYaw == soloYaw)

		for _, total in { 0, 1, 19, 0 / 0, math.huge, -4 } do
			local x, z, yaw = Rules.spawnPointOnTrack(track, 1, total :: any)
			t.assert.truthy(x == x and math.abs(x) ~= math.huge)
			t.assert.truthy(z == z and math.abs(z) ~= math.huge)
			t.assert.truthy(yaw == yaw and math.abs(yaw) ~= math.huge)
			local nearest = Rules.nearestTrackDistance(track, x, z)
			local onX, onZ = Rules.samplePatrolTrack(track, nearest)
			t.assert.near(x, onX, 1e-5)
			t.assert.near(z, onZ, 1e-5)
		end

		local nanX, nanZ, nanYaw = Rules.spawnPointOnTrack(track, 0 / 0, 4)
		t.assert.truthy(nanX == nanX and nanZ == nanZ and nanYaw == nanYaw)
		local highX, highZ = Rules.spawnPointOnTrack(track, 99, 4)
		local clampX, clampZ = Rules.spawnPointOnTrack(track, 4, 4)
		t.assert.near(highX, clampX)
		t.assert.near(highZ, clampZ)
		local lowX, lowZ = Rules.spawnPointOnTrack(track, 0, 4)
		t.assert.near(lowX, firstX)
		t.assert.near(lowZ, firstZ)

		local nineteen = 19
		local seen: { [string]: boolean } = {}
		for i = 1, nineteen do
			local x, z = Rules.spawnPointOnTrack(track, i, nineteen)
			local key = string.format("%.3f:%.3f", x, z)
			t.assert.falsy(seen[key])
			seen[key] = true
		end
	end)

	t.test("stationEntryDistance and approachStep follow clockwise highway then off-ramp", function()
		local track = Rules.buildPatrolTrack(50, 130)
		local stations = Rules.buildStations(50, 130)
		local top = stations[11]
		local bottom = stations[13]
		local center = stations[10]

		local function wrapS(s: number): number
			local u = s % track.perimeter
			if u < 0 then
				u += track.perimeter
			end
			return u
		end

		local topClampedZ = math.clamp(top.z, -track.straightZ, track.straightZ)
		local topS = wrapS(topClampedZ + track.straightZ)
		t.assert.near(Rules.stationEntryDistance(track, top), topS)
		local topEntryX, topEntryZ = Rules.samplePatrolTrack(track, topS)
		t.assert.near(topEntryX, track.laneHalfX)
		t.assert.near(topEntryZ, topClampedZ)

		local bottomClampedZ = math.clamp(bottom.z, -track.straightZ, track.straightZ)
		local bottomS = wrapS(2 * track.straightZ + math.pi * track.laneHalfX + (track.straightZ - bottomClampedZ))
		t.assert.near(Rules.stationEntryDistance(track, bottom), bottomS)
		local botEntryX, botEntryZ = Rules.samplePatrolTrack(track, bottomS)
		t.assert.near(botEntryX, -track.laneHalfX)
		t.assert.near(botEntryZ, bottomClampedZ)

		local centerClampedZ = math.clamp(center.z, -track.straightZ, track.straightZ)
		local centerTopS = wrapS(centerClampedZ + track.straightZ)
		local centerBottomS =
			wrapS(2 * track.straightZ + math.pi * track.laneHalfX + (track.straightZ - centerClampedZ))
		t.assert.near(Rules.stationEntryDistance(track, center), centerTopS)
		t.assert.near(Rules.stationEntryDistance(track, center, track.laneHalfX, center.z), centerTopS)
		t.assert.near(Rules.stationEntryDistance(track, center, -track.laneHalfX, center.z), centerBottomS)

		local besideX, besideZ, besideDist, besideDirect =
			Rules.approachStep(track, top, top.x, top.z, Rules.PATROL_LOOKAHEAD)
		t.assert.truthy(besideDirect)
		t.assert.near(besideX, top.x)
		t.assert.near(besideZ, top.z)
		t.assert.truthy(besideDist < 1)

		local onRampX, onRampZ = Rules.samplePatrolTrack(track, topS)
		local _, _, _, rampDirect = Rules.approachStep(track, top, onRampX, onRampZ, Rules.PATROL_LOOKAHEAD)
		t.assert.truthy(rampDirect)

		local cruiseX, cruiseZ, cruiseRemain, cruiseDirect =
			Rules.approachStep(track, top, track.laneHalfX, 0, Rules.PATROL_LOOKAHEAD)
		t.assert.falsy(cruiseDirect)
		t.assert.near(cruiseX, track.laneHalfX)
		t.assert.truthy(cruiseZ > 0)
		t.assert.truthy(cruiseRemain > Rules.ENTRY_SWITCH_DIST)

		local fromBottomX, fromBottomZ, fromBottomRemain, fromBottomDirect =
			Rules.approachStep(track, stations[1], -track.laneHalfX, 0, Rules.PATROL_LOOKAHEAD)
		t.assert.falsy(fromBottomDirect)
		local bottomCurS = Rules.nearestTrackDistance(track, -track.laneHalfX, 0)
		local expectCruiseX, expectCruiseZ = Rules.samplePatrolTrack(track, bottomCurS + Rules.PATROL_LOOKAHEAD)
		t.assert.near(fromBottomX, expectCruiseX)
		t.assert.near(fromBottomZ, expectCruiseZ)
		t.assert.truthy(fromBottomX < 0)
		t.assert.truthy(fromBottomRemain > dist(-track.laneHalfX, 0, stations[1].x, stations[1].z))

		-- 5 studs before the branch start point must still stay on the yellow oval track.
		local beforeBranchS = wrapS(topS - 5)
		local beforeBranchX, beforeBranchZ = Rules.samplePatrolTrack(track, beforeBranchS)
		local stayX, stayZ, _, stayDirect =
			Rules.approachStep(track, top, beforeBranchX, beforeBranchZ, Rules.PATROL_LOOKAHEAD)
		t.assert.falsy(stayDirect)
		t.assert.near(stayX, track.laneHalfX)
		t.assert.truthy(stayZ > beforeBranchZ)

		-- Once within ENTRY_SWITCH_DIST of the branch start point, turn onto the branch toward the station.
		local switchS = wrapS(topS - 1.5)
		local switchX, switchZ = Rules.samplePatrolTrack(track, switchS)
		local offX, offZ, _, offDirect = Rules.approachStep(track, top, switchX, switchZ, Rules.PATROL_LOOKAHEAD)
		t.assert.truthy(offDirect)
		t.assert.near(offX, top.x)
		t.assert.near(offZ, top.z)

		-- Already walking along the branch line between entry point and station stays on direct entry.
		local midBranchX = (topEntryX + top.x) * 0.5
		local midBranchZ = (topEntryZ + top.z) * 0.5
		local midX, midZ, _, midDirect = Rules.approachStep(track, top, midBranchX, midBranchZ, Rules.PATROL_LOOKAHEAD)
		t.assert.truthy(midDirect)
		t.assert.near(midX, top.x)
		t.assert.near(midZ, top.z)

		local centerFromBottomX, centerFromBottomZ, _, centerFromBottomDirect =
			Rules.approachStep(track, center, -track.laneHalfX, center.z - 20, Rules.PATROL_LOOKAHEAD)
		t.assert.falsy(centerFromBottomDirect)
		t.assert.truthy(centerFromBottomX < 0 or centerFromBottomZ < center.z)

		local nanX, nanZ, nanRemain, nanDirect = Rules.approachStep(track, top, 0 / 0, 0 / 0, nil)
		t.assert.truthy(nanX == nanX and nanZ == nanZ and nanRemain == nanRemain)
		t.assert.truthy(nanDirect == true or nanDirect == false)
	end)

	t.test("limitStep never teleports farther than the per-frame travel budget", function()
		local x, z = Rules.limitStep(0, 0, 20, 0, 0.4)
		t.assert.near(x, 0.4)
		t.assert.near(z, 0)
		local stayX, stayZ = Rules.limitStep(3, 4, 3.1, 4.1, 1)
		t.assert.near(stayX, 3.1)
		t.assert.near(stayZ, 4.1)
		local nanX, nanZ = Rules.limitStep(0 / 0, 1, 8, 9, 0.5)
		t.assert.truthy(nanX == nanX and nanZ == nanZ)
		local zeroX, zeroZ = Rules.limitStep(2, 2, 10, 10, 0)
		t.assert.near(zeroX, 2)
		t.assert.near(zeroZ, 2)
	end)

	t.test(
		"rear-bottom Barbell (19) and rear Pull-Up Bar (20) branch cleanly off the yellow rear arc and animate pull-ups",
		function()
			local track = Rules.buildPatrolTrack(50, 130)
			local stations = Rules.buildStations(50, 130)
			local rearBarbell = stations[19]
			local pullUp = stations[20]

			-- Pull-Up Bar (Back row) enters straight off the rear-arc apex (x = 0, z = +trackHalfZ).
			local backEntryS = Rules.stationEntryDistance(track, pullUp)
			local backEx, backEz = Rules.samplePatrolTrack(track, backEntryS)
			t.assert.near(backEx, 0, 1e-4)
			t.assert.near(backEz, track.trackHalfZ, 1e-4)
			local _, _, _, backDirect = Rules.approachStep(track, pullUp, backEx, backEz, Rules.PATROL_LOOKAHEAD)
			t.assert.truthy(backDirect)

			-- Rear-bottom Barbell (19) enters off the lower-rear curve of the yellow arc.
			local rbEntryS = Rules.stationEntryDistance(track, rearBarbell)
			local rbEx, rbEz = Rules.samplePatrolTrack(track, rbEntryS)
			t.assert.truthy(rbEx < 0)
			t.assert.truthy(rbEz > track.straightZ)
			local _, _, _, rbDirect = Rules.approachStep(track, rearBarbell, rbEx, rbEz, Rules.PATROL_LOOKAHEAD)
			t.assert.truthy(rbDirect)

			-- Contact follows actual reach during jump/drop, including different rig scales.
			t.assert.equal(Rules.pullUpGripWeight("Enter", -1, 4), 0)
			t.assert.equal(Rules.pullUpGripWeight("Enter", 3.8, 4), 1)
			t.assert.equal(Rules.pullUpGripWeight("HangPause", 1, 4), 1)
			t.assert.equal(Rules.pullUpGripWeight("Loop", 0, 4), 1)
			t.assert.equal(Rules.pullUpGripWeight("Exit", 1, 4), 0)
			local contact = Rules.pullUpGripWeight("Exit", 3, 4)
			t.assert.truthy(contact > 0 and contact < 1)
			t.assert.equal(contact, Rules.pullUpGripWeight("Enter", 6, 8))
			t.assert.equal(Rules.pullUpGripWeight("Done", 4, 4), 0)
			t.assert.equal(Rules.pullUpGripWeight("Enter", 0 / 0, 4), 0)
			t.assert.equal(Rules.pullUpGripWeight("Exit", 4, 0), 0)

			-- Pull-up kinematics: hanging at u = 0 / 1, chin-over-bar peak at u = 0.5, safe on NaN/Inf.
			local hang = Rules.pullUpPose(0)
			local peak = Rules.pullUpPose(0.5)
			local endHang = Rules.pullUpPose(1)
			local nanPose = Rules.pullUpPose(0 / 0, -5)
			t.assert.near(hang.pull, 0, 1e-9)
			t.assert.near(hang.liftStuds, 0, 1e-9)
			t.assert.near(peak.pull, 1, 1e-9)
			t.assert.near(peak.liftStuds, Rules.PULL_UP_STROKE_STUDS, 1e-9)
			t.assert.truthy(peak.foreArmBendAngle > hang.foreArmBendAngle)
			t.assert.truthy(peak.kneeBendAngle > hang.kneeBendAngle)
			t.assert.near(endHang.liftStuds, 0, 1e-9)
			t.assert.near(nanPose.pull, 0, 1e-9)
			t.assert.near(nanPose.liftStuds, 0, 1e-9)

			-- 4-stage PullUp timeline: Enter -> HangPause -> Loop (90..150s) -> Exit -> Done.
			t.assert.equal(Rules.PULL_UP_MIN_LOOP_SEC, 90)
			t.assert.equal(Rules.PULL_UP_MAX_LOOP_SEC, 150)
			t.assert.equal(Rules.rollPullUpLoopSec(0), 90)
			t.assert.equal(Rules.rollPullUpLoopSec(0.9999), 150)
			t.assert.equal(Rules.rollPullUpLoopSec(1), 150)
			t.assert.equal(Rules.rollPullUpLoopSec(-1), 90)
			t.assert.equal(Rules.rollPullUpLoopSec(0 / 0), 90)

			local arrived = 100
			local enterSec = 1.6
			local hangSec = 1.2
			local loopSec = 120
			local exitSec = 1.5
			local gymEnd = arrived + enterSec + hangSec + loopSec + exitSec

			local stApproach = Rules.pullUpStage(99, arrived, gymEnd, enterSec, hangSec, exitSec, 2.0)
			t.assert.equal(stApproach, "Approach")

			local stEnter, _, uEnter = Rules.pullUpStage(100.8, arrived, gymEnd, enterSec, hangSec, exitSec, 2.0)
			t.assert.equal(stEnter, "Enter")
			t.assert.near(uEnter, 0.5, 1e-6)

			local stHang, _, uHang = Rules.pullUpStage(102.2, arrived, gymEnd, enterSec, hangSec, exitSec, 2.0)
			t.assert.equal(stHang, "HangPause")
			t.assert.near(uHang, 0.5, 1e-6)

			local stLoop, repLoop, uLoop = Rules.pullUpStage(105.8, arrived, gymEnd, enterSec, hangSec, exitSec, 2.0)
			t.assert.equal(stLoop, "Loop")
			t.assert.equal(repLoop, 2)
			t.assert.near(uLoop, 0.5, 1e-6)

			local stExit, _, uExit = Rules.pullUpStage(gymEnd - 0.75, arrived, gymEnd, enterSec, hangSec, exitSec, 2.0)
			t.assert.equal(stExit, "Exit")
			t.assert.near(uExit, 0.5, 1e-6)

			local stDone = Rules.pullUpStage(gymEnd, arrived, gymEnd, enterSec, hangSec, exitSec, 2.0)
			t.assert.equal(stDone, "Done")
			t.assert.equal(Rules.pullUpStage(0 / 0, arrived, gymEnd), "Done")
		end
	)

	t.test("PenWorkoutRules stays pure Luau with no Roblox globals", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Rules/PenWorkoutRules.luau") :: string
		t.assert.equal(string.sub(source, 1, 9), "--!strict")
		local code = string.gsub(source, "%-%-[^\n]*", "")
		for _, banned in ipairs({ "game", "workspace", "script", "Instance", "Vector3", "CFrame", "task" }) do
			t.assert.falsy(string.find(code, "%f[%w_]" .. banned .. "%f[^%w_]"), "forbidden global " .. banned)
		end
	end)
end
