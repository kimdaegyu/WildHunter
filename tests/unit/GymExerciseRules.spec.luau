--!strict

local BossCutsceneRules = require("../../src/ReplicatedStorage/Shared/Rules/BossCutsceneRules")
local PenWorkoutRules = require("../../src/ReplicatedStorage/Shared/Rules/PenWorkoutRules")

return function(t: any)
	local assert = t.assert

	t.test("odd-floor exercise unlocks follow the new B1F..B15F order", function()
		local f0 = PenWorkoutRules.unlockedExercisesForFloor(0)
		assert.equal(f0.DumbbellCurl, true)
		assert.equal(f0.Squat, true)
		assert.equal(f0.OverheadSquat, false)
		assert.equal(f0.AirSquat, false)
		assert.equal(f0.BicepCurl, false)
		assert.equal(f0.KettlebellSwing, false)
		assert.equal(f0.AirSquatBentArms, false)
		assert.equal(f0.PushUp, false)
		assert.equal(f0.BackSquat, false)
		assert.equal(f0.Burpee, false)

		local f1 = PenWorkoutRules.unlockedExercisesForFloor(1)
		assert.equal(f1.OverheadSquat, true)
		assert.equal(f1.AirSquat, false)
		assert.equal(f1.BicepCurl, false)

		local f5 = PenWorkoutRules.unlockedExercisesForFloor(5)
		assert.equal(f5.OverheadSquat, true)
		assert.equal(f5.AirSquat, true)
		assert.equal(f5.BicepCurl, true)
		assert.equal(f5.KettlebellSwing, false)

		local f7 = PenWorkoutRules.unlockedExercisesForFloor(7)
		assert.equal(f7.KettlebellSwing, true)
		assert.equal(f7.AirSquatBentArms, false)

		local f11 = PenWorkoutRules.unlockedExercisesForFloor(11)
		assert.equal(f11.AirSquatBentArms, true)
		assert.equal(f11.PushUp, true)
		assert.equal(f11.BackSquat, false)

		local f15 = PenWorkoutRules.unlockedExercisesForFloor(15)
		for _, id in
			{
				"DumbbellCurl",
				"Squat",
				"OverheadSquat",
				"AirSquat",
				"BicepCurl",
				"KettlebellSwing",
				"AirSquatBentArms",
				"PushUp",
				"BackSquat",
				"Burpee",
			}
		do
			assert.equal(f15[id :: any], true, id)
		end

		-- PushUp and Burpee are Boss-only and never unlocked for 1F Gym stations.
		assert.equal(PenWorkoutRules.isStationKindUnlocked("PushUp", 15), false)
		assert.equal(PenWorkoutRules.isStationKindUnlocked("Burpee", 15), false)
		assert.equal(PenWorkoutRules.isStationKindUnlocked("Barbell", 0), false)
		assert.equal(PenWorkoutRules.isStationKindUnlocked("Barbell", 1), true)
		assert.equal(PenWorkoutRules.isStationKindUnlocked("Kettlebell", 6), false)
		assert.equal(PenWorkoutRules.isStationKindUnlocked("Kettlebell", 7), true)
	end)

	t.test("pickClipForStation enforces strict zone pools and never returns PushUp or Burpee", function()
		-- Dumbbell pool: DumbbellCurl default, BicepCurl added at B5F
		local db4, db4Prop = PenWorkoutRules.pickClipForStation("Dumbbell", 4, 0.99)
		assert.equal(db4, "Boss_Gym_Idle_DumbbellCurl")
		assert.equal(db4Prop, "DualDumbbell")

		local db5Low, _ = PenWorkoutRules.pickClipForStation("Dumbbell", 5, 0.2)
		local db5High, db5Prop = PenWorkoutRules.pickClipForStation("Dumbbell", 5, 0.8)
		assert.equal(db5Low, "Boss_Gym_Idle_DumbbellCurl")
		assert.equal(db5High, "Boss_Gym_Exercise_BicepCurl")
		assert.equal(db5Prop, "DualDumbbell")

		-- Squat pool: Squat default, AirSquat added at B3F, AirSquatBentArms added at B9F (3 total)
		local sq2, sq2Prop = PenWorkoutRules.pickClipForStation("Squat", 2, 0.99)
		assert.equal(sq2, "Boss_Gym_Idle_Squat")
		assert.equal(sq2Prop, "None")

		local sq3Low, _ = PenWorkoutRules.pickClipForStation("Squat", 3, 0.1)
		local sq3High, sq3Prop = PenWorkoutRules.pickClipForStation("Squat", 3, 0.8)
		assert.equal(sq3Low, "Boss_Gym_Idle_Squat")
		assert.equal(sq3High, "Boss_Gym_Exercise_AirSquat")
		assert.equal(sq3Prop, "None")

		local sq9A, _ = PenWorkoutRules.pickClipForStation("Squat", 9, 0.05)
		local sq9B, _ = PenWorkoutRules.pickClipForStation("Squat", 9, 0.50)
		local sq9C, sq9Prop = PenWorkoutRules.pickClipForStation("Squat", 9, 0.95)
		assert.equal(sq9A, "Boss_Gym_Idle_Squat")
		assert.equal(sq9B, "Boss_Gym_Exercise_AirSquat")
		assert.equal(sq9C, "Boss_Gym_Exercise_AirSquatBentArms")
		assert.equal(sq9Prop, "None")

		-- Barbell pool: none at B0, OverheadSquat B1+, +BackSquat B13+ (2 total)
		local bb0, bb0Prop = PenWorkoutRules.pickClipForStation("Barbell", 0, 0.5)
		assert.equal(bb0, "")
		assert.equal(bb0Prop, "None")

		local bb1, bb1Prop = PenWorkoutRules.pickClipForStation("Barbell", 1, 0.99)
		assert.equal(bb1, "Boss_Gym_Exercise_OverheadSquat")
		assert.equal(bb1Prop, "Barbell")

		local bb12, bb12Prop = PenWorkoutRules.pickClipForStation("Barbell", 12, 0.99)
		assert.equal(bb12, "Boss_Gym_Exercise_OverheadSquat")
		assert.equal(bb12Prop, "Barbell")

		local bb13A, _ = PenWorkoutRules.pickClipForStation("Barbell", 13, 0.1)
		local bb13B, bb13Prop = PenWorkoutRules.pickClipForStation("Barbell", 13, 0.9)
		assert.equal(bb13A, "Boss_Gym_Exercise_OverheadSquat")
		assert.equal(bb13B, "Boss_Gym_Exercise_BackSquat")
		assert.equal(bb13Prop, "Barbell")

		-- Kettlebell station falls back to Squat pool before B7F, plays KettlebellSwing at B7F+
		local kb6Low, kb6Prop = PenWorkoutRules.pickClipForStation("Kettlebell", 6, 0.1)
		local kb6High, _ = PenWorkoutRules.pickClipForStation("Kettlebell", 6, 0.9)
		assert.equal(kb6Low, "Boss_Gym_Idle_Squat")
		assert.equal(kb6High, "Boss_Gym_Exercise_AirSquat")
		assert.equal(kb6Prop, "None")

		local kb7, kb7Prop = PenWorkoutRules.pickClipForStation("Kettlebell", 7, 0.5)
		assert.equal(kb7, "Boss_Gym_Exercise_KettlebellSwing")
		assert.equal(kb7Prop, "Kettlebell")

		-- Boss-only clips are never returned for Gym stations
		local puClip, puProp = PenWorkoutRules.pickClipForStation("PushUp", 15, 0.5)
		local bpClip, bpProp = PenWorkoutRules.pickClipForStation("Burpee", 15, 0.5)
		assert.equal(puClip, "")
		assert.equal(puProp, "None")
		assert.equal(bpClip, "")
		assert.equal(bpProp, "None")
	end)

	t.test("equipment visibility and pickStation gate Barbells and Kettlebell by BOTH PenSlots and floor", function()
		assert.equal(#PenWorkoutRules.buildGymExerciseStations(50, 130), 0)
		assert.equal(#PenWorkoutRules.buildAllStations(50, 130), 20)

		-- Lv.1 (PenSlots = 4) even at floor 15: only slots 1..4 (2 Dumbbells + 2 Squats)
		local v1, p1 = PenWorkoutRules.isEquipmentVisibleForStation(1, 4, 15)
		local v3, p3 = PenWorkoutRules.isEquipmentVisibleForStation(3, 4, 15)
		local v5, p5 = PenWorkoutRules.isEquipmentVisibleForStation(5, 4, 15)
		local v9, p9 = PenWorkoutRules.isEquipmentVisibleForStation(9, 4, 15)
		local v10, p10 = PenWorkoutRules.isEquipmentVisibleForStation(10, 4, 15)
		local v13, p13 = PenWorkoutRules.isEquipmentVisibleForStation(13, 4, 15)
		assert.equal(v1, true)
		assert.equal(p1, "DualDumbbell")
		assert.equal(v3, true)
		assert.equal(p3, "DualDumbbell")
		assert.equal(v5, false)
		assert.equal(p5, "None")
		assert.equal(v9, false)
		assert.equal(p9, "None")
		assert.equal(v10, false)
		assert.equal(p10, "None")
		assert.equal(v13, false)
		assert.equal(p13, "None")

		-- All 1..4 occupied at PenSlots=4, floor 15 -> pickStation returns nil (no hidden 20..26 stations)
		local occ4 = { [1] = true, [2] = true, [3] = true, [4] = true }
		assert.equal(PenWorkoutRules.pickStation(4, occ4, 0.5, 0.5, 0.5, 15), nil)

		-- PenSlots = 18 at floor 0: Barbell slots (5, 9, 13) invisible & unselectable
		for _, bbId in { 5, 9, 13 } do
			local vis, prop = PenWorkoutRules.isEquipmentVisibleForStation(bbId, 18, 0)
			assert.equal(vis, false)
			assert.equal(prop, "None")
			assert.equal(PenWorkoutRules.isStationSelectable(bbId, 18, 0), false)
		end

		-- PenSlots = 5 at floor 1: Barbell slot 5 becomes visible & selectable
		local vis5f1, prop5f1 = PenWorkoutRules.isEquipmentVisibleForStation(5, 5, 1)
		assert.equal(vis5f1, true)
		assert.equal(prop5f1, "Barbell")
		local plan5 = PenWorkoutRules.pickStation(5, occ4, 0.5, 0.5, 0.5, 1)
		assert.truthy(plan5 ~= nil)
		assert.equal((plan5 :: any).point, 5)
		assert.equal((plan5 :: any).kind, "Barbell")

		-- PenSlots = 10 at floor 6: Kettlebell prop hidden, station selectable as Squat fallback
		local vis10f6, prop10f6 = PenWorkoutRules.isEquipmentVisibleForStation(10, 10, 6)
		assert.equal(vis10f6, false)
		assert.equal(prop10f6, "None")
		local occ9 = {
			[1] = true,
			[2] = true,
			[3] = true,
			[4] = true,
			[5] = true,
			[6] = true,
			[7] = true,
			[8] = true,
			[9] = true,
		}
		local plan10f6 = PenWorkoutRules.pickStation(10, occ9, 0.5, 0.5, 0.5, 6)
		assert.truthy(plan10f6 ~= nil)
		assert.equal((plan10f6 :: any).point, 10)
		assert.equal((plan10f6 :: any).kind, "Kettlebell")
		assert.equal((plan10f6 :: any).situation, "PenSquat")

		-- PenSlots = 10 at floor 7: Kettlebell prop visible and runs PenKettlebellSwing
		local vis10f7, prop10f7 = PenWorkoutRules.isEquipmentVisibleForStation(10, 10, 7)
		assert.equal(vis10f7, true)
		assert.equal(prop10f7, "Kettlebell")
		local plan10f7 = PenWorkoutRules.pickStation(10, occ9, 0.5, 0.5, 0.5, 7)
		assert.truthy(plan10f7 ~= nil)
		assert.equal((plan10f7 :: any).point, 10)
		assert.equal((plan10f7 :: any).situation, "PenKettlebellSwing")

		-- Station 16 is the second Kettlebell spot: hidden until PenSlots >= 16, Squat fallback before B7F
		assert.equal(PenWorkoutRules.stationKind(16), "Kettlebell")
		local vis16locked, prop16locked = PenWorkoutRules.isEquipmentVisibleForStation(16, 15, 15)
		assert.equal(vis16locked, false)
		assert.equal(prop16locked, "None")
		local vis16f6, prop16f6 = PenWorkoutRules.isEquipmentVisibleForStation(16, 16, 6)
		assert.equal(vis16f6, false)
		assert.equal(prop16f6, "None")
		local vis16f7, prop16f7 = PenWorkoutRules.isEquipmentVisibleForStation(16, 16, 7)
		assert.equal(vis16f7, true)
		assert.equal(prop16f7, "Kettlebell")
		assert.equal(PenWorkoutRules.isStationSelectable(16, 16, 6), true)
		assert.equal(PenWorkoutRules.isStationSelectable(16, 16, 7), true)

		-- Station 19 (rear-bottom Barbell) unlocks at Pen Level 10; Station 20 (Pull-Up Bar) unlocks at Pen Level 15.
		local v19Lv9, p19Lv9 = PenWorkoutRules.isEquipmentVisibleForStation(19, 12, 15, 9)
		assert.equal(v19Lv9, false)
		assert.equal(p19Lv9, "None")
		assert.equal(PenWorkoutRules.isStationSelectable(19, 12, 15, 9), false)

		local v19Lv10, p19Lv10 = PenWorkoutRules.isEquipmentVisibleForStation(19, 13, 0, 10)
		assert.equal(v19Lv10, true)
		assert.equal(p19Lv10, "Barbell")
		assert.equal(PenWorkoutRules.isStationSelectable(19, 13, 0, 10), true)

		local v20Lv14, p20Lv14 = PenWorkoutRules.isEquipmentVisibleForStation(20, 17, 15, 14)
		assert.equal(v20Lv14, false)
		assert.equal(p20Lv14, "None")
		assert.equal(PenWorkoutRules.isStationSelectable(20, 17, 15, 14), false)

		local v20Lv15, p20Lv15 = PenWorkoutRules.isEquipmentVisibleForStation(20, 18, 0, 15)
		assert.equal(v20Lv15, true)
		assert.equal(p20Lv15, "PullUpBar")
		assert.equal(PenWorkoutRules.isStationSelectable(20, 18, 0, 15), true)

		local puClip20, puProp20 = PenWorkoutRules.pickClipForStation("PullUp", 0, 0.5)
		assert.equal(puClip20, "Boss_Gym_Exercise_PullUp")
		assert.equal(puProp20, "PullUpBar")

		local occ1to19: { [number]: boolean } = {}
		for id = 1, 19 do
			occ1to19[id] = true
		end
		local plan20 = PenWorkoutRules.pickStation(18, occ1to19, 0.5, 0.5, 0.5, 0, 15)
		assert.truthy(plan20 ~= nil)
		assert.equal((plan20 :: any).point, 20)
		assert.equal((plan20 :: any).kind, "PullUp")
		assert.equal((plan20 :: any).situation, "PenPullUp")
	end)

	t.test("resolveBossIntroExercise maps tutorial, odd floors, and even floors to the new order", function()
		local tut = BossCutsceneRules.resolveBossIntroExercise(0)
		assert.equal(tut.exerciseId, "DumbbellCurl")
		assert.equal(tut.framingMode, "UpperBody")
		assert.equal(tut.propType, "DualDumbbell")

		local expected = {
			[1] = { id = "OverheadSquat", prop = "Barbell", mode = "FullBody" },
			[2] = { id = "OverheadSquat", prop = "Barbell", mode = "FullBody" },
			[3] = { id = "AirSquat", prop = "None", mode = "FullBody" },
			[4] = { id = "AirSquat", prop = "None", mode = "FullBody" },
			[5] = { id = "BicepCurl", prop = "DualDumbbell", mode = "UpperBody" },
			[6] = { id = "BicepCurl", prop = "DualDumbbell", mode = "UpperBody" },
			[7] = { id = "KettlebellSwing", prop = "Kettlebell", mode = "FullBody" },
			[8] = { id = "KettlebellSwing", prop = "Kettlebell", mode = "FullBody" },
			[9] = { id = "AirSquatBentArms", prop = "None", mode = "FullBody" },
			[10] = { id = "AirSquatBentArms", prop = "None", mode = "FullBody" },
			[11] = { id = "PushUp", prop = "None", mode = "FullBody" },
			[12] = { id = "PushUp", prop = "None", mode = "FullBody" },
			[13] = { id = "BackSquat", prop = "Barbell", mode = "FullBody" },
			[14] = { id = "BackSquat", prop = "Barbell", mode = "FullBody" },
			[15] = { id = "Burpee", prop = "None", mode = "FullBody" },
		}
		for floor = 1, 15 do
			local spec = BossCutsceneRules.resolveBossIntroExercise(floor)
			assert.equal(spec.exerciseId, expected[floor].id, "floor " .. floor)
			assert.equal(spec.propType, expected[floor].prop, "floor " .. floor)
			assert.equal(spec.framingMode, expected[floor].mode, "floor " .. floor)
		end

		local over = BossCutsceneRules.resolveBossIntroExercise(99)
		assert.equal(over.exerciseId, "Burpee")
		assert.equal(over.propType, "None")
		assert.equal(over.framingMode, "FullBody")
	end)

	t.test("computeFraming pulls back and lowers look target for FullBody exercises", function()
		local upper = BossCutsceneRules.computeFraming(16, "UpperBody")
		local full = BossCutsceneRules.computeFraming(16, "FullBody")
		assert.truthy(full.baseDistance > upper.baseDistance)
		assert.truthy(full.holdDistance > upper.holdDistance)
		assert.truthy(full.lookOffsetY < upper.lookOffsetY)
	end)
end
