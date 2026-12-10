--!strict
-- Thin combat runtime: rate-limited CombatAction, authoritative dummy hits, and whitebox weapons.
-- Grip while attacking or when lobby PVP is on; sheath on the back otherwise.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TableData = require(ReplicatedStorage.Core.TableData)
local CombatTableLoader = require(ReplicatedStorage.Shared.Config.CombatTableLoader)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local CombatActionFSM = require(ReplicatedStorage.Shared.Rules.CombatActionFSM)
local LobbyLayoutRules = require(ReplicatedStorage.Shared.Rules.LobbyLayoutRules)
local LobbyPvpRules = require(ReplicatedStorage.Shared.Rules.LobbyPvpRules)
local MasteryRules = require(ReplicatedStorage.Shared.Rules.MasteryRules)
local CombatSessionDomain = require(script.Parent.Parent.Domain.CombatSessionDomain)
local RequestGate = require(script.Parent.Parent.Domain.RequestGate)
local IdleLoopAdapter = require(script.Parent.IdleLoopAdapter)
local EquipmentRuntimeAdapter = require(script.Parent.EquipmentRuntimeAdapter)
local LobbyWhiteboxAdapter = require(script.Parent.LobbyWhiteboxAdapter)

local CombatRuntimeAdapter = {}

local LOBBY_FOLDER_NAME = "WildHunterLobby"
local VISUAL_SCAN_SEC = 0.2

type WeaponStyle = {
	size: Vector3,
	color: Color3,
}

type WeaponVisual = {
	character: Model,
	model: Model,
	part: Part,
	weld: Weld,
	bladeAttachment: Attachment,
	grip: Attachment,
	sheath: Attachment,
}

local WEAPON_STYLES: { [CombatActionFSM.WeaponType]: WeaponStyle } = {
	Greatsword = { size = Vector3.new(0.4, 4.2, 0.9), color = Color3.fromRGB(176, 186, 198) },
	Hammer = { size = Vector3.new(1.3, 3.4, 1.3), color = Color3.fromRGB(120, 124, 132) },
	DualBlades = { size = Vector3.new(0.28, 2.5, 0.55), color = Color3.fromRGB(214, 218, 224) },
	Staff = { size = Vector3.new(0.35, 4.6, 0.35), color = Color3.fromRGB(122, 86, 48) },
}

local started = false
local combatData: CombatTableLoader.LoadedCombatData? = nil
local requestGate = nil :: RequestGate.RequestGate<number>?
local actionEvent: RemoteEvent? = nil
local hitEvent: RemoteEvent? = nil
local actionConnection: RBXScriptConnection? = nil
local addedConnection: RBXScriptConnection? = nil
local removingConnection: RBXScriptConnection? = nil
local heartbeatConnection: RBXScriptConnection? = nil
local characterConnections: { [number]: RBXScriptConnection } = {}
local states: { [number]: CombatSessionDomain.CombatantState } = {}
local visuals: { [number]: WeaponVisual } = {}
local attackUntil: { [number]: number } = {}
local iframeByUser: { [number]: { startAt: number, endAt: number } } = {}
local spawnProtectedUntil: { [number]: number } = {}
local lastVisualScan = 0
local rng = Random.new()

local function dungeonAdapter(): any
	return (require :: any)(script.Parent.DungeonRuntimeAdapter)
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
	return ensureRemote(folder, RemoteNames.CombatAction), ensureRemote(folder, RemoteNames.CombatHitBroadcast)
end

local function isWeapon(value: string): boolean
	return MasteryRules.isValidWeaponType(value)
end

local function isSlot(value: string): boolean
	return value == "Normal1"
		or value == "Normal2"
		or value == "Normal3"
		or value == "Charge1"
		or value == "Charge2"
		or value == "Special"
		or value == "Skill1"
		or value == "Skill2"
end

local function readPayload(value: unknown): { [string]: any }?
	if typeof(value) ~= "table" then
		return nil
	end
	return value :: { [string]: any }
end

