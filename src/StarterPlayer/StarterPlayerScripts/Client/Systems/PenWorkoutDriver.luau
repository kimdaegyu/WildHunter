--!strict
local RS = game:GetService("ReplicatedStorage")
local Animation = require(RS.Core.AnimationDriver)
local Rules = require(RS.Shared.Rules.PenWorkoutRules)
local Collision = require(RS.Shared.Rules.PenCollisionRules)
local Pen = require(RS.Shared.Rules.PenWorldRules)
local Grip = require(script.Parent.BossCutsceneDriver)
local Sound = require(script.Parent.SoundManager)
local Gym = {}
local plots: { [Model]: any } = {}
local active: { [Model]: any } = {}

function Gym.release(visual: Model)
	local state = active[visual]
	if not state then
		return
	end
	active[visual] = nil
	for _, part in state.weights do
		part:Destroy()
	end
	for _, prop in state.ground do
		if prop.Parent then
			for _, p in prop:GetDescendants() do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = 0
				end
			end
		end
	end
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

local function build(plot: any, pivot: CFrame): any
	local template = RS:FindFirstChild("PenDumbbell")
	if not template or not template:IsA("Model") then
		return nil
	end
	local zones = {}
	for i = 1, 7 do
		local key = if i <= 4 then "PenWorkout_Dumbbell" .. i else "PenWorkout_Squat" .. (i - 4)
		local anchor = plot.ground:FindFirstChild(key)
		if not anchor or not anchor:IsA("Attachment") then
			return nil
		end
		local p = pivot:PointToObjectSpace(anchor.WorldPosition)
		zones[i] = { x = p.X, z = p.Z, radius = 5.0 }
	end
	local folder = Instance.new("Folder")
	folder.Name = "GymEquipment"
	folder.Parent = plot.model
	local ground = {}
	for i = 1, 4 do
		local pair = {}
		for _, side in { -1, 1 } do
			local prop = template:Clone()
			prop:PivotTo(
				pivot * CFrame.new(zones[i].x, 0.76, zones[i].z + side * 2.4) * CFrame.Angles(0, math.pi / 2, 0)
			)
			prop.Parent = folder
			table.insert(pair, prop)
		end
		ground[i] = pair
	end
	local state = { folder = folder, ground = ground, zones = zones, nextSolve = 0, base = plot.ground }
	plots[plot.model] = state
	return state
end

-- Project a destination out of a blocked circle, and steer around obstacles on approach.
local function steer(agent: any, zones: any, own: number?, radius: number)
	local tx, tz = agent.targetX, agent.targetZ
	local nearest = math.huge
	local outX, outZ = tx, tz
	for i, z in zones do
		if i == own then
			continue
		end
		local dx, dz = z.x - agent.x, z.z - agent.z
		local vx, vz = tx - agent.x, tz - agent.z
		local len = math.sqrt(vx * vx + vz * vz)
		if len < 0.01 then
			break
		end
		local along = (dx * vx + dz * vz) / len
		local cross = (dx * vz - dz * vx) / len
		local gap = z.radius + radius * 0.75 + 0.6
		if along > 0 and along <= len + gap and math.abs(cross) < gap and along < nearest then
			nearest = along
			-- Prefer the central aisle between columns for vertical routes.
			local side = if cross >= 0 then 1 else -1
			if math.abs(vz) > math.abs(vx) then
				side = if (z.x - 4) * vz > 0 then 1 else -1
			end
			outX = z.x - side * vz / len * gap
			outZ = z.z + side * vx / len * gap
		end
	end
	return outX, outZ
end

