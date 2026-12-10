--!strict
-- Thin B1F–B15F runtime: whitebox floors, AshWyvern arena, and DungeonRuntimeDomain.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local TableData = require(ReplicatedStorage.Core.TableData)
local DungeonTableLoader = require(ReplicatedStorage.Shared.Config.DungeonTableLoader)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local MobMotionCodec = require(ReplicatedStorage.Shared.Util.MobMotionCodec)
local BossCombatFSM = require(ReplicatedStorage.Shared.Rules.BossCombatFSM)
local DungeonLayoutRules = require(ReplicatedStorage.Shared.Rules.DungeonLayoutRules)
local DungeonRuntimeDomain = require(script.Parent.Parent.Domain.DungeonRuntimeDomain)
local FieldMobDomain = require(script.Parent.Parent.Domain.FieldMobDomain)
local RequestGate = require(script.Parent.Parent.Domain.RequestGate)
local IdleLoopAdapter = require(script.Parent.IdleLoopAdapter)
local EquipmentRuntimeAdapter = require(script.Parent.EquipmentRuntimeAdapter)
local LobbyWhiteboxAdapter = require(script.Parent.LobbyWhiteboxAdapter)

local DungeonRuntimeAdapter = {}

local STEP_SEC = 0.1
local SYNC_SEC = 0.5
local BOSS_HIT_RADIUS = 8
local BARRIER_SEGMENTS = 24
local BARRIER_HEIGHT = 18
local PART_ORDER = { "Horn", "Tail", "Wing" }
local LOBBY_RETURN = Vector3.new(0, 4, 28)
local DEFAULT_AUTO_RETURN_DELAY_SEC = 3.0

local CRIMSON = Color3.fromRGB(239, 68, 68)
local CYAN = Color3.fromRGB(6, 182, 212)
local DECK_COLOR = Color3.fromRGB(58, 64, 74)
local WALL_COLOR = Color3.fromRGB(42, 46, 54)
local EMERALD = Color3.fromRGB(34, 197, 94)
local AMBER = Color3.fromRGB(245, 158, 11)
local BODY_COLOR = Color3.fromRGB(72, 64, 58)
local HEAD_COLOR = Color3.fromRGB(92, 78, 68)
local HORN_COLOR = Color3.fromRGB(230, 190, 120)
local TAIL_COLOR = Color3.fromRGB(90, 70, 62)
local WING_COLOR = Color3.fromRGB(120, 48, 42)
local TELEGRAPH_COLOR = Color3.fromRGB(245, 158, 11)

type BreakVisual = {
	part: BasePart,
	baseSize: Vector3,
	baseTransparency: number,
}

type BodyVisual = {
	part: BasePart,
	baseTransparency: number,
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
	bossModel: Model?,
	bossRoot: BasePart?,
	bodyParts: { BodyVisual },
	breakParts: { [string]: BreakVisual },
	nameGui: BillboardGui?,
	telegraph: TelegraphVisual?,
	barrierShown: boolean?,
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
}