local function findPart(character: Model, names: { string }): BasePart?
	for _, name in names do
		local found = character:FindFirstChild(name)
		if found ~= nil and found:IsA("BasePart") then
			return found
		end
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function findOrCreateAttachment(
	character: Model,
	name: string,
	hostNames: { string },
	offset: CFrame
): Attachment?
	local existing = character:FindFirstChild(name, true)
	if existing ~= nil and existing:IsA("Attachment") then
		return existing
	end
	local host = findPart(character, hostNames)
	if host == nil then
		return nil
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.CFrame = offset
	attachment.Parent = host
	return attachment
end

local function destroyVisual(userId: number)
	local visual = visuals[userId]
	visuals[userId] = nil
	if visual ~= nil then
		visual.model:Destroy()
	end
end

local function placeWeapon(visual: WeaponVisual, attachment: Attachment)
	local host = attachment.Parent
	if host == nil or not host:IsA("BasePart") then
		return
	end
	visual.weld.Part0 = host
	visual.weld.C0 = attachment.CFrame
	visual.weld.C1 = visual.bladeAttachment.CFrame
end

local function applyStyle(visual: WeaponVisual, weaponType: CombatActionFSM.WeaponType)
	local style = WEAPON_STYLES[weaponType]
	visual.part.Size = style.size
	visual.part.Color = style.color
	visual.bladeAttachment.Position = Vector3.new(0, -style.size.Y * 0.42, 0)
end

local function ensureVisual(player: Player, weaponType: CombatActionFSM.WeaponType): WeaponVisual?
	local character = player.Character
	if character == nil then
		return nil
	end
	local existing = visuals[player.UserId]
	if existing ~= nil and existing.character == character and existing.model.Parent == character then
		return existing
	end
	destroyVisual(player.UserId)

	local grip = findOrCreateAttachment(character, "WeaponGrip", { "RightHand", "Right Arm" }, CFrame.new(0, -0.45, 0))
	local sheath = findOrCreateAttachment(
		character,
		"WeaponSheath",
		{ "UpperTorso", "Torso" },
		CFrame.new(0.2, 0.15, 0.65) * CFrame.Angles(0, math.rad(18), math.rad(38))
	)
	if grip == nil or sheath == nil then
		return nil
	end

	local model = Instance.new("Model")
	model.Name = "EquippedWeapon"
	local part = Instance.new("Part")
	part.Name = "MeshHost"
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = model
	model.PrimaryPart = part

	local bladeAttachment = Instance.new("Attachment")
	bladeAttachment.Name = "Handle"
	bladeAttachment.Parent = part

	local gripHost = grip.Parent
	if gripHost == nil or not gripHost:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	local weld = Instance.new("Weld")
	weld.Name = "WeaponWeld"
	weld.Part0 = gripHost
	weld.Part1 = part
	weld.Parent = part

	model.Parent = character
	local visual: WeaponVisual = {
		character = character,
		model = model,
		part = part,
		weld = weld,
		bladeAttachment = bladeAttachment,
		grip = grip,
		sheath = sheath,
	}
	applyStyle(visual, weaponType)
	placeWeapon(visual, sheath)
	visuals[player.UserId] = visual
	return visual
end

local function refreshWeaponVisual(player: Player, now: number)
	local bridge = IdleLoopAdapter.getCombatBridge(player.UserId)
	if bridge == nil then
		return
	end
	local visual = ensureVisual(player, bridge.weaponType)
	if visual == nil then
		return
	end
	applyStyle(visual, bridge.weaponType)
	local gripping = not IdleLoopAdapter.isCarryingCage(player.UserId)
		and (bridge.pvpEnabled or (attackUntil[player.UserId] or 0) > now)
	local attachmentName = LobbyLayoutRules.getWeaponAttachmentName(gripping)
	local attachment = if attachmentName == "WeaponGrip" then visual.grip else visual.sheath
	placeWeapon(visual, attachment)
end

local function findOwnedPlot(userId: number): Model?
	local bridge = IdleLoopAdapter.getCombatBridge(userId)
	if bridge ~= nil and bridge.slotIndex ~= nil then
		local slotted = LobbyWhiteboxAdapter.getPlot(bridge.slotIndex)
		if slotted ~= nil then
			return slotted
		end
	end
	local lobby = Workspace:FindFirstChild(LOBBY_FOLDER_NAME)
	if lobby == nil then
		return nil
	end
	for _, child in lobby:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == userId then
			return child
		end
	end
	return nil
end

