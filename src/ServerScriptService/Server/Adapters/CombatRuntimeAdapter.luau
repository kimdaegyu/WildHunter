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
local DamageRules = require(ReplicatedStorage.Shared.Rules.DamageRules)
local DungeonShrineRules = require(ReplicatedStorage.Shared.Rules.DungeonShrineRules)
local CombatCcRules = require(ReplicatedStorage.Shared.Rules.CombatCcRules)
local BossPatternStageRules = require(ReplicatedStorage.Shared.Rules.BossPatternStageRules)
local JustDodgeRules = require(ReplicatedStorage.Shared.Rules.JustDodgeRules)
local LobbyLayoutRules = require(ReplicatedStorage.Shared.Rules.LobbyLayoutRules)
local LobbyPvpRules = require(ReplicatedStorage.Shared.Rules.LobbyPvpRules)
local MasteryRules = require(ReplicatedStorage.Shared.Rules.MasteryRules)
local PrefabContractRules = require(ReplicatedStorage.Shared.Rules.PrefabContractRules)
local PrefabRegistry = require(script.Parent.Parent.Core.PrefabRegistry)
local CombatSessionDomain = require(script.Parent.Parent.Domain.CombatSessionDomain)
local RequestGate = require(script.Parent.Parent.Domain.RequestGate)
local IdleLoopAdapter = require(script.Parent.IdleLoopAdapter)
local EquipmentRuntimeAdapter = require(script.Parent.EquipmentRuntimeAdapter)
local LobbyWhiteboxAdapter = require(script.Parent.LobbyWhiteboxAdapter)
local CheatRuntimeAdapter = require(script.Parent.CheatRuntimeAdapter)

local CombatRuntimeAdapter = {}

local LOBBY_FOLDER_NAME = "WildHunterLobby"
local VISUAL_SCAN_SEC = 0.2
local WEAPON_MODEL_NAME = "EquippedWeapon"
local HIT_ACTION_MIN_INTERVAL_SEC = 0.06

type WeaponStyle = {
	size: Vector3,
	color: Color3,
}

type WeaponVisual = {
	character: Model,
	model: Model,
	part: BasePart,
	weld: Weld,
	-- Whitebox MeshHost only; prefab weapons align through `gripOffset` instead.
	bladeAttachment: Attachment?,
	-- Empty for the whitebox block, otherwise the weapon prefab name this visual was built from.
	prefabName: string,
	-- Prefab name resolved when this visual was built; differs from `prefabName` only after a whitebox fallback.
	requestedPrefabName: string,
	-- PrimaryPart-relative WeaponGrip frame of a prefab weapon (identity when it has no WeaponGrip).
	gripOffset: CFrame,
	grip: Attachment,
	sheath: Attachment,
}

local WEAPON_STYLES: { [CombatActionFSM.WeaponType]: WeaponStyle } = {
	Greatsword = { size = Vector3.new(0.4, 4.2, 0.9), color = Color3.fromRGB(176, 186, 198) },
	Hammer = { size = Vector3.new(1.3, 3.4, 1.3), color = Color3.fromRGB(120, 124, 132) },
	DualBlades = { size = Vector3.new(0.28, 2.5, 0.55), color = Color3.fromRGB(214, 218, 224) },
	Staff = { size = Vector3.new(0.35, 4.6, 0.35), color = Color3.fromRGB(122, 86, 48) },
}

type SuperArmorWindow = {
	startAt: number,
	endAt: number,
	dmgMult: number,
}

export type BossImpactInput = {
	rawDamage: number,
	impactType: string?,
	impactDirX: number?,
	impactDirZ: number?,
	knockbackDist: number?,
	launchHeight: number?,
	downDurationSec: number?,
	stunDurationSec: number?,
	bypassIFrame: boolean?,
	noInterrupt: boolean?,
	damageOnly: boolean?,
	playHitVfx: boolean?,
	hitstopSec: number?,
	cameraShakePreset: string?,
	defenseTag: BossPatternStageRules.DefenseTag?,
}

export type BossImpactOutcome = {
	appliedDamage: number,
	evaded: boolean,
	resistedBySuperArmor: boolean,
	interruptedAction: boolean,
	justDodged: boolean?,
	triggerBlockableVuln: boolean?,
	nextGauge: number?,
}

local started = false
local combatData: CombatTableLoader.LoadedCombatData? = nil
local requestGate = nil :: RequestGate.RequestGate<number>?
local actionEvent: RemoteEvent? = nil
local hitEvent: RemoteEvent? = nil
local ccEvent: RemoteEvent? = nil
local actionConnection: RBXScriptConnection? = nil
local addedConnection: RBXScriptConnection? = nil
local removingConnection: RBXScriptConnection? = nil
local heartbeatConnection: RBXScriptConnection? = nil
local characterConnections: { [number]: RBXScriptConnection } = {}
local states: { [number]: CombatSessionDomain.CombatantState } = {}
local visuals: { [number]: WeaponVisual } = {}
local attackUntil: { [number]: number } = {}
-- Server estimate of when each attack activation began, so a later Reflect does not punish earlier swings.
local attackStartByUser: { [number]: { serial: number, at: number } } = {}
-- Distance to the boss when each Skill1 cast began, measured on the server for the gap-close bonus.
local skillCastByUser: { [number]: { serial: number, at: number, distance: number } } = {}
local SKILL_CAST_MAX_AGE_SEC = 4
local iframeByUser: { [number]: { startAt: number, endAt: number, serial: number } } = {}
-- One Just Dodge reward per roll: the roll's serial is remembered once it has paid out.
local dodgeSerialByUser: { [number]: number } = {}
local lastJustDodgeSerialByUser: { [number]: number } = {}
local superArmorByUser: { [number]: SuperArmorWindow } = {}
local shieldsByUser: { [number]: CombatSessionDomain.TempShieldState } = {}
local lastCombatAt: { [number]: number } = {}
local ccByUser: { [number]: CombatCcRules.CcState } = {}
local lastFieldHitFxAt: { [number]: number } = {}
local FIELD_HIT_FX_COOLDOWN_SEC = 0.14
local spawnProtectedUntil: { [number]: number } = {}
local lastVisualScan = 0
local rng = Random.new()

local function dungeonAdapter(): any
	return (require :: any)(script.Parent.DungeonRuntimeAdapter)
end

local function syncBuffAttributes(player: Player, state: CombatSessionDomain.CombatantState?, nowOs: number)
	local remaining = 0
	local vfxName = ""
	local mult = 1
	if state ~= nil then
		local untilOs = state.fullChargeBuffUntil
		if type(untilOs) == "number" and untilOs == untilOs and type(nowOs) == "number" and nowOs == nowOs then
			remaining = math.max(0, untilOs - nowOs)
		end
		if type(state.fullChargeBuffVfx) == "string" then
			vfxName = state.fullChargeBuffVfx
		end
		if type(state.fullChargeBuffMult) == "number" and state.fullChargeBuffMult == state.fullChargeBuffMult then
			mult = state.fullChargeBuffMult
		end
	end
	if remaining > 0 and vfxName ~= "" then
		player:SetAttribute("FullChargeBuffUntilServer", Workspace:GetServerTimeNow() + remaining)
		player:SetAttribute("FullChargeBuffMult", mult)
		player:SetAttribute("FullChargeBuffVfx", vfxName)
	else
		player:SetAttribute("FullChargeBuffUntilServer", 0)
		player:SetAttribute("FullChargeBuffMult", 1)
		player:SetAttribute("FullChargeBuffVfx", "")
	end
	local gauge = 0
	if state ~= nil then
		local raw = state.combatGauge
		if type(raw) == "number" and raw == raw and raw >= 0 and raw < math.huge then
			gauge = raw
		end
	end
	player:SetAttribute("CombatGauge", gauge)
end

local function resetSpecialPaidSerial(state: CombatSessionDomain.CombatantState)
	state.specialPaidSerial = -1
end

local function clearCombatantBuff(state: CombatSessionDomain.CombatantState)
	state.fullChargeBuffUntil = 0
	state.fullChargeBuffMult = 1
	state.fullChargeBuffVfx = ""
end

