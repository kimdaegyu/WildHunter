--!strict
-- Thin client VFX driver. Resolves prefabs under ReplicatedStorage/Assets/VFX/<vfxName> and falls back to pooled,
-- lightweight whitebox bursts (ParticleEmitter / flat ring / Trail) when a prefab is not dropped yet. Missing folders
-- or prefabs are never warned about. Budgets (Reduced VFX + Touch) come from the pure VfxContractRules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local InputMode = require(ReplicatedStorage.Core.InputMode)
local VfxContractRules = require(ReplicatedStorage.Shared.Rules.VfxContractRules)
local ClientSettingsStore = require(script.Parent.ClientSettingsStore)

local VfxManager = {}

export type PlayOptions = {
	color: Color3?,
}

type Preset = {
	color: Color3,
	count: number,
	size: number,
	speed: number,
	ringDiameter: number?,
	gravity: number?,
	upward: boolean?,
}

type EmitRequest = {
	emitter: ParticleEmitter,
	count: number,
}

type Burst = {
	release: () -> (),
	done: boolean,
}

type TrailState = {
	trail: Trail,
	extras: { Instance },
	destroying: RBXScriptConnection?,
	vfxName: string,
}

type AuraState = {
	gradeId: number,
	instances: { Instance },
	destroying: RBXScriptConnection?,
}

local ASSETS_FOLDER = "Assets"
local VFX_FOLDER = "VFX"
local RUNTIME_FOLDER = "WildHunterClientVfx"
local MAX_POOL = 32
local SAFETY_PAD_SEC = 0.35
local FAR_AWAY = CFrame.new(0, -5000, 0)

local WHITE = Color3.fromRGB(255, 255, 255)

local PRESETS: { [string]: Preset } = {
	VFX_Hit_Normal = { color = Color3.fromRGB(255, 236, 190), count = 6, size = 0.5, speed = 14 },
	VFX_Hit_Crit = { color = Color3.fromRGB(255, 196, 60), count = 12, size = 0.7, speed = 18 },
	VFX_Hit_WeakPoint = { color = Color3.fromRGB(255, 90, 70), count = 14, size = 0.8, speed = 20, ringDiameter = 4 },
	VFX_Boss_PartBreak = {
		color = Color3.fromRGB(255, 140, 40),
		count = 30,
		size = 1.1,
		speed = 26,
		ringDiameter = 9,
		gravity = 40,
	},
	-- Restraint-seal shatter bursts (the live seals themselves are server-side BreakFx; these are whitebox fallbacks).
	VFX_Seal_HeadCrown = {
		color = Color3.fromRGB(250, 204, 21),
		count = 22,
		size = 0.8,
		speed = 18,
		ringDiameter = 6,
		gravity = 24,
		upward = true,
	},
	VFX_Seal_BackChains = {
		color = Color3.fromRGB(220, 38, 38),
		count = 24,
		size = 0.9,
		speed = 20,
		ringDiameter = 7,
		gravity = 36,
	},
	VFX_Seal_TailShackle = {
		color = Color3.fromRGB(34, 211, 238),
		count = 20,
		size = 1.0,
		speed = 14,
		ringDiameter = 6,
		gravity = 8,
	},
	VFX_Player_Hit = { color = Color3.fromRGB(255, 80, 80), count = 8, size = 0.6, speed = 12 },
	VFX_Player_LaunchDust = {
		color = Color3.fromRGB(190, 175, 150),
		count = 14,
		size = 1.4,
		speed = 10,
		ringDiameter = 7,
		gravity = -4,
		upward = true,
	},
	VFX_Telegraph_Circle = { color = Color3.fromRGB(255, 70, 50), count = 0, size = 1, speed = 0, ringDiameter = 10 },
	VFX_Telegraph_Cone = { color = Color3.fromRGB(255, 70, 50), count = 0, size = 1, speed = 0, ringDiameter = 8 },
	VFX_Telegraph_Line = { color = Color3.fromRGB(255, 70, 50), count = 0, size = 1, speed = 0, ringDiameter = 6 },
	VFX_Cage_Open = {
		color = Color3.fromRGB(255, 232, 150),
		count = 24,
		size = 0.9,
		speed = 16,
		ringDiameter = 7,
		upward = true,
	},
	VFX_Facility_Upgrade = {
		color = Color3.fromRGB(120, 255, 170),
		count = 28,
		size = 0.8,
		speed = 12,
		ringDiameter = 12,
		upward = true,
		gravity = -6,
	},
	VFX_Dummy_HitSpark = { color = Color3.fromRGB(255, 255, 210), count = 5, size = 0.4, speed = 12 },
	VFX_Warp_Portal = {
		color = Color3.fromRGB(150, 120, 255),
		count = 26,
		size = 0.9,
		speed = 14,
		ringDiameter = 8,
		upward = true,
	},
	VFX_CarryCage_AutoReturn = {
		color = Color3.fromRGB(255, 220, 120),
		count = 16,
		size = 0.8,
		speed = 12,
		ringDiameter = 5,
		upward = true,
	},
}

