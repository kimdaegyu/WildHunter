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
	rolledGradeId: number?,
}

export type StoredCage = {
	uid: string,
	eggId: number,
	acquiredAt: number,
	locked: boolean?,
	rolledGradeId: number?,
}

export type EntryBlockReason = "CarryingCage" | "CageInventoryFull"

export type CarryAnchorKind = "UpperTorso" | "Torso" | "HumanoidRootPart"

export type PenGuideTarget = {
	active: boolean,
	targetX: number,
	targetZ: number,
	distance: number,
}

export type GuideBeamBasis = {
	axisX: number,
	axisY: number,
	axisZ: number,
	secondaryAxisX: number,
	secondaryAxisY: number,
	secondaryAxisZ: number,
	widthX: number,
	widthY: number,
	widthZ: number,
}

local function isPositiveInt(value: any): boolean
	return type(value) == "number" and value == value and value >= 1 and value % 1 == 0 and value < math.huge
end

local function isRolledGradeId(value: any): boolean
	return type(value) == "number"
		and value == value
		and value % 1 == 0
		and value >= 1
		and value <= 5
		and value < math.huge
end

-- Rolled grade wins. An invalid roll falls through to the sheet grade, then Common.
function CageCarryRules.resolveCageVisualGrade(rolledGradeId: number?, fallbackGradeId: number?): number
	if isRolledGradeId(rolledGradeId) then
		return rolledGradeId :: number
	end
	if
		type(fallbackGradeId) ~= "number"
		or fallbackGradeId ~= fallbackGradeId
		or fallbackGradeId <= -math.huge
		or fallbackGradeId >= math.huge
	then
		return 1
	end
	return math.clamp(math.floor(fallbackGradeId), 1, 5)
end

local function isTimestamp(value: any): boolean
	return type(value) == "number" and value == value and value >= 0 and value < math.huge
end