local function buffBroadcastFields(result: CombatSessionDomain.HitValidationResult): (boolean, number, boolean)
	local triggered = result.fullChargeBuffTriggered == true
	local mult = if type(result.fullChargeBuffMult) == "number" then result.fullChargeBuffMult else 1
	local finish = result.isOverdriveFinish == true
	return triggered, mult, finish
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

local function ensureRemotes(): (RemoteEvent, RemoteEvent, RemoteEvent)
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
	return ensureRemote(folder, RemoteNames.CombatAction),
		ensureRemote(folder, RemoteNames.CombatHitBroadcast),
		ensureRemote(folder, RemoteNames.PlayerCcEvent)
end

local function isWeapon(value: string): boolean
	return MasteryRules.isValidWeaponType(value)
end

local function positiveMult(value: number?, fallback: number): number
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge then
		return fallback
	end
	return value
end

local function replicateSkillAttributes(player: Player, stats: CombatSessionDomain.CombatEquipmentStats?)
	if stats == nil then
		return
	end
	if type(stats.skill1Unlocked) == "boolean" then
		player:SetAttribute("Skill1Unlocked", stats.skill1Unlocked)
	end
	if type(stats.skill2Unlocked) == "boolean" then
		player:SetAttribute("Skill2Unlocked", stats.skill2Unlocked)
	end
	player:SetAttribute("Skill1MoveDistMult", positiveMult(stats.skill1MoveDistMult, 1))
	player:SetAttribute("Skill1CooldownMult", positiveMult(stats.skill1CooldownMult, 1))
	player:SetAttribute("Skill2RangeMult", positiveMult(stats.skill2RangeMult, 1))
	player:SetAttribute("Skill2CooldownMult", positiveMult(stats.skill2CooldownMult, 1))
end

local function skill2RangeOf(
	data: CombatTableLoader.LoadedCombatData,
	weaponType: CombatActionFSM.WeaponType,
	slot: CombatActionFSM.MoveSlot,
	stats: CombatSessionDomain.CombatEquipmentStats?,
	fallback: number
): number
	if slot ~= "Skill2" then
		return fallback
	end
	local config = data.configsByType[weaponType]
	local move = if config ~= nil then config.moves.Skill2 else nil
	local hitbox = if move ~= nil then move.hitboxRange else nil
	if type(hitbox) ~= "number" or hitbox ~= hitbox or hitbox <= 0 or hitbox >= math.huge then
		return fallback * positiveMult(if stats ~= nil then stats.skill2RangeMult else nil, 1)
	end
	return hitbox * positiveMult(if stats ~= nil then stats.skill2RangeMult else nil, 1)
end

local function isSlot(value: string): boolean
	return value == "Normal1"
		or value == "Normal2"
		or value == "Normal3"
		or value == "Charge1"
		or value == "Charge2"
		or value == "Charge3"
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

local function isChargeSlot(slot: string): boolean
	return slot == "Charge1" or slot == "Charge2" or slot == "Charge3"
end

-- Client-reported overcharge multiplier, clamped to what the move table allows. Non-charge slots ignore it.
local function resolveChargeMult(
	data: CombatTableLoader.LoadedCombatData,
	weaponType: CombatActionFSM.WeaponType,
	slot: string,
	payload: { [string]: any }
): number?
	if not isChargeSlot(slot) then
		return nil
	end
	local raw = payload.chargeDamageMult
	if type(raw) ~= "number" or raw ~= raw or raw >= math.huge or raw <= -math.huge then
		return nil
	end
	local config = data.configsByType[weaponType]
	local move = if config ~= nil then config.moves[slot :: CombatActionFSM.MoveSlot] else nil
	local maxMult = 1
	if move ~= nil and move.overchargeMult ~= nil then
		local configured = move.overchargeMult
		if configured == configured and configured < math.huge then
			maxMult = math.max(1, configured)
		end
	end
	return math.clamp(raw, 1, maxMult)
end

-- Optional multi-hit tick identity. Both fields must be finite numbers together; a half-specified or
-- non-numeric pair is reported as invalid so the hit is dropped instead of silently treated as legacy.
local function readHitTick(payload: { [string]: any }): (number?, number?, boolean)
	local serial = payload.attackSerial
	local index = payload.hitIndex
	if serial == nil and index == nil then
		return nil, nil, true
	end
	if
		type(serial) ~= "number"
		or type(index) ~= "number"
		or serial ~= serial
		or index ~= index
		or math.abs(serial) >= math.huge
		or math.abs(index) >= math.huge
	then
		return nil, nil, false
	end
	return serial, index, true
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
	-- A weapon prefab carries its own WeaponGrip; never mistake it for the character's mount point.
	if existing ~= nil and existing:IsA("Attachment") and existing:FindFirstAncestor(WEAPON_MODEL_NAME) == nil then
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

local function isCharacterAlive(character: Model?): boolean
	if character == nil or character.Parent == nil then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return false
	end
	return LobbyLayoutRules.shouldRenderWeaponVisual(
		humanoid.Health,
		humanoid:GetState() == Enum.HumanoidStateType.Dead
	)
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
	local blade = visual.bladeAttachment
	visual.weld.C1 = if blade ~= nil then blade.CFrame else visual.gripOffset
end

local function applyStyle(visual: WeaponVisual, weaponType: CombatActionFSM.WeaponType)
	local blade = visual.bladeAttachment
	if visual.prefabName ~= "" or blade == nil then
		return
	end
	local style = WEAPON_STYLES[weaponType]
	visual.part.Size = style.size
	visual.part.Color = style.color
	blade.Position = Vector3.new(0, -style.size.Y * 0.42, 0)
end

-- Prefab name the player's weapon should render with, or "" when only the whitebox block is available.
local function resolveActivePrefabName(userId: number, weaponType: CombatActionFSM.WeaponType): string
	local explicitModelAssetId = EquipmentRuntimeAdapter.getEquippedWeaponModelAssetId(userId, weaponType)
	local userWeaponPath = PrefabContractRules.resolveWeaponPrefabPath(weaponType, explicitModelAssetId)
	if PrefabRegistry.has(userWeaponPath) then
		return userWeaponPath
	end
	local rootName = PrefabContractRules.resolveWeaponPrefabName(weaponType, explicitModelAssetId)
	return if PrefabRegistry.has(rootName) then rootName else ""
end

-- Welds every part to the prefab PrimaryPart and records the WeaponGrip frame; nil falls back to whitebox.
local function buildPrefabModel(prefabName: string): (Model?, BasePart?, CFrame?)
	local model = PrefabRegistry.clone(prefabName, "Weapon", { anchored = false, massless = true })
	if model == nil then
		return nil, nil, nil
	end
	local primary = model.PrimaryPart
	if primary == nil then
		warn("[Combat] Weapon prefab " .. prefabName .. " has no PrimaryPart; using whitebox weapon")
		model:Destroy()
		return nil, nil, nil
	end
	model.Name = WEAPON_MODEL_NAME
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanQuery = false
			if descendant ~= primary then
				local constraint = Instance.new("WeldConstraint")
				constraint.Part0 = primary
				constraint.Part1 = descendant
				constraint.Parent = descendant
			end
		end
	end
	local gripOffset = CFrame.identity
	local gripAttachment = model:FindFirstChild("WeaponGrip", true)
	if gripAttachment ~= nil and gripAttachment:IsA("Attachment") then
		gripOffset = primary.CFrame:ToObjectSpace(gripAttachment.WorldCFrame)
	end
	return model, primary, gripOffset
end