export type PlayerBossHit = {
	damage: number,
	stunDamage: number,
	knockdownDamage: number,
	partBreakDamage: number,
	partId: string?,
	isCritical: boolean,
	moveSlot: string,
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

local started = false
local world: DungeonRuntimeDomain.DungeonWorldState? = nil
local dungeonData: DungeonTableLoader.LoadedDungeonData? = nil
local requestGate: RequestGate.RequestGate<number>? = nil
local actionEvent: RemoteEvent? = nil
local syncEvent: RemoteEvent? = nil
local mobMotionEvent: UnreliableRemoteEvent? = nil
local fieldLootEvent: RemoteEvent? = nil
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

local BREAK_OFFSETS: { [string]: { size: Vector3, cframe: CFrame, color: Color3 } } = {
	Horn = {
		size = Vector3.new(0.7, 1.8, 0.7),
		cframe = CFrame.new(0.35, 6.5, -1.7),
		color = HORN_COLOR,
	},
	Tail = {
		size = Vector3.new(1.15, 0.85, 5.4),
		cframe = CFrame.new(0, 2.1, 3.6),
		color = TAIL_COLOR,
	},
	Wing = {
		size = Vector3.new(0.4, 2.5, 4.6),
		cframe = CFrame.new(3.1, 4.3, -0.5) * CFrame.Angles(0, 0, math.rad(-18)),
		color = WING_COLOR,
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
	})
end

local function rememberBreak(visual: FloorVisual, part: BasePart, partId: string)
	part.CanCollide = false
	part.CanQuery = true
	visual.breakParts[partId] = {
		part = part,
		baseSize = part.Size,
		baseTransparency = part.Transparency,
	}
end

local function applyPartAttributes(part: BasePart, config: BossCombatFSM.BossPartConfig)
	part:SetAttribute("HitZone", config.hitZone)
	part:SetAttribute("HitZoneMult", config.hitZoneMult)
	part:SetAttribute("BreakPartId", config.breakPartId)
	part:SetAttribute("BreakThresholdRatio", config.breakThresholdRatio)
	part.CanCollide = false
	part.CanQuery = true
end

local function findPrefab(prefabName: string): Model?
	local folder = ServerStorage:FindFirstChild("Prefabs")
	if folder == nil then
		return nil
	end
	local found = folder:FindFirstChild(prefabName)
	if found ~= nil and found:IsA("Model") then
		return found
	end
	return nil
end

local function warnMissing(model: Model, name: string)
	if model:FindFirstChild(name, true) == nil then
		warn("[Dungeon] Boss prefab missing " .. name)
	end
end

local function placeBoss(model: Model, root: BasePart, layout: DungeonLayoutRules.FloorLayout)
	model.PrimaryPart = root
	model.WorldPivot = root.CFrame
	local spawn = layout.bossSpawn
	local origin = Vector3.new(spawn.x, spawn.y, spawn.z)
	model:PivotTo(CFrame.lookAt(origin, origin + Vector3.new(0, 0, 8)))
	root.Anchored = true
	root.CanCollide = false
end

local function addHumanoid(model: Model)
	if model:FindFirstChildOfClass("Humanoid") ~= nil then
		return
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = 100000
	humanoid.Health = 100000
	humanoid.Parent = model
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

	local head = makePart(
		"Head",
		Vector3.new(2.4, 1.9, 2.6),
		CFrame.new(0, 5.35, -1.55) * CFrame.Angles(math.rad(18), 0, 0),
		HEAD_COLOR,
		model,
		false
	)
	head.CanQuery = true
	rememberBody(visual, head)

	local configsById: { [string]: BossCombatFSM.BossPartConfig } = {}
	for _, config in parts do
		configsById[config.breakPartId] = config
	end
	for _, partId in PART_ORDER do
		local offset = BREAK_OFFSETS[partId]
		local config = configsById[partId]
		if offset ~= nil then
			local part = makePart("Part_" .. partId, offset.size, offset.cframe, offset.color, model, false)
			if config ~= nil then
				applyPartAttributes(part, config)
			else
				part.CanQuery = true
				part:SetAttribute("BreakPartId", partId)
			end
			rememberBreak(visual, part, partId)
		end
	end

	ensureAttachment(root, "VFX_Origin", Vector3.new(0, 1.2, -1.4))
	local overhead = ensureAttachment(root, "UI_Overhead", Vector3.new(0, 5.4, 0))
	addHumanoid(model)
	visual.nameGui = attachBossBillboard(overhead, monster.nameKey)
	visual.bossRoot = root
	visual.bossModel = model
	placeBoss(model, root, visual.layout)
	model.Parent = visual.model
	return model
end

local function adoptPrefab(
	visual: FloorVisual,
	prefab: Model,
	monster: DungeonTableLoader.MonsterConfig,
	parts: { BossCombatFSM.BossPartConfig }
): Model
	local model = prefab:Clone()
	model.Name = monster.prefabName
	local root = model:FindFirstChild("HumanoidRootPart", true)
	if root == nil or not root:IsA("BasePart") then
		warn("[Dungeon] Boss prefab missing HumanoidRootPart; using whitebox")
		model:Destroy()
		return buildWhiteboxBoss(visual, monster, parts)
	end
	warnMissing(model, "VFX_Origin")
	warnMissing(model, "UI_Overhead")
	local overhead = model:FindFirstChild("UI_Overhead", true)
	if overhead == nil or not overhead:IsA("Attachment") then
		overhead = ensureAttachment(root, "UI_Overhead", Vector3.new(0, 6, 0))
	end
	for _, config in parts do
		local tagged = false
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") and descendant:GetAttribute("BreakPartId") == config.breakPartId then
				applyPartAttributes(descendant, config)
				rememberBreak(visual, descendant, config.breakPartId)
				tagged = true
			end
		end
		if not tagged then
			warn("[Dungeon] Boss prefab missing BreakPartId " .. config.breakPartId)
		end
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= root and visual.breakParts[descendant.Name] == nil then
			local partId = descendant:GetAttribute("BreakPartId")
			if type(partId) ~= "string" then
				descendant.CanCollide = false
				rememberBody(visual, descendant)
			end
		end
	end
	addHumanoid(model)
	visual.nameGui = attachBossBillboard(overhead, monster.nameKey)
	visual.bossRoot = root
	visual.bossModel = model
	placeBoss(model, root, visual.layout)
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
	local prefab = findPrefab(monster.prefabName)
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
		part.Transparency = 0.9
		table.insert(visual.barrierParts, part)
	end
	visual.barrierShown = false
end

local function applyBarrier(visual: FloorVisual, active: boolean)
	if visual.barrierShown == active then
		return
	end
	visual.barrierShown = active
	for _, part in visual.barrierParts do
		part.CanCollide = active
		if active then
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
		bossModel = nil,
		bossRoot = nil,
		bodyParts = {},
		breakParts = {},
		nameGui = nil,
		telegraph = nil,
		barrierShown = nil,
	}
	buildBarrier(visual)
	buildBoss(visual, floorNumber)
	model.Parent = folder
	floorModels[floorNumber] = visual
	return visual