local function isFiniteSlotLimit(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function inactivePenGuide(targetX: number, targetZ: number): PenGuideTarget
	return {
		active = false,
		targetX = targetX,
		targetZ = targetZ,
		distance = 0,
	}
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
	if isRolledGradeId(cage.rolledGradeId) then
		stored.rolledGradeId = cage.rolledGradeId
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

-- Show the carried-cage Sell button only when BOTH the 1F Pen egg/cage queue AND the cage bag
-- are full so the player cannot place or store the carried cage anywhere.
function CageCarryRules.shouldShowCarrySellButton(
	carryingCage: CarriedCage?,
	inDungeon: boolean,
	penEggCount: number,
	maxEggQueue: number,
	cageInventory: { StoredCage }?,
	cageMaxSlots: number
): boolean
	if not CageCarryRules.shouldShowCarryActionBar(carryingCage, inDungeon) then
		return false
	end
	local penCount = if isFiniteNumber(penEggCount) and penEggCount > 0 then math.floor(penEggCount) else 0
	local penFull = if isFiniteSlotLimit(maxEggQueue) then penCount >= maxEggQueue else true
	if not penFull then
		return false
	end
	local inv: { StoredCage } = if type(cageInventory) == "table" then cageInventory else {}
	return CageCarryRules.isCageInventoryFull(inv, cageMaxSlots)
end

-- Returns true if (x, z) lies inside [minX - margin, maxX + margin] x [minZ - margin, maxZ + margin]
-- (normalizing min/max order automatically). Non-finite inputs return false. Default margin = 0.
function CageCarryRules.isPointInsidePenBounds(
	x: number,
	z: number,
	minX: number,
	minZ: number,
	maxX: number,
	maxZ: number,
	margin: number?
): boolean
	if
		not isFiniteNumber(x)
		or not isFiniteNumber(z)
		or not isFiniteNumber(minX)
		or not isFiniteNumber(minZ)
		or not isFiniteNumber(maxX)
		or not isFiniteNumber(maxZ)
	then
		return false
	end
	local pad = 0
	if margin ~= nil then
		if isFiniteNumber(margin) then
			pad = math.max(0, margin)
		end
	end
	local loX = math.min(minX, maxX)
	local hiX = math.max(minX, maxX)
	local loZ = math.min(minZ, maxZ)
	local hiZ = math.max(minZ, maxZ)
	return x >= loX - pad and x <= hiX + pad and z >= loZ - pad and z <= hiZ + pad
end

-- When carrying a cage in the lobby and outside own Pen bounds, returns active = true and the
-- target point (clamped closest point inside Pen or Pen center if already on edge) + planar distance.
-- Returns active = false when not carrying, in dungeon, non-finite inputs, or already inside Pen.
function CageCarryRules.computePenGuideTarget(
	carryingCage: CarriedCage?,
	inDungeon: boolean,
	playerX: number,
	playerZ: number,
	minX: number,
	minZ: number,
	maxX: number,
	maxZ: number
): PenGuideTarget
	local boundsFinite = isFiniteNumber(minX) and isFiniteNumber(minZ) and isFiniteNumber(maxX) and isFiniteNumber(maxZ)
	local cx = 0
	local cz = 0
	if boundsFinite then
		cx = (math.min(minX, maxX) + math.max(minX, maxX)) * 0.5
		cz = (math.min(minZ, maxZ) + math.max(minZ, maxZ)) * 0.5
	end
	if carryingCage == nil or inDungeon == true then
		return inactivePenGuide(cx, cz)
	end
	if not boundsFinite or not isFiniteNumber(playerX) or not isFiniteNumber(playerZ) then
		return inactivePenGuide(cx, cz)
	end
	if CageCarryRules.isPointInsidePenBounds(playerX, playerZ, minX, minZ, maxX, maxZ) then
		return inactivePenGuide(cx, cz)
	end

	local loX = math.min(minX, maxX)
	local hiX = math.max(minX, maxX)
	local loZ = math.min(minZ, maxZ)
	local hiZ = math.max(minZ, maxZ)
	local closestX = math.clamp(playerX, loX, hiX)
	local closestZ = math.clamp(playerZ, loZ, hiZ)
	local inwardX = cx - closestX
	local inwardZ = cz - closestZ
	local inwardDist = math.sqrt(inwardX * inwardX + inwardZ * inwardZ)
	local targetX = cx
	local targetZ = cz
	if inwardDist > 1e-6 then
		local pull = math.min(2, inwardDist)
		targetX = closestX + (inwardX / inwardDist) * pull
		targetZ = closestZ + (inwardZ / inwardDist) * pull
	end
	local dx = targetX - playerX
	local dz = targetZ - playerZ
	return {
		active = true,
		targetX = targetX,
		targetZ = targetZ,
		distance = math.sqrt(dx * dx + dz * dz),
	}
end

-- Backward-compatible optional 3rd parameter `insideOwnPen: boolean?`.
-- Existing 2-arg callers (insideOwnPen == nil) behave unchanged.
-- When insideOwnPen == false, returns (false, "MustBeInsidePen").
function CageCarryRules.canResolveCarriedCageAction(
	carryingCage: CarriedCage?,
	inDungeon: boolean,
	insideOwnPen: boolean?
): (boolean, string?)
	if carryingCage == nil then
		return false, "NoCarriedCage"
	end
	if inDungeon == true then
		return false, "MustBeInLobby"
	end
	if insideOwnPen == false then
		return false, "MustBeInsidePen"
	end
	return true, nil
end

-- Pure helper for HUD carry action bar button enablement.
function CageCarryRules.canActivateCarryActionMenu(
	carryingCage: CarriedCage?,
	inDungeon: boolean,
	insideOwnPen: boolean
): boolean
	return carryingCage ~= nil and inDungeon ~= true and insideOwnPen == true
end

function CageCarryRules.startCarry(
	currentCarried: CarriedCage?,
	uid: string,
	eggId: number,
	acquiredAt: number,
	sourceFloor: number,
	rolledGradeId: number?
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
	if rolledGradeId ~= nil and not isRolledGradeId(rolledGradeId) then
		return false, nil, "InvalidGradeId"
	end
	local carried: CarriedCage = {
		uid = uid,
		eggId = eggId,
		acquiredAt = acquiredAt,
		sourceFloor = sourceFloor,
	}
	if isRolledGradeId(rolledGradeId) then
		carried.rolledGradeId = rolledGradeId
	end
	return true, carried, nil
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
	local stored: StoredCage = {
		uid = carryingCage.uid,
		eggId = carryingCage.eggId,
		acquiredAt = carryingCage.acquiredAt,
	}
	if isRolledGradeId(carryingCage.rolledGradeId) then
		stored.rolledGradeId = carryingCage.rolledGradeId
	end
	table.insert(snapshot, stored)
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

-- Computes an orthonormal attachment basis for a horizontal ground Beam (FaceCamera = false).
-- In Roblox Beams (FaceCamera = false), the ribbon's Width expands along Attachment.WorldSecondaryAxis (+Y),
-- while the ribbon normal is WorldAxis (+X) x WorldSecondaryAxis (+Y).
--   WorldAxis (+X)          = horizontal travel direction (ax, 0, az)
--   WorldSecondaryAxis (+Y) = horizontal perpendicular (az, 0, -ax), so Width lies flat on the ground (Y == 0)
--   Normal (+Z = X x Y)     = world up (0, 1, 0), so the beam face points skyward
function CageCarryRules.computeGuideBeamBasis(directionX: number, directionZ: number): GuideBeamBasis
	local dx = if isFiniteNumber(directionX) then directionX else 0
	local dz = if isFiniteNumber(directionZ) then directionZ else 0
	local len = math.sqrt(dx * dx + dz * dz)
	local ax = 0
	local az = -1
	if len > 1e-4 then
		ax = dx / len
		az = dz / len
	end
	-- Right-handed cross product: (ax, 0, az) x (az, 0, -ax) = (0, ax^2 + az^2, 0) = (0, 1, 0)
	return {
		axisX = ax,
		axisY = 0,
		axisZ = az,
		secondaryAxisX = az,
		secondaryAxisY = 0,
		secondaryAxisZ = -ax,
		widthX = az,
		widthY = 0,
		widthZ = -ax,
	}
end

return CageCarryRules