local GRADE_COLORS: { Color3 } = {
	Color3.fromRGB(190, 190, 190),
	Color3.fromRGB(110, 220, 120),
	Color3.fromRGB(90, 160, 255),
	Color3.fromRGB(190, 110, 255),
	Color3.fromRGB(255, 190, 60),
}

local TRAIL_COLORS: { [string]: Color3 } = {
	VFX_Weapon_Trail_Greatsword = Color3.fromRGB(220, 235, 255),
	VFX_Weapon_Trail_Hammer = Color3.fromRGB(255, 200, 140),
	VFX_Weapon_Trail_DualBlades = Color3.fromRGB(170, 255, 230),
	VFX_Weapon_Trail_Staff = Color3.fromRGB(200, 160, 255),
}

local entriesByName: { [string]: VfxContractRules.VfxManifestEntry } = {}
for _, item in VfxContractRules.defaultZone1VfxManifest() do
	entriesByName[item.vfxName] = item
end

local emitterPool: { Part } = {}
local ringPool: { Part } = {}
local activeBursts: { [Burst]: boolean } = {}
local activeCount = 0
local lastSpawnAt: { [string]: number } = {}
local trails: { [Model]: TrailState } = {}
local auras: { [Model]: AuraState } = {}
local runtimeFolder: Folder? = nil
local cachedBudget: VfxContractRules.VfxBudget? = nil
local cachedReduced = false
local cachedMobile = false

local function finiteVector(position: Vector3): boolean
	local x, y, z = position.X, position.Y, position.Z
	return x == x and y == y and z == z and math.abs(x) < 1e6 and math.abs(y) < 1e6 and math.abs(z) < 1e6
end

local function currentBudget(): VfxContractRules.VfxBudget
	local reduced = ClientSettingsStore.get().reducedVfx
	local mobile = InputMode.get() == "Touch"
	local budget = cachedBudget
	if budget == nil or reduced ~= cachedReduced or mobile ~= cachedMobile then
		budget = VfxContractRules.computeBudget(reduced, mobile)
		cachedBudget = budget
		cachedReduced = reduced
		cachedMobile = mobile
	end
	return budget :: VfxContractRules.VfxBudget
end

local function getRuntimeFolder(): Folder
	local folder = runtimeFolder
	if folder ~= nil and folder.Parent ~= nil then
		return folder
	end
	local existing = Workspace:FindFirstChild(RUNTIME_FOLDER)
	if existing ~= nil and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = RUNTIME_FOLDER
		folder.Parent = Workspace
	end
	runtimeFolder = folder
	return folder :: Folder
end