local function ensureVisual(player: Player, weaponType: CombatActionFSM.WeaponType): WeaponVisual?
	local character = player.Character
	if character == nil or not isCharacterAlive(character) then
		destroyVisual(player.UserId)
		return nil
	end
	local prefabName = resolveActivePrefabName(player.UserId, weaponType)
	local existing = visuals[player.UserId]
	if
		existing ~= nil
		and existing.character == character
		and existing.model.Parent == character
		and existing.requestedPrefabName == prefabName
	then
		return existing
	end
	destroyVisual(player.UserId)

	local grip = findOrCreateAttachment(
		character,
		"WeaponGrip",
		{ "RightHand", "Right Arm" },
		CFrame.new(0, -0.25, 0) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.Angles(0, math.rad(90), 0)
	)
	local sheath = findOrCreateAttachment(
		character,
		"WeaponSheath",
		{ "UpperTorso", "Torso" },
		CFrame.new(1.55, 0.85, 0.72) * CFrame.Angles(0, 0, math.rad(112))
	)
	if grip == nil or sheath == nil then
		return nil
	end
	local gripHost = grip.Parent
	if gripHost == nil or not gripHost:IsA("BasePart") then
		return nil
	end

	if prefabName ~= "" then
		local prefabModel, primary, gripOffset = buildPrefabModel(prefabName)
		if prefabModel ~= nil and primary ~= nil and gripOffset ~= nil then
			local weld = Instance.new("Weld")
			weld.Name = "WeaponWeld"
			weld.Part0 = gripHost
			weld.Part1 = primary
			weld.Parent = primary
			prefabModel.Parent = character
			local prefabVisual: WeaponVisual = {
				character = character,
				model = prefabModel,
				part = primary,
				weld = weld,
				bladeAttachment = nil,
				prefabName = prefabName,
				requestedPrefabName = prefabName,
				gripOffset = gripOffset,
				grip = grip,
				sheath = sheath,
			}
			placeWeapon(prefabVisual, sheath)
			visuals[player.UserId] = prefabVisual
			return prefabVisual
		end
	end

	local model = Instance.new("Model")
	model.Name = WEAPON_MODEL_NAME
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
		prefabName = "",
		requestedPrefabName = prefabName,
		gripOffset = CFrame.identity,
		grip = grip,
		sheath = sheath,
	}
	applyStyle(visual, weaponType)
	placeWeapon(visual, sheath)
	visuals[player.UserId] = visual
	return visual
end

local function refreshWeaponVisual(player: Player, now: number)
	if not isCharacterAlive(player.Character) then
		destroyVisual(player.UserId)
		return
	end
	local bridge = IdleLoopAdapter.getCombatBridge(player.UserId)
	if bridge == nil then
		return
	end
	local visual = ensureVisual(player, bridge.weaponType)
	if visual == nil then
		return
	end
	applyStyle(visual, bridge.weaponType)
	local inDungeon = dungeonAdapter().getPlayerFloor(player.UserId) ~= nil
	local gripping = LobbyLayoutRules.shouldGripWeapon(
		bridge.pvpEnabled,
		(attackUntil[player.UserId] or 0) > now,
		bridge.dummyAutoTraining == true,
		IdleLoopAdapter.isCarryingCage(player.UserId),
		inDungeon
	)
	if player:GetAttribute("WeaponDrawn") ~= gripping then
		player:SetAttribute("WeaponDrawn", gripping)
	end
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

local COMBAT_TAG_SEC = 5
local DUMMY_FREE_SPECIAL_STUDS = 16

local function markInCombat(player: Player, now: number)
	lastCombatAt[player.UserId] = now
	if player.Parent ~= nil then
		player:SetAttribute("InCombat", true)
	end
end

local function publishShield(player: Player, shield: CombatSessionDomain.TempShieldState?)
	local amount = 0
	if shield ~= nil and type(shield.amount) == "number" and shield.amount > 0 then
		amount = shield.amount
	end
	if player.Parent ~= nil then
		player:SetAttribute("TempShield", amount)
	end
end

local function clearCombatPresence(player: Player)
	local userId = player.UserId
	lastCombatAt[userId] = nil
	shieldsByUser[userId] = nil
	if player.Parent ~= nil then
		player:SetAttribute("InCombat", false)
		player:SetAttribute("TempShield", 0)
	end
end

local function weaponGaugeMax(weaponType: CombatActionFSM.WeaponType): number
	local data = combatData
	if data == nil then
		return 0
	end
	local stats = data.weaponsByType[weaponType]
	if stats == nil then
		return 0
	end
	local gaugeMax = stats.gaugeMax
	if type(gaugeMax) ~= "number" or gaugeMax ~= gaugeMax or gaugeMax <= 0 or gaugeMax >= math.huge then
		return 0
	end
	return gaugeMax
end

local function readDefense(player: Player): number
	local bridge = IdleLoopAdapter.getCombatBridge(player.UserId)
	local weaponType: CombatActionFSM.WeaponType = if bridge ~= nil then bridge.weaponType else "Greatsword"
	local ctx = EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, weaponType)
	if
		ctx ~= nil
		and type(ctx.defense) == "number"
		and ctx.defense == ctx.defense
		and ctx.defense >= 0
		and ctx.defense < math.huge
	then
		return ctx.defense
	end
	local attr = player:GetAttribute("EquipDefense")
	if type(attr) == "number" and attr == attr and attr >= 0 and attr < math.huge then
		return attr
	end
	return 0
end

local function withinOwnDummy(player: Player): boolean
	local plot = findOwnedPlot(player.UserId)
	if plot == nil then
		return false
	end
	local target = dummyPosition(plot)
	if target == nil then
		return false
	end
	local character = player.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	local delta = root.Position - target
	local horizontal = Vector3.new(delta.X, 0, delta.Z).Magnitude
	return horizontal <= DUMMY_FREE_SPECIAL_STUDS or delta.Magnitude <= DUMMY_FREE_SPECIAL_STUDS
end

local function lobbyFreeSpecial(player: Player, ctx: EquipmentRuntimeAdapter.PlayerCombatContext?): boolean
	local stage = if ctx ~= nil then ctx.stages.DummyMasteryRate else nil
	if stage == nil or stage.maxPerkActive ~= true then
		return false
	end
	if dungeonAdapter().getPlayerFloor(player.UserId) ~= nil then
		return false
	end
	local bridge = IdleLoopAdapter.getCombatBridge(player.UserId)
	if bridge == nil or bridge.pvpEnabled ~= true then
		return false
	end
	return withinOwnDummy(player)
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

local function applySpecialLifesteal(
	player: Player,
	data: CombatTableLoader.LoadedCombatData,
	weaponType: CombatActionFSM.WeaponType,
	moveSlot: string,
	dealtDamage: number,
	evaded: boolean
)
	if moveSlot ~= "Special" then
		return
	end
	local config = data.configsByType[weaponType]
	local move = if config ~= nil then config.moves.Special else nil
	if move == nil then
		return
	end
	local character = player.Character
	local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid == nil or humanoid.Health <= 0 then
		return
	end
	local maxHp = humanoid.MaxHealth
	if type(maxHp) ~= "number" or maxHp ~= maxHp or maxHp <= 0 or maxHp >= math.huge then
		return
	end
	local maxPct = data.lifestealMaxHealPctOfMaxHp
	if type(maxPct) ~= "number" or maxPct ~= maxPct or maxPct < 0 or maxPct >= math.huge then
		maxPct = 0
	end
	local hitCount = move.hitCount
	if type(hitCount) ~= "number" or hitCount ~= hitCount or hitCount < 1 or hitCount >= math.huge then
		hitCount = 1
	else
		hitCount = math.max(1, math.floor(hitCount))
	end
	local combatCtx = EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, weaponType)
	local stats = if combatCtx ~= nil then combatCtx.equipmentStats else nil
	local now = os.clock()
	local healed = CombatSessionDomain.computeSpecialHealAndShield(
		dealtDamage,
		move.lifestealPct,
		evaded,
		humanoid.Health,
		maxHp,
		maxPct,
		hitCount,
		if stats ~= nil then stats.skillHealBonusMult else nil,
		stats ~= nil and stats.skillHealMaxPerkActive == true,
		shieldsByUser[player.UserId],
		now
	)
	shieldsByUser[player.UserId] = healed.nextShield
	publishShield(player, healed.nextShield)
	if healed.hpHealed <= 0 then
		return
	end
	humanoid.Health = math.min(maxHp, humanoid.Health + healed.hpHealed)
	local broadcast = hitEvent
	if broadcast ~= nil then
		broadcast:FireClient(player, {
			event = "Lifesteal",
			attackerUserId = player.UserId,
			amount = healed.hpHealed,
		})
	end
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
	local attackSerial, hitIndex, tickValid = readHitTick(payload)
	if not tickValid then
		return
	end

	local state = ensureState(player.UserId, bridge.weaponType)
	local combatCtx = EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, state.weaponType)
	replicateSkillAttributes(player, if combatCtx ~= nil then combatCtx.equipmentStats else nil)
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
		chargeDamageMult = resolveChargeMult(data, state.weaponType, moveSlot, payload),
		attackSerial = attackSerial,
		hitIndex = hitIndex,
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
	local dealtDamage = CheatRuntimeAdapter.resolveDealtDamage(player.UserId, result.damage)
	applySpecialLifesteal(player, data, state.weaponType, moveSlot, dealtDamage, result.evaded)
	local broadcast = hitEvent
	if broadcast ~= nil then
		local triggered, buffMult, overdriveFinish = buffBroadcastFields(result)
		broadcast:FireAllClients({
			attackerUserId = player.UserId,
			x = target.X,
			y = target.Y + 2.4,
			z = target.Z,
			fx = flat.X,
			fz = flat.Z,
			damage = dealtDamage,
			isCritical = result.isCritical,
			isBurstWindow = false,
			isWeakTail = false,
			evaded = result.evaded,
			moveSlot = moveSlot,
			hitstopSec = result.hitstopSec,
			cameraShakePreset = result.cameraShakePreset,
			fullChargeBuffTriggered = triggered,
			fullChargeBuffMult = buffMult,
			isOverdriveFinish = overdriveFinish,
			targetKind = "Dummy",
		})
	end
	syncBuffAttributes(player, result.nextState, os.clock())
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

