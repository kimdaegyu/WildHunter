--!strict
local RS = game:GetService("ReplicatedStorage")
local Animation = require(RS.Core.AnimationDriver)
local Rules = require(RS.Shared.Rules.PenWorkoutRules)
local Collision = require(RS.Shared.Rules.PenCollisionRules)
local Pen = require(RS.Shared.Rules.PenWorldRules)
local Grip = require(script.Parent.BossCutsceneDriver)
local Sound = require(script.Parent.SoundManager)
local Gym = {}
local ENABLE_COMPANION_COLLISION = true
local plots: { [Model]: any } = {}
local active: { [Model]: any } = {}

type SquatRest = {
	axes: { [string]: Vector3 },
	hipRight: Vector3,
	hipUp: Vector3,
	hipBack: Vector3,
	aL: Rules.Vec3,
	bL: Rules.Vec3,
	aR: Rules.Vec3?,
	bR: Rules.Vec3?,
}

local function toRuleVec3(v: Vector3): Rules.Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function slimCollisionRadius(bodyRadius: number, isBoss: boolean): number
	local cap = if isBoss then Rules.BOSS_COLLISION_RADIUS else Rules.MOB_COLLISION_RADIUS
	local safeRadius = if isFiniteNumber(bodyRadius) then bodyRadius else 0.5
	return math.min(math.max(0.5, safeRadius * 0.45), cap)
end

local function readPlotDim(plot: any, name: string, fallback: number): number
	local attr = plot.model and plot.model:GetAttribute(name)
	if isFiniteNumber(attr) and attr > 0 then
		return attr
	end
	return fallback
end

local function setPairHidden(pair: any, hidden: boolean)
	if type(pair) ~= "table" then
		return
	end
	for _, prop in pair do
		if prop.Parent then
			for _, p in prop:GetDescendants() do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = if hidden then 1 else 0
				end
			end
		end
	end
end

local function destroyPair(pair: any)
	if type(pair) ~= "table" then
		return
	end
	for _, prop in pair do
		prop:Destroy()
	end
end

function Gym.release(visual: Model)
	local state = active[visual]
	if not state then
		return
	end
	active[visual] = nil
	for _, part in state.weights do
		part:Destroy()
	end
	setPairHidden(state.ground, false)
	for _, bone in state.bones do
		bone.Transform = CFrame.identity
	end
	Animation.stop(visual, 0)
end

function Gym.clear(plot: any)
	local state = plots[plot.model]
	if state then
		for _, comp in plot.companions do
			if comp.visual then
				Gym.release(comp.visual)
			end
		end
		state.folder:Destroy()
		plots[plot.model] = nil
	end
end

local function hideHeldGround()
	for _, held in active do
		if held.ground ~= nil then
			setPairHidden(held.ground, true)
		end
	end
end

local function findGymPropTemplate(propName: string): Model?
	local prefabs = RS:FindFirstChild("Prefabs")
	local gymProps = if prefabs ~= nil then prefabs:FindFirstChild("GymProps") else nil
	local found = if gymProps ~= nil then gymProps:FindFirstChild(propName) else nil
	if found ~= nil and found:IsA("Model") then
		return found
	end
	return nil
end

local function makeFallbackProp(propName: string): Model
	local model = Instance.new("Model")
	model.Name = propName
	local bar = Instance.new("Part")
	bar.Name = "Handle"
	bar.Material = Enum.Material.Metal
	bar.Color = Color3.fromRGB(71, 85, 105)
	bar.Anchored = true
	bar.CanCollide = false
	bar.CanQuery = false
	bar.CanTouch = false
	if propName == "Barbell" then
		bar.Shape = Enum.PartType.Cylinder
		bar.Size = Vector3.new(8.5, 0.28, 0.28)
		bar.Parent = model
		for _, side in { -3.5, 3.5 } do
			local plate = Instance.new("Part")
			plate.Name = if side < 0 then "PlateL" else "PlateR"
			plate.Shape = Enum.PartType.Cylinder
			plate.Size = Vector3.new(0.65, 1.9, 1.9)
			plate.Material = Enum.Material.Metal
			plate.Color = Color3.fromRGB(30, 41, 59)
			plate.Anchored = true
			plate.CanCollide = false
			plate.CanQuery = false
			plate.CanTouch = false
			plate.CFrame = CFrame.new(side, 0, 0)
			plate.Parent = model
		end
	else
		bar.Shape = Enum.PartType.Ball
		bar.Size = Vector3.new(1.5, 1.5, 1.5)
		bar.Color = Color3.fromRGB(30, 41, 59)
		bar.Parent = model
	end
	model.PrimaryPart = bar
	return model