-- Prefab lookup never yields and never warns; the folder is optional until artists drop assets.
local function findPrefab(vfxName: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild(ASSETS_FOLDER)
	if assets == nil then
		return nil
	end
	local folder = assets:FindFirstChild(VFX_FOLDER)
	if folder == nil then
		return nil
	end
	return folder:FindFirstChild(vfxName)
end

local function configureInertPart(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

local function makeCarrier(): Part
	local part = Instance.new("Part")
	part.Name = "VfxCarrier"
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Transparency = 1
	configureInertPart(part)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Burst"
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.LightEmission = 0.6
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Parent = part
	return part
end

local function makeRing(): Part
	local ring = Instance.new("Part")
	ring.Name = "VfxRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Size = Vector3.new(0.15, 1, 1)
	ring.Transparency = 1
	configureInertPart(ring)
	return ring
end

local function takeFromPool(pool: { Part }, make: () -> Part): Part
	local part = table.remove(pool)
	if part ~= nil then
		return part
	end
	return make()
end

local function returnToPool(pool: { Part }, part: Part)
	part.Parent = nil
	part.CFrame = FAR_AWAY
	if #pool < MAX_POOL then
		table.insert(pool, part)
	else
		part:Destroy()
	end
end

local function finishBurst(burst: Burst)
	if burst.done then
		return
	end
	burst.done = true
	if activeBursts[burst] then
		activeBursts[burst] = nil
		activeCount = math.max(0, activeCount - 1)
	end
	burst.release()
end

local function registerBurst(burst: Burst, lifetimeSec: number)
	activeBursts[burst] = true
	activeCount += 1
	task.delay(lifetimeSec + SAFETY_PAD_SEC, finishBurst, burst)
end

local function lifetimeRange(seconds: number): NumberRange
	return NumberRange.new(math.max(0.05, seconds * 0.6), math.max(0.05, seconds))
end

local function spawnWhitebox(
	preset: Preset,
	entry: VfxContractRules.VfxManifestEntry,
	cframe: CFrame,
	budget: VfxContractRules.VfxBudget,
	color: Color3
): boolean
	local scaled =
		VfxContractRules.scaleParticleParams(0, preset.count, entry.defaultLifetimeSec, budget, entry.essential)
	local diameter = preset.ringDiameter
	local wantsRing = diameter ~= nil and (scaled.enabled or preset.count == 0)
	if not scaled.enabled and not wantsRing then
		return false
	end
	local lifetimeSec = if scaled.lifetimeSec > 0
		then scaled.lifetimeSec
		else entry.defaultLifetimeSec * budget.lifetimeScale

	local carrier: Part? = nil
	local ring: Part? = nil
	local tween: Tween? = nil
	local folder = getRuntimeFolder()

	if scaled.enabled then
		local part = takeFromPool(emitterPool, makeCarrier)
		local emitter = part:FindFirstChildOfClass("ParticleEmitter")
		if emitter == nil then
			part:Destroy()
			return false
		end
		part.CFrame = cframe
		emitter.Color = ColorSequence.new(color)
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, preset.size),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.7, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = lifetimeRange(lifetimeSec)
		emitter.Speed = NumberRange.new(preset.speed * 0.5, preset.speed)
		emitter.Acceleration = Vector3.new(0, -(preset.gravity or 0), 0)
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.SpreadAngle = if preset.upward == true then Vector2.new(55, 55) else Vector2.new(180, 180)
		emitter.Rate = 0
		emitter.Enabled = false
		part.Parent = folder
		carrier = part
		emitter:Emit(scaled.burstCount)
	end

	if wantsRing and diameter ~= nil then
		local part = takeFromPool(ringPool, makeRing)
		part.Color = color
		part.Transparency = 0.45
		part.Size = Vector3.new(0.15, diameter * 0.2, diameter * 0.2)
		part.CFrame = cframe * CFrame.Angles(0, 0, math.pi / 2)
		part.Parent = folder
		ring = part
		local created = TweenService:Create(
			part,
			TweenInfo.new(math.max(0.1, lifetimeSec), Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.15, diameter, diameter), Transparency = 1 }
		)
		tween = created
		created:Play()
	end

	local burst: Burst
	burst = {
		done = false,
		release = function()
			if tween ~= nil then
				tween:Cancel()
				tween:Destroy()
				tween = nil
			end
			if carrier ~= nil then
				returnToPool(emitterPool, carrier)
				carrier = nil
			end
			if ring ~= nil then
				returnToPool(ringPool, ring)
				ring = nil
			end
		end,
	}
	registerBurst(burst, lifetimeSec)
	return true
end

local function readNumberAttribute(instance: Instance, name: string): number?
	local value = instance:GetAttribute(name)
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge and value >= 0 then
		return value
	end
	return nil
end

