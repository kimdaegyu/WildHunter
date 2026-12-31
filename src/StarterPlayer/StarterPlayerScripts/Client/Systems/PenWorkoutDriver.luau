--!strict
local RS = game:GetService("ReplicatedStorage")
local Animation = require(RS.Core.AnimationDriver)
local PenAccentVisual = require(RS.Core.PenAccentVisual)
local Rules = require(RS.Shared.Rules.PenWorkoutRules)
local BossCutsceneRules = require(RS.Shared.Rules.BossCutsceneRules)
local Collision = require(RS.Shared.Rules.PenCollisionRules)
local GradeVisual = require(RS.Shared.Rules.CompanionGradeVisualRules)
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

type PullUpPair = { left: Bone, right: Bone, roll: CFrame }

type PullUpRest = {
	mirror: { PullUpPair },
	axes: { [string]: Vector3 },
	reachAbovePivot: number,
	footBelowPivot: number,
	strokeStuds: number,
}

local function toRuleVec3(v: Vector3): Rules.Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function resolveGroundTopY(base: BasePart?): number?
	if base == nil or base.Parent == nil then
		return nil
	end
	return base.Position.Y + base.Size.Y * 0.5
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

local function readPlotPenLevel(plot: any): number
	local attr = plot.model and plot.model:GetAttribute("PenLevel")
	if isFiniteNumber(attr) and attr >= 1 then
		return math.floor(attr)
	end
	return 1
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
	Grip.releaseHandGrip(visual)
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
	if propName == "PullUpBar" then
		local barHeight = Rules.PULL_UP_BAR_HEIGHT_STUDS
		local span = Rules.PULL_UP_BAR_WIDTH_STUDS
		local halfSpan = span * 0.5
		local origin = Instance.new("Part")
		origin.Name = "MountOrigin"
		origin.Size = Vector3.new(1, 0.2, 1)
		origin.Transparency = 1
		origin.Anchored = true
		origin.CanCollide = false
		origin.CanQuery = false
		origin.CanTouch = false
		origin.CFrame = CFrame.new(0, 0, 0)
		origin.Parent = model

		local iron = Color3.fromRGB(34, 38, 50)
		local gold = Color3.fromRGB(235, 190, 75)
		local steel = Color3.fromRGB(190, 200, 214)
		local function addPart(name: string, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
			local p = Instance.new("Part")
			p.Name = name
			if shape ~= nil then
				p.Shape = shape
			end
			p.Size = size
			p.CFrame = cf
			p.Material = Enum.Material.Metal
			p.Color = color
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Parent = model
			return p
		end

		for _, side in { -1, 1 } do
			local x = side * halfSpan
			local tag = if side < 0 then "L" else "R"
			addPart("BasePlate" .. tag, Vector3.new(2.4, 0.5, 4.4), CFrame.new(x, 0.25, 0), iron, nil)
			addPart(
				"Upright" .. tag,
				Vector3.new(1.1, barHeight + 0.8, 1.1),
				CFrame.new(x, (barHeight + 0.8) * 0.5, 0),
				iron,
				nil
			)
			addPart("GoldCap" .. tag, Vector3.new(1.4, 0.55, 1.4), CFrame.new(x, barHeight + 1.05, 0), gold, nil)
			addPart(
				"Collar" .. tag,
				Vector3.new(0.7, 1.15, 1.15),
				CFrame.new(x - side * 0.65, barHeight, 0),
				gold,
				Enum.PartType.Cylinder
			)
		end
		addPart(
			"TopBar",
			Vector3.new(span + 0.6, 0.44, 0.44),
			CFrame.new(0, barHeight, 0),
			steel,
			Enum.PartType.Cylinder
		)
		model:SetAttribute("BarHeightStuds", barHeight)
		model.PrimaryPart = origin
		return model
	end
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
		bar.Size = Vector3.new(7, 0.28, 0.28)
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

local SKIN_MATERIALS: { [string]: Enum.Material } = {
	Metal = Enum.Material.Metal,
	Slate = Enum.Material.Slate,
	Foil = Enum.Material.Foil,
	Neon = Enum.Material.Neon,
}

-- Skins one freshly cloned held prop: dark parts stay untouched, yellow parts recolor by grade,
-- and outermost light-grey parts keep the improved metallic grade finish.
local function applyGradeEquipmentSkin(prop: Model, gradeId: number)
	local skin = GradeVisual.getEquipmentSkin(gradeId)
	local pivot = prop:GetPivot()
	local visibleParts: { BasePart } = {}
	local samples: { GradeVisual.PropPartSample } = {}
	for _, part in prop:GetDescendants() do
		if not part:IsA("BasePart") or part.Transparency >= 1 then
			continue
		end
		local c = part.Color
		local rel = pivot:PointToObjectSpace(part.Position)
		table.insert(visibleParts, part)
		table.insert(samples, {
			r = math.round(c.R * 255),
			g = math.round(c.G * 255),
			b = math.round(c.B * 255),
			distFromPivot = rel.Magnitude,
		})
	end

	local roles = GradeVisual.classifyPropParts(samples)
	local yellow = skin.yellowAccentColor
	local outer = skin.outerGreyColor
	local outerMaterial = SKIN_MATERIALS[skin.outerGreyMaterial] or Enum.Material.Metal
	for i, part in visibleParts do
		local role = roles[i]
		if role == "YellowAccent" then
			part.Color = Color3.fromRGB(yellow.r, yellow.g, yellow.b)
		elseif role == "OuterGrey" then
			part.Color = Color3.fromRGB(outer.r, outer.g, outer.b)
			part.Material = outerMaterial
		end
	end

	if skin.plateScaleBonus ~= 1 then
		pcall(function()
			prop:ScaleTo(prop:GetScale() * skin.plateScaleBonus)
		end)
	end
end

local function syncUnlockedEquipment(state: any, plot: any, pivot: CFrame)
	local unlockedCount = Rules.unlockedStationCount(plot.model:GetAttribute("PenSlots") or 4)
	local floorAttr = plot.model:GetAttribute("HighestClearedFloor")
	local clearedFloor = if isFiniteNumber(floorAttr) then math.max(0, math.floor(floorAttr)) else 0
	local penLevel = readPlotPenLevel(plot)
	if state.unlockedCount == unlockedCount and state.clearedFloor == clearedFloor and state.penLevel == penLevel then
		hideHeldGround()
		return
	end
	state.unlockedCount = unlockedCount
	state.clearedFloor = clearedFloor
	state.penLevel = penLevel
	if state.groundPropKind == nil then
		state.groundPropKind = {}
	end
	local template = RS:FindFirstChild("PenDumbbell")
	for id = 1, Rules.MAX_STATIONS do
		local zone = state.zones[id]
		local visible, propKind = Rules.isEquipmentVisibleForStation(id, unlockedCount, clearedFloor, penLevel)
		if not visible or zone == nil then
			if state.ground[id] ~= nil then
				destroyPair(state.ground[id])
				state.ground[id] = nil
				state.groundPropKind[id] = nil
			end
			continue
		end
		if state.ground[id] ~= nil and state.groundPropKind[id] ~= propKind then
			destroyPair(state.ground[id])
			state.ground[id] = nil
			state.groundPropKind[id] = nil
		end
		if state.ground[id] == nil then
			if propKind == "DualDumbbell" then
				if template ~= nil and template:IsA("Model") then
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
					state.groundPropKind[id] = propKind
				end
			elseif propKind == "Barbell" or propKind == "Kettlebell" then
				local prop = cloneGymProp(propKind)
				if propKind == "Kettlebell" then
					pcall(function()
						prop:ScaleTo(prop:GetScale() * BossCutsceneRules.computePenKettlebellScale(1))
					end)
				end
				local yOffset = if propKind == "Barbell" then 1.0 else 0.9
				prop:PivotTo(pivot * CFrame.new(zone.x, yOffset, zone.z) * CFrame.Angles(0, zone.yaw, 0))
				prop.Parent = state.folder
				Grip.seatPropOnFloor(prop, resolveGroundTopY(state.base))
				state.ground[id] = { prop }
				state.groundPropKind[id] = propKind
			elseif propKind == "PullUpBar" then
				local prop = cloneGymProp("PullUpBar")
				PenAccentVisual.pullUp(prop)
				prop:PivotTo(pivot * CFrame.new(zone.x, 0, zone.z) * CFrame.Angles(0, zone.yaw, 0))
				prop.Parent = state.folder
				Grip.seatPropOnFloor(prop, resolveGroundTopY(state.base))
				state.ground[id] = { prop }
				state.groundPropKind[id] = propKind
			end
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
	local fallbackStations = Rules.buildStations(side, depth)
	local zones = {}
	for i = 1, Rules.MAX_STATIONS do
		local spec = fallbackStations[i]
		local anchor = plot.ground:FindFirstChild("PenWorkout_Station" .. i)
		local x = spec.x
		local z = spec.z
		local yaw = spec.yaw
		if anchor ~= nil and anchor:IsA("Attachment") then
			local p = pivot:PointToObjectSpace(anchor.WorldPosition)
			x, z = p.X, p.Z
			local yawAttr = anchor:GetAttribute("StationYaw")
			if spec.row ~= "Back" and isFiniteNumber(yawAttr) then
				yaw = yawAttr
			end
		end
		zones[i] = {
			id = i,
			kind = spec.kind,
			row = spec.row,
			x = x,
			z = z,
			yaw = yaw,
			radius = Rules.STATION_RADIUS,
			propType = spec.propType,
		}
	end
	local folder = Instance.new("Folder")
	folder.Name = "GymEquipment"
	folder.Parent = plot.model
	local state = {
		folder = folder,
		ground = {},
		groundPropKind = {},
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
		penLevel = nil,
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
	local penLevel = state.penLevel or 1
	for id = 1, Rules.MAX_STATIONS do
		local zone = state.zones[id]
		if zone ~= nil then
			local equipVisible = Rules.isEquipmentVisibleForStation(id, unlockedCount, clearedFloor, penLevel)
			local isOccupiedFloor = occupiedSquats[id] == true
			if equipVisible or isOccupiedFloor then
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
	-- Skip side-bias beyond the rear/front straight (e.g. exiting the rear Pull-Up Bar along the yellow arc).
	local sampleX = agent.x
	if state ~= nil and math.abs(agent.z) <= laneTrack.straightZ then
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

local function resolvePullUpBarWorldY(groundPair: any, groundTopY: number?): number
	local floorY = if isFiniteNumber(groundTopY) then groundTopY :: number else 0
	if type(groundPair) == "table" and groundPair[1] ~= nil and groundPair[1]:IsA("Model") then
		local rack = groundPair[1] :: Model
		local topBar = rack:FindFirstChild("TopBar", true)
		if topBar ~= nil and topBar:IsA("BasePart") then
			return topBar.Position.Y
		end
		local attr = rack:GetAttribute("BarHeightStuds")
		if isFiniteNumber(attr) and attr > 0 then
			return floorY + attr
		end
	end
	return floorY + Rules.PULL_UP_BAR_HEIGHT_STUDS
end

-- Reflect the anatomical right arm in the character's sagittal plane.
-- Mixamo bind axes differ across sides, so preserve the left bone's own roll.
local function reflectVector(v: Vector3, normal: Vector3): Vector3
	return v - normal * (2 * v:Dot(normal))
end

local function mirrorRotation(frame: CFrame, normal: Vector3): CFrame
	return CFrame.fromMatrix(
		Vector3.zero,
		reflectVector(frame.RightVector, normal),
		reflectVector(frame.UpVector, normal)
	)
end

local function calibratePullUpMirror(bones: { [string]: Bone }, normal: Vector3): { PullUpPair }
	local pairsByJoint: { PullUpPair } = {}
	for _, joint in { "Shoulder", "Arm", "ForeArm" } do
		local left = bones["Left" .. joint]
		local right = bones["Right" .. joint]
		if not left or not right then
			return {}
		end
		-- Local +Y follows the limb. Compensate only twist, never the
		-- rest-pose difference in elevation that we want to remove.
		local reflected = mirrorRotation(right.WorldCFrame, normal)
		local x = reflected:VectorToObjectSpace(left.WorldCFrame.RightVector)
		table.insert(pairsByJoint, { left = left, right = right, roll = CFrame.Angles(0, math.atan2(-x.Z, x.X), 0) })
	end
	return pairsByJoint
end

local function mirrorPullUpArm(chain: { PullUpPair }, normal: Vector3)
	local shoulders = chain[1]
	if not shoulders then
		return
	end
	local chest = shoulders.right.Parent
	if not chest or not chest:IsA("Bone") or shoulders.left.Parent ~= chest then
		return
	end
	local parent = chest.TransformedWorldCFrame
	local center = parent:PointToWorldSpace((shoulders.left.Position + shoulders.right.Position) * 0.5)
	for _, pair in chain do
		local source = pair.right.TransformedWorldCFrame
		local position = center + reflectVector(source.Position - center, normal)
		local target = mirrorRotation(source, normal) * pair.roll + position
		pair.left.Transform = (parent * pair.left.CFrame):ToObjectSpace(target)
		parent = target
	end
end

local function calibratePullUpRest(model: Model, bones: any, restFrame: CFrame): PullUpRest
	local rightWorld = restFrame.RightVector
	local axes: { [string]: Vector3 } = {}
	for name, b in bones do
		local localAxis = b.WorldCFrame:VectorToObjectSpace(rightWorld)
		if localAxis.Magnitude > 1e-6 then
			axes[name] = localAxis.Unit
		end
	end
	local pivotY = restFrame.Position.Y
	local ok, boxCf, boxSize = pcall(model.GetBoundingBox, model)
	local bodyHeight = 8.0
	local topAbovePivot = 4.0
	local footBelowPivot = 4.0
	if ok and typeof(boxCf) == "CFrame" and typeof(boxSize) == "Vector3" and boxSize.Y > 0.5 then
		bodyHeight = boxSize.Y
		topAbovePivot = math.max(0.5, (boxCf.Position.Y + boxSize.Y * 0.5) - pivotY)
		footBelowPivot = math.max(0.5, pivotY - (boxCf.Position.Y - boxSize.Y * 0.5))
	end
	local reachAbovePivot = topAbovePivot + bodyHeight * 0.22
	if bones.LeftArm and bones.LeftHand then
		local armLen = (bones.LeftHand.WorldPosition - bones.LeftArm.WorldPosition).Magnitude
		local shoulderAbovePivot = bones.LeftArm.WorldPosition.Y - pivotY
		if armLen > 0.3 then
			reachAbovePivot = math.max(topAbovePivot, shoulderAbovePivot + armLen * 0.92)
		end
	end
	local strokeStuds = math.clamp(bodyHeight * 0.2, 1.2, Rules.PULL_UP_STROKE_STUDS)
	return {
		axes = axes,
		mirror = calibratePullUpMirror(bones, rightWorld),
		reachAbovePivot = reachAbovePivot,
		footBelowPivot = footBelowPivot,
		strokeStuds = strokeStuds,
	}
end

local function computePullUpHangY(barWorldY: number, floorY: number, rest: PullUpRest): number
	local hangPivotY = barWorldY - rest.reachAbovePivot
	local minSafePivotY = floorY + rest.footBelowPivot + 1.5
	return math.max(hangPivotY, minSafePivotY)
end

local function applyProceduralPullUpStage(
	model: Model,
	bones: any,
	rest: PullUpRest,
	basePivot: CFrame,
	barWorldY: number,
	floorY: number,
	stage: Rules.PullUpStage,
	u: number
)
	local function rotate(name: string, angle: number)
		local b = bones[name]
		local axis = rest.axes[name]
		if b and axis then
			b.Transform = CFrame.fromAxisAngle(axis, angle)
		end
	end
	local hangY = computePullUpHangY(barWorldY, floorY, rest)
	local groundY = basePivot.Position.Y
	local targetY = groundY
	if stage == "Enter" then
		local t = math.clamp(u, 0, 1)
		local ease = 1 - (1 - t) * (1 - t)
		local armRaise = -math.rad(165) * ease
		rotate("Spine", math.rad(6) * ease)
		for _, side in { "Left", "Right" } do
			rotate(side .. "Arm", armRaise)
			rotate(side .. "ForeArm", math.rad(14) * ease)
			rotate(side .. "UpLeg", -math.rad(10) * ease)
			rotate(side .. "Leg", math.rad(28) * ease)
		end
		targetY = groundY + (hangY - groundY) * ease
	elseif stage == "HangPause" then
		local pose = Rules.pullUpPose(0, rest.strokeStuds)
		rotate("Spine", pose.spineArchAngle)
		for _, side in { "Left", "Right" } do
			rotate(side .. "Arm", pose.armRaiseAngle)
			rotate(side .. "ForeArm", pose.foreArmBendAngle)
			rotate(side .. "UpLeg", -pose.kneeBendAngle * 0.35)
			rotate(side .. "Leg", pose.kneeBendAngle)
		end
		targetY = hangY
	elseif stage == "Loop" then
		local pose = Rules.pullUpPose(u, rest.strokeStuds)
		rotate("Spine", pose.spineArchAngle)
		for _, side in { "Left", "Right" } do
			rotate(side .. "Arm", pose.armRaiseAngle)
			rotate(side .. "ForeArm", pose.foreArmBendAngle)
			rotate(side .. "UpLeg", -pose.kneeBendAngle * 0.35)
			rotate(side .. "Leg", pose.kneeBendAngle)
		end
		targetY = hangY + pose.liftStuds
	elseif stage == "Exit" then
		local t = math.clamp(u, 0, 1)
		local ease = t * t
		local remain = 1 - ease
		rotate("Spine", math.rad(6) * remain)
		for _, side in { "Left", "Right" } do
			rotate(side .. "Arm", -math.rad(165) * remain)
			rotate(side .. "ForeArm", math.rad(14) * remain)
			rotate(side .. "UpLeg", -math.rad(10) * remain)
			rotate(side .. "Leg", math.rad(28) * remain)
		end
		targetY = hangY + (groundY - hangY) * ease
	end
	model:PivotTo(basePivot + Vector3.new(0, targetY - basePivot.Position.Y, 0))
end

local function stepPullUpStage(
	model: Model,
	s: any,
	stage: Rules.PullUpStage,
	u: number,
	enterSec: number,
	period: number,
	exitSec: number
)
	local basePivot = model:GetPivot()
	local rest = s.pullUpRest :: PullUpRest
	local hangY = computePullUpHangY(s.pullUpBarY, s.pullUpFloorY, rest)
	local groundY = basePivot.Position.Y

	if s.pullUpStage ~= stage then
		s.pullUpStage = stage
		s.pullUpStageClip = false
		if stage == "Enter" then
			s.pullUpStageClip = Animation.playClip(model, Rules.PULL_UP_CLIP_ENTER, {
				looped = false,
				targetDurationSec = enterSec,
				restart = true,
			})
		elseif stage == "HangPause" then
			local played = Animation.playClip(model, Rules.PULL_UP_CLIP_LOOP, {
				looped = true,
				fadeTime = 0.08,
			})
			if played then
				Animation.syncLoop(model, 0)
				Animation.setSpeed(model, 0)
				s.pullUpStageClip = true
			end
		elseif stage == "Loop" then
			local played = Animation.playClip(model, Rules.PULL_UP_CLIP_LOOP, {
				looped = true,
				targetDurationSec = period,
				fadeTime = 0.1,
			})
			if played then
				Animation.setSpeed(model, 1)
				s.pullUpStageClip = true
			end
		elseif stage == "Exit" then
			s.pullUpStageClip = Animation.playClip(model, Rules.PULL_UP_CLIP_EXIT, {
				looped = false,
				targetDurationSec = exitSec,
				restart = true,
			})
		end
		if not s.pullUpStageClip then
			Animation.stop(model, 0)
			for _, bone in s.bones do
				bone.Transform = CFrame.identity
			end
		end
	end

	if s.pullUpStageClip then
		local targetY = hangY
		if stage == "Enter" then
			local t = math.clamp(u, 0, 1)
			local ease = 1 - (1 - t) * (1 - t)
			targetY = groundY + (hangY - groundY) * ease
		elseif stage == "HangPause" then
			Animation.syncLoop(model, 0)
			Animation.setSpeed(model, 0)
			targetY = hangY
		elseif stage == "Loop" then
			Animation.syncLoop(model, u)
			targetY = hangY
		elseif stage == "Exit" then
			local t = math.clamp(u, 0, 1)
			local ease = t * t
			targetY = hangY + (groundY - hangY) * ease
		end
		model:PivotTo(basePivot + Vector3.new(0, targetY - basePivot.Position.Y, 0))
	else
		applyProceduralPullUpStage(model, s.bones, rest, basePivot, s.pullUpBarY, s.pullUpFloorY, stage, u)
	end
end

function Gym.animate(state: any, part: BasePart, model: Model, zone: number?, now: number): boolean
	local s = active[model]
	if
		s
		and (
			s.zone ~= zone
			or s.start ~= part:GetAttribute("GymStart")
			or (s.gradeId ~= nil and s.gradeId ~= GradeVisual.sanitizeGradeId(part:GetAttribute("GradeId")))
		)
	then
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
			s.gradeId = GradeVisual.sanitizeGradeId(part:GetAttribute("GradeId"))
			for _ = 1, 2 do
				local prop = template:Clone()
				prop:ScaleTo(prop:GetScale() * (model:GetAttribute("BossScale") or 1) * 7.26 / 4.2)
				applyGradeEquipmentSkin(prop, s.gradeId)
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
			local scaleMult = if propType == "Barbell"
				then BossCutsceneRules.computeWorkoutBarbellBaseScale(model:GetAttribute("BossScale"))
				else BossCutsceneRules.computePenKettlebellScale(model:GetAttribute("BossScale"))
			pcall(function()
				prop:ScaleTo(prop:GetScale() * scaleMult)
			end)
			s.gradeId = GradeVisual.sanitizeGradeId(part:GetAttribute("GradeId"))
			applyGradeEquipmentSkin(prop, s.gradeId)
			if propType == "Barbell" then
				prop:SetAttribute("GymBarbellMaxLength", BossCutsceneRules.BARBELL_PEN_MAX_LENGTH_STUDS)
			end
			prop.Parent = state.folder
			table.insert(s.weights, prop)
			local floorY = resolveGroundTopY(state.base)
			s.bind = if propType == "Barbell"
				then Grip.bindBarbell(model, prop, floorY)
				else Grip.bindKettlebell(model, prop, floorY)
			if not Animation.playClip(model, clip, { looped = true, targetDurationSec = period }) then
				Gym.release(model)
				active[model] = { zone = zone, start = start, weights = {}, ground = {}, bones = {}, failed = true }
				return false
			end
			s.ground = state.ground[zone]
			setPairHidden(s.ground, true)
		elseif propType == "PullUpBar" then
			for _, bone in model:GetDescendants() do
				if bone:IsA("Bone") then
					bone.Transform = CFrame.identity
					if bone.Name:match("mixamorig:") then
						s.bones[bone.Name:gsub("^.*:", "")] = bone
					end
				end
			end
			s.pullUpRest = calibratePullUpRest(model, s.bones, model:GetPivot())
			s.pullUpGrip = Grip.bindPullUp(model)
			s.pullUpBarY = resolvePullUpBarWorldY(state.ground[zone], resolveGroundTopY(state.base))
			s.pullUpFloorY = resolveGroundTopY(state.base) or 0
			s.pullUpActive = true
			s.arrivedAt = now
			s.pullUpStage = nil
			s.pullUpStageClip = false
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
	if s.pullUpActive and s.pullUpRest then
		local gymEnd = part:GetAttribute("GymEnd")
		local endAt = if isFiniteNumber(gymEnd) then gymEnd else start + duration
		local enterAttr = part:GetAttribute("GymEnterSec")
		local hangAttr = part:GetAttribute("GymHangSec")
		local exitAttr = part:GetAttribute("GymExitSec")
		local enterSec = if isFiniteNumber(enterAttr) and enterAttr > 0 then enterAttr else Rules.PULL_UP_ENTER_SEC
		local hangSec = if isFiniteNumber(hangAttr) and hangAttr >= 0 then hangAttr else Rules.PULL_UP_HANG_PAUSE_SEC
		local exitSec = if isFiniteNumber(exitAttr) and exitAttr > 0 then exitAttr else Rules.PULL_UP_EXIT_SEC
		local stage, pullRep, pullU =
			Rules.pullUpStage(now, s.arrivedAt or now, endAt, enterSec, hangSec, exitSec, period)
		if stage == "Done" then
			Gym.release(model)
			return false
		end
		stepPullUpStage(model, s, stage, pullU, enterSec, period, exitSec)
		if stage == "HangPause" or stage == "Loop" then
			mirrorPullUpArm(s.pullUpRest.mirror, model:GetPivot().RightVector)
		end
		local pair = state.ground[zone]
		local bar = pair and pair[1] and pair[1]:FindFirstChild("TopBar", true)
		if s.pullUpGrip and bar and bar:IsA("BasePart") then
			local reach = 1
			for _, side in { "Left", "Right" } do
				local arm = s.bones[side .. "Arm"]
				local elbow = s.bones[side .. "ForeArm"]
				local hand = s.bones[side .. "Hand"]
				if arm and elbow and hand then
					local length = elbow.Position.Magnitude + hand.Position.Magnitude
					local rise = (elbow.TransformedWorldCFrame * hand.CFrame).Y - arm.TransformedWorldCFrame.Y
					reach = math.min(reach, Rules.pullUpGripWeight(stage, rise, length))
				end
			end
			-- A small recoil after catching the bar must not reopen the fingers.
			if stage == "Enter" then
				reach = math.max(s.lastGripWeight or 0, reach)
			elseif stage == "Exit" then
				reach = math.min(s.lastGripWeight or 1, reach)
			end
			s.lastGripWeight = reach
			s.pullUpGrip(bar, reach)
		end
		if stage == "Loop" and s.last ~= pullRep and pullU >= 0.5 then
			s.last = pullRep
			local pos = model:GetPivot().Position
			local camera = workspace.CurrentCamera
			local cue = part:GetAttribute("GymSfx")
			if cue and cue ~= "" and camera and (camera.CFrame.Position - pos).Magnitude < 42 then
				Sound.playCue(cue, { position = pos, volumeMult = 0.13 })
			end
		end
		return true
	elseif s.procedural then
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