end

local function ensureFloor(floorNumber: number): FloorVisual?
	local existing = floorModels[floorNumber]
	if existing ~= nil and existing.model.Parent ~= nil then
		return existing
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
		if part ~= nil then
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

local function buildPayload(userId: number, openSelector: boolean): { [string]: any }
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
		floors = floors,
		boss = boss,
	}
end

local function pushSync(player: Player, openSelector: boolean)
	local remote = syncEvent
	if remote == nil or player.Parent ~= Players then
		return
	end
	remote:FireClient(player, buildPayload(player.UserId, openSelector))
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

local function reconcileBreaks(visual: FloorVisual, boss: DungeonRuntimeDomain.FloorRuntimeState, alive: boolean)
	for partId, entry in visual.breakParts do
		if not alive then
			entry.part.Transparency = 1
		else
			local runtime = boss.boss.parts[partId]
			if runtime ~= nil and runtime.broken then
				entry.part.Transparency = 0.72
				entry.part.Size = entry.baseSize * 0.45
			else
				entry.part.Transparency = entry.baseTransparency
				entry.part.Size = entry.baseSize
			end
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

local function spawnTelegraph(visual: FloorVisual, patternCode: string, targetUserId: number?)
	clearTelegraph(visual)
	local origin = if visual.bossRoot ~= nil then visual.bossRoot.Position else nil
	if origin == nil then
		local spawn = visual.layout.bossSpawn
		origin = Vector3.new(spawn.x, spawn.y, spawn.z)
	end
	local spec = DungeonLayoutRules.getTelegraphSpec(patternCode)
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
	if spec.shape == "Circle" then
		local diameter = math.max(1, spec.radius * 2)
		pad.Shape = Enum.PartType.Cylinder
		pad.Size = Vector3.new(0.35, diameter, diameter)
		pad.CFrame = CFrame.new(origin.X, y, origin.Z) * CFrame.Angles(0, 0, math.rad(90))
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
		local center = Vector3.new(origin.X, y, origin.Z) + flat * (length * 0.5)
		pad.CFrame = CFrame.lookAt(center, center + flat)
	end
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

local function damageTelegraph(visual: FloorVisual, damage: number, now: number)
	local telegraph = visual.telegraph
	if telegraph == nil then
		return
	end
	telegraph.pad.Color = CRIMSON
	telegraph.pad.Transparency = 0.12
	local current = world
	if current == nil or damage <= 0 then
		return
	end
	local runtime = current.floors[visual.layout.floor]
	if runtime == nil then
		return
	end
	for userId, present in runtime.session.encounterParticipants do
		if present and not IdleLoopAdapter.isCarryingCage(userId) and not isInvulnerable(userId, now) then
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
					humanoid:TakeDamage(damage)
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
		damageTelegraph(visual, if event.damage ~= nil then event.damage else 0, now)
	elseif event.kind == "BossHitEnd" then
		clearTelegraph(visual)
	elseif event.kind == "BossRespawned" or event.kind == "BossReset" then
		presentBoss(visual, true)
		rearmBossZone(visual.layout.floor, now)
	end
end