end

local function cloneGymProp(propName: string): Model
	local template = findGymPropTemplate(propName)
	local prop = if template ~= nil then template:Clone() else makeFallbackProp(propName)
	for _, p in prop:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
	end
	return prop
end

local function syncUnlockedEquipment(state: any, plot: any, pivot: CFrame)
	local unlockedCount = Rules.unlockedStationCount(plot.model:GetAttribute("PenSlots") or 4)
	local floorAttr = plot.model:GetAttribute("HighestClearedFloor")
	local clearedFloor = if isFiniteNumber(floorAttr) then math.max(0, math.floor(floorAttr)) else 0
	if state.unlockedCount == unlockedCount and state.clearedFloor == clearedFloor then
		hideHeldGround()
		return
	end
	state.unlockedCount = unlockedCount
	state.clearedFloor = clearedFloor
	local template = RS:FindFirstChild("PenDumbbell")
	for id = 1, Rules.MAX_STATIONS do
		local zone = state.zones[id]
		local wantsDumbbell = zone ~= nil and zone.kind == "Dumbbell" and id <= unlockedCount
		if wantsDumbbell then
			if state.ground[id] == nil and template ~= nil and template:IsA("Model") then
				local pair = {}
				for _, sideOffset in { -1, 1 } do
					local prop = template:Clone()
					prop:ScaleTo(prop:GetScale() * 1.5)
					prop:PivotTo(
						pivot * CFrame.new(zone.x, 1.14, zone.z + sideOffset * 2.4) * CFrame.Angles(0, zone.yaw, 0)
					)
					prop.Parent = state.folder
					table.insert(pair, prop)
				end
				state.ground[id] = pair
			end
		elseif state.ground[id] ~= nil then
			destroyPair(state.ground[id])
			state.ground[id] = nil
		end
	end
	for id = Rules.EXERCISE_STATION_START, Rules.MAX_ALL_STATIONS do
		local zone = state.zones[id]
		if zone == nil then
			continue
		end
		local propKind = zone.propType
		local unlocked = Rules.isStationKindUnlocked(zone.kind, clearedFloor)
		local wantsProp = unlocked and (propKind == "Barbell" or propKind == "Kettlebell")
		if wantsProp then
			if state.ground[id] == nil then
				local prop = cloneGymProp(propKind :: string)
				local yOffset = if propKind == "Barbell" then 1.0 else 0.9
				prop:PivotTo(pivot * CFrame.new(zone.x, yOffset, zone.z) * CFrame.Angles(0, zone.yaw, 0))
				prop.Parent = state.folder
				state.ground[id] = { prop }
			end
		elseif state.ground[id] ~= nil then
			destroyPair(state.ground[id])
			state.ground[id] = nil
		end
	end
	hideHeldGround()
end

