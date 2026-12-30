--!strict
-- 12-player circular lobby: plot transforms, slot assignment, and opt-in PVP.
-- Pure data only. Adapters convert Vec3 into CFrame.

local LobbyLayoutRules = {}

LobbyLayoutRules.DEFAULT_DUMMY_SIGN_HEIGHT_Y = 12.5
LobbyLayoutRules.DEFAULT_DUMMY_FRONT_YAW_DEG = 0
LobbyLayoutRules.DEFAULT_OWNER_AVATAR_HEIGHT_Y = 37.125

export type Vec3 = { x: number, y: number, z: number }
export type Vec2 = { x: number, z: number }

export type LobbyLayoutConfig = {
	maxPlayers: number,
	plotCenterDist: number,
	plotSideLength: number,
	plotDepth: number?,
	dummyOffset: number,
	dummyLateralOffset: number?,
	eggSlotCount: number?,
	groundY: number?,
}

export type PlotTransform = {
	slotIndex: number,
	angleRad: number,
	plotCenter: Vec3,
	facingToOrigin: Vec2,
	dummyPos: Vec3,
	dummyFacing: Vec2,
	eggLocalOffsets: { Vec2 },
	penInnerHalfSize: number,
	penInnerHalfWidth: number,
	penInnerHalfDepth: number,
}

export type SpawnTransform = {
	position: Vec3,
	lookTarget: Vec3,
}

export type LobbySlotState = {
	maxPlayers: number,
	ownerBySlot: { [number]: number },
	slotByUser: { [number]: number },
	pvpEnabledByUser: { [number]: boolean },
}

