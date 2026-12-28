--!strict
-- Floor-clear equipment slot unlocks. Weapon and Charm stay open from the start.
-- Accessible floors are 1 .. min(totalFloors, highestClearedFloor + 1).

local EquipmentSlotUnlockRules = {}

export type UnlockableSlot =
	"Weapon"
	| "Charm"
	| "Head"
	| "Torso"
	| "Shoulder"
	| "Hands"
	| "Belt"
	| "Bracers"
	| "Legs"
	| "Feet"
	| "Necklace"
	| "Earring"
	| "RingL"
	| "RingR"

export type FloorUnlockConfig = {
	unlockEquipSlot: string?,
}

local DEFAULT_TOTAL_FLOORS = 15

local DEFAULT_FLOOR_SLOTS: { [number]: string } = {
	[1] = "Head",
	[2] = "Torso",
	[3] = "Shoulder",
	[4] = "Hands",
	[5] = "Belt",
	[6] = "Bracers",
	[7] = "Legs",
	[8] = "Feet",
	[9] = "Necklace",
	[10] = "Earring",
	[11] = "RingL",
	[12] = "RingR",
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function wholeNonNegative(value: any): number
	if not isFiniteNumber(value) then
		return 0
	end
	return math.max(0, math.floor(value))
end

function EquipmentSlotUnlockRules.defaultFloorConfigs(): { [number]: FloorUnlockConfig }
	local configs: { [number]: FloorUnlockConfig } = {}
	for floor = 1, DEFAULT_TOTAL_FLOORS do
		configs[floor] = {
			unlockEquipSlot = DEFAULT_FLOOR_SLOTS[floor] or "",
		}
	end
	return configs
end

function EquipmentSlotUnlockRules.getMaxAccessibleFloor(highestClearedFloor: number, totalFloors: number?): number
	local total = DEFAULT_TOTAL_FLOORS
	if isFiniteNumber(totalFloors) then
		total = math.max(0, math.floor(totalFloors :: number))
	end
	local cleared = wholeNonNegative(highestClearedFloor)
	return math.min(total, cleared + 1)
end

local function slotFromFloor(floorConfigs: { [number]: FloorUnlockConfig }, floor: number): string?
	local cfg = floorConfigs[floor]
	if type(cfg) ~= "table" then
		return nil
	end
	local slot = cfg.unlockEquipSlot
	if type(slot) ~= "string" then
		return nil
	end
	local trimmed = string.match(slot, "^%s*(.-)%s*$")
	if trimmed == nil or trimmed == "" then
		return nil
	end
	return trimmed
end

function EquipmentSlotUnlockRules.getUnlockedSlots(
	highestClearedFloor: number,
	floorConfigs: { [number]: FloorUnlockConfig }
): { [string]: boolean }
	local unlocked: { [string]: boolean } = {
		Weapon = true,
		Charm = true,
	}
	local maxFloor = EquipmentSlotUnlockRules.getMaxAccessibleFloor(highestClearedFloor, nil)
	if type(floorConfigs) == "table" then
		local highestConfigured = 0
		for floor in floorConfigs do
			if type(floor) == "number" and floor > highestConfigured then
				highestConfigured = floor
			end
		end
		if highestConfigured > 0 then
			maxFloor = EquipmentSlotUnlockRules.getMaxAccessibleFloor(highestClearedFloor, highestConfigured)
		end
	end
	for floor = 1, maxFloor do
		local slot = slotFromFloor(floorConfigs, floor)
		if slot ~= nil then
			unlocked[slot] = true
		end
	end
	return unlocked
end

function EquipmentSlotUnlockRules.isSlotUnlocked(
	slot: string,
	highestClearedFloor: number,
	floorConfigs: { [number]: FloorUnlockConfig }
): boolean
	if slot == "Weapon" or slot == "Charm" then
		return true
	end
	if type(slot) ~= "string" or slot == "" then
		return false
	end
	local unlocked = EquipmentSlotUnlockRules.getUnlockedSlots(highestClearedFloor, floorConfigs)
	return unlocked[slot] == true
end

function EquipmentSlotUnlockRules.getNewlyUnlockedSlotOnClear(
	clearedFloor: number,
	floorConfigs: { [number]: FloorUnlockConfig }
): string?
	if not isFiniteNumber(clearedFloor) then
		return nil
	end
	local floor = math.floor(clearedFloor)
	if floor < 1 then
		return nil
	end
	-- Clearing Bn grants access to B(n+1), which is what unlocks that floor's slot.
	return slotFromFloor(floorConfigs, floor + 1)
end

return EquipmentSlotUnlockRules
