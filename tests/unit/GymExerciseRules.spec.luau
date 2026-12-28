--!strict

local BossCutsceneRules = require("../../src/ReplicatedStorage/Shared/Rules/BossCutsceneRules")
local PenWorkoutRules = require("../../src/ReplicatedStorage/Shared/Rules/PenWorkoutRules")

return function(t: any)
	local assert = t.assert

	t.test("odd-floor exercise unlocks gate all 8 new exercises cleanly", function()
		local f0 = PenWorkoutRules.unlockedExercisesForFloor(0)
		assert.equal(f0.DumbbellCurl, true)
		assert.equal(f0.Squat, true)
		assert.equal(f0.BicepCurl, false)
		assert.equal(f0.AirSquat, false)
		assert.equal(f0.KettlebellSwing, false)

		local f1 = PenWorkoutRules.unlockedExercisesForFloor(1)
		assert.equal(f1.BicepCurl, true)
		assert.equal(f1.AirSquat, false)

		local f9 = PenWorkoutRules.unlockedExercisesForFloor(9)
		assert.equal(f9.BicepCurl, true)
		assert.equal(f9.AirSquat, true)
		assert.equal(f9.PushUp, true)
		assert.equal(f9.Burpee, true)
		assert.equal(f9.Snatch, true)
		assert.equal(f9.OverheadSquat, false)

		local f15 = PenWorkoutRules.unlockedExercisesForFloor(15)
		for _, id in
			{
				"DumbbellCurl",
				"Squat",
				"BicepCurl",
				"AirSquat",
				"PushUp",
				"Burpee",
				"Snatch",
				"OverheadSquat",
				"BackSquat",
				"KettlebellSwing",
			}
		do
			assert.equal(f15[id :: any], true, id)
		end
	end)

	t.test("pickClipForStation randomly blends legacy and Mixamo clips once unlocked", function()
		-- Before B1 clear, Dumbbell always plays legacy DumbbellCurl
		local clip0, prop0 = PenWorkoutRules.pickClipForStation("Dumbbell", 0, 0.9)
		assert.equal(clip0, "Boss_Gym_Idle_DumbbellCurl")
		assert.equal(prop0, "DualDumbbell")

		-- After B1 clear, 50/50 split
		local clipLow, _ = PenWorkoutRules.pickClipForStation("Dumbbell", 1, 0.25)
		local clipHigh, _ = PenWorkoutRules.pickClipForStation("Dumbbell", 1, 0.75)
		assert.equal(clipLow, "Boss_Gym_Idle_DumbbellCurl")
		assert.equal(clipHigh, "Boss_Gym_Exercise_BicepCurl")

		-- Before B3 clear, Squat always plays legacy Squat
		local sq0, _ = PenWorkoutRules.pickClipForStation("Squat", 2, 0.9)
		assert.equal(sq0, "Boss_Gym_Idle_Squat")

		-- After B3 clear, 50/50 split with AirSquat
		local sqLow, _ = PenWorkoutRules.pickClipForStation("Squat", 3, 0.1)
		local sqHigh, _ = PenWorkoutRules.pickClipForStation("Squat", 3, 0.8)
		assert.equal(sqLow, "Boss_Gym_Idle_Squat")
		assert.equal(sqHigh, "Boss_Gym_Exercise_AirSquat")

		-- Barbell and Kettlebell stations return their matching props
		local snClip, snProp = PenWorkoutRules.pickClipForStation("Snatch", 9, 0.5)
		assert.equal(snClip, "Boss_Gym_Exercise_Snatch")
		assert.equal(snProp, "Barbell")
		local kbClip, kbProp = PenWorkoutRules.pickClipForStation("KettlebellSwing", 15, 0.5)
		assert.equal(kbClip, "Boss_Gym_Exercise_KettlebellSwing")
		assert.equal(kbProp, "Kettlebell")
	end)

	t.test("buildGymExerciseStations defines 7 dedicated stations with anchors and unlock floors", function()
		local extra = PenWorkoutRules.buildGymExerciseStations(50, 130)
		assert.equal(#extra, 7)
		local byId: { [number]: PenWorkoutRules.WorkoutStation } = {}
		for _, station in extra do
			byId[station.id] = station
		end
		assert.equal(byId[20].anchorName, "PenWorkout_PushUp1")
		assert.equal(byId[21].anchorName, "PenWorkout_Burpee1")
		assert.equal(byId[22].anchorName, "PenWorkout_AirSquat1")
		assert.equal(byId[23].anchorName, "PenWorkout_Snatch1")
		assert.equal(byId[23].propType, "Barbell")
		assert.equal(byId[24].anchorName, "PenWorkout_OverheadSquat1")
		assert.equal(byId[24].propType, "Barbell")
		assert.equal(byId[25].anchorName, "PenWorkout_BackSquat1")
		assert.equal(byId[25].propType, "Barbell")
		assert.equal(byId[26].anchorName, "PenWorkout_Kettlebell1")
		assert.equal(byId[26].propType, "Kettlebell")

		-- With all 1..4 base stations occupied and floor 9 cleared, pickStation selects unlocked special stations
		local occupied = { [1] = true, [2] = true, [3] = true, [4] = true }
		local plan = PenWorkoutRules.pickStation(4, occupied, 0.99, 0.5, 0.5, 9)
		assert.truthy(plan ~= nil)
		assert.equal((plan :: any).point, 23)
		assert.equal((plan :: any).kind, "Snatch")
		assert.equal((plan :: any).situation, "PenSnatch")
	end)

	t.test("resolveBossIntroExercise maps tutorial, odd floors, and even floors to prior odd exercise", function()
		local tut = BossCutsceneRules.resolveBossIntroExercise(0)
		assert.equal(tut.exerciseId, "DumbbellCurl")
		assert.equal(tut.framingMode, "UpperBody")
		assert.equal(tut.propType, "DualDumbbell")

		local expected = {
			[1] = { id = "BicepCurl", prop = "DualDumbbell", mode = "UpperBody" },
			[2] = { id = "BicepCurl", prop = "DualDumbbell", mode = "UpperBody" },
			[3] = { id = "AirSquat", prop = "None", mode = "FullBody" },
			[4] = { id = "AirSquat", prop = "None", mode = "FullBody" },
			[5] = { id = "PushUp", prop = "None", mode = "FullBody" },
			[6] = { id = "PushUp", prop = "None", mode = "FullBody" },
			[7] = { id = "Burpee", prop = "None", mode = "FullBody" },
			[8] = { id = "Burpee", prop = "None", mode = "FullBody" },
			[9] = { id = "Snatch", prop = "Barbell", mode = "FullBody" },
			[10] = { id = "Snatch", prop = "Barbell", mode = "FullBody" },
			[11] = { id = "OverheadSquat", prop = "Barbell", mode = "FullBody" },
			[12] = { id = "OverheadSquat", prop = "Barbell", mode = "FullBody" },
			[13] = { id = "BackSquat", prop = "Barbell", mode = "FullBody" },
			[14] = { id = "BackSquat", prop = "Barbell", mode = "FullBody" },
			[15] = { id = "KettlebellSwing", prop = "Kettlebell", mode = "FullBody" },
		}
		for floor = 1, 15 do
			local spec = BossCutsceneRules.resolveBossIntroExercise(floor)
			assert.equal(spec.exerciseId, expected[floor].id, "floor " .. floor)
			assert.equal(spec.propType, expected[floor].prop, "floor " .. floor)
			assert.equal(spec.framingMode, expected[floor].mode, "floor " .. floor)
		end
	end)

	t.test("computeFraming pulls back and lowers look target for FullBody exercises", function()
		local upper = BossCutsceneRules.computeFraming(16, "UpperBody")
		local full = BossCutsceneRules.computeFraming(16, "FullBody")
		assert.truthy(full.baseDistance > upper.baseDistance)
		assert.truthy(full.holdDistance > upper.holdDistance)
		assert.truthy(full.lookOffsetY < upper.lookOffsetY)
	end)
end