function Gym.prepare(plot: any, pivot: CFrame, now: number, clearance: number): any
	local state = plots[plot.model]
	if state and (state.base ~= plot.ground or not state.folder.Parent) then
		Gym.clear(plot)
		state = nil
	end
	if not state then
		state = build(plot, pivot)
	end
	if not state or now < state.nextSolve then
		return state
	end
	state.nextSolve = now + 0.1
	local bodies = {}
	local agents = {}
	for part, c in plot.companions do
		local agent = c.agent
		if not agent or c.cutsceneHold or c.hatchPopElapsed then
			continue
		end
		local zone = part:GetAttribute("GymPoint")
		local fixed = zone
			and now >= (part:GetAttribute("GymStart") or math.huge)
			and now < (part:GetAttribute("GymEnd") or 0)
		local b = Pen.computeAgentRoamBounds(plot.rawBoundsMin, plot.rawBoundsMax, c.bodyRadius, clearance)
		local radius = math.min(c.bodyRadius, if c.isBoss then 6.4 else 3.5)
		if fixed then
			agent.x = state.zones[zone].x
			agent.z = state.zones[zone].z
		end
		table.insert(bodies, {
			x = agent.x,
			z = agent.z,
			radius = radius,
			fixed = fixed == true,
			minX = b.minX,
			maxX = b.maxX,
			minZ = b.minZ,
			maxZ = b.maxZ,
			zone = zone,
		})
		table.insert(agents, agent)
		if not zone and agent.state == "Walk" then
			for _, z in state.zones do
				if (agent.targetX - z.x) ^ 2 + (agent.targetZ - z.z) ^ 2 < (radius * 0.75 + z.radius) ^ 2 then
					agent.state = "Idle"
					agent.waitRemaining = 0.1
					break
				end
			end
		end
	end
	Collision.resolve(bodies, state.zones)
	for i, b in bodies do
		agents[i].x = b.x
		agents[i].z = b.z
	end
	return state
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
	local zone = state and state.zones[own]
	if zone and start and now < (part:GetAttribute("GymEnd") or 0) then
		if now >= start then
			agent.x = zone.x
			agent.z = zone.z
			agent.yaw = if own <= 4 then math.pi / 2 else 0
			agent.bobY = 0
			agent.state = "Idle"
			agent.waitRemaining = 0
			return agent, own
		end
		agent.targetX = zone.x
		agent.targetZ = zone.z
		agent.state = "Walk"
		local distance = math.sqrt((agent.x - zone.x) ^ 2 + (agent.z - zone.z) ^ 2)
		agent.speed = math.clamp(distance / math.max(0.1, start - now - 1), 4, 12)
		if distance < 1 then
			agent.state = "Idle"
			agent.waitRemaining = 2
		end
	else
		own = nil
	end
	local tx, tz = agent.targetX, agent.targetZ
	local walking = agent.state == "Walk"
	if state and walking then
		agent.targetX, agent.targetZ = steer(agent, state.zones, own, math.min(radius, 6.4))
	end
	local nextAgent = Pen.stepWanderAgent(agent, bounds, dt, rng, cfg)
	if walking then
		nextAgent.targetX = tx
		nextAgent.targetZ = tz
	end
	return nextAgent, nil
end

-- Procedural articulated squat on the imported Mixamo skeleton. Keep the planted ankle fixed.
local function squat(bones: any, frame: CFrame, u: number)
	local bend = math.sin(math.pi * u) ^ 2
	local thigh = math.rad(62) * bend
	local shin = math.rad(34) * bend
	local right = frame.RightVector
	local function rotate(name: string, angle: number)
		local b = bones[name]
		if b then
			b.Transform = CFrame.fromAxisAngle(b.WorldCFrame:VectorToObjectSpace(right), angle)
		end
	end
	local hip = bones.Hips
	local upper = bones.LeftUpLeg
	local knee = bones.LeftLeg
	local foot = bones.LeftFoot
	if not hip or not upper or not knee or not foot then
		return
	end
	local a = knee.WorldPosition - upper.WorldPosition
	local b = foot.WorldPosition - knee.WorldPosition
	local shift = a
		+ b
		- CFrame.fromAxisAngle(right, thigh):VectorToWorldSpace(a)
		- CFrame.fromAxisAngle(right, -shin):VectorToWorldSpace(b)
	hip.Transform = CFrame.new(hip.WorldCFrame:VectorToObjectSpace(shift))
	rotate("Spine", -0.47 * bend)
	for _, side in { "Left", "Right" } do
		rotate(side .. "UpLeg", thigh)
		rotate(side .. "Leg", -thigh - shin)
		rotate(side .. "Foot", shin)
		rotate(side .. "Arm", 0.55 + 1.05 * bend)
		rotate(side .. "ForeArm", 0.65)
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
	local reps = part:GetAttribute("GymReps")
	local clip = part:GetAttribute("GymClip")
	if not start or not period or not reps or not clip then
		return false
	end
	local phase, rep, u = Rules.phase(now, start, period, reps)
	if phase ~= "Exercise" then
		Gym.release(model)
		return false
	end
	if not s then
		s = { zone = zone, start = start, weights = {}, ground = {}, bones = {}, last = 0 }
		active[model] = s
		if zone <= 4 then
			local template = RS:FindFirstChild("PenDumbbell")
			if not template or not template:IsA("Model") then
				Gym.release(model)
				return false
			end
			for _ = 1, 2 do
				local prop = template:Clone()
				prop:ScaleTo(prop:GetScale() * (model:GetAttribute("BossScale") or 1) * 4.84 / 4.2)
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
			for _, prop in s.ground do
				for _, p in prop:GetDescendants() do
					if p:IsA("BasePart") then
						p.LocalTransparencyModifier = 1
					end
				end
			end
		elseif not Animation.playClip(model, clip, { looped = true, targetDurationSec = period }) then
			Animation.stop(model, 0)
			for _, bone in model:GetDescendants() do
				if bone:IsA("Bone") and bone.Name:match("mixamorig:") then
					s.bones[bone.Name:gsub("^.*:", "")] = bone
				end
			end
			s.procedural = true
		end
	end
	if s.failed then
		return false
	end
	if s.procedural then
		squat(s.bones, model:GetPivot(), u)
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