local function dummyPosition(plot: Model): Vector3?
	local dummy = plot:FindFirstChild("TrainingDummy")
	if dummy == nil then
		return nil
	end
	if dummy:IsA("Model") then
		local root = dummy:FindFirstChild("HumanoidRootPart")
		if root ~= nil and root:IsA("BasePart") then
			return root.Position
		end
		return dummy:GetPivot().Position
	end
	if dummy:IsA("BasePart") then
		return dummy.Position
	end
	return nil
end

local function ensureState(userId: number, weaponType: CombatActionFSM.WeaponType): CombatSessionDomain.CombatantState
	local state = states[userId]
	if state == nil then
		local created = CombatSessionDomain.createState(weaponType)
		states[userId] = created
		return created
	end
	if state.weaponType ~= weaponType then
		local switchedOk, switched = CombatSessionDomain.switchWeapon(state, weaponType)
		if switchedOk and type(switched) == "table" then
			states[userId] = switched
			return switched
		end
	end
	return state
end

local function onHitDummy(player: Player, payload: { [string]: any })
	local data = combatData
	local bridge = IdleLoopAdapter.getCombatBridge(player.UserId)
	if data == nil or bridge == nil then
		return
	end
	local moveSlot = payload.moveSlot
	if type(moveSlot) ~= "string" or not isSlot(moveSlot) then
		return
	end
	local character = player.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local plot = findOwnedPlot(player.UserId)
	if plot == nil then
		return
	end
	local target = dummyPosition(plot)
	if target == nil then
		return
	end

	local state = ensureState(player.UserId, bridge.weaponType)
	local combatCtx = EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, state.weaponType)
	local result = CombatSessionDomain.validateAndResolveHit(state, data, {
		weaponType = state.weaponType,
		moveSlot = moveSlot :: CombatActionFSM.MoveSlot,
		attackerPos = { x = root.Position.X, z = root.Position.Z },
		targetPos = { x = target.X, z = target.Z },
		masteryPoints = IdleLoopAdapter.getActiveMastery(player.UserId, state.weaponType),
		targetDefense = 0,
		targetHasIFrame = false,
		now = os.clock(),
		critRoll = rng:NextNumber(),
		equipmentStats = if combatCtx ~= nil then combatCtx.equipmentStats else nil,
	})
	if not result.accepted then
		return
	end
	states[player.UserId] = result.nextState
	IdleLoopAdapter.applyCombatDummyHit(player.UserId, state.weaponType)

	local config = data.configsByType[state.weaponType]
	local move = if config ~= nil then config.moves[moveSlot :: CombatActionFSM.MoveSlot] else nil
	local recovery = if move ~= nil then math.max(move.recoveryEndSec, 0.2) else 0.4
	attackUntil[player.UserId] = os.clock() + recovery
	refreshWeaponVisual(player, os.clock())

	local flat = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	else
		flat = flat.Unit
	end
	local broadcast = hitEvent
	if broadcast ~= nil then
		broadcast:FireAllClients({
			attackerUserId = player.UserId,
			x = target.X,
			y = target.Y + 2.4,
			z = target.Z,
			fx = flat.X,
			fz = flat.Z,
			damage = result.damage,
			isCritical = result.isCritical,
			evaded = result.evaded,
			moveSlot = moveSlot,
		})
	end
end

local function closestSurface(attacker: Vector3, center: Vector3, radius: number): (number, number)
	local flat = Vector3.new(attacker.X - center.X, 0, attacker.Z - center.Z)
	local distance = flat.Magnitude
	local inset = radius
	if inset ~= inset or inset < 0 or inset >= math.huge then
		inset = 0
	end
	if distance <= 1e-4 then
		return center.X, center.Z
	end
	local used = math.min(inset, distance)
	return center.X + flat.X / distance * used, center.Z + flat.Z / distance * used
end