local function resolveAttackStartedAt(
	userId: number,
	attackSerial: number?,
	move: CombatActionFSM.MoveConfig?,
	now: number
): number
	local windup = if move ~= nil then move.hitStartSec else 0
	if type(windup) ~= "number" or windup ~= windup or windup < 0 or windup >= math.huge then
		windup = 0
	end
	if attackSerial == nil then
		return now - windup
	end
	local record = attackStartByUser[userId]
	-- The age cap stops a replayed serial from keeping an old start time.
	if record == nil or record.serial ~= attackSerial or now - record.at > 10 then
		record = { serial = attackSerial, at = now - windup }
		attackStartByUser[userId] = record
	end
	return record.at
end

-- Keeps what the swing already cost (Special payment, cooldowns, hit ticks) without gauge gain or buffs.
local function withoutHitRewards(
	previous: CombatSessionDomain.CombatantState,
	resolved: CombatSessionDomain.CombatantState
): CombatSessionDomain.CombatantState
	local guarded = table.clone(previous)
	guarded.combatGauge = math.min(previous.combatGauge, resolved.combatGauge)
	guarded.lastMoveAt = resolved.lastMoveAt
	guarded.skill1CooldownEnd = resolved.skill1CooldownEnd
	guarded.skill2CooldownEnd = resolved.skill2CooldownEnd
	guarded.lastAttackSerial = resolved.lastAttackSerial
	guarded.consumedHitTicks = resolved.consumedHitTicks
	guarded.specialPaidSerial = resolved.specialPaidSerial
	return guarded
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

local function onSkillStart(player: Player, payload: { [string]: any })
	local serial = payload.attackSerial
	if
		payload.moveSlot ~= "Skill1"
		or type(serial) ~= "number"
		or serial ~= serial
		or math.abs(serial) >= math.huge
	then
		return
	end
	local userId = player.UserId
	local now = os.clock()
	local character = player.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local target = dungeonAdapter().getBossHitTarget(userId, nil, root.Position)
	if type(target) ~= "table" or typeof(target.pos) ~= "Vector3" then
		skillCastByUser[userId] = nil
		return
	end
	local offset = target.pos - root.Position
	skillCastByUser[userId] = { serial = serial, at = now, distance = Vector3.new(offset.X, 0, offset.Z).Magnitude }
end