local function build(plot: any, pivot: CFrame): any
	if plot.ground == nil then
		return nil
	end
	local side = readPlotDim(plot, "PlotSideLength", 50)
	local depth = readPlotDim(plot, "PlotDepth", 130)
	local zones = {}
	for i = 1, Rules.MAX_STATIONS do
		local anchor = plot.ground:FindFirstChild("PenWorkout_Station" .. i)
		if anchor ~= nil and anchor:IsA("Attachment") then
			local p = pivot:PointToObjectSpace(anchor.WorldPosition)
			local kindAttr = anchor:GetAttribute("StationKind")
			local yawAttr = anchor:GetAttribute("StationYaw")
			local kind = if kindAttr == "Dumbbell" or kindAttr == "Squat" then kindAttr else Rules.stationKind(i)
			local yaw = if isFiniteNumber(yawAttr) then yawAttr else 0
			local row = if kind == "Squat" then "Center" elseif p.X >= 0 then "Top" else "Bottom"
			zones[i] = {
				id = i,
				kind = kind,
				row = row,
				x = p.X,
				z = p.Z,
				yaw = yaw,
				radius = Rules.STATION_RADIUS,
			}
		end
	end
	for _, spec in Rules.buildGymExerciseStations(side, depth) do
		local x = spec.x
		local z = spec.z
		local yaw = spec.yaw
		if type(spec.anchorName) == "string" then
			local found = plot.model:FindFirstChild(spec.anchorName, true)
			if found ~= nil and found:IsA("Attachment") then
				local p = pivot:PointToObjectSpace(found.WorldPosition)
				x, z = p.X, p.Z
				local yawAttr = found:GetAttribute("StationYaw")
				if isFiniteNumber(yawAttr) then
					yaw = yawAttr
				end
			elseif found ~= nil and found:IsA("BasePart") then
				local p = pivot:PointToObjectSpace(found.Position)
				x, z = p.X, p.Z
				local yawAttr = found:GetAttribute("StationYaw")
				if isFiniteNumber(yawAttr) then
					yaw = yawAttr
				end
			end
		end
		zones[spec.id] = {
			id = spec.id,
			kind = spec.kind,
			row = spec.row,
			x = x,
			z = z,
			yaw = yaw,
			radius = Rules.STATION_RADIUS,
			propType = spec.propType,
			anchorName = spec.anchorName,
		}
	end
	local folder = Instance.new("Folder")
	folder.Name = "GymEquipment"
	folder.Parent = plot.model
	local state = {
		folder = folder,
		ground = {},
		zones = zones,
		track = Rules.buildPatrolTrack(side, depth),
		laneTracks = {},
		base = plot.ground,
		bodies = {},
		indexByPart = {},
		isBossByPart = {},
		activeZones = {},
		unlockedCount = nil,
		clearedFloor = nil,
		arrivedByPart = {},
		branchEnteredByPart = {},
		seenPart = {},
		laneSideByPart = {},
	}
	plots[plot.model] = state
	syncUnlockedEquipment(state, plot, pivot)
	return state
end

local function readSpawnOrder(part: BasePart, comp: any): number
	local attr = part:GetAttribute("SpawnOrder")
	if type(attr) == "number" and attr == attr and attr > -math.huge and attr < math.huge then
		return attr
	end
	local seq = comp.spawnSeq
	if type(seq) == "number" and seq == seq and seq > -math.huge and seq < math.huge then
		return seq
	end
	return math.huge
end

