--!strict

local EquipmentSlotUnlockRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentSlotUnlockRules")

return function(t: any)
	local assert = t.assert
	local floors = EquipmentSlotUnlockRules.defaultFloorConfigs()

	t.test("keeps Weapon and Charm open and unlocks B1 Head at highestClearedFloor 0", function()
		assert.equal(EquipmentSlotUnlockRules.getMaxAccessibleFloor(0), 1)
		assert.equal(EquipmentSlotUnlockRules.getMaxAccessibleFloor(0, 15), 1)
		local unlocked = EquipmentSlotUnlockRules.getUnlockedSlots(0, floors)
		assert.equal(unlocked.Weapon, true)
		assert.equal(unlocked.Charm, true)
		assert.equal(unlocked.Head, true)
		assert.equal(unlocked.Torso, nil)
		assert.truthy(EquipmentSlotUnlockRules.isSlotUnlocked("Weapon", 0, floors))
		assert.truthy(EquipmentSlotUnlockRules.isSlotUnlocked("Charm", 0, floors))
		assert.truthy(EquipmentSlotUnlockRules.isSlotUnlocked("Head", 0, floors))
		assert.falsy(EquipmentSlotUnlockRules.isSlotUnlocked("Torso", 0, floors))
	end)

	t.test("unlocks B2 through B12 slots as each previous floor is cleared", function()
		local expected = {
			[1] = "Torso",
			[2] = "Shoulder",
			[3] = "Hands",
			[4] = "Belt",
			[5] = "Bracers",
			[6] = "Legs",
			[7] = "Feet",
			[8] = "Necklace",
			[9] = "Earring",
			[10] = "RingL",
			[11] = "RingR",
		}
		for cleared = 0, 11 do
			assert.equal(EquipmentSlotUnlockRules.getMaxAccessibleFloor(cleared), cleared + 1)
			local unlocked = EquipmentSlotUnlockRules.getUnlockedSlots(cleared, floors)
			assert.equal(unlocked.Weapon, true)
			assert.equal(unlocked.Charm, true)
			assert.equal(unlocked.Head, true)
			if cleared >= 1 then
				assert.equal(unlocked.Torso, true)
			end
			if cleared >= 11 then
				assert.equal(unlocked.RingR, true)
			end
		end
		for cleared, slot in expected do
			assert.equal(EquipmentSlotUnlockRules.getNewlyUnlockedSlotOnClear(cleared, floors), slot)
			assert.falsy(EquipmentSlotUnlockRules.isSlotUnlocked(slot, cleared - 1, floors))
			assert.truthy(EquipmentSlotUnlockRules.isSlotUnlocked(slot, cleared, floors))
		end
	end)

	t.test("clearing B12 through B15 unlocks no new slot and B15 stays accessible", function()
		assert.equal(EquipmentSlotUnlockRules.getNewlyUnlockedSlotOnClear(12, floors), nil)
		assert.equal(EquipmentSlotUnlockRules.getNewlyUnlockedSlotOnClear(15, floors), nil)
		assert.equal(EquipmentSlotUnlockRules.getMaxAccessibleFloor(14), 15)
		assert.equal(EquipmentSlotUnlockRules.getMaxAccessibleFloor(15), 15)
		local unlocked = EquipmentSlotUnlockRules.getUnlockedSlots(14, floors)
		assert.equal(unlocked.RingR, true)
		assert.equal(unlocked.Weapon, true)
		assert.equal(unlocked.Charm, true)
	end)
end
