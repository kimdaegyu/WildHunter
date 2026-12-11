--!strict
-- Thin B1F–B15F runtime: whitebox floors, AshWyvern arena, and DungeonRuntimeDomain.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnimationDriver = require(ReplicatedStorage.Core.AnimationDriver)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local TableData = require(ReplicatedStorage.Core.TableData)
local DungeonTableLoader = require(ReplicatedStorage.Shared.Config.DungeonTableLoader)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local MobMotionCodec = require(ReplicatedStorage.Shared.Util.MobMotionCodec)
local AnimationContractRules = require(ReplicatedStorage.Shared.Rules.AnimationContractRules)
local BossCombatFSM = require(ReplicatedStorage.Shared.Rules.BossCombatFSM)
local BossDropPreviewRules = require(ReplicatedStorage.Shared.Rules.BossDropPreviewRules)
local BossPoseRules = require(ReplicatedStorage.Shared.Rules.BossPoseRules)
local DungeonLayoutRules = require(ReplicatedStorage.Shared.Rules.DungeonLayoutRules)
local LobbyBroadcastRules = require(ReplicatedStorage.Shared.Rules.LobbyBroadcastRules)
local DataConfig = require(script.Parent.Parent.Core.DataConfig)
local VfxContractRules = require(ReplicatedStorage.Shared.Rules.VfxContractRules)
local PrefabRegistry = require(script.Parent.Parent.Core.PrefabRegistry)
local DungeonRuntimeDomain = require(script.Parent.Parent.Domain.DungeonRuntimeDomain)
local FieldMobDomain = require(script.Parent.Parent.Domain.FieldMobDomain)
local RequestGate = require(script.Parent.Parent.Domain.RequestGate)
local IdleLoopAdapter = require(script.Parent.IdleLoopAdapter)
local EquipmentRuntimeAdapter = require(script.Parent.EquipmentRuntimeAdapter)
local LobbyWhiteboxAdapter = require(script.Parent.LobbyWhiteboxAdapter)
local CheatRuntimeAdapter = require(script.Parent.CheatRuntimeAdapter)

local DungeonRuntimeAdapter = {}

local STEP_SEC = 0.1
local SYNC_SEC = 0.5
local BOSS_HIT_RADIUS = 8
local BARRIER_SEGMENTS = 24
local BARRIER_HEIGHT = 18
local BARRIER_PREFAB_NAME = "Prop_BossArenaBarrier"
local PART_ORDER = { "Head", "Back", "Tail", "Leg" }
local BREAK_FX_NAME = "BreakFx"
-- Head (1.5x) and a broken Back (1.25x) both read as weak-point hits; Tail (1.1x) and an intact Back do not.
local WEAK_POINT_MIN_MULT = 1.25
local TAIL_SWAY_HZ = 2.6
local TAIL_SWAY_RAD = math.rad(14)
local TAIL_SWEEP_SWAY_MULT = 2.4
local CROWN_SPIN_RAD_PER_SEC = 1.8
local LOBBY_RETURN = Vector3.new(0, 4, 28)
local DEFAULT_AUTO_RETURN_DELAY_SEC = 3.0
-- placeBoss looks along +Z; yaw convention: forward = (-sin yaw, -cos yaw).
local BOSS_SPAWN_YAW = math.pi
local BOSS_TURN_RATE = 5
local TINT_STRENGTH = 0.35
local BOSS_CLIP_MARKERS = { "Telegraph", "HitStart", "HitEnd", "MoveStart", "MoveEnd", "SFX" }
local BOSS_LOOPED_CLIP_SUFFIXES = { "_Idle", "_Walk", "_Loop" }

local CRIMSON = Color3.fromRGB(239, 68, 68)
local CYAN = Color3.fromRGB(6, 182, 212)
local DECK_COLOR = Color3.fromRGB(58, 64, 74)
local WALL_COLOR = Color3.fromRGB(42, 46, 54)
local EMERALD = Color3.fromRGB(34, 197, 94)
local AMBER = Color3.fromRGB(245, 158, 11)
local BODY_COLOR = Color3.fromRGB(72, 64, 58)
local HEAD_COLOR = Color3.fromRGB(92, 78, 68)
local TAIL_COLOR = Color3.fromRGB(90, 70, 62)
local BACK_COLOR = Color3.fromRGB(64, 56, 54)
local LEG_COLOR = Color3.fromRGB(78, 68, 60)
local GOLD = Color3.fromRGB(250, 204, 21)
local VIOLET = Color3.fromRGB(167, 94, 255)
local OBSIDIAN = Color3.fromRGB(22, 18, 28)
local SHACKLE_CYAN = Color3.fromRGB(34, 211, 238)
local MIST_COLOR = Color3.fromRGB(46, 24, 72)
local TELEGRAPH_COLOR = Color3.fromRGB(245, 158, 11)
local FIELD_COLOR = Color3.fromRGB(46, 82, 58)
local GUIDE_COLOR = Color3.fromRGB(122, 116, 104)
local STONE_COLOR = Color3.fromRGB(96, 90, 82)

type BreakFxPart = {
	part: BasePart,
	baseTransparency: number,
}

type BreakFxToggle = {
	instance: Instance,
	baseEnabled: boolean,
}

-- Restraint-seal VFX attached to a breakable part. Hidden (never resized) when the part breaks or the boss dies.
type BreakFxVisual = {
	container: Instance,
	parts: { BreakFxPart },
	toggles: { BreakFxToggle },
	spinWeld: Weld?,
	spinBase: CFrame,
	shown: boolean,
}

type BreakVisual = {
	part: BasePart,
	baseTransparency: number,
	fx: BreakFxVisual?,
}

type TailMotor = {
	motor: Motor6D,
	restC0: CFrame,
}

type BodyVisual = {
	part: BasePart,
	baseTransparency: number,
	baseColor: Color3,
}

type TelegraphVisual = {
	pad: BasePart,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	spec: DungeonLayoutRules.TelegraphSpec,
}

type FloorVisual = {
	model: Model,
	layout: DungeonLayoutRules.FloorLayout,
	barrierParts: { BasePart },
	barrierPrefabParts: { BodyVisual },
	bossModel: Model?,
	bossRoot: BasePart?,
	bodyParts: { BodyVisual },
	-- Several BaseParts may share one BreakPartId (e.g. Part_LegL / Part_LegR -> "Leg").
	breakParts: { [string]: { BreakVisual } },
	tailMotors: { TailMotor },
	nameGui: BillboardGui?,
	telegraph: TelegraphVisual?,
	barrierShown: boolean?,
	-- Upright logical boss transform. Pose pitch/roll is layered on top each step so turning never accumulates tilt.
	bossX: number,
	bossRootY: number,
	bossZ: number,
	bossYaw: number,
	lastMovedDistInPattern: number,
	whiteboxBoss: boolean,
	appliedTint: string,
	gateStatusLabel: TextLabel?,
}

export type PlayerMobCleave = {
	attackerX: number,
	attackerZ: number,
	dirX: number,
	dirZ: number,
	range: number,
	halfAngleDeg: number,
	maxTargets: number,
	damage: number,
	isCritical: boolean,
	moveSlot: string,
	hitstopSec: number?,
	cameraShakePreset: string?,
}

export type PlayerBossHit = {
	damage: number,
	stunDamage: number,
	knockdownDamage: number,
	partBreakDamage: number,
	partId: string?,
	isCritical: boolean,
	moveSlot: string,
	hitstopSec: number?,
	cameraShakePreset: string?,
}

export type BossHitTarget = {
	floor: number,
	pos: Vector3,
	hitPos: Vector3,
	bossRadius: number,
}

type PendingRespawn = {
	floor: number,
	destination: string,
}

type DropPresentation = { nameKey: string, gradeId: number }

local started = false
local world: DungeonRuntimeDomain.DungeonWorldState? = nil
local dungeonData: DungeonTableLoader.LoadedDungeonData? = nil
local requestGate: RequestGate.RequestGate<number>? = nil
local actionEvent: RemoteEvent? = nil
local syncEvent: RemoteEvent? = nil
local mobMotionEvent: UnreliableRemoteEvent? = nil
local fieldLootEvent: RemoteEvent? = nil
local lobbyDropBroadcastEvent: RemoteEvent? = nil
local broadcastMinGrade = 4
local cagePresentation: { [number]: DropPresentation } = {}
local itemPresentation: { [number]: DropPresentation } = {}
local accessoryNameKeys: { [number]: string } = {}
local bossPreviewByFloor: { [number]: BossDropPreviewRules.BossEntrancePreview } = {}
local landmarkPromptConnections: { RBXScriptConnection } = {}
local returnToLobby: ((player: Player) -> ())? = nil
local openBossPreviewFor: ((player: Player) -> ())? = nil
local floorModels: { [number]: FloorVisual } = {}
local swarms: { [number]: FieldMobDomain.FloorMobSwarmState } = {}
local pendingRespawn: { [number]: PendingRespawn } = {}
local autoReturnTasks: { [number]: thread } = {}
local autoReturnDelaySec = DEFAULT_AUTO_RETURN_DELAY_SEC
local deathConnections: { [number]: RBXScriptConnection } = {}
local characterConnections: { [number]: RBXScriptConnection } = {}
local actionConnection: RBXScriptConnection? = nil
local addedConnection: RBXScriptConnection? = nil
local removingConnection: RBXScriptConnection? = nil
local heartbeatConnection: RBXScriptConnection? = nil
local promptConnection: RBXScriptConnection? = nil
local entryBlockDisconnect: (() -> ())? = nil
local stepAccumulator = 0
local syncAccumulator = 0
local rng = Random.new()

type BreakLayoutEntry = {
	partId: string,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
}

-- Whitebox hitboxes (boss looks along local -Z). Head is ground-reachable, Back is out of standing melee reach
-- (exposed when KnockedDown), Tail is rear/low, and both legs share BreakPartId "Leg" (non-breakable).
local BREAK_LAYOUT: { BreakLayoutEntry } = {
	{
		partId = "Head",
		name = "Part_Head",
		size = Vector3.new(2.4, 1.9, 2.6),
		cframe = CFrame.new(0, 4.6, -2.1) * CFrame.Angles(math.rad(18), 0, 0),
		color = HEAD_COLOR,
	},
	{
		partId = "Back",
		name = "Part_Back",
		-- Whitebox root sits ~0.8 stud lower than the deck-relative frame, so this dorsal hump spans ~7.5..9.1 studs
		-- above the deck: out of grounded melee reach (Y+4.5), exposed once the boss is KnockedDown or hit by Staff.
		size = Vector3.new(3.2, 1.6, 2.8),
		cframe = CFrame.new(0, 7.5, 0.3),
		color = BACK_COLOR,
	},
	{
		partId = "Tail",
		name = "Part_Tail",
		size = Vector3.new(1.15, 0.85, 5.4),
		cframe = CFrame.new(0, 2.4, 3.6),
		color = TAIL_COLOR,
	},
	{
		partId = "Leg",
		name = "Part_LegL",
		size = Vector3.new(1.1, 3, 1.3),
		cframe = CFrame.new(-1.5, 1.5, 0.4),
		color = LEG_COLOR,
	},
	{
		partId = "Leg",
		name = "Part_LegR",
		size = Vector3.new(1.1, 3, 1.3),
		cframe = CFrame.new(1.5, 1.5, 0.4),
		color = LEG_COLOR,
	},
}

local function loadCombatAdapter(): any
	return (require :: any)(script.Parent.CombatRuntimeAdapter)
end

local function isInvulnerable(userId: number, now: number): boolean
	local ask = loadCombatAdapter().isPlayerInvulnerable
	if type(ask) ~= "function" then
		return false
	end
	return ask(userId, now) == true
end