local function resolveSkillBonus(
	userId: number,
	moveSlot: string,
	attackSerial: number?,
	partId: string?,
	target: any,
	now: number
): (DamageRules.ConditionalSkillBonus, number)
	local cast = skillCastByUser[userId]
	local startDistance: number? = nil
	if cast ~= nil and cast.serial == attackSerial and now - cast.at <= SKILL_CAST_MAX_AGE_SEC then
		startDistance = cast.distance
	end
	-- A bonus must never enlarge damage the boss reflects back at the attacker.
	if target.damageState == "Reflect" or target.damageState == "Invulnerable" then
		return DamageRules.computeConditionalSkillBonus({ moveKey = "" }), 1.0
	end
	local bonus = DamageRules.computeConditionalSkillBonus({
		moveKey = moveSlot,
		bossPhase = target.phase,
		bossDamageState = target.damageState,
		startDistanceStuds = startDistance,
		hitPartId = partId,
		partAlreadyBroken = target.partBroken ~= false,
	})
	return bonus, DamageRules.capSkillBonusMult(bonus.hpDamageMult, target.externalDamageMult)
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
	local attackSerial, hitIndex, tickValid = readHitTick(payload)
	if not tickValid then
		return
	end
	local dirX, dirZ = resolveFacing(payload, root)
	local target = dungeonAdapter().getBossHitTarget(player.UserId, partId, root.Position, Vector3.new(dirX, 0, dirZ))
	if type(target) ~= "table" or typeof(target.hitPos) ~= "Vector3" then
		return
	end
	local rejectedTail = partId == "Tail" and target.resolvedPartId ~= "Tail"
	partId = target.resolvedPartId
	local radius = target.bossRadius
	if type(radius) ~= "number" then
		radius = 0
	end
	local hitX, hitZ = closestSurface(root.Position, target.hitPos, radius)
	local state = ensureState(player.UserId, bridge.weaponType)
	local now = os.clock()
	local combatCtx = EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, state.weaponType)
	replicateSkillAttributes(player, if combatCtx ~= nil then combatCtx.equipmentStats else nil)
	local result = CombatSessionDomain.validateAndResolveHit(state, data, {
		weaponType = state.weaponType,
		moveSlot = moveSlot :: CombatActionFSM.MoveSlot,
		attackerPos = { x = root.Position.X, z = root.Position.Z },
		targetPos = { x = hitX, z = hitZ },
		masteryPoints = 0,
		targetDefense = 0,
		targetHasIFrame = false,
		targetIsBossOrElite = true,
		now = now,
		critRoll = rng:NextNumber(),
		equipmentStats = if combatCtx ~= nil then combatCtx.equipmentStats else nil,
		chargeDamageMult = resolveChargeMult(data, state.weaponType, moveSlot, payload),
		attackSerial = attackSerial,
		hitIndex = hitIndex,
	})
	if not result.accepted or result.evaded then
		return
	end
	-- Commit only the cost of the swing; hit rewards wait for the boss to accept it.
	local guarded = withoutHitRewards(state, result.nextState)
	states[player.UserId] = guarded
	markInCombat(player, now)
	local config = data.configsByType[state.weaponType]
	local move = if config ~= nil then config.moves[moveSlot :: CombatActionFSM.MoveSlot] else nil
	local recovery = if move ~= nil then math.max(move.recoveryEndSec, 0.2) else 0.4
	attackUntil[player.UserId] = now + recovery
	refreshWeaponVisual(player, now)
	local attackStartedAt = resolveAttackStartedAt(player.UserId, attackSerial, move, now)
	local contactPos: Vector3? = nil
	local rawHitX, rawHitY, rawHitZ = if rejectedTail then nil else payload.hitX, payload.hitY, payload.hitZ
	if
		type(rawHitX) == "number"
		and type(rawHitY) == "number"
		and type(rawHitZ) == "number"
		and rawHitX == rawHitX
		and rawHitY == rawHitY
		and rawHitZ == rawHitZ
		and math.abs(rawHitX) < 1e6
		and math.abs(rawHitY) < 1e6
		and math.abs(rawHitZ) < 1e6
	then
		local candidate = Vector3.new(rawHitX, rawHitY, rawHitZ)
		local maxContactRadius = math.max(12, radius + 8)
		local offset = candidate - target.hitPos
		if offset.Magnitude <= maxContactRadius then
			contactPos = candidate
		else
			contactPos = target.hitPos + offset.Unit * maxContactRadius
		end
	end
	local triggered, buffMult, overdriveFinish = buffBroadcastFields(result)
	local shrineAtkMult = DungeonShrineRules.resolveActiveMultipliers(
		player:GetAttribute("ShrineAtkMult"),
		player:GetAttribute("ShrineMoveSpeedBonus"),
		player:GetAttribute("ShrineBuffActive")
	)
	local skillBonus, skillMult = resolveSkillBonus(player.UserId, moveSlot, attackSerial, partId, target, now)
	local bossDealt = CheatRuntimeAdapter.resolveDealtDamage(player.UserId, result.damage * shrineAtkMult * skillMult)
	local isMaxChargeOrSpecial = moveSlot == "Special"
		or moveSlot == "Charge3"
		or (moveSlot == "Charge2" and state.weaponType ~= "Greatsword")
	local cleaveSpec = CombatTableLoader.cleaveSpecFor(
		state.weaponType,
		moveSlot :: CombatActionFSM.MoveSlot,
		data.fieldCleaveMaxTargetsWide
	)
	local bossAccepted, bossHpLost, bossMeta = dungeonAdapter().applyPlayerBossHit(player, {
		attackSerial = attackSerial,
		attackStartedAt = attackStartedAt,
		attackerX = root.Position.X,
		attackerZ = root.Position.Z,
		dirX = dirX,
		dirZ = dirZ,
		range = skill2RangeOf(
			data,
			state.weaponType,
			moveSlot :: CombatActionFSM.MoveSlot,
			if combatCtx ~= nil then combatCtx.equipmentStats else nil,
			cleaveSpec.range
		),
		damage = bossDealt,
		stunDamage = result.stunDamage,
		knockdownDamage = result.knockdownDamage,
		partBreakDamage = result.partBreakDamage * skillBonus.partBreakMult,
		partId = partId,
		weaponType = state.weaponType,
		isMaxChargeOrSpecial = isMaxChargeOrSpecial,
		isBurstWindow = DamageRules.isBurstWindow(target.phase, target.damageState),
		isWeakTail = partId == "Tail" and target.partBroken == false,
		skillBonusTag = if skillBonus.bonusTag ~= "None" then skillBonus.bonusTag else nil,
		isCritical = result.isCritical,
		moveSlot = moveSlot,
		hitstopSec = result.hitstopSec,
		cameraShakePreset = result.cameraShakePreset,
		contactPos = contactPos,
		fullChargeBuffTriggered = triggered,
		fullChargeBuffMult = buffMult,
		isOverdriveFinish = overdriveFinish,
	})
	local rewarded = bossAccepted == true and (type(bossMeta) ~= "table" or bossMeta.grantHitRewards ~= false)
	if rewarded then
		if states[player.UserId] == guarded then
			states[player.UserId] = result.nextState
		end
		local lost = if type(bossHpLost) == "number" then bossHpLost else 0
		applySpecialLifesteal(player, data, state.weaponType, moveSlot, lost, result.evaded)
	elseif
		type(bossMeta) == "table"
		and type(bossMeta.reflectedDamage) == "number"
		and bossMeta.reflectedDamage > 0
	then
		local hpDamage = CombatRuntimeAdapter.applyIncomingDamageToPlayer(player, bossMeta.reflectedDamage, {
			alreadyCheatResolved = false,
		})
		local current = player.Character
		local humanoid = if current ~= nil then current:FindFirstChildOfClass("Humanoid") else nil
		if humanoid ~= nil and humanoid.Health > 0 and hpDamage > 0 then
			local dungeon = (require :: any)(script.Parent.DungeonRuntimeAdapter)
			if type(dungeon.applyBossDamageToPlayer) == "function" then
				dungeon.applyBossDamageToPlayer(player, humanoid, hpDamage)
			else
				humanoid:TakeDamage(hpDamage)
			end
		end
	end
	syncBuffAttributes(player, states[player.UserId], now)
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
	local attackSerial, hitIndex, tickValid = readHitTick(payload)
	if not tickValid then
		return
	end
	local state = ensureState(player.UserId, weaponType)
	local now = os.clock()
	local combatCtx = EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, state.weaponType)
	replicateSkillAttributes(player, if combatCtx ~= nil then combatCtx.equipmentStats else nil)
	local result = CombatSessionDomain.validateAndResolveHit(state, data, {
		weaponType = state.weaponType,
		moveSlot = slot,
		attackerPos = { x = root.Position.X, z = root.Position.Z },
		targetPos = { x = root.Position.X, z = root.Position.Z },
		masteryPoints = 0,
		targetDefense = 0,
		targetHasIFrame = false,
		targetIsBossOrElite = false,
		now = now,
		critRoll = rng:NextNumber(),
		equipmentStats = if combatCtx ~= nil then combatCtx.equipmentStats else nil,
		chargeDamageMult = resolveChargeMult(data, state.weaponType, slot, payload),
		attackSerial = attackSerial,
		hitIndex = hitIndex,
	})
	if not result.accepted or result.evaded then
		return
	end
	states[player.UserId] = result.nextState
	markInCombat(player, now)
	local config = data.configsByType[state.weaponType]
	local move = if config ~= nil then config.moves[slot] else nil
	local recovery = if move ~= nil then math.max(move.recoveryEndSec, 0.2) else 0.4
	attackUntil[player.UserId] = now + recovery
	refreshWeaponVisual(player, now)
	syncBuffAttributes(player, result.nextState, now)
	local spec = CombatTableLoader.cleaveSpecFor(state.weaponType, slot, data.fieldCleaveMaxTargetsWide)
	local dirX, dirZ = resolveFacing(payload, root)
	local triggered, buffMult, overdriveFinish = buffBroadcastFields(result)
	local shrineAtkMult = DungeonShrineRules.resolveActiveMultipliers(
		player:GetAttribute("ShrineAtkMult"),
		player:GetAttribute("ShrineMoveSpeedBonus"),
		player:GetAttribute("ShrineBuffActive")
	)
	local eliteDamageMult = 1
	if combatCtx ~= nil and type(combatCtx.equipmentStats.bossDamagePct) == "number" then
		eliteDamageMult = 1 + math.max(0, combatCtx.equipmentStats.bossDamagePct)
	end
	local killedCount, totalHpLost = dungeonAdapter().applyPlayerMobCleave(player, {
		attackerX = root.Position.X,
		attackerZ = root.Position.Z,
		dirX = dirX,
		dirZ = dirZ,
		range = skill2RangeOf(
			data,
			state.weaponType,
			slot,
			if combatCtx ~= nil then combatCtx.equipmentStats else nil,
			spec.range
		),
		halfAngleDeg = spec.halfAngleDeg,
		maxTargets = spec.maxTargets,
		damage = CheatRuntimeAdapter.resolveDealtDamage(player.UserId, result.damage * shrineAtkMult),
		eliteDamageMult = eliteDamageMult,
		weaponType = state.weaponType,
		isCritical = result.isCritical,
		moveSlot = slot,
		hitstopSec = result.hitstopSec,
		cameraShakePreset = result.cameraShakePreset,
		fullChargeBuffTriggered = triggered,
		fullChargeBuffMult = buffMult,
		isOverdriveFinish = overdriveFinish,
	})
	local fieldHpLost = if type(totalHpLost) == "number" then totalHpLost else 0
	applySpecialLifesteal(player, data, state.weaponType, slot, fieldHpLost, result.evaded)
	if type(killedCount) ~= "number" or killedCount ~= killedCount or killedCount <= 0 then
		return
	end
	killedCount = math.floor(killedCount)
	if killedCount <= 0 then
		return
	end
	local reduced = CombatSessionDomain.applyFieldKillCooldownReduce(
		result.nextState,
		now,
		killedCount,
		data.fieldKillSkillCooldownReduceSec
	)
	states[player.UserId] = reduced
	local reduceSec = killedCount * data.fieldKillSkillCooldownReduceSec
	local broadcast = hitEvent
	if broadcast ~= nil and type(reduceSec) == "number" and reduceSec == reduceSec and reduceSec > 0 then
		broadcast:FireClient(player, {
			event = "FieldKillCooldown",
			attackerUserId = player.UserId,
			reduceSec = reduceSec,
		})
	end
end