function Gym.prepare(plot: any, pivot: CFrame, now: number, dt: number, clearance: number): any
	local state = plots[plot.model]
	if state and (state.base ~= plot.ground or not state.folder.Parent) then
		Gym.clear(plot)
		state = nil
	end
	if not state then
		state = build(plot, pivot)
	end
	if not state then
		return nil
	end

	syncUnlockedEquipment(state, plot, pivot)

	if state.arrivedByPart == nil then
		state.arrivedByPart = {}
	end
	if state.branchEnteredByPart == nil then
		state.branchEnteredByPart = {}
	end
	if state.seenPart == nil then
		state.seenPart = {}
	end
	if state.laneSideByPart == nil then
		state.laneSideByPart = {}
	end
	for part in state.arrivedByPart do
		if plot.companions[part] == nil then
			state.arrivedByPart[part] = nil
		end
	end
	for part in state.branchEnteredByPart do
		if plot.companions[part] == nil then
			state.branchEnteredByPart[part] = nil
		end
	end
	for part in state.seenPart do
		if plot.companions[part] == nil then
			state.seenPart[part] = nil
		end
	end
	for part in state.laneSideByPart do
		if plot.companions[part] == nil then
			state.laneSideByPart[part] = nil
		end
	end

	local entries: { { part: BasePart, comp: any, order: number, uid: string } } = {}
	for part, c in plot.companions do
		local agent = c.agent
		if not agent or c.cutsceneHold or c.hatchPopElapsed then
			continue
		end
		local gymStart = part:GetAttribute("GymStart")
		if state.arrivedByPart[part] ~= nil and state.arrivedByPart[part] ~= gymStart then
			state.arrivedByPart[part] = nil
		end
		if state.branchEnteredByPart[part] ~= nil and state.branchEnteredByPart[part] ~= gymStart then
			state.branchEnteredByPart[part] = nil
		end
		table.insert(entries, {
			part = part,
			comp = c,
			order = readSpawnOrder(part, c),
			uid = tostring(c.uid or ""),
		})
	end
	table.sort(entries, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.uid < b.uid
	end)

	local unlockedCount = state.unlockedCount or 0
	local occupiedSquats: { [number]: boolean } = {}
	local bodies: { Collision.Body } = {}
	local agents = {}
	local indexByPart: { [BasePart]: number } = {}
	local isBossByPart: { [BasePart]: boolean } = {}
	for i, entry in entries do
		local part = entry.part
		local c = entry.comp
		local agent = c.agent
		local zone = part:GetAttribute("GymPoint")
		local zoneId = if isFiniteNumber(zone) then zone else nil
		local gymStart = part:GetAttribute("GymStart")
		local gymEnd = part:GetAttribute("GymEnd") or 0
		local fixed = zoneId ~= nil
			and isFiniteNumber(gymStart)
			and now < gymEnd
			and state.arrivedByPart[part] == gymStart
		local b = Pen.computeAgentRoamBounds(plot.rawBoundsMin, plot.rawBoundsMax, c.bodyRadius, clearance)
		local radius = slimCollisionRadius(c.bodyRadius, c.isBoss == true)
		if fixed and zoneId ~= nil and state.zones[zoneId] then
			agent.x = state.zones[zoneId].x
			agent.z = state.zones[zoneId].z
			if state.zones[zoneId].kind ~= "Dumbbell" then
				occupiedSquats[zoneId] = true
			end
		end
		local allowOwnZone = fixed == true or (isFiniteNumber(gymStart) and state.branchEnteredByPart[part] == gymStart)
		if not allowOwnZone and zoneId ~= nil and state.zones[zoneId] ~= nil and state.track ~= nil then
			local _, _, _, directEntry =
				Rules.approachStep(state.track, state.zones[zoneId], agent.x, agent.z, Rules.PATROL_LOOKAHEAD)
			allowOwnZone = directEntry
		end
		local dirX = 0
		local dirZ = 0
		local moving = not fixed and agent.state == "Walk"
		if moving then
			local vx = agent.targetX - agent.x
			local vz = agent.targetZ - agent.z
			local vLen = math.sqrt(vx * vx + vz * vz)
			if vLen > 1e-4 then
				dirX = vx / vLen
				dirZ = vz / vLen
			end
		end
		bodies[i] = {
			x = agent.x,
			z = agent.z,
			radius = radius,
			size = c.bodyRadius,
			order = entry.order,
			fixed = fixed == true,
			minX = b.minX,
			maxX = b.maxX,
			minZ = b.minZ,
			maxZ = b.maxZ,
			zone = if allowOwnZone then zoneId else nil,
			dirX = dirX,
			dirZ = dirZ,
			moving = moving,
		}
		agents[i] = agent
		indexByPart[part] = i
		isBossByPart[part] = c.isBoss == true
	end

	local activeZones: { [number]: Collision.Zone } = {}
	local clearedFloor = state.clearedFloor or 0
	for id = 1, Rules.MAX_ALL_STATIONS do
		local zone = state.zones[id]
		if zone ~= nil then
			local isUnlockedDumbbell = zone.kind == "Dumbbell" and id <= unlockedCount
			local isUnlockedEquip = (zone.propType == "Barbell" or zone.propType == "Kettlebell")
				and Rules.isStationKindUnlocked(zone.kind, clearedFloor)
			local isOccupiedFloor = occupiedSquats[id] == true
			if isUnlockedDumbbell or isUnlockedEquip or isOccupiedFloor then
				activeZones[id] = { x = zone.x, z = zone.z, radius = zone.radius }
			end
		end
	end

	if ENABLE_COMPANION_COLLISION then
		Collision.resolveSmooth(bodies, activeZones, dt)
		for i, b in bodies do
			agents[i].x = b.x
			agents[i].z = b.z
		end
	end
	state.bodies = bodies
	state.indexByPart = indexByPart
	state.isBossByPart = isBossByPart
	state.activeZones = activeZones
	return state