local function scalePrefabEffects(
	root: Instance,
	budget: VfxContractRules.VfxBudget,
	essential: boolean
): ({ EmitRequest }, number)
	local emits: { EmitRequest } = {}
	local longest = 0
	local nodes = root:GetDescendants()
	table.insert(nodes, root)
	for _, node in nodes do
		if node:IsA("BasePart") then
			configureInertPart(node)
		elseif node:IsA("ParticleEmitter") then
			local baseBurst = readNumberAttribute(node, "EmitCount") or 0
			local scaled =
				VfxContractRules.scaleParticleParams(node.Rate, baseBurst, node.Lifetime.Max, budget, essential)
			node.Rate = scaled.rate
			node.Lifetime = NumberRange.new(node.Lifetime.Min * budget.lifetimeScale, scaled.lifetimeSec)
			if not scaled.enabled then
				node.Enabled = false
			end
			if scaled.burstCount > 0 then
				table.insert(emits, { emitter = node, count = scaled.burstCount })
			end
			longest = math.max(longest, scaled.lifetimeSec)
		elseif node:IsA("Trail") then
			node.Lifetime = node.Lifetime * budget.lifetimeScale
			longest = math.max(longest, node.Lifetime)
		end
	end
	return emits, longest
end

local function spawnPrefab(
	prefab: Instance,
	entry: VfxContractRules.VfxManifestEntry,
	cframe: CFrame,
	budget: VfxContractRules.VfxBudget
): boolean
	local clone = prefab:Clone()
	local emits, longest = scalePrefabEffects(clone, budget, entry.essential)
	if clone:IsA("Model") then
		clone:PivotTo(cframe)
	elseif clone:IsA("BasePart") then
		clone.CFrame = cframe
	end
	local authored = readNumberAttribute(clone, "LifetimeSec")
	local lifetimeSec = math.max(longest, (authored or entry.defaultLifetimeSec) * budget.lifetimeScale)
	clone.Parent = getRuntimeFolder()
	for _, request in emits do
		request.emitter:Emit(request.count)
	end
	local burst: Burst
	burst = {
		done = false,
		release = function()
			clone:Destroy()
		end,
	}
	registerBurst(burst, lifetimeSec)
	return true
end

-- Plays a one-shot VFX at a world CFrame. Returns false when throttled, budgeted out, unknown, or invalid.
function VfxManager.playAt(vfxName: string, cframe: CFrame, options: PlayOptions?): boolean
	local entry = entriesByName[vfxName]
	if entry == nil or typeof(cframe) ~= "CFrame" or not finiteVector(cframe.Position) then
		return false
	end
	local budget = currentBudget()
	if not entry.essential and not budget.allowNonEssential then
		return false
	end
	local now = os.clock()
	if
		VfxContractRules.shouldThrottleSpawn(
			activeCount,
			budget.maxConcurrentBursts,
			lastSpawnAt[vfxName],
			now,
			entry.minCooldownSec
		)
	then
		return false
	end
	local spawned = false
	local prefab = findPrefab(vfxName)
	if prefab ~= nil then
		spawned = spawnPrefab(prefab, entry, cframe, budget)
	else
		local preset = PRESETS[vfxName]
		if preset ~= nil then
			local color = if options ~= nil and options.color ~= nil then options.color else preset.color
			spawned = spawnWhitebox(preset, entry, cframe, budget, color)
		end
	end
	if spawned then
		lastSpawnAt[vfxName] = now
	end
	return spawned
end

local function destroyAll(instances: { Instance })
	for _, instance in instances do
		instance:Destroy()
	end
	table.clear(instances)
end

local function stopTrailState(character: Model, state: TrailState, immediate: boolean)
	if trails[character] == state then
		trails[character] = nil
	end
	if state.destroying ~= nil then
		state.destroying:Disconnect()
		state.destroying = nil
	end
	state.trail.Enabled = false
	if immediate then
		state.trail:Destroy()
		destroyAll(state.extras)
		return
	end
	local fade = state.trail.Lifetime + 0.1
	task.delay(fade, function()
		state.trail:Destroy()
		destroyAll(state.extras)
	end)
end