local function faceBoss(visual: FloorVisual, dt: number)
	local current = world
	if current == nil or visual.bossModel == nil or visual.bossRoot == nil then
		return
	end
	local runtime = current.floors[visual.layout.floor]
	if runtime == nil or not runtime.session.bossEncounterActive or runtime.bossTargetUserId == nil then
		return
	end
	local aim = targetPosition(runtime.bossTargetUserId)
	if aim == nil then
		return
	end
	local origin = visual.bossRoot.Position
	local flat = Vector3.new(aim.X - origin.X, 0, aim.Z - origin.Z)
	if flat.Magnitude < 0.25 then
		return
	end
	local desired = CFrame.lookAt(origin, origin + flat)
	local alpha = math.clamp(dt * 5, 0, 1)
	visual.bossModel:PivotTo(visual.bossModel:GetPivot():Lerp(desired, alpha))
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
				humanoid:TakeDamage(attack.damage)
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
		faceBoss(visual, dt)
		for _, event in events do
			applyStepEvent(visual, event, now)
		end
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
		character:PivotTo(CFrame.new(point.x, point.y, point.z))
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
		placeCharacter(player, entrance.x, entrance.y, entrance.z)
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

local function broadcastHit(
	player: Player,
	cmd: PlayerBossHit,
	outcome: DungeonRuntimeDomain.BossHitOutcome,
	visual: FloorVisual?
)
	local remote = hitBroadcast()
	if remote == nil then
		return
	end
	local pos = Vector3.zero
	if visual ~= nil and visual.bossRoot ~= nil then
		pos = visual.bossRoot.Position
	end
	if cmd.partId ~= nil and visual ~= nil then
		local breakVisual = visual.breakParts[cmd.partId]
		if breakVisual ~= nil then
			pos = breakVisual.part.Position
		end
	end
	local root = playerRoot(player)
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
			})
		end
	end

	if outcome.killedCount > 0 then
		EquipmentRuntimeAdapter.grantHunterExp(player.UserId, outcome.totalHunterExp)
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
			loot:FireClient(player, {
				x = anchor.x,
				y = anchor.y,
				z = anchor.z,
				hunterExp = outcome.totalHunterExp,
				placedEggIds = placedEggIds,
				penFullEggIds = penFullEggIds,
				items = outcome.droppedItems,
			})
		end
	end

	broadcastMobMotion(floorNumber)
	return true
end

function DungeonRuntimeAdapter.getBossHitTarget(userId: number, partId: string?): BossHitTarget?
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
		local breakVisual = visual.breakParts[partId]
		if breakVisual ~= nil then
			hitPos = breakVisual.part.Position
		end
	end
	return {
		floor = floorNumber,
		pos = visual.bossRoot.Position,
		hitPos = hitPos,
		bossRadius = BOSS_HIT_RADIUS,
	}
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
	broadcastHit(player, cmd, outcome, visual)
	if visual ~= nil then
		refreshFloorVisual(visual)
	end
	local anchorX, anchorY, anchorZ = bossWorldPosition(floorNumber)
	if outcome.bonusDrop ~= nil then
		local recipients = outcome.participantUserIds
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
			local placedEggIds: { number } = {}
			local penFullEggIds: { number } = {}
			local carriedEggId: number? = nil
			local items: { FieldMobDomain.ItemDrop } = {}
			local accessory = nil
			if bossMonster ~= nil then
				local rolled = FieldMobDomain.rollMonsterDrops(bossMonster, function()
					return rng:NextNumber()
				end)
				items = rolled.droppedItems
				if #items > 0 then
					EquipmentRuntimeAdapter.grantMaterials(userId, items)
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
			if loot ~= nil and recipient ~= nil and recipient.Parent == Players then
				local payload: { [string]: any } = {
					x = anchorX,
					y = anchorY,
					z = anchorZ,
					hunterExp = outcome.hunterExpReward,
					placedEggIds = placedEggIds,
					penFullEggIds = penFullEggIds,
					carriedEggId = carriedEggId,
					items = items,
				}
				if accessory ~= nil then
					payload.accessory = accessory
				end
				loot:FireClient(recipient, payload)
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

function DungeonRuntimeAdapter.init(boot: LobbyWhiteboxAdapter.LobbyBoot)
	if started then
		return
	end
	started = true
	local consts = TableData.rows("ConstDataSheet")
	autoReturnDelaySec = readAutoReturnDelay(consts)
	dungeonData = DungeonTableLoader.build({
		consts = consts,
		dungeons = TableData.rows("DungeonDataSheet"),
		monsters = TableData.rows("MonsterDataSheet"),
		bossParts = TableData.rows("BossPartDataSheet"),
		bossPatterns = TableData.rows("BossPatternDataSheet"),
	})
	world = DungeonRuntimeDomain.createWorld(dungeonData)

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