end

local function steerAndStep(
	state: any,
	part: BasePart,
	agent: any,
	bounds: any,
	dt: number,
	rng: () -> number,
	cfg: any,
	radius: number,
	own: number?,
	isBoss: boolean?
): any
	local tx, tz = agent.targetX, agent.targetZ
	local walking = agent.state == "Walk"
	if ENABLE_COMPANION_COLLISION then
		local zones = if state then state.activeZones or state.zones else nil
		if state and walking and zones then
			local selfIndex = state.indexByPart and state.indexByPart[part]
			if selfIndex ~= nil and state.bodies then
				agent.targetX, agent.targetZ =
					Collision.steerTarget(selfIndex, state.bodies, zones, agent.targetX, agent.targetZ)
			else
				local tempBody: Collision.Body = {
					x = agent.x,
					z = agent.z,
					radius = slimCollisionRadius(radius, isBoss == true),
					fixed = false,
					minX = bounds.minX,
					maxX = bounds.maxX,
					minZ = bounds.minZ,
					maxZ = bounds.maxZ,
					zone = own,
				}
				agent.targetX, agent.targetZ =
					Collision.steerTarget(1, { tempBody }, zones, agent.targetX, agent.targetZ)
			end
		end
	end
	local nextAgent = Pen.stepWanderAgent(agent, bounds, dt, rng, cfg)
	if walking then
		nextAgent.targetX = tx
		nextAgent.targetZ = tz
	end
	return nextAgent
end

