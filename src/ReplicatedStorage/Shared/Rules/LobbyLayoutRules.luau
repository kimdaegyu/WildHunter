--!strict
-- 12-player circular lobby: plot transforms, slot assignment, and opt-in PVP.
-- Pure data only. Adapters convert Vec3 into CFrame.

local LobbyLayoutRules = {}

export type Vec3 = { x: number, y: number, z: number }
export type Vec2 = { x: number, z: number }

export type LobbyLayoutConfig = {
	maxPlayers: number,
	plotCenterDist: number,
	plotSideLength: number,
	dummyOffset: number,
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

local function wholeCount(value: number): number
	local count = finite(value, 0)
	if count < 1 then
		return 0
	end
	return math.floor(count)
end

-- Positive local Z is deeper into the pen (away from the origin). Local -Z is the gate.
local function eggLocalOffsets(innerHalf: number): { Vec2 }
	local lateral = innerHalf * 0.45
	local frontDepth = innerHalf * 0.25
	local backDepth = innerHalf * 0.75
	return {
		{ x = -lateral, z = frontDepth },
		{ x = lateral, z = frontDepth },
		{ x = -lateral, z = backDepth },
		{ x = lateral, z = backDepth },
	}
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
	local groundY = if config.groundY ~= nil then finite(config.groundY, 0) else 0
	local innerHalf = math.max(1, side / 2 - 3)
	local nests = eggLocalOffsets(innerHalf)
	local plots: { PlotTransform } = {}
	local turn = if count > 0 then (2 * math.pi / count) else 0

	for slotIndex = 1, count do
		local angleRad = (slotIndex - 1) * turn
		local cosine = math.cos(angleRad)
		local sine = math.sin(angleRad)
		local facingX = -cosine
		local facingZ = -sine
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
				x = cosine * radius + facingX * dummyOffset,
				y = groundY,
				z = sine * radius + facingZ * dummyOffset,
			},
			dummyFacing = {
				x = facingX,
				z = facingZ,
			},
			eggLocalOffsets = offsets,
			penInnerHalfSize = innerHalf,
		})
	end

	return plots
end

function LobbyLayoutRules.checkPlotsNonOverlapping(plots: { PlotTransform }, sideLength: number): boolean
	local side = finite(sideLength, -1)
	if side < 0 then
		return false
	end
	local minDistSq = side * side
	for index = 1, #plots do
		local origin = plots[index].plotCenter
		for other = index + 1, #plots do
			local target = plots[other].plotCenter
			local dx = origin.x - target.x
			local dz = origin.z - target.z
			if dx * dx + dz * dz <= minDistSq then
				return false
			end
		end
	end
	return true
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

function LobbyLayoutRules.getWeaponAttachmentName(pvpEnabled: boolean): "WeaponGrip" | "WeaponSheath"
	if pvpEnabled then
		return "WeaponGrip"
	end
	return "WeaponSheath"
end

return LobbyLayoutRules