local function findTrailAttachments(character: Model): (Attachment?, Attachment?, { Instance })
	local startAttachment = character:FindFirstChild("TrailStart", true)
	local endAttachment = character:FindFirstChild("TrailEnd", true)
	if
		startAttachment ~= nil
		and endAttachment ~= nil
		and startAttachment:IsA("Attachment")
		and endAttachment:IsA("Attachment")
	then
		return startAttachment, endAttachment, {}
	end
	-- Whitebox characters have no authored weapon rig; sweep a ribbon from the swinging hand instead.
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if hand == nil or not hand:IsA("BasePart") then
		return nil, nil, {}
	end
	local a = Instance.new("Attachment")
	a.Name = "WildHunterTrailA"
	a.Position = Vector3.new(0, -0.2, 0)
	a.Parent = hand
	local b = Instance.new("Attachment")
	b.Name = "WildHunterTrailB"
	b.Position = Vector3.new(0, -3.2, 0)
	b.Parent = hand
	return a, b, { a, b }
end

local function buildTrail(character: Model, vfxName: string, budget: VfxContractRules.VfxBudget): TrailState?
	local a, b, extras = findTrailAttachments(character)
	if a == nil or b == nil then
		return nil
	end
	local trail: Trail? = nil
	local prefab = findPrefab(vfxName)
	if prefab ~= nil then
		local source = if prefab:IsA("Trail") then prefab else prefab:FindFirstChildWhichIsA("Trail", true)
		if source ~= nil then
			trail = source:Clone()
		end
	end
	if trail == nil then
		local created = Instance.new("Trail")
		created.Color = ColorSequence.new(TRAIL_COLORS[vfxName] or WHITE)
		created.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		created.LightEmission = 0.5
		created.MinLength = 0.1
		created.FaceCamera = true
		created.Lifetime = entriesByName[vfxName].defaultLifetimeSec
		trail = created
	end
	local built = trail :: Trail
	built.Lifetime = built.Lifetime * budget.lifetimeScale
	built.Attachment0 = a
	built.Attachment1 = b
	built.Enabled = true
	built.Parent = a.Parent
	return { trail = built, extras = extras, destroying = nil, vfxName = vfxName }
end

-- Toggles the weapon swing ribbon for a character. Trails are non-essential and vanish under Reduced VFX.
function VfxManager.setWeaponTrail(character: Model?, weaponType: string, active: boolean)
	if character == nil or typeof(character) ~= "Instance" or not character:IsA("Model") then
		return
	end
	local existing = trails[character]
	if not active then
		if existing ~= nil then
			stopTrailState(character, existing, false)
		end
		return
	end
	local budget = currentBudget()
	if not budget.allowNonEssential then
		if existing ~= nil then
			stopTrailState(character, existing, true)
		end
		return
	end
	local vfxName = VfxContractRules.resolveWeaponTrailVfx(weaponType)
	if existing ~= nil then
		if existing.vfxName == vfxName and existing.trail.Parent ~= nil then
			existing.trail.Enabled = true
			return
		end
		stopTrailState(character, existing, true)
	end
	local state = buildTrail(character, vfxName, budget)
	if state == nil then
		return
	end
	state.destroying = character.Destroying:Connect(function()
		stopTrailState(character, state, true)
	end)
	trails[character] = state
end

local function findCageOrigin(cageModel: Model): Instance?
	local origin = cageModel:FindFirstChild("VFX_Origin", true)
	if origin ~= nil and (origin:IsA("Attachment") or origin:IsA("BasePart")) then
		return origin
	end
	local primary = cageModel.PrimaryPart or cageModel:FindFirstChildWhichIsA("BasePart", true)
	if primary == nil then
		return nil
	end
	local created = Instance.new("Attachment")
	created.Name = "VFX_Origin"
	created.Parent = primary
	return created
end