function Gym.move(
	state: any,
	part: BasePart,
	agent: any,
	bounds: any,
	dt: number,
	rng: () -> number,
	cfg: any,
	now: number,
	radius: number
): (any, number?)
	local own = part:GetAttribute("GymPoint")
	local start = part:GetAttribute("GymStart")
	local zoneId = if isFiniteNumber(own) then own else nil
	local zone = state and zoneId and state.zones[zoneId]
	local gymEnd = part:GetAttribute("GymEnd") or 0
	local isBoss = state ~= nil and state.isBossByPart ~= nil and state.isBossByPart[part] == true
	if zone and start and now < gymEnd then
		if state.arrivedByPart == nil then
			state.arrivedByPart = {}
		end
		if state.seenPart == nil then
			state.seenPart = {}
		end
		local alreadyArrived = state.arrivedByPart[part] == start
		if alreadyArrived then
			state.arrivedByPart[part] = start
			agent.x = zone.x
			agent.z = zone.z
			agent.yaw = zone.yaw
			agent.bobY = 0
			agent.state = "Idle"
			agent.waitRemaining = 0
			state.seenPart[part] = true
			return agent, zoneId
		end
		local tx, tz, remainingDist, directEntry = zone.x, zone.z, 0, true
		local branchLatched = state.branchEnteredByPart ~= nil and state.branchEnteredByPart[part] == start
		if branchLatched then
			remainingDist = math.sqrt((agent.x - zone.x) ^ 2 + (agent.z - zone.z) ^ 2)
			directEntry = true
		elseif state.track then
			tx, tz, remainingDist, directEntry =
				Rules.approachStep(state.track, zone, agent.x, agent.z, Rules.PATROL_LOOKAHEAD)
			if directEntry then
				if state.branchEnteredByPart == nil then
					state.branchEnteredByPart = {}
				end
				state.branchEnteredByPart[part] = start
			end
		else
			remainingDist = math.sqrt((agent.x - zone.x) ^ 2 + (agent.z - zone.z) ^ 2)
		end
		-- Measure distance against the reachable station point inside roam bounds so oversized bosses
		-- never stall just shy of a wall-side dumbbell station.
		local reachableX = math.clamp(zone.x, bounds.minX, bounds.maxX)
		local reachableZ = math.clamp(zone.z, bounds.minZ, bounds.maxZ)
		local reachableDist = math.sqrt((agent.x - reachableX) ^ 2 + (agent.z - reachableZ) ^ 2)
		if directEntry and (remainingDist <= 1.2 or reachableDist <= 1.0) then
			state.arrivedByPart[part] = start
			agent.x = zone.x
			agent.z = zone.z
			agent.yaw = zone.yaw
			agent.bobY = 0
			agent.state = "Idle"
			agent.waitRemaining = 0
			state.seenPart[part] = true
			return agent, zoneId
		end
		agent.targetX = if directEntry then reachableX else tx
		agent.targetZ = if directEntry then reachableZ else tz
		agent.state = "Walk"
		agent.waitRemaining = 0
		agent.speed = Rules.UNIFORM_WALK_SPEED
		local approachCfg = table.clone(cfg)
		approachCfg.arrivalRadius = 0.25
		local nextAgent = steerAndStep(
			state,
			part,
			agent,
			bounds,
			dt,
			rng,
			approachCfg,
			radius,
			if directEntry then zoneId else nil,
			isBoss
		)
		nextAgent.state = "Walk"
		nextAgent.waitRemaining = 0
		state.seenPart[part] = true
		return nextAgent, nil
	end

	if state and state.arrivedByPart then
		state.arrivedByPart[part] = nil
	end
	if state and state.branchEnteredByPart then
		state.branchEnteredByPart[part] = nil
	end

	local track = if state and state.track then state.track else Rules.buildPatrolTrack(50, 130)
	local key = tostring(part:GetAttribute("CompanionUid") or part.Name)
	if state and state.laneTracks == nil then
		state.laneTracks = {}
	end
	local laneTrack = if state and state.laneTracks then state.laneTracks[key] else nil
	if laneTrack == nil then
		laneTrack = Rules.computeLaneTrack(track, Rules.laneOffsetForKey(key))
		if state and state.laneTracks then
			state.laneTracks[key] = laneTrack
		end
	end
	-- Keep a hysteresis side when near x == 0 (e.g. leaving a center Squat station) so tiny nudges
	-- cannot flip nearestTrackDistance 180 degrees between the opposite straights.
	local sampleX = agent.x
	if state ~= nil then
		if state.laneSideByPart == nil then
			state.laneSideByPart = {}
		end
		local side = state.laneSideByPart[part]
		if math.abs(agent.x) >= 1.5 then
			side = if agent.x >= 0 then 1 else -1
			state.laneSideByPart[part] = side
		elseif side == nil then
			-- Pick the side that matches current forward heading (-sin(yaw), -cos(yaw)).
			local fwdZ = -math.cos(agent.yaw)
			side = if fwdZ >= 0 then 1 else -1
			state.laneSideByPart[part] = side
		end
		if math.abs(agent.x) < 1.5 then
			sampleX = side * 1.5
		end
	end
	local tx, tz = Rules.nextClockwiseTarget(laneTrack, sampleX, agent.z, Rules.PATROL_LOOKAHEAD)
	agent.targetX = tx
	agent.targetZ = tz
	agent.state = "Walk"
	agent.waitRemaining = 0
	agent.speed = Rules.UNIFORM_WALK_SPEED
	local nextAgent = steerAndStep(state, part, agent, bounds, dt, rng, cfg, radius, nil, isBoss)
	nextAgent.state = "Walk"
	nextAgent.waitRemaining = 0
	if state then
		if state.seenPart == nil then
			state.seenPart = {}
		end
		state.seenPart[part] = true
	end
	return nextAgent, nil