local function onHitBoss(player: Player, payload: { [string]: any })
	local data = combatData
	local bridge = IdleLoopAdapter.getCombatBridge(player.UserId)
	if data == nil or bridge == nil then
		return
	end
	local moveSlot = payload.moveSlot
	if type(moveSlot) ~= "string" or not isSlot(moveSlot) then
		return
	end
	local partId: string? = nil
	if type(payload.partId) == "string" and payload.partId ~= "" then
		partId = payload.partId
	end
	local character = player.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local target = dungeonAdapter().getBossHitTarget(player.UserId, partId)
	if type(target) ~= "table" or typeof(target.hitPos) ~= "Vector3" then
		return
	end
	local radius = target.bossRadius
	if type(radius) ~= "number" then
		radius = 0
	end
	local hitX, hitZ = closestSurface(root.Position, target.hitPos, radius)
	local state = ensureState(player.UserId, bridge.weaponType)
	local now = os.clock()
	local combatCtx = EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, state.weaponType)
	local result = CombatSessionDomain.validateAndResolveHit(state, data, {
		weaponType = state.weaponType,
		moveSlot = moveSlot :: CombatActionFSM.MoveSlot,
		attackerPos = { x = root.Position.X, z = root.Position.Z },
		targetPos = { x = hitX, z = hitZ },
		masteryPoints = IdleLoopAdapter.getActiveMastery(player.UserId, state.weaponType),
		targetDefense = 0,
		targetHasIFrame = false,
		now = now,
		critRoll = rng:NextNumber(),
		equipmentStats = if combatCtx ~= nil then combatCtx.equipmentStats else nil,
	})
	if not result.accepted or result.evaded then
		return
	end
	states[player.UserId] = result.nextState
	local config = data.configsByType[state.weaponType]
	local move = if config ~= nil then config.moves[moveSlot :: CombatActionFSM.MoveSlot] else nil
	local recovery = if move ~= nil then math.max(move.recoveryEndSec, 0.2) else 0.4
	attackUntil[player.UserId] = now + recovery
	refreshWeaponVisual(player, now)
	dungeonAdapter().applyPlayerBossHit(player, {
		damage = result.damage,
		stunDamage = result.stunDamage,
		knockdownDamage = result.knockdownDamage,
		partBreakDamage = result.partBreakDamage,
		partId = partId,
		isCritical = result.isCritical,
		moveSlot = moveSlot,
	})
end

local function resolveFacing(payload: { [string]: any }, root: BasePart): (number, number)
	local dirX = payload.dirX
	local dirZ = payload.dirZ
	if
		type(dirX) == "number"
		and type(dirZ) == "number"
		and dirX == dirX
		and dirZ == dirZ
		and math.abs(dirX) < math.huge
		and math.abs(dirZ) < math.huge
		and dirX * dirX + dirZ * dirZ > 1e-6
	then
		return dirX, dirZ
	end
	local look = root.CFrame.LookVector
	return look.X, look.Z
end

local function onHitMobs(player: Player, payload: { [string]: any })
	local data = combatData
	if data == nil then
		return
	end
	if dungeonAdapter().getPlayerFloor(player.UserId) == nil then
		return
	end
	local moveSlot = payload.moveSlot
	if type(moveSlot) ~= "string" or not isSlot(moveSlot) then
		return
	end
	local slot = moveSlot :: CombatActionFSM.MoveSlot
	local character = player.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local bridge = IdleLoopAdapter.getCombatBridge(player.UserId)
	local existing = states[player.UserId]
	local weaponType: CombatActionFSM.WeaponType = "Greatsword"
	if bridge ~= nil then
		weaponType = bridge.weaponType
	elseif existing ~= nil then
		weaponType = existing.weaponType
	end
	local state = ensureState(player.UserId, weaponType)
	local now = os.clock()
	local combatCtx = EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, state.weaponType)
	local result = CombatSessionDomain.validateAndResolveHit(state, data, {
		weaponType = state.weaponType,
		moveSlot = slot,
		attackerPos = { x = root.Position.X, z = root.Position.Z },
		targetPos = { x = root.Position.X, z = root.Position.Z },
		masteryPoints = IdleLoopAdapter.getActiveMastery(player.UserId, state.weaponType),
		targetDefense = 0,
		targetHasIFrame = false,
		now = now,
		critRoll = rng:NextNumber(),
		equipmentStats = if combatCtx ~= nil then combatCtx.equipmentStats else nil,
	})
	if not result.accepted or result.evaded then
		return
	end
	states[player.UserId] = result.nextState
	local config = data.configsByType[state.weaponType]
	local move = if config ~= nil then config.moves[slot] else nil
	local recovery = if move ~= nil then math.max(move.recoveryEndSec, 0.2) else 0.4
	attackUntil[player.UserId] = now + recovery
	refreshWeaponVisual(player, now)
	local spec = CombatTableLoader.cleaveSpecFor(state.weaponType, slot)
	local dirX, dirZ = resolveFacing(payload, root)
	dungeonAdapter().applyPlayerMobCleave(player, {
		attackerX = root.Position.X,
		attackerZ = root.Position.Z,
		dirX = dirX,
		dirZ = dirZ,
		range = spec.range,
		halfAngleDeg = spec.halfAngleDeg,
		maxTargets = spec.maxTargets,
		damage = result.damage,
		isCritical = result.isCritical,
		moveSlot = slot,
	})