function CombatRuntimeAdapter.resetPlayerCombatResources(player: Player)
	local userId = player.UserId
	local state = states[userId]
	if state ~= nil then
		state.combatGauge = 0
		state.fullChargeBuffUntil = 0
		state.fullChargeBuffMult = 1
		state.fullChargeBuffVfx = ""
		syncBuffAttributes(player, state, os.clock())
	else
		player:SetAttribute("CombatGauge", 0)
		player:SetAttribute("FullChargeBuffUntilServer", 0)
		player:SetAttribute("FullChargeBuffMult", 1)
		player:SetAttribute("FullChargeBuffVfx", "")
	end
	ccByUser[userId] = nil
	iframeByUser[userId] = nil
	superArmorByUser[userId] = nil
	skillCastByUser[userId] = nil
end

function CombatRuntimeAdapter.isPlayerInvulnerable(userId: number, now: number): boolean
	if CheatRuntimeAdapter.isTakeZero(userId) then
		return true
	end
	local player = Players:GetPlayerByUserId(userId)
	if player ~= nil then
		if player:GetAttribute("BossDowned") == true then
			return true
		end
		local invulnUntilServer = player:GetAttribute("BossReviveInvulnUntilServer")
		if
			type(invulnUntilServer) == "number"
			and invulnUntilServer == invulnUntilServer
			and Workspace:GetServerTimeNow() < invulnUntilServer
		then
			return true
		end
	end
	if type(now) ~= "number" or now ~= now or now >= math.huge or now <= -math.huge then
		return false
	end
	local cc = ccByUser[userId]
	if cc ~= nil and cc.hasIFrame then
		return true
	end
	local window = iframeByUser[userId]
	if window == nil then
		return false
	end
	return now >= window.startAt and now < window.endAt
end