end

-- Calibrate rest-pose local leg vectors and bone axes ONCE after zeroing transforms so
-- subsequent squat frames never read back already-transformed bone positions.
local function calibrateSquatRest(bones: any, restFrame: CFrame): SquatRest?
	local hip = bones.Hips
	local upperL = bones.LeftUpLeg
	local kneeL = bones.LeftLeg
	local footL = bones.LeftFoot
	if not hip or not upperL or not kneeL or not footL then
		return nil
	end

	local rightWorld = restFrame.RightVector
	local axes: { [string]: Vector3 } = {}
	for name, b in bones do
		local localAxis = b.WorldCFrame:VectorToObjectSpace(rightWorld)
		if localAxis.Magnitude > 1e-6 then
			axes[name] = localAxis.Unit
		end
	end

	local aL = toRuleVec3(restFrame:VectorToObjectSpace(kneeL.WorldPosition - upperL.WorldPosition))
	local bL = toRuleVec3(restFrame:VectorToObjectSpace(footL.WorldPosition - kneeL.WorldPosition))
	local aR: Rules.Vec3? = nil
	local bR: Rules.Vec3? = nil
	if bones.RightUpLeg and bones.RightLeg and bones.RightFoot then
		aR = toRuleVec3(restFrame:VectorToObjectSpace(bones.RightLeg.WorldPosition - bones.RightUpLeg.WorldPosition))
		bR = toRuleVec3(restFrame:VectorToObjectSpace(bones.RightFoot.WorldPosition - bones.RightLeg.WorldPosition))
	end

	return {
		axes = axes,
		hipRight = hip.WorldCFrame:VectorToObjectSpace(restFrame.RightVector),
		hipUp = hip.WorldCFrame:VectorToObjectSpace(restFrame.UpVector),
		hipBack = hip.WorldCFrame:VectorToObjectSpace(-restFrame.LookVector),
		aL = aL,
		bL = bL,
		aR = aR,
		bR = bR,
	}
end

-- Procedural articulated squat driven strictly from cached rest kinematics.
local function squat(bones: any, rest: SquatRest?, u: number)
	if not rest then
		return
	end
	local hip = bones.Hips
	if not hip then
		return
	end

	local pose = Rules.squatPose(u, rest.aL, rest.bL, rest.aR, rest.bR)
	hip.Transform = CFrame.new(rest.hipRight * pose.hipX + rest.hipUp * pose.hipY + rest.hipBack * pose.hipZ)

	local function rotate(name: string, angle: number)
		local b = bones[name]
		local axis = rest.axes[name]
		if b and axis then
			b.Transform = CFrame.fromAxisAngle(axis, angle)
		end
	end

	rotate("Spine", pose.spineAngle)
	for _, side in { "Left", "Right" } do
		rotate(side .. "UpLeg", pose.thighAngle)
		rotate(side .. "Leg", -pose.thighAngle - pose.shinAngle)
		rotate(side .. "Foot", pose.shinAngle)
		rotate(side .. "Arm", pose.armAngle)
		rotate(side .. "ForeArm", pose.foreArmAngle)
	end
end