end

function CombatRuntimeAdapter.isPlayerInvulnerable(userId: number, now: number): boolean
	if type(now) ~= "number" or now ~= now or now >= math.huge or now <= -math.huge then
		return false
	end
	local window = iframeByUser[userId]
	if window == nil then
		return false
	end
	return now >= window.startAt and now < window.endAt
end

local function readTargetUserId(value: unknown): number?
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge or value ~= math.floor(value) then
		return nil
	end
	return value
end

local function humanoidAlive(humanoid: Humanoid): boolean
	return humanoid.Health > 0 and humanoid:GetState() ~= Enum.HumanoidStateType.Dead
end

local function onHitPlayer(player: Player, payload: { [string]: any })
	local data = combatData
	if data == nil then
		return
	end
	local moveSlot = payload.moveSlot
	if type(moveSlot) ~= "string" or not isSlot(moveSlot) then
		return
	end
	local slot = moveSlot :: CombatActionFSM.MoveSlot
	local targetUserId = readTargetUserId(payload.targetUserId)
	if targetUserId == nil or targetUserId == player.UserId then
		return
	end
	local targetPlayer = Players:GetPlayerByUserId(targetUserId)
	if targetPlayer == nil or targetPlayer.Parent == nil then
		return
	end
	local attackerCharacter = player.Character
	local defenderCharacter = targetPlayer.Character
	if attackerCharacter == nil or defenderCharacter == nil then
		return
	end
	local attackerHumanoid = attackerCharacter:FindFirstChildOfClass("Humanoid")
	local defenderHumanoid = defenderCharacter:FindFirstChildOfClass("Humanoid")
	local attackerRoot = attackerCharacter:FindFirstChild("HumanoidRootPart")
	local defenderRoot = defenderCharacter:FindFirstChild("HumanoidRootPart")
	if
		attackerHumanoid == nil
		or defenderHumanoid == nil
		or attackerRoot == nil
		or not attackerRoot:IsA("BasePart")
		or defenderRoot == nil
		or not defenderRoot:IsA("BasePart")
	then
		return
	end
	local attackerBridge = IdleLoopAdapter.getCombatBridge(player.UserId)
	local defenderBridge = IdleLoopAdapter.getCombatBridge(targetPlayer.UserId)
	if attackerBridge == nil or defenderBridge == nil then
		return
	end
	if math.abs(attackerRoot.Position.Y - defenderRoot.Position.Y) > 80 then
		return
	end

	local now = os.clock()
	local attackerPart: LobbyPvpRules.PvpParticipant = {
		userId = player.UserId,
		inLobby = dungeonAdapter().getPlayerFloor(player.UserId) == nil,
		pvpEnabled = attackerBridge.pvpEnabled,
		alive = humanoidAlive(attackerHumanoid),
		pos = { x = attackerRoot.Position.X, z = attackerRoot.Position.Z },
		maxHp = attackerHumanoid.MaxHealth,
		currentHp = attackerHumanoid.Health,
	}
	local defenderPart: LobbyPvpRules.PvpParticipant = {
		userId = targetPlayer.UserId,
		inLobby = dungeonAdapter().getPlayerFloor(targetPlayer.UserId) == nil,
		pvpEnabled = defenderBridge.pvpEnabled,
		alive = humanoidAlive(defenderHumanoid),
		pos = { x = defenderRoot.Position.X, z = defenderRoot.Position.Z },
		maxHp = defenderHumanoid.MaxHealth,
		currentHp = defenderHumanoid.Health,
		hasIFrame = CombatRuntimeAdapter.isPlayerInvulnerable(targetPlayer.UserId, now),
		spawnProtectedUntil = spawnProtectedUntil[targetPlayer.UserId],
	}
	if LobbyPvpRules.canDuel(attackerPart, defenderPart) ~= true then
		return
	end

	local state = ensureState(player.UserId, attackerBridge.weaponType)
	local combatCtx = EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, state.weaponType)
	local combatResult = CombatSessionDomain.validateAndResolveHit(state, data, {
		weaponType = state.weaponType,
		moveSlot = slot,
		attackerPos = { x = attackerRoot.Position.X, z = attackerRoot.Position.Z },
		targetPos = { x = attackerRoot.Position.X, z = attackerRoot.Position.Z },
		masteryPoints = IdleLoopAdapter.getActiveMastery(player.UserId, state.weaponType),
		targetDefense = 0,
		targetHasIFrame = false,
		now = now,
		critRoll = rng:NextNumber(),
		equipmentStats = if combatCtx ~= nil then combatCtx.equipmentStats else nil,
	})
	if not combatResult.accepted then
		return
	end

	local pvpResult = LobbyPvpRules.resolveHit({
		attacker = attackerPart,
		defender = defenderPart,
		rawDamage = combatResult.damage,
		isCritical = combatResult.isCritical,
		weaponRangeStuds = CombatTableLoader.reachFor(state.weaponType),
		now = now,
	}, LobbyPvpRules.DEFAULT_CONFIG)
	if not pvpResult.accepted then
		return
	end

	states[player.UserId] = combatResult.nextState
	local moveConfig = data.configsByType[state.weaponType]
	local move = if moveConfig ~= nil then moveConfig.moves[slot] else nil
	local recovery = if move ~= nil then math.max(move.recoveryEndSec, 0.2) else 0.4
	attackUntil[player.UserId] = now + recovery
	refreshWeaponVisual(player, now)
	if not pvpResult.evaded and pvpResult.damage > 0 then
		defenderHumanoid:TakeDamage(pvpResult.damage)
	end

	local flat = Vector3.new(
		defenderRoot.Position.X - attackerRoot.Position.X,
		0,
		defenderRoot.Position.Z - attackerRoot.Position.Z
	)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	else
		flat = flat.Unit
	end
	local broadcast = hitEvent
	if broadcast ~= nil then
		broadcast:FireAllClients({
			attackerUserId = player.UserId,
			targetUserId = targetPlayer.UserId,
			pvp = true,
			x = defenderRoot.Position.X,
			y = defenderRoot.Position.Y + 2.4,
			z = defenderRoot.Position.Z,
			fx = flat.X,
			fz = flat.Z,
			damage = pvpResult.damage,
			isCritical = pvpResult.isCritical,
			evaded = pvpResult.evaded,
			moveSlot = moveSlot,
		})
	end