local function ensureRemote(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("RemoteEvent") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function ensureUnreliable(parent: Instance, name: string): UnreliableRemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("UnreliableRemoteEvent") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local remote = Instance.new("UnreliableRemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function ensureFieldChannels()
	local folder = ReplicatedStorage:FindFirstChild(RemoteNames.Folder)
	if folder == nil or not folder:IsA("Folder") then
		return
	end
	mobMotionEvent = ensureUnreliable(folder, RemoteNames.MobMotionSync)
	fieldLootEvent = ensureRemote(folder, RemoteNames.FieldLootNotify)
end

local function ensureRemotes(): (RemoteEvent, RemoteEvent)
	local existing = ReplicatedStorage:FindFirstChild(RemoteNames.Folder)
	local folder: Folder
	if existing ~= nil and existing:IsA("Folder") then
		folder = existing
	else
		if existing ~= nil then
			existing:Destroy()
		end
		folder = Instance.new("Folder")
		folder.Name = RemoteNames.Folder
		folder.Parent = ReplicatedStorage
	end
	lobbyDropBroadcastEvent = ensureRemote(folder, RemoteNames.LobbyDropBroadcast)
	return ensureRemote(folder, RemoteNames.DungeonAction), ensureRemote(folder, RemoteNames.DungeonStateSync)
end

local function hitBroadcast(): RemoteEvent?
	local folder = ReplicatedStorage:FindFirstChild(RemoteNames.Folder)
	if folder == nil or not folder:IsA("Folder") then
		return nil
	end
	return ensureRemote(folder, RemoteNames.CombatHitBroadcast)
end

local function layoutFor(floorNumber: number): DungeonLayoutRules.FloorLayout?
	local data = dungeonData
	if data == nil then
		return nil
	end
	local floorCfg = data.floorsByNumber[floorNumber]
	if floorCfg == nil then
		return nil
	end
	return DungeonLayoutRules.computeFloorLayout(floorNumber, floorCfg.originY, data.dungeonSizeStuds)
end

local function makePart(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	parent: Instance,
	canCollide: boolean,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = canCollide
	part.CanQuery = false
	part.CanTouch = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = if material ~= nil then material else Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function attachBossBillboard(parent: Instance, nameKey: string): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "BossNameplate"
	gui.Size = UDim2.fromScale(10, 2.2)
	gui.MaxDistance = 120
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	if parent:IsA("Attachment") or parent:IsA("BasePart") then
		gui.Adornee = parent
	end

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(248, 250, 252)
	label.TextStrokeTransparency = 0.35
	label.Text = Localization.getText(nameKey)
	label.AutoLocalize = false
	label:SetAttribute("LocKey", nameKey)
	label.Parent = gui

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 36
	constraint.MinTextSize = 20
	constraint.Parent = label

	gui.Parent = parent
	return gui
end

local function ensureAttachment(parent: BasePart, name: string, position: Vector3): Attachment
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("Attachment") then
		return existing
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = position
	attachment.Parent = parent
	return attachment
end

local function rememberBody(visual: FloorVisual, part: BasePart)
	table.insert(visual.bodyParts, {
		part = part,
		baseTransparency = part.Transparency,
		baseColor = part.Color,
	})
end

local function makeFxPart(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number,
	shape: Enum.PartType?,
	container: Instance
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	if shape ~= nil then
		part.Shape = shape
	end
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Transparency = transparency
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = container
	return part
end

local function weldRigid(anchor: BasePart, follower: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Name = "FxWeld"
	weld.Part0 = anchor
	weld.Part1 = follower
	weld.Parent = follower
end

local function makeEmitter(
	parent: Instance,
	color: Color3,
	rate: number,
	lifetime: number,
	speed: number,
	sizeStart: number,
	sizeEnd: number,
	lightEmission: number,
	texture: string
): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "FxEmitter"
	emitter.Color = ColorSequence.new(color)
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(lifetime * 0.7, lifetime)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.LightEmission = lightEmission
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, sizeStart),
		NumberSequenceKeypoint.new(1, sizeEnd),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Texture = texture
	emitter.Parent = parent
	return emitter
end

local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"

-- Builds a hollow polygonal neon ring around `hub` in the local XZ plane (normal = +Y) or XY plane (normal = +Z).
local function buildHollowRing(
	hub: BasePart,
	namePrefix: string,
	radius: number,
	thickness: number,
	segments: number,
	color: Color3,
	transparency: number,
	inXYPlane: boolean,
	container: Instance
)
	local step = math.pi * 2 / segments
	local segLength = 2 * radius * math.sin(step * 0.5) * 1.12
	for index = 1, segments do
		local angle = (index - 0.5) * step
		local localCf: CFrame
		if inXYPlane then
			localCf = CFrame.new(math.cos(angle) * radius, math.sin(angle) * radius, 0)
				* CFrame.Angles(0, 0, angle + math.pi * 0.5)
		else
			localCf = CFrame.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
				* CFrame.Angles(0, -angle + math.pi * 0.5, 0)
		end
		local seg = makeFxPart(
			namePrefix .. index,
			Vector3.new(segLength, thickness, thickness),
			hub.CFrame * localCf,
			color,
			Enum.Material.Neon,
			transparency,
			nil,
			container
		)
		weldRigid(hub, seg)
	end
end

-- Gold/violet hollow laurel-style headband ring orbiting at forehead level (never floating above ears).
local function buildHeadCrown(anchor: BasePart, container: Instance): (Weld?, CFrame)
	local size = anchor.Size
	local radius = math.clamp(math.max(size.X, size.Z) * 0.58, 0.9, 2.2)
	local hubOffset = CFrame.new(0, size.Y * 0.05, -size.Z * 0.12)
	local hub = makeFxPart(
		"CrownHub",
		Vector3.new(0.2, 0.2, 0.2),
		anchor.CFrame * hubOffset,
		GOLD,
		Enum.Material.Neon,
		1,
		nil,
		container
	)
	local weld = Instance.new("Weld")
	weld.Name = "CrownSpin"
	weld.Part0 = anchor
	weld.Part1 = hub
	weld.C0 = hubOffset
	weld.Parent = hub

	buildHollowRing(hub, "CrownArc", radius, 0.14, 8, GOLD, 0.15, false, container)
	local beads = 8
	for index = 1, beads do
		local angle = (index - 1) / beads * math.pi * 2
		local bead = makeFxPart(
			"CrownBead" .. index,
			Vector3.new(0.28, 0.28, 0.28),
			hub.CFrame * CFrame.new(math.cos(angle) * radius, 0, math.sin(angle) * radius),
			if index % 2 == 0 then GOLD else VIOLET,
			Enum.Material.Neon,
			0.05,
			Enum.PartType.Ball,
			container
		)
		weldRigid(hub, bead)
	end
	local light = Instance.new("PointLight")
	light.Name = "CrownLight"
	light.Color = GOLD
	light.Range = 8
	light.Brightness = 1.6
	light.Parent = hub
	makeEmitter(hub, VIOLET, 8, 0.75, 1.2, 0.24, 0.04, 1, SPARK_TEXTURE)
	return weld, hubOffset
end

-- Heavy obsidian X cross-bars flush against the rear dorsal surface (+Z, XY plane) with crimson rune caps.
local function buildBackChains(anchor: BasePart, container: Instance)
	local size = anchor.Size
	local barLength = math.clamp(math.max(size.X, size.Y) * 0.92, 1.3, 3.2)
	local backOffset = CFrame.new(0, 0, size.Z * 0.45 + 0.18)
	local hub = makeFxPart(
		"RuneHub",
		Vector3.new(0.2, 0.2, 0.2),
		anchor.CFrame * backOffset,
		CRIMSON,
		Enum.Material.Neon,
		1,
		nil,
		container
	)
	weldRigid(anchor, hub)
	for barIndex, rollDeg in { 42, -42 } do
		local barCFrame = anchor.CFrame * backOffset * CFrame.Angles(0, 0, math.rad(rollDeg))
		local bar = makeFxPart(
			"ChainBar" .. barIndex,
			Vector3.new(barLength, 0.24, 0.24),
			barCFrame,
			OBSIDIAN,
			Enum.Material.Metal,
			0,
			nil,
			container
		)
		weldRigid(anchor, bar)
		for capIndex, sign in { -1, 1 } do
			local cap = makeFxPart(
				string.format("RuneCap%d_%d", barIndex, capIndex),
				Vector3.new(0.36, 0.36, 0.36),
				barCFrame * CFrame.new(sign * barLength * 0.48, 0, 0),
				CRIMSON,
				Enum.Material.Neon,
				0.1,
				nil,
				container
			)
			weldRigid(anchor, cap)
		end
	end
	local light = Instance.new("PointLight")
	light.Name = "RuneLight"
	light.Color = CRIMSON
	light.Range = 7
	light.Brightness = 1.5
	light.Parent = hub
	makeEmitter(hub, CRIMSON, 10, 0.7, 1.8, 0.22, 0.04, 1, SPARK_TEXTURE)
end

-- Compact hollow cyan/violet shackle rings encircling the tail with drifting dark mist.
local function buildTailShackle(anchor: BasePart, container: Instance)
	local size = anchor.Size
	local radius = math.clamp(math.max(size.X, size.Y) * 0.56, 0.42, 1.05)
	local ringSpan = math.min(size.Z * 0.22, 0.35)
	local rings = { { z = -ringSpan, color = SHACKLE_CYAN }, { z = ringSpan, color = VIOLET } }
	for index, spec in rings do
		local ringHub = makeFxPart(
			"ShackleHub" .. index,
			Vector3.new(0.15, 0.15, 0.15),
			anchor.CFrame * CFrame.new(0, 0, spec.z),
			spec.color,
			Enum.Material.Neon,
			1,
			nil,
			container
		)
		weldRigid(anchor, ringHub)
		buildHollowRing(ringHub, "ShackleArc" .. index .. "_", radius, 0.13, 6, spec.color, 0.15, true, container)
		local lock = makeFxPart(
			"ShackleLock" .. index,
			Vector3.new(0.28, 0.28, 0.28),
			anchor.CFrame * CFrame.new(0, -radius, spec.z),
			OBSIDIAN,
			Enum.Material.Metal,
			0,
			nil,
			container
		)
		weldRigid(anchor, lock)
	end
	local hub = makeFxPart(
		"MistHub",
		Vector3.new(0.2, 0.2, 0.2),
		anchor.CFrame,
		MIST_COLOR,
		Enum.Material.SmoothPlastic,
		1,
		nil,
		container
	)
	weldRigid(anchor, hub)
	makeEmitter(hub, MIST_COLOR, 10, 1.3, 0.6, 0.7, 1.8, 0, SMOKE_TEXTURE)
	local light = Instance.new("PointLight")
	light.Name = "ShackleLight"
	light.Color = SHACKLE_CYAN
	light.Range = 6
	light.Brightness = 1.2
	light.Parent = hub
end

local function isFxToggle(instance: Instance): boolean
	return instance:IsA("ParticleEmitter") or instance:IsA("Beam") or instance:IsA("Light")
end

-- Records the base transparency / enabled state of every ornamental instance under (and including) a BreakFx root.
local function collectBreakFx(container: Instance, spinWeld: Weld?, spinBase: CFrame): BreakFxVisual
	local fx: BreakFxVisual = {
		container = container,
		parts = {},
		toggles = {},
		spinWeld = spinWeld,
		spinBase = spinBase,
		shown = true,
	}
	local function record(instance: Instance)
		if instance:IsA("BasePart") then
			instance.CanCollide = false
			instance.CanQuery = false
			instance.CanTouch = false
			instance.Massless = true
			table.insert(fx.parts, { part = instance, baseTransparency = instance.Transparency })
		elseif isFxToggle(instance) then
			table.insert(fx.toggles, { instance = instance, baseEnabled = (instance :: any).Enabled == true })
		end
	end
	record(container)
	for _, descendant in container:GetDescendants() do
		record(descendant)
	end
	return fx
end

local function findSealPrefab(style: string): Instance?
	local vfxName = VfxContractRules.resolveBossSealVfx(style)
	if vfxName == nil then
		return nil
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local vfxFolder = if assets ~= nil then assets:FindFirstChild("VFX") else nil
	return if vfxFolder ~= nil then vfxFolder:FindFirstChild(vfxName) else nil
end

local function mountSealPrefab(source: Instance, anchor: BasePart): Instance
	local clone = source:Clone()
	clone.Name = BREAK_FX_NAME
	if clone:IsA("Model") then
		clone:PivotTo(anchor.CFrame)
		local primary = clone.PrimaryPart or clone:FindFirstChildWhichIsA("BasePart", true)
		if primary ~= nil then
			weldRigid(anchor, primary)
		end
		for _, descendant in clone:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.Anchored = false
				if descendant ~= primary then
					weldRigid(primary or anchor, descendant)
				end
			end
		end
	elseif clone:IsA("BasePart") then
		clone.CFrame = anchor.CFrame
		clone.Anchored = false
		weldRigid(anchor, clone)
	end
	clone.Parent = anchor
	return clone
end

-- Attaches (or adopts) the restraint-seal VFX for one breakable part. Never resizes the part.
local function attachBreakFx(anchor: BasePart, config: BossCombatFSM.BossPartConfig): BreakFxVisual?
	local style = config.breakFxStyle
	if config.breakThresholdRatio <= 0 or style == nil or style == "" or style == "None" then
		return nil
	end
	local authored = anchor:FindFirstChild(BREAK_FX_NAME)
	if authored ~= nil then
		return collectBreakFx(authored, nil, CFrame.identity)
	end
	local prefab = findSealPrefab(style)
	if prefab ~= nil then
		return collectBreakFx(mountSealPrefab(prefab, anchor), nil, CFrame.identity)
	end

	local container = Instance.new("Folder")
	container.Name = BREAK_FX_NAME
	local spinWeld: Weld? = nil
	local spinBase = CFrame.identity
	if style == "HeadCrown" then
		spinWeld, spinBase = buildHeadCrown(anchor, container)
	elseif style == "BackChains" then
		buildBackChains(anchor, container)
	elseif style == "TailShackle" then
		buildTailShackle(anchor, container)
	else
		container:Destroy()
		return nil
	end
	container.Parent = anchor
	return collectBreakFx(container, spinWeld, spinBase)
end

local function rememberBreak(visual: FloorVisual, part: BasePart, partId: string, config: BossCombatFSM.BossPartConfig?)
	part.CanCollide = false
	part.CanQuery = true
	-- Replicated to clients so the 3D overlap scan can read live broken state without extra Remote traffic.
	part:SetAttribute("PartBroken", false)
	local entries = visual.breakParts[partId]
	if entries == nil then
		entries = {}
		visual.breakParts[partId] = entries
	end
	local entry: BreakVisual = {
		part = part,
		baseTransparency = part.Transparency,
		fx = if config ~= nil then attachBreakFx(part, config) else nil,
	}
	table.insert(entries :: { BreakVisual }, entry)
end

local function isBreakTagged(visual: FloorVisual, part: BasePart): boolean
	for _, entries in visual.breakParts do
		for _, entry in entries do
			if entry.part == part then
				return true
			end
		end
	end
	return false
end

local function applyPartAttributes(part: BasePart, config: BossCombatFSM.BossPartConfig)
	part:SetAttribute("HitZone", config.hitZone)
	part:SetAttribute("HitZoneMult", config.hitZoneMult)
	part:SetAttribute("BreakPartId", config.breakPartId)
	part:SetAttribute("BreakThresholdRatio", config.breakThresholdRatio)
	part.CanCollide = false
	part.CanQuery = true
end

local function warnMissing(model: Model, name: string)
	if model:FindFirstChild(name, true) == nil then
		warn("[Dungeon] Boss prefab missing " .. name)
	end
end

local function placeBoss(model: Model, root: BasePart, layout: DungeonLayoutRules.FloorLayout, rootY: number?)
	model.PrimaryPart = root
	model.WorldPivot = root.CFrame
	local spawn = layout.bossSpawn
	local y = if rootY ~= nil then rootY else spawn.y
	local origin = Vector3.new(spawn.x, y, spawn.z)
	model:PivotTo(CFrame.lookAt(origin, origin + Vector3.new(0, 0, 8)))
	root.Anchored = true
	root.CanCollide = false
end

local function addHumanoid(model: Model)
	-- Avatar Auto-Setup models already carry a Humanoid with default nameplates; always silence them.
	local existing = model:FindFirstChildOfClass("Humanoid")
	local humanoid: Humanoid
	if existing ~= nil then
		humanoid = existing
	else
		humanoid = Instance.new("Humanoid")
		humanoid.Name = "Humanoid"
		humanoid.MaxHealth = 100000
		humanoid.Health = 100000
		humanoid.Parent = model
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.NameDisplayDistance = 0
	humanoid.HealthDisplayDistance = 0
	humanoid.BreakJointsOnDeath = false
end

local function buildWhiteboxBoss(
	visual: FloorVisual,
	monster: DungeonTableLoader.MonsterConfig,
	parts: { BossCombatFSM.BossPartConfig }
): Model
	local model = Instance.new("Model")
	model.Name = monster.prefabName

	local root =
		makePart("HumanoidRootPart", Vector3.new(3.2, 2.1, 2.2), CFrame.new(0, 3.2, 0), BODY_COLOR, model, false)
	root.Transparency = 1

	local torso = makePart(
		"Torso",
		Vector3.new(4.6, 3.3, 2.6),
		CFrame.new(0, 3.4, -0.45) * CFrame.Angles(math.rad(32), 0, 0),
		BODY_COLOR,
		model,
		false
	)
	torso.CanQuery = true
	rememberBody(visual, torso)

	-- Visual-only spine linking the torso to the raised dorsal hump so the whitebox Back does not float.
	local spine = makePart("SpineRidge", Vector3.new(1.0, 1.6, 1.6), CFrame.new(0, 6.1, 0.2), BODY_COLOR, model, false)
	rememberBody(visual, spine)

	local configsById: { [string]: BossCombatFSM.BossPartConfig } = {}
	for _, config in parts do
		configsById[config.breakPartId] = config
	end
	for _, partId in PART_ORDER do
		local config = configsById[partId]
		for _, layout in BREAK_LAYOUT do
			if layout.partId == partId then
				local part = makePart(layout.name, layout.size, layout.cframe, layout.color, model, false)
				if config ~= nil then
					applyPartAttributes(part, config)
				else
					part.CanQuery = true
					part:SetAttribute("BreakPartId", partId)
				end
				rememberBreak(visual, part, partId, config)
			end
		end
	end

	ensureAttachment(root, "VFX_Origin", Vector3.new(0, 1.2, -1.4))
	local overhead = ensureAttachment(root, "UI_Overhead", Vector3.new(0, 5.4, 0))
	addHumanoid(model)
	visual.nameGui = attachBossBillboard(overhead, monster.nameKey)
	visual.bossRoot = root
	visual.bossModel = model
	visual.whiteboxBoss = true
	placeBoss(model, root, visual.layout)
	model.Parent = visual.model
	return model
end

local function hasAnyJoint(model: Model, part: BasePart): boolean
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("WeldConstraint") or descendant:IsA("JointInstance") then
			local joint = descendant :: any
			if joint.Enabled and (joint.Part0 == part or joint.Part1 == part) then
				return true
			end
		end
	end
	return false
end

local function adoptPrefab(
	visual: FloorVisual,
	model: Model,
	monster: DungeonTableLoader.MonsterConfig,
	parts: { BossCombatFSM.BossPartConfig }
): Model
	model.Name = monster.prefabName
	local root = model:FindFirstChild("HumanoidRootPart", true)
	if root == nil or not root:IsA("BasePart") then
		warn("[Dungeon] Boss prefab missing HumanoidRootPart; using whitebox")
		model:Destroy()
		return buildWhiteboxBoss(visual, monster, parts)
	end
	warnMissing(model, "VFX_Origin")
	warnMissing(model, "UI_Overhead")
	-- Measure the rigged body bounds before attaching BreakFx so feet sit flush on BossArenaPlate at any Scale.
	local bodyBoxCf, bodyBoxSize = model:GetBoundingBox()
	local bodyMinY = bodyBoxCf.Position.Y - bodyBoxSize.Y * 0.5
	local bodyMaxY = bodyBoxCf.Position.Y + bodyBoxSize.Y * 0.5
	local footOffset = math.max(0.5, root.Position.Y - bodyMinY)
	visual.bossRootY = visual.layout.originY + 0.36 + footOffset

	local overhead = model:FindFirstChild("UI_Overhead", true)
	if overhead == nil or not overhead:IsA("Attachment") then
		overhead = ensureAttachment(root, "UI_Overhead", Vector3.new(0, (bodyMaxY - root.Position.Y) + 1.2, 0))
	else
		-- R15 Humanoid AutomaticScaling overwrites Attachment.Position with OriginalPosition (0,0,0) on spawn.
		local originalPos = overhead:FindFirstChild("OriginalPosition")
		if originalPos ~= nil then
			originalPos:Destroy()
		end
		if overhead.WorldPosition.Y < bodyMaxY + 0.4 then
			-- Lift any low/torso-level UI_Overhead above the ears/head regardless of model Scale.
			overhead.Parent = root
			overhead.Position = Vector3.new(0, math.max(5.5, (bodyMaxY - root.Position.Y) + 1.2), 0)
		end
	end
	for _, config in parts do
		local tagged = false
		-- Collect ALL descendants sharing this BreakPartId (e.g. Part_LegL + Part_LegR -> "Leg").
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") and descendant:GetAttribute("BreakPartId") == config.breakPartId then
				applyPartAttributes(descendant, config)
				descendant.Massless = true
				if descendant ~= root then
					descendant.Anchored = false
					if not hasAnyJoint(model, descendant) then
						weldRigid(root :: BasePart, descendant)
					end
				end
				rememberBreak(visual, descendant, config.breakPartId, config)
				tagged = true
			end
		end
		if not tagged then
			warn("[Dungeon] Boss prefab missing BreakPartId " .. config.breakPartId)
		end
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= root and not isBreakTagged(visual, descendant) then
			if type(descendant:GetAttribute("BreakPartId")) ~= "string" then
				-- Seal VFX parts (inside BreakFx) are not boss body surfaces.
				if descendant:FindFirstAncestor(BREAK_FX_NAME) == nil then
					descendant.CanCollide = false
					rememberBody(visual, descendant)
				end
			end
		end
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Motor6D") and string.find(string.lower(descendant.Name), "tail", 1, true) ~= nil then
			table.insert(visual.tailMotors, { motor = descendant, restC0 = descendant.C0 })
		end
	end
	addHumanoid(model)
	visual.nameGui = attachBossBillboard(overhead, monster.nameKey)
	visual.bossRoot = root
	visual.bossModel = model
	placeBoss(model, root, visual.layout, visual.bossRootY)
	model.Parent = visual.model
	return model
end

local function buildBoss(visual: FloorVisual, floorNumber: number)
	local data = dungeonData
	if data == nil then
		return
	end
	local floorCfg = data.floorsByNumber[floorNumber]
	if floorCfg == nil then
		return
	end
	local monster = data.monstersById[floorCfg.bossMonsterId]
	if monster == nil then
		return
	end
	local parts = data.bossPartsByMonsterId[floorCfg.bossMonsterId] or {}
	local prefab = PrefabRegistry.clone(monster.prefabName, "Boss")
	if prefab ~= nil then
		adoptPrefab(visual, prefab, monster, parts)
	else
		buildWhiteboxBoss(visual, monster, parts)
	end
end

local function buildBarrier(visual: FloorVisual)
	local layout = visual.layout
	local center = layout.bossArenaCenter
	local radius = layout.bossArenaRadius
	local step = math.pi * 2 / BARRIER_SEGMENTS
	local chord = 2 * radius * math.sin(step * 0.5)
	local y = layout.originY + BARRIER_HEIGHT * 0.5
	-- An authored Prop_BossArenaBarrier replaces the ring visuals; the invisible ring keeps the collision.
	local prefab = PrefabRegistry.clone(BARRIER_PREFAB_NAME, "Landmark", { anchored = true })
	if prefab ~= nil then
		prefab:PivotTo(CFrame.new(center.x, layout.originY, center.z))
		for _, descendant in prefab:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.CanCollide = false
				table.insert(visual.barrierPrefabParts, {
					part = descendant,
					baseTransparency = descendant.Transparency,
					baseColor = descendant.Color,
				})
				descendant.Transparency = 1
			end
		end
		prefab.Parent = visual.model
	end
	for index = 1, BARRIER_SEGMENTS do
		local angle = (index - 1) * step
		local x = center.x + math.cos(angle) * radius
		local z = center.z + math.sin(angle) * radius
		local part = makePart(
			string.format("Barrier_%02d", index),
			Vector3.new(chord * 1.08, BARRIER_HEIGHT, 2.2),
			CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(center.x, y, center.z)),
			CYAN,
			visual.model,
			false
		)
		part.Transparency = if prefab ~= nil then 1 else 0.9
		table.insert(visual.barrierParts, part)
	end
	visual.barrierShown = false
end

local function applyBarrier(visual: FloorVisual, active: boolean)
	if visual.barrierShown == active then
		return
	end
	visual.barrierShown = active
	for _, entry in visual.barrierPrefabParts do
		entry.part.Transparency = if active then entry.baseTransparency else 1
	end
	local hasPrefab = #visual.barrierPrefabParts > 0
	for _, part in visual.barrierParts do
		part.CanCollide = active
		if hasPrefab then
			part.Transparency = 1
		elseif active then
			part.Transparency = 0.45
			part.Material = Enum.Material.Neon
			part.Color = CRIMSON
		else
			part.Transparency = 0.9
			part.Material = Enum.Material.SmoothPlastic
			part.Color = CYAN
		end
	end
end

local function firstBasePart(root: Instance): BasePart?
	if root:IsA("BasePart") then
		return root
	end
	if root:IsA("Model") and root.PrimaryPart ~= nil then
		return root.PrimaryPart
	end
	local found = root:FindFirstChildWhichIsA("BasePart", true)
	if found ~= nil and found:IsA("BasePart") then
		return found
	end
	return nil
end

local function attachStudBillboard(host: BasePart, name: string, studsW: number, studsH: number, key: string): TextLabel
	local attachment = Instance.new("Attachment")
	attachment.Name = name .. "Anchor"
	attachment.Position = Vector3.new(0, host.Size.Y * 0.5 + 1.2, 0)
	attachment.Parent = host

	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = UDim2.fromScale(studsW, studsH)
	gui.MaxDistance = 140
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.Parent = attachment

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(248, 250, 252)
	label.TextStrokeTransparency = 0.35
	label.Text = Localization.getText(key)
	label.AutoLocalize = false
	label:SetAttribute("LocKey", key)
	label.Parent = gui

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 36
	constraint.MinTextSize = 20
	constraint.Parent = label
	return label
end

local function attachZonePrompt(
	host: BasePart,
	name: string,
	actionKey: string,
	objectKey: string,
	onTrigger: (Player) -> ()
)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = Localization.getText(actionKey)
	prompt.ObjectText = Localization.getText(objectKey)
	prompt:SetAttribute("LocActionKey", actionKey)
	prompt:SetAttribute("LocObjectKey", objectKey)
	prompt.MaxActivationDistance = 16
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = host
	table.insert(
		landmarkPromptConnections,
		prompt.Triggered:Connect(function(player: Player)
			if player.Parent ~= nil then
				onTrigger(player)
			end
		end)
	)
end

local function makeDisc(name: string, center: Vector3, radius: number, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	local diameter = math.max(1, radius * 2)
	part.Size = Vector3.new(0.4, diameter, diameter)
	part.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	part.Color = color
	part.Material = Enum.Material.Slate
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function buildWhiteboxArch(name: string, pivot: CFrame, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = name
	local left =
		makePart("PillarL", Vector3.new(2.6, 14, 2.6), pivot * CFrame.new(-6.2, 7, 0), STONE_COLOR, model, false)
	makePart("PillarR", Vector3.new(2.6, 14, 2.6), pivot * CFrame.new(6.2, 7, 0), STONE_COLOR, model, false)
	makePart("Lintel", Vector3.new(16.4, 2.2, 2.8), pivot * CFrame.new(0, 14.4, 0), STONE_COLOR, model, false)
	model.PrimaryPart = left
	model.Parent = parent
	return model
end

local function landmarkModel(prefabName: string, pivot: CFrame, parent: Instance): Model
	local model = PrefabRegistry.clone(prefabName, "Landmark")
	if model == nil then
		return buildWhiteboxArch(prefabName, pivot, parent)
	end
	model.Name = prefabName
	model:PivotTo(pivot)
	model.Parent = parent
	return model
end

local function buildZoneLandmarks(visual: FloorVisual)
	local layout = visual.layout
	local deckY = layout.originY
	local parent = visual.model

	local warp = layout.dungeonEntrance
	makeDisc("WarpSafePad", Vector3.new(warp.x, deckY + 0.3, warp.z), layout.warpSafeRadius, EMERALD, parent)
	local warpPivot = CFrame.new(warp.x, deckY, warp.z)
	local warpGate = landmarkModel("Prop_DungeonWarpGate", warpPivot, parent)
	local warpHost = firstBasePart(warpGate)
	if warpHost ~= nil then
		attachStudBillboard(warpHost, "WarpArrivalSign", 12, 2.8, LocalizationKeys.Dungeon_Zone_WarpArrival)
		attachZonePrompt(
			warpHost,
			"Prompt_ReturnLobby",
			LocalizationKeys.Prompt_ReturnLobby,
			LocalizationKeys.Dungeon_Zone_WarpArrival,
			function(player: Player)
				if returnToLobby ~= nil then
					returnToLobby(player)
				end
			end
		)
	end

	local zone = layout.fieldHuntZone
	local width = math.max(1, zone.maxX - zone.minX)
	local depth = math.max(1, zone.maxZ - zone.minZ)
	makePart(
		"FieldHuntSlab",
		Vector3.new(width, 0.4, depth),
		CFrame.new((zone.minX + zone.maxX) * 0.5, deckY + 0.22, (zone.minZ + zone.maxZ) * 0.5),
		FIELD_COLOR,
		parent,
		false,
		Enum.Material.Slate
	)
	local pathLength = math.max(1, math.abs(layout.guidePathEnd.z - layout.guidePathStart.z))
	local pathMidZ = (layout.guidePathStart.z + layout.guidePathEnd.z) * 0.5
	makePart(
		"GuidePath",
		Vector3.new(8, 0.35, pathLength),
		CFrame.new(0, deckY + 0.48, pathMidZ),
		GUIDE_COLOR,
		parent,
		false,
		Enum.Material.Cobblestone
	)
	local corners = {
		Vector3.new(zone.minX, zone.minZ),
		Vector3.new(zone.maxX, zone.minZ),
		Vector3.new(zone.minX, zone.maxZ),
		Vector3.new(zone.maxX, zone.maxZ),
	}
	for index, corner in corners do
		makePart(
			string.format("HuntPillar_%02d", index),
			Vector3.new(2.2, 5, 2.2),
			CFrame.new(corner.X, deckY + 2.6, corner.Y),
			STONE_COLOR,
			parent,
			false
		)
	end

	local entrance = layout.bossEntrance
	makeDisc(
		"BossEntrancePad",
		Vector3.new(entrance.x, deckY + 0.3, entrance.z),
		layout.bossEntranceSafeRadius,
		AMBER,
		parent
	)
	local gatePos = layout.bossGatePos
	local bossGate = landmarkModel("Prop_BossEntranceGate", CFrame.new(gatePos.x, gatePos.y, gatePos.z), parent)
	local gateHost = firstBasePart(bossGate)
	if gateHost ~= nil then
		visual.gateStatusLabel =
			attachStudBillboard(gateHost, "BossGateStatus", 14, 3, LocalizationKeys.Boss_Gate_StatusReady)
	end

	local signPos = layout.bossInfoSignPos
	local signOrigin = Vector3.new(signPos.x, deckY + 4.2, signPos.z)
	local sign = makePart(
		"BossInfoSign",
		Vector3.new(7.5, 8.4, 0.7),
		CFrame.lookAt(signOrigin, signOrigin + Vector3.new(0, 0, 1)),
		AMBER,
		parent,
		false,
		Enum.Material.Wood
	)
	attachStudBillboard(sign, "BossInfoSignLabel", 10, 2.4, LocalizationKeys.Prompt_InspectBossGate)
	attachZonePrompt(
		sign,
		"Prompt_InspectBossGate",
		LocalizationKeys.Prompt_InspectBossGate,
		LocalizationKeys.Dungeon_Zone_BossEntrance,
		function(player: Player)
			if openBossPreviewFor ~= nil then
				openBossPreviewFor(player)
			end
		end
	)

	local arena = layout.bossArenaCenter
	makeDisc("BossArenaPlate", Vector3.new(arena.x, deckY + 0.16, arena.z), layout.bossArenaRadius, STONE_COLOR, parent)
end

local function buildFloor(floorNumber: number): FloorVisual?
	local layout = layoutFor(floorNumber)
	if layout == nil then
		return nil
	end
	local folder = Workspace:FindFirstChild("WildHunterDungeons")
	if folder == nil then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = string.format("Floor_%02d", floorNumber)
	model:SetAttribute("Floor", floorNumber)

	local half = layout.sizeStuds * 0.5
	local thick = 4
	local wallHeight = 24
	local wallY = layout.originY + wallHeight * 0.5
	makePart(
		"Deck",
		Vector3.new(layout.sizeStuds, 2, layout.sizeStuds),
		CFrame.new(0, layout.originY - 1, 0),
		DECK_COLOR,
		model,
		true,
		Enum.Material.Slate
	)
	makePart(
		"WallNorth",
		Vector3.new(layout.sizeStuds + thick * 2, wallHeight, thick),
		CFrame.new(0, wallY, -half - thick * 0.5),
		WALL_COLOR,
		model,
		true
	)
	makePart(
		"WallSouth",
		Vector3.new(layout.sizeStuds + thick * 2, wallHeight, thick),
		CFrame.new(0, wallY, half + thick * 0.5),
		WALL_COLOR,
		model,
		true
	)
	makePart(
		"WallEast",
		Vector3.new(thick, wallHeight, layout.sizeStuds),
		CFrame.new(half + thick * 0.5, wallY, 0),
		WALL_COLOR,
		model,
		true
	)
	makePart(
		"WallWest",
		Vector3.new(thick, wallHeight, layout.sizeStuds),
		CFrame.new(-half - thick * 0.5, wallY, 0),
		WALL_COLOR,
		model,
		true
	)
	makePart(
		"DungeonEntrancePad",
		Vector3.new(14, 0.35, 14),
		CFrame.new(layout.dungeonEntrance.x, layout.originY + 0.25, layout.dungeonEntrance.z),
		EMERALD,
		model,
		false,
		Enum.Material.Neon
	)
	makePart(
		"BossEntranceGate",
		Vector3.new(16, 0.4, 10),
		CFrame.new(layout.bossEntrance.x, layout.originY + 0.3, layout.bossEntrance.z),
		AMBER,
		model,
		false,
		Enum.Material.Neon
	)

	local visual: FloorVisual = {
		model = model,
		layout = layout,
		barrierParts = {},
		barrierPrefabParts = {},
		bossModel = nil,
		bossRoot = nil,
		bodyParts = {},
		breakParts = {},
		tailMotors = {},
		nameGui = nil,
		telegraph = nil,
		barrierShown = nil,
		bossX = layout.bossSpawn.x,
		bossRootY = layout.bossSpawn.y,
		bossZ = layout.bossSpawn.z,
		bossYaw = BOSS_SPAWN_YAW,
		lastMovedDistInPattern = 0,
		whiteboxBoss = false,
		appliedTint = "None",
		gateStatusLabel = nil,
	}
	buildBarrier(visual)
	buildBoss(visual, floorNumber)
	buildZoneLandmarks(visual)
	model.Parent = folder
	floorModels[floorNumber] = visual
	return visual
end

local function ensureFloor(floorNumber: number): FloorVisual?
	local existing = floorModels[floorNumber]
	if existing ~= nil and existing.model.Parent ~= nil then
		return existing
	end
	if existing ~= nil and existing.bossModel ~= nil then
		AnimationDriver.cleanup(existing.bossModel)
	end
	return buildFloor(floorNumber)
end

local function countPresent(flags: { [number]: boolean }): number
	local total = 0
	for _, present in flags do
		if present then
			total += 1
		end
	end
	return total
end

local function sortedFloors(): { DungeonTableLoader.FloorConfig }
	local data = dungeonData
	if data == nil then
		return {}
	end
	return data.floorList
end

local function bossHudFor(floorNumber: number, now: number): { [string]: any }?
	local current = world
	local data = dungeonData
	if current == nil or data == nil then
		return nil
	end
	local runtime = current.floors[floorNumber]
	local floorCfg = data.floorsByNumber[floorNumber]
	if runtime == nil or floorCfg == nil then
		return nil
	end
	local monster = data.monstersById[floorCfg.bossMonsterId]
	local parts = {}
	for _, partId in PART_ORDER do
		local part = runtime.boss.parts[partId]
		-- Non-breakable hitboxes (Leg, threshold 0) never appear in the break-badge strip.
		if part ~= nil and part.threshold > 0 then
			table.insert(parts, {
				partId = partId,
				accumulated = part.accumulated,
				threshold = part.threshold,
				broken = part.broken,
			})
		end
	end
	local remaining = 0
	if runtime.bossRespawnAt ~= nil then
		remaining = math.max(0, runtime.bossRespawnAt - now)
	end
	return {
		monsterId = floorCfg.bossMonsterId,
		nameKey = if monster ~= nil then monster.nameKey else LocalizationKeys.Monster_AshWyvern_Name,
		phase = runtime.boss.phase,
		isEnraged = runtime.boss.isEnraged == true,
		hp = runtime.boss.hp,
		maxHp = runtime.boss.maxHp,
		stunAccum = runtime.boss.stunAccum,
		stunThreshold = runtime.boss.stunThreshold,
		knockdownAccum = runtime.boss.knockdownAccum,
		knockdownThreshold = runtime.boss.knockdownThreshold,
		barrierActive = runtime.session.barrierActive,
		respawnRemainingSec = remaining,
		parts = parts,
	}
end

local function buildPayload(userId: number, openSelector: boolean, openBossPreview: boolean?): { [string]: any }
	local current = world
	local data = dungeonData
	local _, entryBlockReason = IdleLoopAdapter.canEnterDungeon(userId)
	local floors = {}
	if current ~= nil and data ~= nil then
		for _, floorCfg in sortedFloors() do
			local runtime = current.floors[floorCfg.floor]
			local monster = data.monstersById[floorCfg.bossMonsterId]
			local playerCount = if runtime ~= nil then countPresent(runtime.session.dungeonPlayers) else 0
			table.insert(floors, {
				floor = floorCfg.floor,
				nameKey = floorCfg.nameKey,
				unlockHunterLv = floorCfg.unlockHunterLv,
				playerCount = playerCount,
				maxPlayers = floorCfg.maxPlayers,
				bossNameKey = if monster ~= nil then monster.nameKey else "",
				bossAlive = runtime ~= nil and runtime.boss.phase ~= "Dead",
			})
		end
	end
	local activeFloor = if current ~= nil then current.playerFloor[userId] else nil
	local inBossZone = false
	local boss = nil
	if current ~= nil and activeFloor ~= nil then
		local runtime = current.floors[activeFloor]
		if runtime ~= nil then
			inBossZone = runtime.session.bossZonePlayers[userId] == true
			if inBossZone or runtime.session.bossEncounterActive then
				boss = bossHudFor(activeFloor, os.clock())
			end
		end
	end
	return {
		hunterLevel = IdleLoopAdapter.getHunterLevel(userId),
		entryBlockReason = entryBlockReason,
		activeFloor = activeFloor,
		inBossZone = inBossZone,
		openSelector = openSelector,
		openBossPreview = openBossPreview == true,
		bossPreview = if activeFloor ~= nil then bossPreviewByFloor[activeFloor] else nil,
		floors = floors,
		boss = boss,
	}
end

local function pushSync(player: Player, openSelector: boolean, openBossPreview: boolean?)
	local remote = syncEvent
	if remote == nil or player.Parent ~= Players then
		return
	end
	remote:FireClient(player, buildPayload(player.UserId, openSelector, openBossPreview))
end

openBossPreviewFor = function(player: Player)
	pushSync(player, false, true)
end

local function pushFloor(floorNumber: number)
	local current = world
	if current == nil then
		return
	end
	for userId, occupied in current.playerFloor do
		if occupied == floorNumber then
			local player = Players:GetPlayerByUserId(userId)
			if player ~= nil then
				pushSync(player, false)
			end
		end
	end
end

local function placeCharacter(player: Player, x: number, y: number, z: number)
	local character = player.Character
	if character == nil then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end
	character:PivotTo(CFrame.new(x, y, z))
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

-- Arrival and death respawn look north, down the path toward the field and the boss gate.
local function placeFacingNorth(player: Player, x: number, y: number, z: number)
	local character = player.Character
	if character == nil then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local origin = Vector3.new(x, y, z)
	character:PivotTo(CFrame.lookAt(origin, origin + Vector3.new(0, 0, -1)))
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local function playerRoot(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function isAlive(player: Player): boolean
	local character = player.Character
	if character == nil then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function clearTelegraph(visual: FloorVisual)
	local telegraph = visual.telegraph
	visual.telegraph = nil
	if telegraph ~= nil then
		telegraph.pad:Destroy()
	end
end

local function presentBoss(visual: FloorVisual, alive: boolean)
	if visual.bossModel ~= nil then
		visual.bossModel:SetAttribute("Alive", alive)
	end
	for _, entry in visual.bodyParts do
		entry.part.Transparency = if alive then entry.baseTransparency else 1
	end
	if visual.nameGui ~= nil then
		visual.nameGui.Enabled = alive
	end
	if not alive then
		clearTelegraph(visual)
	end
end

local function setBreakFxShown(fx: BreakFxVisual, shown: boolean)
	if fx.shown == shown then
		return
	end
	fx.shown = shown
	for _, entry in fx.parts do
		entry.part.Transparency = if shown then entry.baseTransparency else 1
	end
	for _, toggle in fx.toggles do
		(toggle.instance :: any).Enabled = shown and toggle.baseEnabled
	end
end

-- Breaking a part only hides its restraint-seal VFX; part Size is never touched so R15 rigs stay intact.
local function reconcileBreaks(visual: FloorVisual, boss: DungeonRuntimeDomain.FloorRuntimeState, alive: boolean)
	for partId, entries in visual.breakParts do
		local runtime = boss.boss.parts[partId]
		local broken = runtime ~= nil and runtime.broken == true
		for _, entry in entries do
			entry.part.Transparency = if alive then entry.baseTransparency else 1
			if entry.part:GetAttribute("PartBroken") ~= broken then
				entry.part:SetAttribute("PartBroken", broken)
			end
			if entry.fx ~= nil then
				setBreakFxShown(entry.fx, alive and not broken)
			end
		end
	end
end

-- Per-frame decoration: orbiting crown ring and procedural R15 tail sway (zero-op for whitebox bosses).
local function animateBossDecor(visual: FloorVisual, now: number)
	local current = world
	local runtime = if current ~= nil then current.floors[visual.layout.floor] else nil
	if runtime == nil or runtime.boss.phase == "Dead" then
		return
	end
	for _, entries in visual.breakParts do
		for _, entry in entries do
			local fx = entry.fx
			if fx ~= nil and fx.shown and fx.spinWeld ~= nil and fx.spinWeld.Parent ~= nil then
				fx.spinWeld.C0 = fx.spinBase * CFrame.Angles(0, now * CROWN_SPIN_RAD_PER_SEC, 0)
			end
		end
	end
	if #visual.tailMotors == 0 then
		return
	end
	local boss = runtime.boss
	local amplitude = 1
	if boss.phase == "Active" and boss.activePattern ~= nil and boss.activePattern.patternCode == "TailSweep" then
		amplitude = TAIL_SWEEP_SWAY_MULT
	end
	local swing = math.sin(now * TAIL_SWAY_HZ) * TAIL_SWAY_RAD * amplitude
	for _, tail in visual.tailMotors do
		if tail.motor.Parent ~= nil then
			tail.motor.C0 = tail.restC0 * CFrame.Angles(0, swing, 0)
		end
	end
end

local function horizontalDistance(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function targetPosition(userId: number?): Vector3?
	if userId == nil or IdleLoopAdapter.isCarryingCage(userId) then
		return nil
	end
	local player = Players:GetPlayerByUserId(userId)
	if player == nil then
		return nil
	end
	local root = playerRoot(player)
	if root == nil then
		return nil
	end
	return root.Position
end

local function findPattern(floorNumber: number, patternCode: string): BossCombatFSM.BossPatternConfig?
	local data = dungeonData
	if data == nil then
		return nil
	end
	local floorCfg = data.floorsByNumber[floorNumber]
	if floorCfg == nil then
		return nil
	end
	local patterns = data.bossPatternsByMonsterId[floorCfg.bossMonsterId]
	if patterns == nil then
		return nil
	end
	for _, pattern in patterns do
		if pattern.patternCode == patternCode then
			return pattern
		end
	end
	return nil
end

-- Rescales a pattern-derived telegraph spec to a weakened (part-broken) reach; other dimensions are kept.
local function specWithRange(spec: DungeonLayoutRules.TelegraphSpec, range: number?): DungeonLayoutRules.TelegraphSpec
	if
		range == nil
		or range ~= range
		or range <= 0
		or range >= math.huge
		or spec.radius <= 0
		or math.abs(range - spec.radius) < 1e-3
	then
		return spec
	end
	local ratio = range / spec.radius
	return {
		patternCode = spec.patternCode,
		shape = spec.shape,
		radius = range,
		length = spec.length * ratio,
		width = spec.width,
		halfAngleDeg = spec.halfAngleDeg,
	}
end

local function brokenPartFlags(boss: BossCombatFSM.BossState): { [string]: boolean }
	local flags: { [string]: boolean } = {}
	for partId, part in boss.parts do
		if part.broken then
			flags[partId] = true
		end
	end
	return flags
end

-- Sizes and places the telegraph pad for a spec (Circle = ground disc, otherwise a pad extending along dir).
local function layoutTelegraphPad(
	pad: BasePart,
	spec: DungeonLayoutRules.TelegraphSpec,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	y: number
)
	if spec.shape == "Circle" then
		local diameter = math.max(1, spec.radius * 2)
		pad.Shape = Enum.PartType.Cylinder
		pad.Size = Vector3.new(0.35, diameter, diameter)
		pad.CFrame = CFrame.new(originX, y, originZ) * CFrame.Angles(0, 0, math.rad(90))
	else
		local flat = Vector3.new(dirX, 0, dirZ)
		if flat.Magnitude < 1e-4 then
			flat = Vector3.new(0, 0, 1)
		else
			flat = flat.Unit
		end
		local length = math.max(1, spec.length)
		local width = math.max(1, spec.width)
		pad.Size = Vector3.new(width, 0.35, length)
		local center = Vector3.new(originX, y, originZ) + flat * (length * 0.5)
		pad.CFrame = CFrame.lookAt(center, center + flat)
	end
end

local function spawnTelegraph(visual: FloorVisual, patternCode: string, targetUserId: number?)
	clearTelegraph(visual)
	local origin = Vector3.new(visual.bossX, visual.layout.bossSpawn.y, visual.bossZ)
	local pattern = findPattern(visual.layout.floor, patternCode)
	local spec =
		BossPoseRules.telegraphSpecForPattern(if pattern ~= nil then pattern else { patternCode = patternCode })
	local current = world
	local runtime = if current ~= nil then current.floors[visual.layout.floor] else nil
	if pattern ~= nil and pattern.hitboxRange ~= nil and runtime ~= nil then
		-- Breaking Head/Back visibly shrinks the reach of the patterns it weakens (e.g. LungingBite, AshRoarSlam).
		local effective = BossCombatFSM.resolvePatternEffectiveStats(pattern, brokenPartFlags(runtime.boss))
		spec = specWithRange(spec, effective.hitboxRange)
	end
	local aim = targetPosition(targetUserId)
	local dirX = 0
	local dirZ = 1
	if aim ~= nil then
		dirX = aim.X - origin.X
		dirZ = aim.Z - origin.Z
	end
	if dirX * dirX + dirZ * dirZ < 1e-6 then
		dirX = 0
		dirZ = 1
	end
	local y = visual.layout.originY + 0.45
	local pad = Instance.new("Part")
	pad.Name = "TelegraphPad"
	pad.Anchored = true
	pad.CanCollide = false
	pad.CanQuery = false
	pad.CanTouch = false
	pad.Material = Enum.Material.Neon
	pad.Color = TELEGRAPH_COLOR
	pad.Transparency = 0.42
	layoutTelegraphPad(pad, spec, origin.X, origin.Z, dirX, dirZ, y)
	pad.Parent = visual.model
	visual.telegraph = {
		pad = pad,
		originX = origin.X,
		originZ = origin.Z,
		dirX = dirX,
		dirZ = dirZ,
		spec = spec,
	}
end

local function damageTelegraph(visual: FloorVisual, event: DungeonRuntimeDomain.FloorStepEvent, now: number)
	local damage = if event.damage ~= nil then event.damage else 0
	local telegraph = visual.telegraph
	if telegraph == nil then
		return
	end
	telegraph.pad.Color = CRIMSON
	telegraph.pad.Transparency = 0.12
	-- Honor the weakened reach resolved by the domain at HitStart (a part may have broken mid-telegraph).
	local pattern = if event.patternCode ~= nil then findPattern(visual.layout.floor, event.patternCode) else nil
	if pattern ~= nil and pattern.hitboxRange ~= nil and event.effectiveHitboxRange ~= nil then
		local resolved = specWithRange(BossPoseRules.telegraphSpecForPattern(pattern), event.effectiveHitboxRange)
		local changed = math.abs(resolved.radius - telegraph.spec.radius) > 1e-3
		telegraph.spec = resolved
		if changed then
			layoutTelegraphPad(
				telegraph.pad,
				resolved,
				telegraph.originX,
				telegraph.originZ,
				telegraph.dirX,
				telegraph.dirZ,
				visual.layout.originY + 0.45
			)
		end
	end
	local current = world
	if current == nil or damage <= 0 then
		return
	end
	local runtime = current.floors[visual.layout.floor]
	if runtime == nil then
		return
	end
	local combat = loadCombatAdapter()
	local routeImpact = combat.applyBossImpactToPlayer
	for userId, present in runtime.session.encounterParticipants do
		if present and not IdleLoopAdapter.isCarryingCage(userId) then
			local player = Players:GetPlayerByUserId(userId)
			local root = if player ~= nil then playerRoot(player) else nil
			local humanoid = if player ~= nil and player.Character ~= nil
				then player.Character:FindFirstChildOfClass("Humanoid")
				else nil
			if root ~= nil and humanoid ~= nil and humanoid.Health > 0 then
				local inside = DungeonLayoutRules.isPointInTelegraph(
					telegraph.originX,
					telegraph.originZ,
					telegraph.dirX,
					telegraph.dirZ,
					root.Position.X,
					root.Position.Z,
					telegraph.spec
				)
				if inside then
					local effectiveDamage = CheatRuntimeAdapter.resolveTakenDamage(userId, damage)
					if type(routeImpact) == "function" and player ~= nil then
						local dx = root.Position.X - telegraph.originX
						local dz = root.Position.Z - telegraph.originZ
						if dx * dx + dz * dz < 1e-6 then
							dx = telegraph.dirX
							dz = telegraph.dirZ
						end
						local outcome = routeImpact(player, {
							rawDamage = effectiveDamage,
							impactType = event.impactType,
							impactDirX = dx,
							impactDirZ = dz,
							knockbackDist = event.knockbackDist,
							launchHeight = event.launchHeight,
							downDurationSec = event.downDurationSec,
							hitstopSec = event.hitstopSec,
							cameraShakePreset = event.cameraShakePreset,
						})
						if type(outcome) == "table" and type(outcome.appliedDamage) == "number" then
							if outcome.appliedDamage > 0 then
								humanoid:TakeDamage(outcome.appliedDamage)
							end
						end
					elseif not isInvulnerable(userId, now) then
						if effectiveDamage > 0 then
							humanoid:TakeDamage(effectiveDamage)
						end
					end
				end
			end
		end
	end
end

local function rearmBossZone(floorNumber: number, now: number)
	local current = world
	local data = dungeonData
	if current == nil or data == nil then
		return
	end
	local runtime = current.floors[floorNumber]
	if runtime == nil then
		return
	end
	local ids = {}
	for userId, present in runtime.session.bossZonePlayers do
		if present then
			table.insert(ids, userId)
		end
	end
	for _, userId in ids do
		local player = Players:GetPlayerByUserId(userId)
		if player ~= nil and isAlive(player) and world ~= nil then
			local ok, nextWorld = DungeonRuntimeDomain.enterBossZone(world, data, userId, now)
			if ok then
				world = nextWorld :: DungeonRuntimeDomain.DungeonWorldState
			end
		end
	end
end

local function applyStepEvent(visual: FloorVisual, event: DungeonRuntimeDomain.FloorStepEvent, now: number)
	if event.kind == "PatternStarted" then
		spawnTelegraph(visual, if event.patternCode ~= nil then event.patternCode else "", event.targetUserId)
	elseif event.kind == "BossHitStart" then
		damageTelegraph(visual, event, now)
	elseif event.kind == "BossHitEnd" then
		clearTelegraph(visual)
	elseif event.kind == "BossRespawned" or event.kind == "BossReset" then
		visual.bossX = visual.layout.bossSpawn.x
		visual.bossZ = visual.layout.bossSpawn.z
		visual.bossYaw = BOSS_SPAWN_YAW
		visual.lastMovedDistInPattern = 0
		presentBoss(visual, true)
		rearmBossZone(visual.layout.floor, now)
	end
end

local PHASES_THAT_CANNOT_TURN: { [string]: boolean } = {
	Stunned = true,
	KnockedDown = true,
	Dead = true,
}

local TINT_COLORS: { [string]: Color3 } = {
	Crimson = CRIMSON,
	Cyan = CYAN,
	Amber = AMBER,
}

local function shortestAngle(from: number, to: number): number
	return ((to - from + math.pi) % (math.pi * 2)) - math.pi
end

local function applyBossTint(visual: FloorVisual, tint: string)
	if visual.appliedTint == tint then
		return
	end
	visual.appliedTint = tint
	if not visual.whiteboxBoss then
		return
	end
	local tintColor = TINT_COLORS[tint]
	for _, entry in visual.bodyParts do
		entry.part.Color = if tintColor ~= nil then entry.baseColor:Lerp(tintColor, TINT_STRENGTH) else entry.baseColor
	end
end

local function onBossMarker(model: Model, event: AnimationContractRules.MarkerEvent)
	local previous = model:GetAttribute("BossMarkerSeq")
	local seq = if type(previous) == "number" then previous + 1 else 1
	model:SetAttribute("BossLastMarker", event.kind)
	model:SetAttribute("BossMarkerParam", event.param)
	model:SetAttribute("BossMarkerSeq", seq)
end

local function isLoopedBossClip(clipName: string): boolean
	for _, suffix in BOSS_LOOPED_CLIP_SUFFIXES do
		if string.sub(clipName, -#suffix) == suffix then
			return true
		end
	end
	return false
end

-- Plays the pose clip (idle fallback for partially authored rigs). Returns true while a clip is animating the boss.
local function playBossClip(model: Model, clipName: string): boolean
	local function play(name: string): boolean
		return AnimationDriver.playClip(model, name, {
			looped = isLoopedBossClip(name),
			markers = BOSS_CLIP_MARKERS,
			onMarker = function(event: AnimationContractRules.MarkerEvent)
				onBossMarker(model, event)
			end,
		})
	end
	if play(clipName) then
		return true
	end
	local idleClip = AnimationContractRules.resolveBossClip("Idle", nil, nil, model.Name)
	if idleClip ~= clipName and play(idleClip) then
		return true
	end
	AnimationDriver.stop(model)
	return false
end

-- Steps the boss' upright logical transform (turn + MHW lunge) and layers the phase pose on top.
local function updateBossTransform(visual: FloorVisual, dt: number)
	local current = world
	local model = visual.bossModel
	if current == nil or model == nil or visual.bossRoot == nil then
		return
	end
	local runtime = current.floors[visual.layout.floor]
	if runtime == nil then
		return
	end
	local boss = runtime.boss

	-- Turn toward the target unless the pattern locked facing or the boss is incapacitated.
	if
		not boss.facingLocked
		and PHASES_THAT_CANNOT_TURN[boss.phase] ~= true
		and runtime.session.bossEncounterActive
		and runtime.bossTargetUserId ~= nil
	then
		local aim = targetPosition(runtime.bossTargetUserId)
		if aim ~= nil then
			local dx = aim.X - visual.bossX
			local dz = aim.Z - visual.bossZ
			if dx * dx + dz * dz >= 0.25 * 0.25 then
				local desiredYaw = math.atan2(-dx, -dz)
				local alpha = math.clamp(dt * BOSS_TURN_RATE, 0, 1)
				visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
			end
		end
	end

	-- Directional lunge along the locked facing, clamped inside the arena.
	local moved = boss.movedDistInPattern
	local delta = moved - visual.lastMovedDistInPattern
	visual.lastMovedDistInPattern = moved
	if delta > 0 and boss.phase ~= "Dead" then
		local layout = visual.layout
		visual.bossX, visual.bossZ = BossPoseRules.computeArenaClampedLunge(
			visual.bossX,
			visual.bossZ,
			-math.sin(visual.bossYaw),
			-math.cos(visual.bossYaw),
			delta,
			layout.bossArenaCenter.x,
			layout.bossArenaCenter.z,
			layout.bossArenaRadius
		)
	end

	local patternClip = if boss.activePattern ~= nil then boss.activePattern.animClipName else nil
	local pose = BossPoseRules.resolveBossPose(boss.phase, boss.isEnraged, model.Name, patternClip)
	model:SetAttribute("BossPhase", boss.phase)
	model:SetAttribute("IsEnraged", boss.isEnraged == true)
	model:SetAttribute("BossAnimClip", pose.animClipName)
	model:SetAttribute("BossStatusTint", pose.statusTint)
	applyBossTint(visual, pose.statusTint)

	-- Rigged bosses animate through authored clips; whitebox bosses keep the exact pose tilt below.
	local animated = playBossClip(model, pose.animClipName)
	local useTilt = AnimationContractRules.shouldUseWhiteboxTilt(animated)
	local rootOffsetY = if useTilt then pose.rootOffsetY else 0
	local pitchDeg = if useTilt then pose.pitchDeg else 0
	local rollDeg = if useTilt then pose.rollDeg else 0

	local baseY = visual.bossRootY + rootOffsetY
	model:PivotTo(
		CFrame.new(visual.bossX, baseY, visual.bossZ)
			* CFrame.Angles(0, visual.bossYaw, 0)
			* CFrame.Angles(-math.rad(pitchDeg), 0, math.rad(rollDeg))
	)
end

local function refreshFloorVisual(visual: FloorVisual)
	local current = world
	if current == nil then
		return
	end
	local runtime = current.floors[visual.layout.floor]
	if runtime == nil then
		return
	end
	local alive = runtime.boss.phase ~= "Dead"
	applyBarrier(visual, runtime.session.barrierActive)
	presentBoss(visual, alive)
	reconcileBreaks(visual, runtime, alive)
	local gateLabel = visual.gateStatusLabel
	if gateLabel ~= nil then
		local key = LocalizationKeys.Boss_Gate_StatusReady
		local args: { [string]: number }? = nil
		local now = os.clock()
		if runtime.boss.phase == "Dead" or runtime.bossRespawnAt ~= nil then
			key = LocalizationKeys.Boss_Phase_Respawning
			local remaining = 0
			if runtime.bossRespawnAt ~= nil then
				remaining = math.max(0, runtime.bossRespawnAt - now)
			end
			args = { sec = math.max(0, math.ceil(remaining - 1e-4)) }
		elseif runtime.session.bossEncounterActive then
			key = LocalizationKeys.Boss_Gate_StatusBattle
		end
		local text = Localization.getText(key, nil, args)
		if gateLabel.Text ~= text then
			gateLabel.Text = text
			gateLabel:SetAttribute("LocKey", key)
		end
	end
end

local function occupiedFloors(): { number }
	local seen: { [number]: boolean } = {}
	local list: { number } = {}
	local current = world
	if current == nil then
		return list
	end
	for _, floorNumber in current.playerFloor do
		if not seen[floorNumber] then
			seen[floorNumber] = true
			table.insert(list, floorNumber)
		end
	end
	table.sort(list)
	return list
end

local function resolveZones()
	local current = world
	local data = dungeonData
	if current == nil or data == nil then
		return
	end
	local snapshots = {}
	for userId, floorNumber in current.playerFloor do
		local player = Players:GetPlayerByUserId(userId)
		local root = if player ~= nil then playerRoot(player) else nil
		if player ~= nil and root ~= nil and isAlive(player) then
			table.insert(snapshots, {
				userId = userId,
				player = player,
				floor = floorNumber,
				x = root.Position.X,
				z = root.Position.Z,
			})
		end
	end
	for _, snap in snapshots do
		if world == nil or data == nil then
			return
		end
		local runtime = world.floors[snap.floor]
		local layout = layoutFor(snap.floor)
		if runtime ~= nil and layout ~= nil then
			local center = layout.bossArenaCenter
			local dx = snap.x - center.x
			local dz = snap.z - center.z
			local outsideWall = dx * dx + dz * dz > layout.bossArenaRadius * layout.bossArenaRadius
			local inside = DungeonLayoutRules.isInsideBossArena(snap.x, snap.z, layout)
			local inZone = runtime.session.bossZonePlayers[snap.userId] == true
			local now = os.clock()
			if inside and not inZone then
				local ok, nextWorld = DungeonRuntimeDomain.enterBossZone(world, data, snap.userId, now)
				if ok then
					world = nextWorld :: DungeonRuntimeDomain.DungeonWorldState
				elseif nextWorld == "BarrierLocked" then
					placeCharacter(snap.player, layout.bossEntrance.x, layout.bossEntrance.y, layout.bossEntrance.z)
				end
			elseif inZone and outsideWall then
				if runtime.session.barrierActive then
					placeCharacter(snap.player, layout.bossSpawn.x, layout.bossSpawn.y, layout.bossSpawn.z)
				else
					local ok, nextWorld = DungeonRuntimeDomain.leaveBossZone(world, data, snap.userId, now)
					if ok then
						world = nextWorld :: DungeonRuntimeDomain.DungeonWorldState
					end
				end
			end
		end
	end
end

local function ensureSwarm(floorNumber: number): FieldMobDomain.FloorMobSwarmState?
	local data = dungeonData
	if data == nil then
		return nil
	end
	local floorCfg = data.floorsByNumber[floorNumber]
	if floorCfg == nil then
		return nil
	end
	local swarm = swarms[floorNumber]
	if swarm == nil then
		swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		swarms[floorNumber] = swarm
	end
	local current = world
	local runtime = if current ~= nil then current.floors[floorNumber] else nil
	if runtime ~= nil then
		local effectiveCount = runtime.session.fieldMobScaling.effectivePlayerCount
		local mult = floorCfg.hpMults[effectiveCount] or 1
		if swarm.hpMultiplier ~= mult then
			swarm = FieldMobDomain.syncPartyHpMultiplier(swarm, mult)
			swarms[floorNumber] = swarm
		end
	end
	return swarm
end

local function broadcastMobMotion(floorNumber: number)
	local event = mobMotionEvent
	local swarm = swarms[floorNumber]
	local current = world
	if event == nil or swarm == nil or current == nil then
		return
	end
	local packet =
		MobMotionCodec.encode(floorNumber, Workspace:GetServerTimeNow(), FieldMobDomain.toMotionEntries(swarm))
	for userId, occupiedFloor in current.playerFloor do
		if occupiedFloor == floorNumber then
			local player = Players:GetPlayerByUserId(userId)
			if player ~= nil then
				event:FireClient(player, packet)
			end
		end
	end
end

local function stepFieldSwarm(floorNumber: number, dt: number)
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return
	end
	local floorCfg = data.floorsByNumber[floorNumber]
	if floorCfg == nil then
		return
	end
	local swarm = ensureSwarm(floorNumber)
	if swarm == nil then
		return
	end
	local fieldPlayers: { FieldMobDomain.FieldPlayerInput } = {}
	for userId, occupiedFloor in current.playerFloor do
		if occupiedFloor == floorNumber then
			local player = Players:GetPlayerByUserId(userId)
			local x = 0
			local z = 0
			local alive = false
			if player ~= nil then
				alive = isAlive(player) and not IdleLoopAdapter.isCarryingCage(userId)
				local root = playerRoot(player)
				if root ~= nil then
					x = root.Position.X
					z = root.Position.Z
				end
			end
			table.insert(fieldPlayers, {
				userId = userId,
				x = x,
				z = z,
				alive = alive,
			})
		end
	end
	local now = os.clock()
	local nextSwarm, mobAttacks = FieldMobDomain.stepSwarm(swarm, floorCfg, data, fieldPlayers, now, dt, function()
		return rng:NextNumber()
	end)
	swarms[floorNumber] = nextSwarm
	for _, attack in mobAttacks do
		if not IdleLoopAdapter.isCarryingCage(attack.targetUserId) and not isInvulnerable(attack.targetUserId, now) then
			local player = Players:GetPlayerByUserId(attack.targetUserId)
			local character = if player ~= nil then player.Character else nil
			local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
			if humanoid ~= nil and humanoid.Health > 0 then
				local takenDamage = CheatRuntimeAdapter.resolveTakenDamage(attack.targetUserId, attack.damage)
				if takenDamage > 0 then
					humanoid:TakeDamage(takenDamage)
				end
			end
		end
	end
	broadcastMobMotion(floorNumber)
end

local function stepFloor(floorNumber: number, dt: number)
	local data = dungeonData
	local current = world
	if data == nil or current == nil or current.floors[floorNumber] == nil then
		return
	end
	local visual = ensureFloor(floorNumber)
	local bossPos = if visual ~= nil and visual.bossRoot ~= nil then visual.bossRoot.Position else Vector3.new(0, 0, 0)
	local candidates: { DungeonRuntimeDomain.PlayerCandidateInput } = {}
	local runtime = current.floors[floorNumber]
	for userId, present in runtime.session.bossZonePlayers do
		if present then
			local player = Players:GetPlayerByUserId(userId)
			local distance = 999
			local alive = false
			if player ~= nil then
				alive = isAlive(player) and not IdleLoopAdapter.isCarryingCage(userId)
				local root = playerRoot(player)
				if root ~= nil then
					distance = horizontalDistance(root.Position, bossPos)
				end
			end
			table.insert(candidates, {
				userId = userId,
				distance = distance,
				alive = alive,
			})
		end
	end
	local now = os.clock()
	local nextWorld, events = DungeonRuntimeDomain.stepFloor(current, data, floorNumber, now, dt, candidates, function()
		return rng:NextNumber()
	end)
	world = nextWorld
	if visual ~= nil then
		for _, event in events do
			applyStepEvent(visual, event, now)
		end
		updateBossTransform(visual, dt)
		refreshFloorVisual(visual)
	end
	if #events > 0 then
		pushFloor(floorNumber)
	end
	stepFieldSwarm(floorNumber, dt)
end

local function onDied(player: Player)
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return
	end
	local floorNumber = current.playerFloor[player.UserId]
	if floorNumber == nil then
		return
	end
	local nextWorld, destination = DungeonRuntimeDomain.onPlayerDeath(current, data, player.UserId, os.clock())
	world = nextWorld
	if destination ~= nil then
		pendingRespawn[player.UserId] = {
			floor = floorNumber,
			destination = destination,
		}
	end
	local visual = floorModels[floorNumber]
	if visual ~= nil then
		refreshFloorVisual(visual)
	end
	pushFloor(floorNumber)
end

local function hookDied(player: Player, character: Model)
	local previous = deathConnections[player.UserId]
	if previous ~= nil then
		previous:Disconnect()
		deathConnections[player.UserId] = nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return
	end
	deathConnections[player.UserId] = humanoid.Died:Connect(function()
		onDied(player)
	end)
end

local function onCharacterAdded(player: Player, character: Model)
	task.defer(function()
		if player.Parent ~= Players or player.Character ~= character or character.Parent == nil then
			return
		end
		hookDied(player, character)
		local pending = pendingRespawn[player.UserId]
		local current = world
		if pending == nil or current == nil or current.playerFloor[player.UserId] ~= pending.floor then
			pendingRespawn[player.UserId] = nil
			return
		end
		local ok, root = pcall(function()
			return character:WaitForChild("HumanoidRootPart", 8)
		end)
		if
			not ok
			or root == nil
			or not root:IsA("BasePart")
			or player.Parent ~= Players
			or player.Character ~= character
			or pendingRespawn[player.UserId] ~= pending
		then
			return
		end
		local layout = layoutFor(pending.floor)
		if layout == nil or world == nil or world.playerFloor[player.UserId] ~= pending.floor then
			pendingRespawn[player.UserId] = nil
			return
		end
		local point = if pending.destination == "BossEntrance" then layout.bossEntrance else layout.dungeonEntrance
		local origin = Vector3.new(point.x, point.y, point.z)
		character:PivotTo(CFrame.lookAt(origin, origin + Vector3.new(0, 0, -1)))
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		pendingRespawn[player.UserId] = nil
	end)
end

local function watchPlayer(player: Player)
	if characterConnections[player.UserId] ~= nil then
		return
	end
	characterConnections[player.UserId] = player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character ~= nil then
		onCharacterAdded(player, player.Character)
	end
end

local function cancelAutoReturn(userId: number)
	local pending = autoReturnTasks[userId]
	if pending ~= nil then
		autoReturnTasks[userId] = nil
		task.cancel(pending)
	end
end

local function forgetPlayer(player: Player)
	local userId = player.UserId
	cancelAutoReturn(userId)
	local data = dungeonData
	local current = world
	if data ~= nil and current ~= nil and current.playerFloor[userId] ~= nil then
		local floorNumber = current.playerFloor[userId]
		world = DungeonRuntimeDomain.leaveFloor(current, data, userId, os.clock())
		if floorNumber ~= nil then
			pushFloor(floorNumber)
		end
	end
	pendingRespawn[userId] = nil
	local deathConn = deathConnections[userId]
	if deathConn ~= nil then
		deathConn:Disconnect()
		deathConnections[userId] = nil
	end
	local characterConn = characterConnections[userId]
	if characterConn ~= nil then
		characterConn:Disconnect()
		characterConnections[userId] = nil
	end
	if requestGate ~= nil then
		requestGate:forget(userId)
	end
end

local function tryEnter(player: Player, floorNumber: number)
	local userId = player.UserId
	if not IdleLoopAdapter.canEnterDungeon(userId) then
		pushSync(player, false)
		return
	end
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return
	end
	cancelAutoReturn(userId)
	local now = os.clock()
	local previous = current.playerFloor[userId]
	if previous ~= nil and previous ~= floorNumber then
		world = DungeonRuntimeDomain.leaveFloor(current, data, userId, now)
		current = world :: DungeonRuntimeDomain.DungeonWorldState
		pendingRespawn[userId] = nil
	end
	local ok, nextWorld =
		DungeonRuntimeDomain.enterFloor(current, data, userId, floorNumber, IdleLoopAdapter.getHunterLevel(userId), now)
	if not ok then
		pushSync(player, false)
		return
	end
	world = nextWorld :: DungeonRuntimeDomain.DungeonWorldState
	pendingRespawn[userId] = nil
	local visual = ensureFloor(floorNumber)
	if visual ~= nil then
		local entrance = visual.layout.dungeonEntrance
		placeFacingNorth(player, entrance.x, entrance.y, entrance.z)
	end
	ensureSwarm(floorNumber)
	broadcastMobMotion(floorNumber)
	if previous ~= nil and previous ~= floorNumber then
		pushFloor(previous)
	end
	pushFloor(floorNumber)
end

local function tryLeave(player: Player)
	local userId = player.UserId
	cancelAutoReturn(userId)
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return
	end
	local floorNumber = current.playerFloor[userId]
	if floorNumber == nil then
		return
	end
	world = DungeonRuntimeDomain.leaveFloor(current, data, userId, os.clock())
	pendingRespawn[userId] = nil
	local returnPos = IdleLoopAdapter.getLobbyReturnPosition(userId) or LOBBY_RETURN
	placeCharacter(player, returnPos.X, returnPos.Y, returnPos.Z)
	pushFloor(floorNumber)
	pushSync(player, false)
end

returnToLobby = tryLeave

local function carriedCageUid(userId: number): string?
	local profile = IdleLoopAdapter.getProfile(userId)
	local carrying = if profile ~= nil then profile.carryingCage else nil
	return if carrying ~= nil then carrying.uid else nil
end

local function scheduleAutoReturn(player: Player, floorNumber: number)
	local userId = player.UserId
	local carryUid = carriedCageUid(userId)
	if carryUid == nil then
		return
	end
	cancelAutoReturn(userId)
	-- The task is its own unique token, even across cancellation and rejoin.
	autoReturnTasks[userId] = task.delay(autoReturnDelaySec, function()
		if autoReturnTasks[userId] ~= coroutine.running() then
			return
		end
		autoReturnTasks[userId] = nil
		local current = world
		if
			player.Parent == Players
			and Players:GetPlayerByUserId(userId) == player
			and current ~= nil
			and current.playerFloor[userId] == floorNumber
			and IdleLoopAdapter.isCarryingCage(userId)
			and carriedCageUid(userId) == carryUid
		then
			tryLeave(player)
		end
	end)
end

local function readFloor(value: unknown): number?
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge or value ~= math.floor(value) then
		return nil
	end
	return value
end

local function onDungeonAction(player: Player, action: unknown, payload: unknown)
	if player.Parent == nil or type(action) ~= "string" or requestGate == nil then
		return
	end
	if requestGate:check(player.UserId, action) ~= true then
		return
	end
	local body = if type(payload) == "table" then payload :: { [string]: any } else {}
	if action == "EnterFloor" then
		local floorNumber = readFloor(body.floor)
		if floorNumber ~= nil then
			tryEnter(player, floorNumber)
		end
	elseif action == "LeaveFloor" then
		tryLeave(player)
	elseif action == "RequestSync" then
		pushSync(player, false)
	end
end

local function attachPortal(boot: LobbyWhiteboxAdapter.LobbyBoot)
	local portal = boot.folder:FindFirstChild("Lobby_DungeonPortal", true)
	local pit = if portal ~= nil then portal:FindFirstChild("PortalPit", true) else nil
	if pit == nil or not pit:IsA("BasePart") then
		warn("[Dungeon] Lobby_DungeonPortal.PortalPit missing")
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "EnterDungeonPrompt"
	prompt.ActionText = Localization.getText(LocalizationKeys.Prompt_EnterDungeon)
	prompt.ObjectText = Localization.getText(LocalizationKeys.Lobby_DungeonPortal_Name)
	prompt:SetAttribute("LocActionKey", LocalizationKeys.Prompt_EnterDungeon)
	prompt:SetAttribute("LocObjectKey", LocalizationKeys.Lobby_DungeonPortal_Name)
	prompt.MaxActivationDistance = 18
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = pit
	promptConnection = prompt.Triggered:Connect(function(player: Player)
		if player.Parent ~= nil then
			pushSync(player, true)
		end
	end)
end

-- Closest BasePart tagged with `partId` to `from` (several parts can share one BreakPartId, e.g. both legs).
local function nearestBreakPart(visual: FloorVisual, partId: string, from: Vector3?): BasePart?
	local entries = visual.breakParts[partId]
	if entries == nil then
		return nil
	end
	local best: BasePart? = nil
	local bestDistSq = math.huge
	for _, entry in entries do
		if entry.part.Parent ~= nil then
			if from == nil then
				return entry.part
			end
			local delta = entry.part.Position - from
			local distSq = delta:Dot(delta)
			if best == nil or distSq < bestDistSq then
				best = entry.part
				bestDistSq = distSq
			end
		end
	end
	return best
end

local function broadcastHit(
	player: Player,
	cmd: PlayerBossHit,
	outcome: DungeonRuntimeDomain.BossHitOutcome,
	visual: FloorVisual?,
	isWeakPoint: boolean
)
	local remote = hitBroadcast()
	if remote == nil then
		return
	end
	local root = playerRoot(player)
	local pos = Vector3.zero
	if visual ~= nil and visual.bossRoot ~= nil then
		pos = visual.bossRoot.Position
	end
	if cmd.partId ~= nil and visual ~= nil then
		local struck = nearestBreakPart(visual, cmd.partId, if root ~= nil then root.Position else nil)
		if struck ~= nil then
			pos = struck.Position
		end
	end
	local flat = Vector3.new(0, 0, -1)
	if root ~= nil then
		flat = Vector3.new(pos.X - root.Position.X, 0, pos.Z - root.Position.Z)
		if flat.Magnitude < 1e-3 then
			flat = Vector3.new(0, 0, -1)
		else
			flat = flat.Unit
		end
	end
	remote:FireAllClients({
		attackerUserId = player.UserId,
		x = pos.X,
		y = pos.Y + 2.4,
		z = pos.Z,
		fx = flat.X,
		fz = flat.Z,
		damage = outcome.appliedHpDamage,
		isCritical = cmd.isCritical,
		evaded = false,
		moveSlot = cmd.moveSlot,
		hitstopSec = cmd.hitstopSec,
		cameraShakePreset = cmd.cameraShakePreset,
		partId = cmd.partId,
		isWeakPoint = isWeakPoint,
		brokenPartId = outcome.brokenPartId,
		triggeredPartBreakStagger = outcome.triggeredPartBreakStagger,
	})
end

local function bossWorldPosition(floorNumber: number): (number, number, number)
	local visual = floorModels[floorNumber]
	if visual ~= nil and visual.bossRoot ~= nil then
		local pos = visual.bossRoot.Position
		return pos.X, pos.Y, pos.Z
	end
	local layout = layoutFor(floorNumber)
	if layout ~= nil then
		return layout.bossSpawn.x, layout.bossSpawn.y, layout.bossSpawn.z
	end
	return 0, 0, 0
end

function DungeonRuntimeAdapter.getPlayerFloor(userId: number): number?
	local current = world
	if current == nil then
		return nil
	end
	return current.playerFloor[userId]
end

function DungeonRuntimeAdapter.applyPlayerMobCleave(player: Player, cmd: PlayerMobCleave): boolean
	if IdleLoopAdapter.isCarryingCage(player.UserId) then
		return false
	end
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return false
	end
	local floorNumber = current.playerFloor[player.UserId]
	if floorNumber == nil then
		return false
	end
	local floorCfg = data.floorsByNumber[floorNumber]
	if floorCfg == nil then
		return false
	end
	local swarm = ensureSwarm(floorNumber)
	if swarm == nil then
		return false
	end
	local outcome = FieldMobDomain.applyPlayerCleave(
		swarm,
		floorCfg,
		data,
		{
			userId = player.UserId,
			attackerX = cmd.attackerX,
			attackerZ = cmd.attackerZ,
			dirX = cmd.dirX,
			dirZ = cmd.dirZ,
			range = cmd.range,
			halfAngleDeg = cmd.halfAngleDeg,
			damage = cmd.damage,
			maxTargets = cmd.maxTargets,
		},
		os.clock(),
		function()
			return rng:NextNumber()
		end
	)
	swarms[floorNumber] = outcome.nextSwarm
	if #outcome.hits == 0 then
		return false
	end

	local remote = hitBroadcast()
	local anchor: FieldMobDomain.MobHitEntry? = nil
	for _, hit in outcome.hits do
		if anchor == nil and hit.killed then
			anchor = hit
		end
		if remote ~= nil then
			remote:FireAllClients({
				attackerUserId = player.UserId,
				x = hit.x,
				y = hit.y + 2.2,
				z = hit.z,
				fx = cmd.dirX,
				fz = cmd.dirZ,
				damage = hit.appliedDamage,
				isCritical = cmd.isCritical,
				evaded = false,
				moveSlot = cmd.moveSlot,
				hitstopSec = cmd.hitstopSec,
				cameraShakePreset = cmd.cameraShakePreset,
			})
		end
	end

	if outcome.killedCount > 0 then
		EquipmentRuntimeAdapter.grantHunterExp(player.UserId, outcome.totalHunterExp)
		if outcome.totalGoldDrop > 0 then
			IdleLoopAdapter.grantGold(player.UserId, outcome.totalGoldDrop)
		end
		if #outcome.droppedItems > 0 then
			EquipmentRuntimeAdapter.grantMaterials(player.UserId, outcome.droppedItems)
		end
		local placedEggIds: { number } = {}
		local penFullEggIds: { number } = {}
		for _, eggId in outcome.droppedEggIds do
			if IdleLoopAdapter.grantDroppedEgg(player.UserId, eggId) then
				table.insert(placedEggIds, eggId)
			else
				table.insert(penFullEggIds, eggId)
			end
		end
		local loot = fieldLootEvent
		if loot ~= nil and anchor ~= nil then
			local payload: { [string]: any } = {
				x = anchor.x,
				y = anchor.y,
				z = anchor.z,
				hunterExp = outcome.totalHunterExp,
				placedEggIds = placedEggIds,
				penFullEggIds = penFullEggIds,
				items = outcome.droppedItems,
			}
			if outcome.totalGoldDrop > 0 then
				payload.gold = outcome.totalGoldDrop
			end
			loot:FireClient(player, payload)
		end
	end

	broadcastMobMotion(floorNumber)
	return true
end

function DungeonRuntimeAdapter.getBossHitTarget(userId: number, partId: string?, attackerPos: Vector3?): BossHitTarget?
	if IdleLoopAdapter.isCarryingCage(userId) then
		return nil
	end
	local current = world
	if current == nil then
		return nil
	end
	local floorNumber = current.playerFloor[userId]
	if floorNumber == nil then
		return nil
	end
	local runtime = current.floors[floorNumber]
	local visual = floorModels[floorNumber]
	if runtime == nil or visual == nil or visual.bossRoot == nil or runtime.boss.phase == "Dead" then
		return nil
	end
	local hitPos = visual.bossRoot.Position
	if partId ~= nil then
		-- Validate against whichever tagged part (e.g. LegL vs LegR) is actually closest to the attacker.
		local struck = nearestBreakPart(visual, partId, attackerPos)
		if struck ~= nil then
			hitPos = struck.Position
		end
	end
	return {
		floor = floorNumber,
		pos = visual.bossRoot.Position,
		hitPos = hitPos,
		bossRadius = BOSS_HIT_RADIUS,
	}
end

local function broadcastBossDropsToLobby(
	playerName: string,
	floorNumber: number,
	accessory: DataConfig.ProfileAccessory?,
	cageEggIds: { number },
	items: { FieldMobDomain.ItemDrop }
)
	local remote = lobbyDropBroadcastEvent
	if remote == nil then
		return
	end
	local candidates: { LobbyBroadcastRules.DropBroadcastCandidate } = {}
	local function addCandidate(kind: LobbyBroadcastRules.DropKind, nameKey: string?, gradeId: number)
		if nameKey ~= nil then
			table.insert(candidates, {
				playerName = playerName,
				dropKind = kind,
				itemNameKey = nameKey,
				gradeId = gradeId,
				floorNumber = floorNumber,
			})
		end
	end

	if accessory ~= nil then
		addCandidate("Accessory", accessoryNameKeys[accessory.templateId], accessory.gradeId)
	end
	for _, eggId in cageEggIds do
		local entry = cagePresentation[eggId]
		if entry ~= nil then
			addCandidate("CaptureCage", entry.nameKey, entry.gradeId)
		end
	end
	for _, item in items do
		local entry = itemPresentation[item.itemId]
		if entry ~= nil then
			addCandidate("Item", entry.nameKey, entry.gradeId)
		end
	end
	local entries = LobbyBroadcastRules.buildBroadcasts(candidates, broadcastMinGrade)
	if #entries == 0 then
		return
	end
	local connected = Players:GetPlayers()
	for _, entry in entries do
		for _, lobbyPlayer in connected do
			local current = world
			if lobbyPlayer.Parent == Players and (current == nil or current.playerFloor[lobbyPlayer.UserId] == nil) then
				remote:FireClient(lobbyPlayer, entry)
			end
		end
	end
end

function DungeonRuntimeAdapter.applyPlayerBossHit(player: Player, cmd: PlayerBossHit): boolean
	if IdleLoopAdapter.isCarryingCage(player.UserId) then
		return false
	end
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return false
	end
	local floorNumber = current.playerFloor[player.UserId]
	if floorNumber == nil then
		return false
	end
	-- Weak point = the struck part's active multiplier (post-break if already broken) is at least 1.25x.
	local isWeakPoint = false
	local floorCfgForHit = data.floorsByNumber[floorNumber]
	local runtimeForHit = current.floors[floorNumber]
	if cmd.partId ~= nil and floorCfgForHit ~= nil and runtimeForHit ~= nil then
		local partList = data.bossPartsByMonsterId[floorCfgForHit.bossMonsterId]
		local runtimePart = runtimeForHit.boss.parts[cmd.partId]
		local alreadyBroken = runtimePart ~= nil and runtimePart.broken == true
		for _, partConfig in partList or {} do
			if partConfig.breakPartId == cmd.partId then
				local mult = partConfig.hitZoneMult
				if alreadyBroken and partConfig.brokenHitZoneMult ~= nil then
					mult = partConfig.brokenHitZoneMult
				end
				isWeakPoint = mult >= WEAK_POINT_MIN_MULT
				break
			end
		end
	end
	local outcome = DungeonRuntimeDomain.applyBossHit(current, data, {
		userId = player.UserId,
		damage = cmd.damage,
		stunDamage = cmd.stunDamage,
		knockdownDamage = cmd.knockdownDamage,
		partBreakDamage = cmd.partBreakDamage,
		partId = cmd.partId,
	}, os.clock())
	if not outcome.accepted then
		return false
	end
	world = outcome.nextWorld
	local visual = floorModels[floorNumber]
	broadcastHit(player, cmd, outcome, visual, isWeakPoint)
	if visual ~= nil then
		refreshFloorVisual(visual)
	end
	local anchorX, anchorY, anchorZ = bossWorldPosition(floorNumber)
	if outcome.bonusDrop ~= nil then
		-- Every encounter participant is rewarded for the break, not only the player who landed it.
		local recipients = outcome.breakRecipientUserIds
		if #recipients == 0 then
			recipients = { player.UserId }
		end
		local grantDrops = {
			{
				itemId = outcome.bonusDrop.itemId,
				count = outcome.bonusDrop.count,
			},
		}
		for _, userId in recipients do
			EquipmentRuntimeAdapter.grantMaterials(userId, grantDrops)
			local loot = fieldLootEvent
			local recipient = Players:GetPlayerByUserId(userId)
			if loot ~= nil and recipient ~= nil then
				loot:FireClient(recipient, {
					x = anchorX,
					y = anchorY,
					z = anchorZ,
					items = { outcome.bonusDrop },
				})
			end
		end
	end
	if outcome.bossKilled then
		local floorCfg = data.floorsByNumber[floorNumber]
		local bossMonster = if floorCfg ~= nil then data.monstersById[floorCfg.bossMonsterId] else nil
		for _, userId in outcome.participantUserIds do
			local recipient = Players:GetPlayerByUserId(userId)
			EquipmentRuntimeAdapter.grantHunterExp(userId, outcome.hunterExpReward)
			if outcome.goldReward > 0 then
				IdleLoopAdapter.grantGold(userId, outcome.goldReward)
			end
			local placedEggIds: { number } = {}
			local penFullEggIds: { number } = {}
			local carriedEggId: number? = nil
			local items: { FieldMobDomain.ItemDrop } = {}
			local materialsGranted = false
			local accessory: DataConfig.ProfileAccessory? = nil
			if bossMonster ~= nil then
				local rolled = FieldMobDomain.rollMonsterDrops(bossMonster, function()
					return rng:NextNumber()
				end)
				items = rolled.droppedItems
				if #items > 0 then
					materialsGranted = EquipmentRuntimeAdapter.grantMaterials(userId, items)
				end
				for _, eggId in rolled.droppedEggIds do
					if
						carriedEggId == nil
						and recipient ~= nil
						and recipient.Parent == Players
						and IdleLoopAdapter.startCarryCage(userId, eggId, floorNumber)
					then
						carriedEggId = eggId
						scheduleAutoReturn(recipient, floorNumber)
					elseif IdleLoopAdapter.grantDroppedEgg(userId, eggId) then
						table.insert(placedEggIds, eggId)
					else
						table.insert(penFullEggIds, eggId)
					end
				end
			end
			if floorCfg ~= nil then
				local granted, dropped = EquipmentRuntimeAdapter.grantBossAccessory(userId, floorCfg.bossMonsterId)
				if granted and dropped ~= nil then
					accessory = dropped
				end
			end
			local loot = fieldLootEvent
			if recipient ~= nil and recipient.Parent == Players then
				local cageIds = table.clone(placedEggIds)
				if carriedEggId ~= nil then
					table.insert(cageIds, 1, carriedEggId)
				end
				broadcastBossDropsToLobby(
					if recipient.DisplayName ~= "" then recipient.DisplayName else recipient.Name,
					floorNumber,
					accessory,
					cageIds,
					if materialsGranted then items else {}
				)
				if loot ~= nil then
					local payload: { [string]: any } = {
						x = anchorX,
						y = anchorY,
						z = anchorZ,
						hunterExp = outcome.hunterExpReward,
						placedEggIds = placedEggIds,
						penFullEggIds = penFullEggIds,
						carriedEggId = carriedEggId,
						items = items,
						accessory = accessory,
					}
					if outcome.goldReward > 0 then
						payload.gold = outcome.goldReward
					end
					loot:FireClient(recipient, payload)
				end
			end
		end
	end
	pushFloor(floorNumber)
	return true
end

local function readAutoReturnDelay(consts: { TableData.Row }): number
	for _, row in consts do
		if row.Key == "CageCarryAutoReturnDelaySec" then
			local value = tonumber(row.Value)
			if value ~= nil and value >= 0 and value < math.huge then
				return value
			end
		end
	end
	return DEFAULT_AUTO_RETURN_DELAY_SEC
end

local function readConstOptional(rows: { TableData.Row }, key: string, fallback: number): number
	for _, row in rows do
		if row.Key == key then
			return tonumber(row.Value) or fallback
		end
	end
	return fallback
end

local function readDropPresentation(sheet: string): { [number]: DropPresentation }
	local lookup: { [number]: DropPresentation } = {}
	for _, row in TableData.rows(sheet) do
		local id = tonumber(row.Id)
		local gradeId = tonumber(row.GradeId)
		if id ~= nil and gradeId ~= nil and type(row.NameKey) == "string" then
			lookup[id] = { nameKey = row.NameKey, gradeId = gradeId }
		end
	end
	return lookup
end

local function presentationLabels(source: { [number]: DropPresentation }): { [number]: BossDropPreviewRules.DropLabel }
	local labels: { [number]: BossDropPreviewRules.DropLabel } = {}
	for id, entry in source do
		labels[id] = {
			nameKey = entry.nameKey,
			gradeId = entry.gradeId,
		}
	end
	return labels
end

local function loadAccessoryRows(): { BossDropPreviewRules.AccessoryRowInput }
	local rows: { BossDropPreviewRules.AccessoryRowInput } = {}
	for _, row in TableData.rows("AccessoryDataSheet") do
		local id = tonumber(row.Id)
		local sourceBossId = tonumber(row.SourceBossId)
		local dropWeight = tonumber(row.DropWeight)
		if id ~= nil and sourceBossId ~= nil and type(row.Slot) == "string" and type(row.NameKey) == "string" then
			table.insert(rows, {
				id = id,
				slot = row.Slot,
				nameKey = row.NameKey,
				sourceBossId = sourceBossId,
				dropWeight = if dropWeight ~= nil then dropWeight else 0,
			})
		end
	end
	return rows
end

local function buildBossPreviews()
	local data = dungeonData
	if data == nil then
		return
	end
	local accessories = loadAccessoryRows()
	local eggLabels = presentationLabels(cagePresentation)
	local itemLabels = presentationLabels(itemPresentation)
	table.clear(bossPreviewByFloor)
	for _, floorCfg in data.floorList do
		local monster = data.monstersById[floorCfg.bossMonsterId]
		if monster ~= nil then
			bossPreviewByFloor[floorCfg.floor] = BossDropPreviewRules.build({
				floorCfg = floorCfg,
				bossMonster = monster,
				bossParts = data.bossPartsByMonsterId[floorCfg.bossMonsterId] or {},
				accessories = accessories,
				eggLabels = eggLabels,
				itemLabels = itemLabels,
			})
		end
	end
end

function DungeonRuntimeAdapter.init(boot: LobbyWhiteboxAdapter.LobbyBoot)
	if started then
		return
	end
	started = true
	local consts = TableData.rows("ConstDataSheet")
	autoReturnDelaySec = readAutoReturnDelay(consts)
	broadcastMinGrade = LobbyBroadcastRules.sanitizeMinGrade(readConstOptional(consts, "LobbyDropBroadcastMinGrade", 4))
	cagePresentation = readDropPresentation("EggDataSheet")
	itemPresentation = readDropPresentation("ItemDataSheet")
	for _, row in TableData.rows("AccessoryDataSheet") do
		local id = tonumber(row.Id)
		if id ~= nil and type(row.NameKey) == "string" then
			accessoryNameKeys[id] = row.NameKey
		end
	end
	dungeonData = DungeonTableLoader.build({
		consts = consts,
		dungeons = TableData.rows("DungeonDataSheet"),
		monsters = TableData.rows("MonsterDataSheet"),
		bossParts = TableData.rows("BossPartDataSheet"),
		bossPatterns = TableData.rows("BossPatternDataSheet"),
	})
	world = DungeonRuntimeDomain.createWorld(dungeonData)
	buildBossPreviews()

	local existingFolder = Workspace:FindFirstChild("WildHunterDungeons")
	if existingFolder ~= nil then
		existingFolder:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "WildHunterDungeons"
	folder.Parent = Workspace
	ensureFloor(1)

	actionEvent, syncEvent = ensureRemotes()
	ensureFieldChannels()
	requestGate = RequestGate.new({
		Actions = {
			EnterFloor = 0.5,
			LeaveFloor = 0.5,
			RequestSync = 0.4,
		},
		Capacity = 10,
		RefillPerSecond = 5,
		MaxActionLength = 32,
		Clock = os.clock,
	})
	attachPortal(boot)
	actionConnection = actionEvent.OnServerEvent:Connect(onDungeonAction)
	addedConnection = Players.PlayerAdded:Connect(watchPlayer)
	removingConnection = Players.PlayerRemoving:Connect(forgetPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	heartbeatConnection = RunService.Heartbeat:Connect(function(dt: number)
		if dt ~= dt or dt < 0 then
			dt = 0
		elseif dt > 0.25 then
			dt = 0.25
		end
		resolveZones()
		local decorNow = os.clock()
		for _, floorNumber in occupiedFloors() do
			local floorVisual = floorModels[floorNumber]
			if floorVisual ~= nil then
				animateBossDecor(floorVisual, decorNow)
			end
		end
		stepAccumulator += dt
		while stepAccumulator >= STEP_SEC do
			stepAccumulator -= STEP_SEC
			for _, floorNumber in occupiedFloors() do
				stepFloor(floorNumber, STEP_SEC)
			end
		end
		syncAccumulator += dt
		if syncAccumulator >= SYNC_SEC then
			syncAccumulator = 0
			for _, floorNumber in occupiedFloors() do
				pushFloor(floorNumber)
			end
		end
	end)

	-- Idle starts before Dungeon, so subscribe after the Dungeon remotes are ready
	-- and replay current state for players who loaded before subscription.
	entryBlockDisconnect = IdleLoopAdapter.onEntryBlockChanged(function(player)
		if player.Parent ~= Players then
			return
		end
		if not IdleLoopAdapter.isCarryingCage(player.UserId) then
			cancelAutoReturn(player.UserId)
		end
		pushSync(player, false)
	end)
	for _, player in Players:GetPlayers() do
		pushSync(player, false)
	end

	game:BindToClose(function()
		for _, visual in floorModels do
			if visual.bossModel ~= nil then
				AnimationDriver.cleanup(visual.bossModel)
			end
		end
		if entryBlockDisconnect ~= nil then
			entryBlockDisconnect()
			entryBlockDisconnect = nil
		end
		for userId in autoReturnTasks do
			cancelAutoReturn(userId)
		end
		if actionConnection ~= nil then
			actionConnection:Disconnect()
			actionConnection = nil
		end
		if addedConnection ~= nil then
			addedConnection:Disconnect()
			addedConnection = nil
		end
		if removingConnection ~= nil then
			removingConnection:Disconnect()
			removingConnection = nil
		end
		if heartbeatConnection ~= nil then
			heartbeatConnection:Disconnect()
			heartbeatConnection = nil
		end
		if promptConnection ~= nil then
			promptConnection:Disconnect()
			promptConnection = nil
		end
		for _, connection in landmarkPromptConnections do
			connection:Disconnect()
		end
		table.clear(landmarkPromptConnections)
		for userId, connection in characterConnections do
			connection:Disconnect()
			characterConnections[userId] = nil
		end
		for userId, connection in deathConnections do
			connection:Disconnect()
			deathConnections[userId] = nil
		end
	end)
end

return DungeonRuntimeAdapter