function Gym.animate(state: any, part: BasePart, model: Model, zone: number?, now: number): boolean
	local s = active[model]
	if s and (s.zone ~= zone or s.start ~= part:GetAttribute("GymStart")) then
		Gym.release(model)
		s = nil
	end
	if not zone or not state then
		return false
	end
	local start = part:GetAttribute("GymStart")
	local period = part:GetAttribute("GymPeriod")
	local clip = part:GetAttribute("GymClip")
	if not start or not period or not clip then
		return false
	end
	local duration = part:GetAttribute("GymDuration")
	if not isFiniteNumber(duration) or duration <= 0 then
		duration = (part:GetAttribute("GymEnd") or 0) - start
	end
	local phase, rep, u = Rules.phase(now, start, period, duration)
	if phase ~= "Exercise" then
		Gym.release(model)
		return false
	end
	local station = state.zones[zone]
	local propAttr = part:GetAttribute("GymProp")
	local propType = if type(propAttr) == "string" and propAttr ~= ""
		then propAttr
		elseif station ~= nil and station.propType ~= nil then station.propType
		elseif station ~= nil and station.kind == "Dumbbell" then "DualDumbbell"
		else "None"
	if not s then
		s = { zone = zone, start = start, weights = {}, ground = {}, bones = {}, last = 0 }
		active[model] = s
		if propType == "DualDumbbell" then
			local template = RS:FindFirstChild("PenDumbbell")
			if not template or not template:IsA("Model") then
				Gym.release(model)
				return false
			end
			for _ = 1, 2 do
				local prop = template:Clone()
				prop:ScaleTo(prop:GetScale() * (model:GetAttribute("BossScale") or 1) * 7.26 / 4.2)
				prop.Parent = state.folder
				table.insert(s.weights, prop)
			end
			s.bind = Grip.bindPenWeights(model, s.weights[1], s.weights[2])
			if not s.bind or not Animation.playClip(model, clip, { looped = true, targetDurationSec = period }) then
				Gym.release(model)
				active[model] = { zone = zone, start = start, weights = {}, ground = {}, bones = {}, failed = true }
				return false
			end
			s.ground = state.ground[zone]
			setPairHidden(s.ground, true)
		elseif propType == "Barbell" or propType == "Kettlebell" then
			local prop = cloneGymProp(propType)
			local scaleMult = math.clamp((model:GetAttribute("BossScale") or 1) * 1.15, 0.7, 2.5)
			pcall(function()
				prop:ScaleTo(prop:GetScale() * scaleMult)
			end)
			prop.Parent = state.folder
			table.insert(s.weights, prop)
			s.bind = if propType == "Barbell" then Grip.bindBarbell(model, prop) else Grip.bindKettlebell(model, prop)
			if not Animation.playClip(model, clip, { looped = true, targetDurationSec = period }) then
				Gym.release(model)
				active[model] = { zone = zone, start = start, weights = {}, ground = {}, bones = {}, failed = true }
				return false
			end
			s.ground = state.ground[zone]
			setPairHidden(s.ground, true)
		elseif not Animation.playClip(model, clip, { looped = true, targetDurationSec = period }) then
			Animation.stop(model, 0)
			local animator = model:FindFirstChildWhichIsA("Animator", true)
			if animator then
				for _, track in animator:GetPlayingAnimationTracks() do
					track:Stop(0)
				end
			end
			for _, bone in model:GetDescendants() do
				if bone:IsA("Bone") then
					bone.Transform = CFrame.identity
					if bone.Name:match("mixamorig:") then
						s.bones[bone.Name:gsub("^.*:", "")] = bone
					end
				end
			end
			s.squatRest = calibrateSquatRest(s.bones, model:GetPivot())
			s.procedural = true
		end
	end
	if s.failed then
		return false
	end
	if s.procedural then
		squat(s.bones, s.squatRest, u)
	else
		Animation.syncLoop(model, u)
		if s.bind then
			s.bind()
		end
	end
	if s.last ~= rep and u >= 0.5 then
		s.last = rep
		local pos = model:GetPivot().Position
		local camera = workspace.CurrentCamera
		local cue = part:GetAttribute("GymSfx")
		if cue and cue ~= "" and camera and (camera.CFrame.Position - pos).Magnitude < 42 then
			Sound.playCue(cue, { position = pos, volumeMult = 0.13 })
		end
	end
	return true
end
return Gym