local function isFiniteNumber(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- Which i-frame covers this instant, and the dodge serial when it is a roll.
function CombatRuntimeAdapter.resolveIFrameSource(userId: number, now: number): (JustDodgeRules.IFrameSource, number?)
	if CheatRuntimeAdapter.isTakeZero(userId) then
		return "Cheat", nil
	end
	local cc = ccByUser[userId]
	if cc ~= nil and cc.hasIFrame then
		return "Wakeup", nil
	end
	local window = iframeByUser[userId]
	if window ~= nil and now >= window.startAt and now < window.endAt then
		return "DodgeRoll", window.serial
	end
	return "None", nil
end

-- Active Tackle super-armor window (if any). dmgMult is the damage fraction taken while armored.
function CombatRuntimeAdapter.getPlayerSuperArmor(userId: number, now: number): (boolean, number)
	local window = superArmorByUser[userId]
	if window == nil or not isFiniteNumber(now) then
		return false, 1
	end
	if now >= window.startAt and now < window.endAt then
		return true, window.dmgMult
	end
	return false, 1
end

local function ccStateFor(userId: number): CombatCcRules.CcState
	local state = ccByUser[userId]
	if state == nil then
		state = CombatCcRules.createNone()
		ccByUser[userId] = state
	end
	return state
end

local function canPlayerAct(userId: number): boolean
	local state = ccByUser[userId]
	return state == nil or state.canAct
end

-- Applies a boss impact through CombatCcRules (i-frame evade, Tackle super-armor, or CC) and notifies the client.
-- Returns nil when the player is already down/airborne (no re-hit chain). Damage is applied by the caller.
function CombatRuntimeAdapter.applyBossImpactToPlayer(player: Player, input: BossImpactInput): BossImpactOutcome?
	local userId = player.UserId
	if CheatRuntimeAdapter.isTakeZero(userId) then
		return {
			appliedDamage = 0,
			evaded = true,
			resistedBySuperArmor = false,
			interruptedAction = false,
		}
	end
	if player:GetAttribute("BossDowned") == true then
		return nil
	end
	local invulnUntilServer = player:GetAttribute("BossReviveInvulnUntilServer")
	if
		type(invulnUntilServer) == "number"
		and invulnUntilServer == invulnUntilServer
		and Workspace:GetServerTimeNow() < invulnUntilServer
	then
		return {
			appliedDamage = 0,
			evaded = true,
			resistedBySuperArmor = false,
			interruptedAction = false,
		}
	end
	local now = os.clock()
	local current = ccStateFor(userId)
	local bypassIFrame = input.bypassIFrame == true
	local damageOnly = input.damageOnly == true or input.noInterrupt == true
	if not bypassIFrame and not damageOnly and (current.phase == "KnockedDown" or current.phase == "Launched") then
		return nil
	end
	local hasArmor, armorMult = CombatRuntimeAdapter.getPlayerSuperArmor(userId, now)
	if bypassIFrame then
		hasArmor = false
		armorMult = 1
	end
	local rawDamage = if isFiniteNumber(input.rawDamage) and input.rawDamage > 0 then input.rawDamage else 0
	local impactType: CombatCcRules.ImpactType = "Flinch"
	local requested = input.impactType
	if
		requested == "Flinch"
		or requested == "Knockback"
		or requested == "Launch"
		or requested == "Knockdown"
		or requested == "RoarStun"
		or requested == "Stun"
	then
		impactType = requested :: CombatCcRules.ImpactType
	end
	local dirX = if isFiniteNumber(input.impactDirX) then input.impactDirX :: number else 0
	local dirZ = if isFiniteNumber(input.impactDirZ) then input.impactDirZ :: number else 1
	local iframeSource, dodgeSerial = CombatRuntimeAdapter.resolveIFrameSource(userId, now)
	local bridge = IdleLoopAdapter.getCombatBridge(userId)
	local combatant = states[userId] or ensureState(userId, if bridge ~= nil then bridge.weaponType else "Greatsword")
	local jd = if bypassIFrame
		then {
			evaded = false,
			triggeredJustDodge = false,
			triggerBlockableVuln = false,
			gaugeGain = 0,
			nextGauge = combatant.combatGauge,
			nextLastRewardedDodgeSerial = lastJustDodgeSerialByUser[userId],
		}
		else JustDodgeRules.evaluateJustDodge({
			defenseTag = input.defenseTag or "Unblockable",
			iframeSource = iframeSource,
			dodgeSerial = dodgeSerial,
			lastRewardedDodgeSerial = lastJustDodgeSerialByUser[userId],
			currentGauge = combatant.combatGauge,
			gaugeMax = weaponGaugeMax(combatant.weaponType),
		})
	local rewardedGauge: number? = nil
	if jd.triggeredJustDodge then
		lastJustDodgeSerialByUser[userId] = jd.nextLastRewardedDodgeSerial
		if jd.gaugeGain > 0 then
			combatant.combatGauge = jd.nextGauge
			rewardedGauge = jd.nextGauge
			syncBuffAttributes(player, combatant, now)
		end
	end
	if damageOnly then
		local outcome = CombatCcRules.applyImpact(current, {
			impactType = impactType,
			rawDamage = rawDamage,
			impactDir = { x = dirX, z = dirZ },
			knockbackDist = 0,
			launchHeight = 0,
			downDurationSec = 0,
			targetHasIFrame = jd.evaded,
			targetHasSuperArmor = hasArmor,
			targetSuperArmorDmgMult = armorMult,
			damageOnly = true,
		})
		if outcome.evaded then
			return {
				appliedDamage = 0,
				evaded = true,
				resistedBySuperArmor = false,
				interruptedAction = false,
				justDodged = jd.triggeredJustDodge,
				triggerBlockableVuln = jd.triggerBlockableVuln,
				nextGauge = rewardedGauge,
			}
		end
		local remote = ccEvent
		if remote ~= nil and player.Parent == Players then
			local allowBasicFeel = input.playHitVfx == true
			remote:FireClient(player, {
				phase = "None",
				impactType = "Flinch",
				appliedDamage = outcome.appliedDamage,
				evaded = false,
				resistedBySuperArmor = outcome.resistedBySuperArmor,
				interruptedAction = false,
				damageOnly = true,
				playHitVfx = allowBasicFeel,
				hitstopSec = if allowBasicFeel and isFiniteNumber(input.hitstopSec) then input.hitstopSec else 0,
				cameraShakePreset = if allowBasicFeel and type(input.cameraShakePreset) == "string"
					then input.cameraShakePreset
					else "None",
			})
		end
		return {
			appliedDamage = outcome.appliedDamage,
			evaded = false,
			resistedBySuperArmor = outcome.resistedBySuperArmor,
			interruptedAction = false,
			justDodged = false,
			triggerBlockableVuln = false,
			nextGauge = nil,
		}
	end
	local outcome = CombatCcRules.applyImpact(current, {
		impactType = impactType,
		rawDamage = rawDamage,
		impactDir = { x = dirX, z = dirZ },
		knockbackDist = input.knockbackDist,
		launchHeight = input.launchHeight,
		downDurationSec = input.downDurationSec,
		stunDurationSec = input.stunDurationSec,
		-- "Jump" waves ignore the roll's i-frames; wake-up and cheat i-frames still evade.
		targetHasIFrame = jd.evaded,
		targetHasSuperArmor = hasArmor,
		targetSuperArmorDmgMult = armorMult,
	})
	ccByUser[userId] = outcome.state
	if outcome.interruptedAction then
		-- A real interruption cancels any in-flight Tackle armor and dodge window.
		superArmorByUser[userId] = nil
		iframeByUser[userId] = nil
	end

	local flat = Vector3.new(dirX, 0, dirZ)
	if flat.Magnitude > 1e-6 then
		flat = flat.Unit
	else
		flat = Vector3.new(0, 0, 1)
	end
	local remote = ccEvent
	if remote ~= nil and player.Parent == Players then
		remote:FireClient(player, {
			phase = outcome.state.phase,
			impactType = impactType,
			appliedDamage = outcome.appliedDamage,
			evaded = outcome.evaded,
			resistedBySuperArmor = outcome.resistedBySuperArmor,
			interruptedAction = outcome.interruptedAction,
			impactDirX = flat.X,
			impactDirZ = flat.Z,
			knockbackDist = outcome.state.knockbackDist,
			launchHeight = outcome.state.launchHeight,
			downDurationSec = outcome.state.downDurationSec,
			stunDurationSec = if outcome.state.phase == "Stunned" or outcome.state.phase == "RoarStun"
				then outcome.state.durationSec
				else nil,
			hitstopSec = if isFiniteNumber(input.hitstopSec) then input.hitstopSec else 0,
			cameraShakePreset = if type(input.cameraShakePreset) == "string" then input.cameraShakePreset else "Medium",
			justDodged = jd.triggeredJustDodge,
			triggerBlockableVuln = jd.triggerBlockableVuln,
			nextGauge = rewardedGauge,
		})
	end
	return {
		appliedDamage = outcome.appliedDamage,
		evaded = outcome.evaded,
		resistedBySuperArmor = outcome.resistedBySuperArmor,
		interruptedAction = outcome.interruptedAction,
		justDodged = jd.triggeredJustDodge,
		triggerBlockableVuln = jd.triggerBlockableVuln,
		nextGauge = rewardedGauge,
	}
end

-- Sends lightweight damage-only hit feedback (VFX/SFX/popup/light shake) when a field mob hits a player.
function CombatRuntimeAdapter.notifyPlayerFieldHit(player: Player, appliedDamage: number, fieldWeaponId: number?)
	if player.Parent ~= Players or not isFiniteNumber(appliedDamage) or appliedDamage <= 0 then
		return
	end
	local remote = ccEvent
	if remote == nil then
		return
	end
	local now = os.clock()
	local userId = player.UserId
	local prev = lastFieldHitFxAt[userId] or 0
	local playFx = (now - prev) >= FIELD_HIT_FX_COOLDOWN_SEC
	if playFx then
		lastFieldHitFxAt[userId] = now
	end
	remote:FireClient(player, {
		phase = "None",
		impactType = "Flinch",
		appliedDamage = appliedDamage,
		evaded = false,
		resistedBySuperArmor = false,
		interruptedAction = false,
		damageOnly = true,
		playHitVfx = playFx,
		fieldWeaponId = fieldWeaponId,
		hitstopSec = 0,
		cameraShakePreset = if playFx then "Light" else "None",
	})
end

function CombatRuntimeAdapter.applyIncomingDamageToPlayer(
	player: Player,
	rawDamage: number,
	options: { alreadyCheatResolved: boolean? }?
): (number, number)
	if player.Parent == nil then
		return 0, 0
	end
	local damage = rawDamage
	if type(damage) ~= "number" then
		damage = 0
	end
	if options == nil or options.alreadyCheatResolved ~= true then
		damage = CheatRuntimeAdapter.resolveTakenDamage(player.UserId, damage)
	end
	local now = os.clock()
	local result = CombatSessionDomain.resolvePlayerIncomingDamage(
		damage,
		readDefense(player),
		250,
		shieldsByUser[player.UserId],
		now
	)
	shieldsByUser[player.UserId] = result.nextShield
	publishShield(player, result.nextShield)
	if damage > 0 or result.hpDamage > 0 or result.shieldAbsorbed > 0 then
		markInCombat(player, now)
	end
	return result.hpDamage, result.shieldAbsorbed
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
	replicateSkillAttributes(player, if combatCtx ~= nil then combatCtx.equipmentStats else nil)
	local combatResult = CombatSessionDomain.validateAndResolveHit(state, data, {
		weaponType = state.weaponType,
		moveSlot = slot,
		attackerPos = { x = attackerRoot.Position.X, z = attackerRoot.Position.Z },
		targetPos = { x = attackerRoot.Position.X, z = attackerRoot.Position.Z },
		masteryPoints = 0,
		targetDefense = 0,
		targetHasIFrame = false,
		targetIsBossOrElite = false,
		now = now,
		critRoll = rng:NextNumber(),
		equipmentStats = if combatCtx ~= nil then combatCtx.equipmentStats else nil,
		chargeDamageMult = resolveChargeMult(data, state.weaponType, slot, payload),
	})
	if not combatResult.accepted then
		return
	end

	local pvpResult = LobbyPvpRules.resolveHit({
		attacker = attackerPart,
		defender = defenderPart,
		rawDamage = combatResult.damage,
		isCritical = combatResult.isCritical,
		weaponRangeStuds = skill2RangeOf(
			data,
			state.weaponType,
			slot,
			if combatCtx ~= nil then combatCtx.equipmentStats else nil,
			CombatTableLoader.reachFor(state.weaponType)
		),
		now = now,
	}, LobbyPvpRules.DEFAULT_CONFIG)
	if not pvpResult.accepted then
		return
	end

	states[player.UserId] = combatResult.nextState
	markInCombat(player, now)
	local moveConfig = data.configsByType[state.weaponType]
	local move = if moveConfig ~= nil then moveConfig.moves[slot] else nil
	local recovery = if move ~= nil then math.max(move.recoveryEndSec, 0.2) else 0.4
	attackUntil[player.UserId] = now + recovery
	refreshWeaponVisual(player, now)
	local pvpDealt = CheatRuntimeAdapter.resolveDealtDamage(player.UserId, pvpResult.damage)
	local pvpDamage = CheatRuntimeAdapter.resolveTakenDamage(targetPlayer.UserId, pvpDealt)
	local defenderHpBefore = defenderHumanoid.Health
	if not pvpResult.evaded and pvpDamage > 0 then
		local hpDamage = CombatRuntimeAdapter.applyIncomingDamageToPlayer(targetPlayer, pvpDamage, {
			alreadyCheatResolved = true,
		})
		if hpDamage > 0 then
			defenderHumanoid:TakeDamage(hpDamage)
		end
	end
	local defenderHpAfter = defenderHumanoid.Health
	local pvpHpLost = 0
	if
		type(defenderHpBefore) == "number"
		and defenderHpBefore == defenderHpBefore
		and type(defenderHpAfter) == "number"
		and defenderHpAfter == defenderHpAfter
	then
		pvpHpLost = CombatSessionDomain.actualHpLost(defenderHpBefore, math.max(0, defenderHpBefore - defenderHpAfter))
	end
	applySpecialLifesteal(player, data, state.weaponType, slot, pvpHpLost, pvpResult.evaded)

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
		local triggered, buffMult, overdriveFinish = buffBroadcastFields(combatResult)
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
			isBurstWindow = false,
			isWeakTail = false,
			evaded = pvpResult.evaded,
			moveSlot = moveSlot,
			hitstopSec = combatResult.hitstopSec,
			cameraShakePreset = combatResult.cameraShakePreset,
			fullChargeBuffTriggered = triggered,
			fullChargeBuffMult = buffMult,
			isOverdriveFinish = overdriveFinish,
		})
	end
	syncBuffAttributes(player, combatResult.nextState, now)