local function addAuraInstances(
	host: Instance,
	gradeId: number,
	vfxName: string,
	budget: VfxContractRules.VfxBudget
): { Instance }
	local created: { Instance } = {}
	local prefab = findPrefab(vfxName)
	if prefab ~= nil then
		local sources: { Instance } = {}
		if prefab:IsA("ParticleEmitter") or prefab:IsA("Light") then
			table.insert(sources, prefab)
		end
		for _, node in prefab:GetDescendants() do
			if node:IsA("ParticleEmitter") or node:IsA("Light") then
				table.insert(sources, node)
			end
		end
		for _, source in sources do
			local clone = source:Clone()
			if clone:IsA("ParticleEmitter") then
				local scaled = VfxContractRules.scaleParticleParams(clone.Rate, 0, clone.Lifetime.Max, budget, false)
				clone.Rate = scaled.rate
				clone.Lifetime = NumberRange.new(clone.Lifetime.Min * budget.lifetimeScale, scaled.lifetimeSec)
			end
			clone.Parent = host
			table.insert(created, clone)
		end
		return created
	end
	local color = GRADE_COLORS[math.clamp(gradeId, 1, #GRADE_COLORS)]
	local scaled = VfxContractRules.scaleParticleParams(5 + gradeId * 2, 0, 2.0, budget, false)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "WildHunterCageAura"
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.5
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.6) })
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = lifetimeRange(scaled.lifetimeSec)
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = scaled.rate
	emitter.Parent = host
	table.insert(created, emitter)
	local light = Instance.new("PointLight")
	light.Name = "WildHunterCageGlow"
	light.Color = color
	light.Brightness = 0.6 + gradeId * 0.2
	light.Range = 6 + gradeId
	light.Parent = host
	table.insert(created, light)
	return created
end

local function detachAura(cageModel: Model)
	local state = auras[cageModel]
	if state == nil then
		return
	end
	auras[cageModel] = nil
	if state.destroying ~= nil then
		state.destroying:Disconnect()
		state.destroying = nil
	end
	destroyAll(state.instances)
end

local function buildAura(cageModel: Model, gradeId: number): boolean
	local budget = currentBudget()
	if not budget.allowNonEssential then
		return false
	end
	local origin = findCageOrigin(cageModel)
	if origin == nil then
		return false
	end
	local vfxName = VfxContractRules.resolveCageAuraVfx(gradeId)
	local state: AuraState = {
		gradeId = gradeId,
		instances = addAuraInstances(origin, gradeId, vfxName, budget),
		destroying = cageModel.Destroying:Connect(function()
			detachAura(cageModel)
		end),
	}
	auras[cageModel] = state
	return true
end

-- Attaches a persistent grade aura to a Capture Cage. Returns a detach function. Replaces any previous aura.
function VfxManager.attachCageAura(cageModel: Model, gradeId: number): () -> ()
	if typeof(cageModel) ~= "Instance" or not cageModel:IsA("Model") then
		return function() end
	end
	local safeGrade = tonumber(string.match(VfxContractRules.resolveCageAuraVfx(gradeId), "%d+$")) or 1
	detachAura(cageModel)
	if not buildAura(cageModel, safeGrade) then
		-- Remember the grade so a later settings refresh can bring the aura back when Reduced VFX is turned off.
		auras[cageModel] = {
			gradeId = safeGrade,
			instances = {},
			destroying = cageModel.Destroying:Connect(function()
				detachAura(cageModel)
			end),
		}
	end
	return function()
		detachAura(cageModel)
	end
end

-- Re-applies Reduced VFX / input-mode budgets to live trails and cage auras.
function VfxManager.refreshSettings()
	cachedBudget = nil
	local budget = currentBudget()
	if not budget.allowNonEssential then
		for character, state in table.clone(trails) do
			stopTrailState(character, state, true)
		end
	end
	for cageModel, state in table.clone(auras) do
		local gradeId = state.gradeId
		detachAura(cageModel)
		if cageModel.Parent ~= nil then
			if not buildAura(cageModel, gradeId) then
				auras[cageModel] = {
					gradeId = gradeId,
					instances = {},
					destroying = cageModel.Destroying:Connect(function()
						detachAura(cageModel)
					end),
				}
			end
		end
	end
end

-- Destroys every live burst, trail, and aura and empties the pools.
function VfxManager.cleanup()
	for burst in table.clone(activeBursts) do
		finishBurst(burst)
	end
	table.clear(activeBursts)
	activeCount = 0
	for character, state in table.clone(trails) do
		stopTrailState(character, state, true)
	end
	for cageModel in table.clone(auras) do
		detachAura(cageModel)
	end
	for _, part in emitterPool do
		part:Destroy()
	end
	for _, part in ringPool do
		part:Destroy()
	end
	table.clear(emitterPool)
	table.clear(ringPool)
	table.clear(lastSpawnAt)
	if runtimeFolder ~= nil then
		runtimeFolder:Destroy()
		runtimeFolder = nil
	end
	cachedBudget = nil
end

return VfxManager