local function finite(value: number, fallback: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

local function isFiniteNumber(value: number?): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function wholeCount(value: number): number
	local count = finite(value, 0)
	if count < 1 then
		return 0
	end
	return math.floor(count)
end

-- Local +X is viewer-left from the plaza. Local -Z is the gate (toward the origin).
-- Cage pads pack tightly along the inner -X wall from the entrance (-Z).
local function eggLocalOffsets(width: number, depth: number, count: number): { Vec2 }
	local slots = wholeCount(count)
	if slots < 1 then
		return {}
	end
	local x = -(width / 2 - 4.5)
	if slots == 1 then
		return {
			{ x = x, z = 0 },
		}
	end
	local marginZ = 6
	local startZ = -(depth / 2) + marginZ
	local maxSpan = math.max(0, depth - marginZ * 2)
	local desiredPitch = 5.2
	local step = math.min(desiredPitch, maxSpan / (slots - 1))
	local offsets: { Vec2 } = {}
	for index = 0, slots - 1 do
		table.insert(offsets, {
			x = x,
			z = startZ + step * index,
		})
	end
	return offsets
end

local function cloneState(state: LobbySlotState): LobbySlotState
	local ownerBySlot: { [number]: number } = {}
	local slotByUser: { [number]: number } = {}
	local pvpEnabledByUser: { [number]: boolean } = {}
	for slotIndex, userId in state.ownerBySlot do
		ownerBySlot[slotIndex] = userId
	end
	for userId, slotIndex in state.slotByUser do
		slotByUser[userId] = slotIndex
	end
	for userId, enabled in state.pvpEnabledByUser do
		pvpEnabledByUser[userId] = enabled
	end
	return {
		maxPlayers = state.maxPlayers,
		ownerBySlot = ownerBySlot,
		slotByUser = slotByUser,
		pvpEnabledByUser = pvpEnabledByUser,
	}
end

function LobbyLayoutRules.computeAllPlots(config: LobbyLayoutConfig): { PlotTransform }
	local count = wholeCount(config.maxPlayers)
	local radius = finite(config.plotCenterDist, 0)
	local dummyOffset = finite(config.dummyOffset, 0)
	local side = finite(config.plotSideLength, 0)
	local depth = if config.plotDepth ~= nil then finite(config.plotDepth, side) else side
	local lateral = if config.dummyLateralOffset ~= nil then finite(config.dummyLateralOffset, 0) else 0
	local slotCount = if config.eggSlotCount ~= nil then config.eggSlotCount else 8
	local groundY = if config.groundY ~= nil then finite(config.groundY, 0) else 0
	local innerHalfWidth = math.max(1, side / 2 - 3)
	local innerHalfDepth = math.max(1, depth / 2 - 3)
	local nests = eggLocalOffsets(side, depth, slotCount)
	local plots: { PlotTransform } = {}
	local turn = if count > 0 then (2 * math.pi / count) else 0

	for slotIndex = 1, count do
		local angleRad = (slotIndex - 1) * turn
		local cosine = math.cos(angleRad)
		local sine = math.sin(angleRad)
		local facingX = -cosine
		local facingZ = -sine
		local rightX = -facingZ
		local rightZ = facingX
		local offsets: { Vec2 } = {}
		for _, offset in nests do
			table.insert(offsets, {
				x = offset.x,
				z = offset.z,
			})
		end
		table.insert(plots, {
			slotIndex = slotIndex,
			angleRad = angleRad,
			plotCenter = {
				x = cosine * radius,
				y = groundY,
				z = sine * radius,
			},
			facingToOrigin = {
				x = facingX,
				z = facingZ,
			},
			dummyPos = {
				x = cosine * radius + facingX * dummyOffset + rightX * lateral,
				y = groundY,
				z = sine * radius + facingZ * dummyOffset + rightZ * lateral,
			},
			dummyFacing = {
				x = facingX,
				z = facingZ,
			},
			eggLocalOffsets = offsets,
			penInnerHalfSize = innerHalfWidth,
			penInnerHalfWidth = innerHalfWidth,
			penInnerHalfDepth = innerHalfDepth,
		})
	end

	return plots
end

function LobbyLayoutRules.checkPlotsNonOverlapping(plots: { PlotTransform }, width: number, depth: number?): boolean
	local side = finite(width, -1)
	if side < 0 then
		return false
	end
	local span: number? = nil
	if depth ~= nil then
		span = finite(depth, -1)
		if span < 0 then
			return false
		end
	end
	local minDistSq = side * side
	for index = 1, #plots do
		local originPlot = plots[index]
		local originX = originPlot.plotCenter.x
		local originZ = originPlot.plotCenter.z
		if span ~= nil then
			originX += originPlot.facingToOrigin.x * (span / 2)
			originZ += originPlot.facingToOrigin.z * (span / 2)
		end
		for other = index + 1, #plots do
			local targetPlot = plots[other]
			local targetX = targetPlot.plotCenter.x
			local targetZ = targetPlot.plotCenter.z
			if span ~= nil then
				targetX += targetPlot.facingToOrigin.x * (span / 2)
				targetZ += targetPlot.facingToOrigin.z * (span / 2)
			end
			local dx = originX - targetX
			local dz = originZ - targetZ
			if dx * dx + dz * dz <= minDistSq then
				return false
			end
		end
	end
	return true
end

function LobbyLayoutRules.computeLobbySpawn(plot: PlotTransform, depth: number, exitOffsetStuds: number): SpawnTransform
	local span = finite(depth, 0)
	local offset = finite(exitOffsetStuds, 0)
	local facingX = finite(plot.facingToOrigin.x, 0)
	local facingZ = finite(plot.facingToOrigin.z, 0)
	local rightX = -facingZ
	local rightZ = facingX
	local dummyY = finite(plot.dummyPos.y, 0)
	local centerY = finite(plot.plotCenter.y, dummyY)
	return {
		position = {
			x = finite(plot.dummyPos.x, 0) + rightX * offset,
			y = dummyY,
			z = finite(plot.dummyPos.z, 0) + rightZ * offset,
		},
		lookTarget = {
			x = finite(plot.plotCenter.x, 0) + facingX * (span / 2),
			y = centerY,
			z = finite(plot.plotCenter.z, 0) + facingZ * (span / 2),
		},
	}
end

function LobbyLayoutRules.createState(maxPlayers: number): LobbySlotState
	return {
		maxPlayers = wholeCount(maxPlayers),
		ownerBySlot = {},
		slotByUser = {},
		pvpEnabledByUser = {},
	}
end

function LobbyLayoutRules.assignSlot(state: LobbySlotState, userId: number): (boolean, LobbySlotState | string, number?)
	local existing = state.slotByUser[userId]
	if existing ~= nil then
		return true, cloneState(state), existing
	end

	local freeSlot: number? = nil
	for slotIndex = 1, state.maxPlayers do
		if state.ownerBySlot[slotIndex] == nil then
			freeSlot = slotIndex
			break
		end
	end
	if freeSlot == nil then
		return false, "LobbyFull", nil
	end

	local nextState = cloneState(state)
	nextState.ownerBySlot[freeSlot] = userId
	nextState.slotByUser[userId] = freeSlot
	if nextState.pvpEnabledByUser[userId] == nil then
		nextState.pvpEnabledByUser[userId] = false
	end
	return true, nextState, freeSlot
end

function LobbyLayoutRules.releaseSlot(state: LobbySlotState, userId: number): LobbySlotState
	local nextState = cloneState(state)
	local slotIndex = nextState.slotByUser[userId]
	if slotIndex ~= nil then
		nextState.ownerBySlot[slotIndex] = nil
		nextState.slotByUser[userId] = nil
	end
	nextState.pvpEnabledByUser[userId] = nil
	return nextState
end

function LobbyLayoutRules.setPvpEnabled(state: LobbySlotState, userId: number, enabled: boolean): LobbySlotState
	local nextState = cloneState(state)
	nextState.pvpEnabledByUser[userId] = enabled
	return nextState
end

function LobbyLayoutRules.canPvpDamage(state: LobbySlotState, attackerUserId: number, targetUserId: number): boolean
	if attackerUserId == targetUserId then
		return false
	end
	return state.pvpEnabledByUser[attackerUserId] == true and state.pvpEnabledByUser[targetUserId] == true
end

function LobbyLayoutRules.resolveDummySignHeightY(value: number?): number
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge or value <= -math.huge then
		return LobbyLayoutRules.DEFAULT_DUMMY_SIGN_HEIGHT_Y
	end
	return value
end

function LobbyLayoutRules.resolveOwnerAvatarHeightY(value: number?): number
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge or value <= -math.huge then
		return LobbyLayoutRules.DEFAULT_OWNER_AVATAR_HEIGHT_Y
	end
	return value
end

-- Local -Z is the gym gate. Place the owner portrait 1/4 of the way from the front toward the back.
function LobbyLayoutRules.computeOwnerAvatarAnchor(depth: number, heightY: number?): Vec3
	local safeDepth = math.max(finite(depth, 0), 0)
	return {
		x = 0,
		y = LobbyLayoutRules.resolveOwnerAvatarHeightY(heightY),
		z = -safeDepth / 4,
	}
end

function LobbyLayoutRules.inferDummyFrontYawDeg(
	explicitFrontYawDeg: number?,
	faceLocalX: number?,
	faceLocalZ: number?
): number
	if isFiniteNumber(explicitFrontYawDeg) then
		return explicitFrontYawDeg :: number
	end
	if isFiniteNumber(faceLocalX) and isFiniteNumber(faceLocalZ) then
		local x = faceLocalX :: number
		local z = faceLocalZ :: number
		if math.sqrt(x * x + z * z) > 0.05 then
			if math.abs(z) >= math.abs(x) then
				if z <= 0 then
					return 0
				end
				return 180
			end
			if x > 0 then
				return 90
			end
			return -90
		end
	end
	return LobbyLayoutRules.DEFAULT_DUMMY_FRONT_YAW_DEG
end

function LobbyLayoutRules.resolveDummyFrontYawRad(frontYawDeg: number?): number
	local fallback = LobbyLayoutRules.DEFAULT_DUMMY_FRONT_YAW_DEG
	if type(frontYawDeg) ~= "number" then
		return math.rad(fallback)
	end
	return math.rad(finite(frontYawDeg, fallback))
end

function LobbyLayoutRules.canPlayerAttack(
	inDungeon: boolean,
	pvpEnabled: boolean,
	carryingCage: boolean,
	isDummyAutoTraining: boolean
): boolean
	if carryingCage == true or isDummyAutoTraining == true then
		return false
	end
	if inDungeon == true then
		return true
	end
	return pvpEnabled == true
end

function LobbyLayoutRules.shouldGripWeapon(
	pvpEnabled: boolean,
	isAttacking: boolean,
	isDummyAutoTraining: boolean,
	carryingCage: boolean,
	inDungeon: boolean?
): boolean
	if carryingCage == true then
		return false
	end
	return inDungeon == true or pvpEnabled == true or isAttacking == true or isDummyAutoTraining == true
end

function LobbyLayoutRules.getWeaponAttachmentName(pvpEnabled: boolean): "WeaponGrip" | "WeaponSheath"
	if pvpEnabled then
		return "WeaponGrip"
	end
	return "WeaponSheath"
end

-- Returns true only while the character has a live Humanoid (finite Health > 0 and not Dead state).
function LobbyLayoutRules.shouldRenderWeaponVisual(humanoidHealth: number?, isDeadState: boolean): boolean
	if isDeadState == true then
		return false
	end
	if
		type(humanoidHealth) ~= "number"
		or humanoidHealth ~= humanoidHealth
		or humanoidHealth <= 0
		or humanoidHealth >= math.huge
	then
		return false
	end
	return true
end

return LobbyLayoutRules