end

local function onSpecialStart(player: Player, payload: { [string]: any })
	local data = combatData
	if data == nil then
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
	local combatCtx = EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, weaponType)
	local result =
		CombatSessionDomain.startSpecial(state, data, payload.attackSerial, lobbyFreeSpecial(player, combatCtx))
	if result.accepted then
		states[player.UserId] = result.nextState
		local startedSerial = payload.attackSerial
		if type(startedSerial) == "number" then
			attackStartByUser[player.UserId] = { serial = startedSerial, at = os.clock() }
		end
		local healStage = if combatCtx ~= nil then combatCtx.stages.SkillHealBonus else nil
		if healStage ~= nil and healStage.maxPerkActive == true then
			local config = data.configsByType[state.weaponType]
			local move = if config ~= nil then config.moves.Special else nil
			local hitEnd = if move ~= nil then move.hitEndSec else 0.1
			if type(hitEnd) ~= "number" or hitEnd ~= hitEnd or hitEnd >= math.huge then
				hitEnd = 0.1
			end
			local now = os.clock()
			superArmorByUser[player.UserId] = {
				startAt = now,
				endAt = now + math.max(0.1, hitEnd),
				dmgMult = 0.85,
			}
		end
	end
	syncBuffAttributes(player, states[player.UserId], os.clock())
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
	replicateSkillAttributes(player, if combatCtx ~= nil then combatCtx.equipmentStats else nil)
	if combatCtx ~= nil then
		cooldownMult = combatCtx.dodgeCooldownMult
	end
	if cooldownMult ~= cooldownMult or cooldownMult < 0 or cooldownMult >= math.huge then
		cooldownMult = 1
	end
	state.dodgeCooldownEnd = now + math.max(0.2, config.baseDodgeCooldownSec * cooldownMult)
	local serial = (dodgeSerialByUser[player.UserId] or 0) + 1
	dodgeSerialByUser[player.UserId] = serial
	iframeByUser[player.UserId] = {
		serial = serial,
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
	syncBuffAttributes(player, switched, os.clock())
end

local function onCombatAction(player: Player, action: unknown, payload: unknown)
	if player.Parent == nil or type(action) ~= "string" or requestGate == nil then
		return
	end
	if requestGate:check(player.UserId, action) ~= true then
		return
	end
	if player:GetAttribute("BossDowned") == true then
		return
	end
	if action ~= "Dodge" and action ~= "SwitchWeapon" and IdleLoopAdapter.isCarryingCage(player.UserId) then
		return
	end
	local body = readPayload(payload)
	if body == nil then
		return
	end
	if action ~= "SwitchWeapon" and not canPlayerAct(player.UserId) then
		return
	end
	if action == "HitDummy" or action == "SpecialStart" then
		local inDungeon = dungeonAdapter().getPlayerFloor(player.UserId) ~= nil
		local bridge = IdleLoopAdapter.getCombatBridge(player.UserId)
		if
			not LobbyLayoutRules.canPlayerAttack(
				inDungeon,
				bridge ~= nil and bridge.pvpEnabled == true,
				IdleLoopAdapter.isCarryingCage(player.UserId),
				bridge ~= nil and bridge.dummyAutoTraining == true
			)
		then
			return
		end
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
	elseif action == "SpecialStart" then
		onSpecialStart(player, body)
	elseif action == "SkillStart" then
		onSkillStart(player, body)
	end
end

local function watchPlayer(player: Player)
	if characterConnections[player.UserId] ~= nil then
		return
	end
	characterConnections[player.UserId] = player.CharacterAdded:Connect(function(character: Model)
		ccByUser[player.UserId] = nil
		superArmorByUser[player.UserId] = nil
		iframeByUser[player.UserId] = nil
		spawnProtectedUntil[player.UserId] = os.clock() + LobbyPvpRules.DEFAULT_CONFIG.spawnProtectionSec
		local state = states[player.UserId]
		if state ~= nil then
			clearCombatantBuff(state)
			resetSpecialPaidSerial(state)
		end
		syncBuffAttributes(player, state, os.clock())
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid ~= nil then
			humanoid.Died:Connect(function()
				destroyVisual(player.UserId)
				local dying = states[player.UserId]
				if dying ~= nil then
					clearCombatantBuff(dying)
					resetSpecialPaidSerial(dying)
				end
				clearCombatPresence(player)
				syncBuffAttributes(player, dying, os.clock())
			end)
		end
		task.defer(function()
			if player.Parent ~= nil then
				refreshWeaponVisual(player, os.clock())
			end
		end)
	end)
	if player.Character ~= nil then
		spawnProtectedUntil[player.UserId] = os.clock() + LobbyPvpRules.DEFAULT_CONFIG.spawnProtectionSec
		refreshWeaponVisual(player, os.clock())
		syncBuffAttributes(player, states[player.UserId], os.clock())
		local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid ~= nil then
			humanoid.Died:Connect(function()
				destroyVisual(player.UserId)
				local dying = states[player.UserId]
				if dying ~= nil then
					clearCombatantBuff(dying)
					resetSpecialPaidSerial(dying)
				end
				clearCombatPresence(player)
				syncBuffAttributes(player, dying, os.clock())
			end)
		end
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
	attackStartByUser[userId] = nil
	skillCastByUser[userId] = nil
	iframeByUser[userId] = nil
	dodgeSerialByUser[userId] = nil
	lastJustDodgeSerialByUser[userId] = nil
	superArmorByUser[userId] = nil
	ccByUser[userId] = nil
	lastFieldHitFxAt[userId] = nil
	spawnProtectedUntil[userId] = nil
	clearCombatPresence(player)
	player:SetAttribute("FullChargeBuffUntilServer", 0)
	player:SetAttribute("FullChargeBuffMult", 1)
	player:SetAttribute("FullChargeBuffVfx", "")
	player:SetAttribute("CombatGauge", 0)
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
	actionEvent, hitEvent, ccEvent = ensureRemotes()
	requestGate = RequestGate.new({
		Actions = {
			SwitchWeapon = 0.2,
			-- 0.06s floor lets multi-hit ticks of one attackSerial through; CombatSessionDomain rejects
			-- duplicate (attackSerial, hitIndex) pairs and out-of-range hitIndex authoritatively.
			HitDummy = HIT_ACTION_MIN_INTERVAL_SEC,
			HitBoss = HIT_ACTION_MIN_INTERVAL_SEC,
			HitMobs = HIT_ACTION_MIN_INTERVAL_SEC,
			HitPlayer = 0.1,
			Dodge = 0.25,
			SpecialStart = 0.25,
			SkillStart = 0.25,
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

	heartbeatConnection = RunService.Heartbeat:Connect(function(dt: number)
		for userId, ccState in ccByUser do
			if ccState.phase ~= "None" then
				ccByUser[userId] = CombatCcRules.step(ccState, dt).state
			end
		end
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			if player.Parent == nil then
				continue
			end
			local userId = player.UserId
			local shield = shieldsByUser[userId]
			if shield ~= nil and (shield.amount <= 0 or now >= shield.expiresAt) then
				shieldsByUser[userId] = nil
				player:SetAttribute("TempShield", 0)
			end
			local taggedAt = lastCombatAt[userId]
			local inCombat = type(taggedAt) == "number" and now - taggedAt <= COMBAT_TAG_SEC
			if player:GetAttribute("InCombat") ~= inCombat then
				player:SetAttribute("InCombat", inCombat)
			end
			local state = states[userId]
			if inCombat and state ~= nil then
				local ctx = EquipmentRuntimeAdapter.resolvePlayerCombat(userId, state.weaponType)
				if ctx ~= nil and ctx.equipmentStats.energyGainMaxPerkActive == true then
					local nextState =
						CombatSessionDomain.stepEnergyRegen(state, weaponGaugeMax(state.weaponType), true, true, dt)
					states[userId] = nextState
					if nextState.combatGauge ~= state.combatGauge then
						syncBuffAttributes(player, nextState, now)
					end
				end
			end
		end
		if now - lastVisualScan < VISUAL_SCAN_SEC then
			return
		end
		lastVisualScan = now
		for _, player in Players:GetPlayers() do
			refreshWeaponVisual(player, now)
			syncBuffAttributes(player, states[player.UserId], now)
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
