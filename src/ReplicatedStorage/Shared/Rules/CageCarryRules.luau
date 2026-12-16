--!strict
-- Capture Cage carry, storage, and Dungeon/PVP entry locks.
-- Every transition returns new tables and does not mutate the caller's tables.
-- Placing a locked stored cage into a Pen is allowed; lock only blocks dismantle/delete.

local CageCarryRules = {}

export type CarriedCage = {
	uid: string,
	eggId: number,
	acquiredAt: number,
	sourceFloor: number,
}

export type StoredCage = {
	uid: string,
	eggId: number,
	acquiredAt: number,
	locked: boolean?,
}

export type EntryBlockReason = "CarryingCage" | "CageInventoryFull"

export type CarryAnchorKind = "UpperTorso" | "Torso" | "HumanoidRootPart"

local function isPositiveInt(value: any): boolean
	return type(value) == "number" and value == value and value >= 1 and value % 1 == 0 and value < math.huge
end

local function isTimestamp(value: any): boolean
	return type(value) == "number" and value == value and value >= 0 and value < math.huge
end

local function isFiniteSlotLimit(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function copyStored(cage: any): StoredCage
	local stored: StoredCage = {
		uid = cage.uid,
		eggId = cage.eggId,
		acquiredAt = cage.acquiredAt,
	}
	if type(cage.locked) == "boolean" then
		stored.locked = cage.locked
	end
	return stored
end

local function copyInventory(cageInventory: { StoredCage }): { StoredCage }
	local copy: { StoredCage } = {}
	if type(cageInventory) ~= "table" then
		return copy
	end
	for _, cage in cageInventory do
		if type(cage) == "table" then
			table.insert(copy, copyStored(cage))
		end
	end
	return copy
end

local function hasUid(cageInventory: { StoredCage }, uid: string): boolean
	if type(cageInventory) ~= "table" then
		return false
	end
	for _, cage in cageInventory do
		if type(cage) == "table" and cage.uid == uid then
			return true
		end
	end
	return false
end

function CageCarryRules.isCageInventoryFull(cageInventory: { StoredCage }, maxSlots: number): boolean
	local count = if type(cageInventory) == "table" then #cageInventory else 0
	if not isFiniteSlotLimit(maxSlots) then
		return true
	end
	return count >= maxSlots
end

function CageCarryRules.getEntryBlockReason(
	carryingCage: CarriedCage?,
	cageInventory: { StoredCage },
	maxSlots: number
): EntryBlockReason?
	if carryingCage ~= nil then
		return "CarryingCage"
	end
	if CageCarryRules.isCageInventoryFull(cageInventory, maxSlots) then
		return "CageInventoryFull"
	end
	return nil
end

local function entryPermission(
	carryingCage: CarriedCage?,
	cageInventory: { StoredCage },
	maxSlots: number
): (boolean, EntryBlockReason?)
	local reason = CageCarryRules.getEntryBlockReason(carryingCage, cageInventory, maxSlots)
	if reason ~= nil then
		return false, reason
	end
	return true, nil
end

function CageCarryRules.canEnterDungeon(
	carryingCage: CarriedCage?,
	cageInventory: { StoredCage },
	maxSlots: number
): (boolean, EntryBlockReason?)
	return entryPermission(carryingCage, cageInventory, maxSlots)
end

function CageCarryRules.canEnablePvp(
	carryingCage: CarriedCage?,
	cageInventory: { StoredCage },
	maxSlots: number
): (boolean, EntryBlockReason?)
	return entryPermission(carryingCage, cageInventory, maxSlots)
end

function CageCarryRules.shouldShowCarryActionBar(carryingCage: CarriedCage?, inDungeon: boolean): boolean
	return carryingCage ~= nil and inDungeon ~= true
end

function CageCarryRules.canResolveCarriedCageAction(carryingCage: CarriedCage?, inDungeon: boolean): (boolean, string?)
	if carryingCage == nil then
		return false, "NoCarriedCage"
	end
	if inDungeon == true then
		return false, "MustBeInLobby"
	end
	return true, nil
end

function CageCarryRules.startCarry(
	currentCarried: CarriedCage?,
	uid: string,
	eggId: number,
	acquiredAt: number,
	sourceFloor: number
): (boolean, CarriedCage?, string?)
	if currentCarried ~= nil then
		return false, nil, "AlreadyCarryingCage"
	end
	if type(uid) ~= "string" or uid == "" then
		return false, nil, "InvalidUid"
	end
	if not isPositiveInt(eggId) then
		return false, nil, "InvalidEggId"
	end
	if not isPositiveInt(sourceFloor) or sourceFloor > 15 then
		return false, nil, "InvalidSourceFloor"
	end
	if not isTimestamp(acquiredAt) then
		return false, nil, "InvalidAcquiredAt"
	end
	return true, {
		uid = uid,
		eggId = eggId,
		acquiredAt = acquiredAt,
		sourceFloor = sourceFloor,
	}, nil
end

function CageCarryRules.storeCarriedCage(
	carryingCage: CarriedCage?,
	cageInventory: { StoredCage },
	maxSlots: number
): (boolean, { StoredCage }, string?)
	local snapshot = copyInventory(cageInventory)
	if carryingCage == nil then
		return false, snapshot, "NoCarriedCage"
	end
	if CageCarryRules.isCageInventoryFull(cageInventory, maxSlots) then
		return false, snapshot, "CageInventoryFull"
	end
	if type(carryingCage) ~= "table" or type(carryingCage.uid) ~= "string" or carryingCage.uid == "" then
		return false, snapshot, "InvalidUid"
	end
	if hasUid(cageInventory, carryingCage.uid) then
		return false, snapshot, "DuplicateUid"
	end
	if not isPositiveInt(carryingCage.eggId) then
		return false, snapshot, "InvalidEggId"
	end
	if not isTimestamp(carryingCage.acquiredAt) then
		return false, snapshot, "InvalidAcquiredAt"
	end
	table.insert(snapshot, {
		uid = carryingCage.uid,
		eggId = carryingCage.eggId,
		acquiredAt = carryingCage.acquiredAt,
	})
	return true, snapshot, nil
end

function CageCarryRules.takeStoredCage(
	cageInventory: { StoredCage },
	uid: string
): (boolean, StoredCage?, { StoredCage }, string?)
	local snapshot = copyInventory(cageInventory)
	if type(uid) ~= "string" or uid == "" then
		return false, nil, snapshot, "InvalidUid"
	end
	local foundIndex: number? = nil
	for index, cage in snapshot do
		if cage.uid == uid then
			foundIndex = index
			break
		end
	end
	if foundIndex == nil then
		return false, nil, snapshot, "CageNotFound"
	end
	local taken = table.remove(snapshot, foundIndex)
	return true, taken, snapshot, nil
end

-- Computes the Y offset from the carry anchor part so the cage's bottom CarryGrip rests
-- directly on top of the character's raised palms (just above the top of the Head).
function CageCarryRules.computeCarryHeightOffset(anchorKind: CarryAnchorKind, headTopLocalY: number?): number
	local hasHeadTop = type(headTopLocalY) == "number"
		and headTopLocalY == headTopLocalY
		and headTopLocalY > 0
		and headTopLocalY < math.huge
	if anchorKind == "HumanoidRootPart" then
		if hasHeadTop then
			return math.clamp((headTopLocalY :: number) + 0.12, 2.55, 3.35)
		end
		return 3.05
	end
	if hasHeadTop then
		return math.clamp((headTopLocalY :: number) + 0.12, 1.75, 2.35)
	end
	return 2.05
end

return CageCarryRules