end

local function onDodge(player: Player)
	local data = combatData
	if data == nil then
		return
	end
	local bridge = IdleLoopAdapter.getCombatBridge(player.UserId)
	local weaponType: CombatActionFSM.WeaponType = if bridge ~= nil then bridge.weaponType else "Greatsword"
	local config = data.configsByType[weaponType]
	if config == nil then
		return
	end
	local now = os.clock()
	local state = ensureState(player.UserId, weaponType)
	if now < state.dodgeCooldownEnd then
		return
	end
	local startSec = config.dodgeIFrameStartSec
	local endSec = config.dodgeIFrameEndSec
	if startSec ~= startSec or endSec ~= endSec or endSec <= startSec then
		return
	end
	local cooldownMult = config.modifiers.dodgeCooldownMult
	local combatCtx = EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, weaponType)
	if combatCtx ~= nil then
		cooldownMult = combatCtx.dodgeCooldownMult
	end
	if cooldownMult ~= cooldownMult or cooldownMult < 0 or cooldownMult >= math.huge then
		cooldownMult = 1
	end
	state.dodgeCooldownEnd = now + math.max(0.2, config.baseDodgeCooldownSec * cooldownMult)
	iframeByUser[player.UserId] = {
		startAt = now + math.max(0, startSec),
		endAt = now + math.max(0, endSec),
	}
end

local function onSwitchWeapon(player: Player, payload: { [string]: any })
	local weaponName = payload.weaponType
	if type(weaponName) ~= "string" or not isWeapon(weaponName) then
		return
	end
	local typed = weaponName :: CombatActionFSM.WeaponType
	local state = states[player.UserId] or CombatSessionDomain.createState(typed)
	local switchedOk, switched = CombatSessionDomain.switchWeapon(state, typed)
	if not switchedOk or type(switched) ~= "table" then
		return
	end
	states[player.UserId] = switched
	IdleLoopAdapter.setActiveWeapon(player.UserId, typed)
	attackUntil[player.UserId] = 0
	refreshWeaponVisual(player, os.clock())
end

local function onCombatAction(player: Player, action: unknown, payload: unknown)
	if player.Parent == nil or type(action) ~= "string" or requestGate == nil then
		return
	end
	if requestGate:check(player.UserId, action) ~= true then
		return
	end
	if action ~= "Dodge" and action ~= "SwitchWeapon" and IdleLoopAdapter.isCarryingCage(player.UserId) then
		return
	end
	local body = readPayload(payload)
	if body == nil then
		return
	end
	if action == "HitDummy" then
		onHitDummy(player, body)
	elseif action == "HitBoss" then
		onHitBoss(player, body)
	elseif action == "HitMobs" then
		onHitMobs(player, body)
	elseif action == "HitPlayer" then
		onHitPlayer(player, body)
	elseif action == "SwitchWeapon" then
		onSwitchWeapon(player, body)
	elseif action == "Dodge" then
		onDodge(player)
	end
end

local function watchPlayer(player: Player)
	if characterConnections[player.UserId] ~= nil then
		return
	end
	characterConnections[player.UserId] = player.CharacterAdded:Connect(function()
		spawnProtectedUntil[player.UserId] = os.clock() + LobbyPvpRules.DEFAULT_CONFIG.spawnProtectionSec
		task.defer(function()
			if player.Parent ~= nil then
				refreshWeaponVisual(player, os.clock())
			end
		end)
	end)
	if player.Character ~= nil then
		spawnProtectedUntil[player.UserId] = os.clock() + LobbyPvpRules.DEFAULT_CONFIG.spawnProtectionSec
		refreshWeaponVisual(player, os.clock())
	end
end

local function forgetPlayer(player: Player)
	local userId = player.UserId
	local connection = characterConnections[userId]
	if connection ~= nil then
		connection:Disconnect()
		characterConnections[userId] = nil
	end
	destroyVisual(userId)
	states[userId] = nil
	attackUntil[userId] = nil
	iframeByUser[userId] = nil
	spawnProtectedUntil[userId] = nil
	if requestGate ~= nil then
		requestGate:forget(userId)
	end
end

function CombatRuntimeAdapter.init()
	if started then
		return
	end
	started = true
	combatData = CombatTableLoader.build({
		consts = TableData.rows("ConstDataSheet"),
		weapons = TableData.rows("WeaponDataSheet"),
		weaponMoves = TableData.rows("WeaponMoveDataSheet"),
	})
	actionEvent, hitEvent = ensureRemotes()
	requestGate = RequestGate.new({
		Actions = {
			SwitchWeapon = 0.2,
			HitDummy = 0.1,
			HitBoss = 0.1,
			HitMobs = 0.1,
			HitPlayer = 0.1,
			Dodge = 0.25,
		},
		Capacity = 16,
		RefillPerSecond = 10,
		MaxActionLength = 32,
		Clock = os.clock,
	})

	actionConnection = actionEvent.OnServerEvent:Connect(onCombatAction)
	addedConnection = Players.PlayerAdded:Connect(watchPlayer)
	removingConnection = Players.PlayerRemoving:Connect(forgetPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	heartbeatConnection = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - lastVisualScan < VISUAL_SCAN_SEC then
			return
		end
		lastVisualScan = now
		for _, player in Players:GetPlayers() do
			refreshWeaponVisual(player, now)
		end
	end)

	game:BindToClose(function()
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
		for userId, connection in characterConnections do
			connection:Disconnect()
			characterConnections[userId] = nil
			destroyVisual(userId)
			spawnProtectedUntil[userId] = nil
		end
	end)
end

return CombatRuntimeAdapter
