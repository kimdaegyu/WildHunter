--!strict
-- Predicted combat, responsive HUD, and authoritative training-dummy hit requests.
-- Screen HUD lives on ResponsiveCanvas. Damage numbers use stud-scaled BillboardGuis.

local ContextActionService = game:GetService("ContextActionService")
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local InputMode = require(ReplicatedStorage.Core.InputMode)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local TableData = require(ReplicatedStorage.Core.TableData)
local CombatTableLoader = require(ReplicatedStorage.Shared.Config.CombatTableLoader)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local AnimationContractRules = require(ReplicatedStorage.Shared.Rules.AnimationContractRules)
local BossHitboxRules = require(ReplicatedStorage.Shared.Rules.BossHitboxRules)
local BossPoseRules = require(ReplicatedStorage.Shared.Rules.BossPoseRules)
local CombatActionFSM = require(ReplicatedStorage.Shared.Rules.CombatActionFSM)
local SkillTreeRules = require(ReplicatedStorage.Shared.Rules.SkillTreeRules)
local BossCutsceneRules = require(ReplicatedStorage.Shared.Rules.BossCutsceneRules)
local CombatCcRules = require(ReplicatedStorage.Shared.Rules.CombatCcRules)
local FieldShotRules = require(ReplicatedStorage.Shared.Rules.FieldShotRules)
local CombatFeelRules = require(ReplicatedStorage.Shared.Rules.CombatFeelRules)
local VfxContractRules = require(ReplicatedStorage.Shared.Rules.VfxContractRules)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local SoftAimRules = require(ReplicatedStorage.Shared.Rules.SoftAimRules)
local CameraShakeDriver = require(script.Parent.Systems.CameraShakeDriver)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local MobR15AnimFallback = require(script.Parent.Systems.MobR15AnimFallback)
local SoundManager = require(script.Parent.Systems.SoundManager)
local VfxManager = require(script.Parent.Systems.VfxManager)
local UITheme = require(script.Parent.UI.UITheme)
local DiabloHudBar = require(script.Parent.UI.Components.DiabloHudBar)
local DiabloHudRules = require(ReplicatedStorage.Shared.Rules.DiabloHudRules)
local PopButton = require(script.Parent.UI.Components.PopButton)

type SkillBind = {
	input: CombatActionFSM.InputType,
	key: string,
	badge: string,
	code: Enum.KeyCode,
	variant: UIThemeTokens.ButtonVariant,
}

-- Packed into one table so this LocalScript stays under Luau's 200 local-register limit.
local C = {
	CollectionService = game:GetService("CollectionService"),
	Lighting = game:GetService("Lighting"),
	BossGimmickRules = require(ReplicatedStorage.Shared.Rules.BossGimmickRules),
	HOLD_SEC = 0.18,
	BOSS_BODY_RADIUS = 8,
	DEFAULT_STRIKE_WIDTH_DEG = 90,
	STRIKE_MIN_WIDTH = 3,
	STRIKE_BELOW_STUDS = 1.5,
	STRIKE_ABOVE_STUDS = 4.5,
	STRIKE_AERIAL_BONUS_STUDS = 4,
	STRIKE_BACK_PAD_STUDS = 1,
	PART_BREAK_HITSTOP_SEC = 0.10,
	PART_NAME_KEYS = {
		Head = LocalizationKeys.Boss_Part_Head,
		Back = LocalizationKeys.Boss_Part_Back,
		Tail = LocalizationKeys.Boss_Part_Tail,
		Leg = LocalizationKeys.Boss_Part_Leg,
		Horn = LocalizationKeys.Boss_Part_Horn,
		Wing = LocalizationKeys.Boss_Part_Wing,
	} :: { [string]: string },
	SEAL_SHATTER_VFX = {
		Head = "VFX_Seal_HeadCrown",
		Back = "VFX_Seal_BackChains",
		Tail = "VFX_Seal_TailShackle",
	} :: { [string]: string },
	DUMMY_HIT_VFX_RADIUS = 8,
	POPUP_LIFE = 0.75,
	POPUP_WIDTH = 6,
	POPUP_HEIGHT = 1.8,
	POPUP_TEXT_SIZE = 44,
	KO_WEAPON_TELEPORT_STUDS = 40,
	PREDICTED_HIT_WINDOW_SEC = 0.35,
	CHARGE_FLASH_SEC = 0.14,
	FALLBACK_BOSS_CORE_RADIUS = 4.8,
	BOSS_SOFT_BODY_MAX_DY = 18,
	BOSS_SOFT_BODY_BLEND_RATE = 24,
	BOSS_FADE_REBUILD_SEC = 1,
	DRAWN_RUN_ANIM_SPEED = 1.05,
	BASE_WALK_SPEED = require(ReplicatedStorage.Shared.Rules.EquipmentAffixRules).BASE_WALK_SPEED,
	HUD = ResponsiveUiRules.COMBAT_HUD,
	-- Stored on C so this LocalScript does not spend another local register.
	EquipmentUiRules = require(ReplicatedStorage.Shared.Rules.EquipmentUiRules),
	DungeonShrineRules = require(ReplicatedStorage.Shared.Rules.DungeonShrineRules),
	LobbyLayoutRules = require(ReplicatedStorage.Shared.Rules.LobbyLayoutRules),
	DummyAutoTrainRules = require(ReplicatedStorage.Shared.Rules.DummyAutoTrainRules),
	TEXT_COLOR = UITheme.color(UIThemeTokens.COLORS.TextPrimary),
	GOLD_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentGold),
	CYAN_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentCyan),
	AMBER_COLOR = Color3.fromRGB(245, 158, 11),
	CRIMSON_COLOR = Color3.fromRGB(239, 68, 68),
	DARK_COLOR = UITheme.color(UIThemeTokens.COLORS.StrokeDark),
	INSET_COLOR = UITheme.color(UIThemeTokens.COLORS.SurfaceInset),
	SKILLS = {
		{
			input = "Special",
			key = LocalizationKeys.Combat_Special_Btn,
			badge = "Q",
			code = Enum.KeyCode.Q,
			variant = "Reward",
		},
		{
			input = "Skill1",
			key = LocalizationKeys.Combat_Skill1_Btn,
			badge = "E",
			code = Enum.KeyCode.E,
			variant = "Action",
		},
		{
			input = "Skill2",
			key = LocalizationKeys.Combat_Skill2_Btn,
			badge = "R",
			code = Enum.KeyCode.R,
			variant = "Primary",
		},
	} :: { SkillBind },
}

-- Reused across every strike scan (never allocated per frame); the filter list is refreshed per call.
local bossOverlapParams = OverlapParams.new()
bossOverlapParams.FilterType = Enum.RaycastFilterType.Include
bossOverlapParams.RespectCanCollide = false
bossOverlapParams.MaxParts = 64
local bossSweepParams = RaycastParams.new()
bossSweepParams.FilterType = Enum.RaycastFilterType.Include
bossSweepParams.IgnoreWater = true

type Popup = {
	part: Part,
	gui: BillboardGui,
	label: TextLabel,
	stroke: UIStroke,
	constraint: UITextSizeConstraint,
	born: number,
	base: Vector3,
	active: boolean,
	life: number,
	width: number,
	height: number,
	textSize: number,
	peak: number,
}

type ActiveBladeSweep = {
	slot: CombatActionFSM.MoveSlot,
	serial: number,
	hitIndex: number,
	chargeDamageMult: number,
	endElapsed: number,
	prevSamples: { Vector3 }?,
	resolved: boolean,
}

local player = Players.LocalPlayer
MobR15AnimFallback.init()
local Present = {}
Present.jumpLocked = false
Present.idleAction = nil :: RemoteEvent?
local Hud = {}
Hud.shieldPanel = nil :: Frame?
Hud.shieldFill = nil :: Frame?
Hud.shieldLabel = nil :: TextLabel?
Hud.shieldHumanoid = nil :: Humanoid?
Hud.shieldHealthConn = nil :: RBXScriptConnection?
Hud.shieldChildConn = nil :: RBXScriptConnection?
Hud.hpHealthConn = nil :: RBXScriptConnection?
Hud.hpMaxConn = nil :: RBXScriptConnection?
Hud.hpChildConn = nil :: RBXScriptConnection?
Hud.shrinePanel = nil :: Frame?
Hud.shrineLabel = nil :: TextLabel?
Hud.dummyAnimSpeedMult = 2
local playerGui = player:WaitForChild("PlayerGui")

local function constNumber(rows: { { [string]: string } }, key: string, fallback: number): number
	for _, row in rows do
		if row.Key == key then
			local value = tonumber(row.Value)
			if value ~= nil and value == value and value > -math.huge and value < math.huge then
				return value
			end
		end
	end
	return fallback
end

local constRows = TableData.rows("ConstDataSheet")
local loaded = CombatTableLoader.build({
	consts = constRows,
	weapons = TableData.rows("WeaponDataSheet"),
	weaponMoves = TableData.rows("WeaponMoveDataSheet"),
})
local greatswordConfig = loaded.configsByType.Greatsword
if greatswordConfig == nil then
	warn("[Combat] Greatsword config missing")
	return
end

local softAimAngle = constNumber(constRows, "SoftAimMaxAngleDeg", 30)
local softAimDist = constNumber(constRows, "SoftAimMaxDist", 18)
Hud.dummyAnimSpeedMult =
	C.DummyAutoTrainRules.resolveAttackAnimSpeedMult(constNumber(constRows, "DummyAutoAttackAnimSpeedMult", 2), 2)
local weaponType: CombatActionFSM.WeaponType = "Greatsword"
local config: CombatActionFSM.CombatConfig = greatswordConfig
local fsmState = CombatActionFSM.createInitial(nil, os.clock())
local attackHeld = false
local attackDownAt = 0
local chargeArmed = false
local pressConsumed = false
local heldInput: InputObject? = nil
-- Multi-hit tick bookkeeping: one attackSerial per attack activation, hitIndex 1..move.hitCount per tick.
local attackSerial = 0
-- Packed so this LocalScript stays under Luau's 200 local-register limit.
local gaugeSync = {
	specialGraceUntil = 0,
	graceArmed = false,
	evadeHasteUntil = 0,
}
local lastSwingVisualSerial = -1
-- Packed into one table so this LocalScript stays under Luau's 200 local-register limit.
local audioState = {
	swingAudioSerial = -1,
	pendingSwingSlot = nil :: CombatActionFSM.MoveSlot?,
	pendingSwingCueSec = nil :: number?,
	lastLocalImpactAt = nil :: number?,
	lastFieldCueAt = nil :: number?,
	lastFieldSparkAt = nil :: number?,
	lastFieldCritCueAt = nil :: number?,
	lastFieldCritSparkAt = nil :: number?,
	observedBossModel = nil :: Model?,
	lastObservedBossMarkerSeq = 0,
}
local firedSerial = -1
local firedIndex = 0
local pendingHitTicks: { number } = {}
local nextTickIndex = 1
local clipSerial = 0
local markerIFrame = false
local steppedIFrame = false
local shownIFrame = false
local idleLatched = false
local iframeHighlight: Highlight? = nil
local superArmorHighlight: Highlight? = nil
local shownSuperArmor = false
local shownDodging = false
local flashHighlight: Highlight? = nil
local flashUntil = 0
local ccState = CombatCcRules.createNone()
local ccGroundY = 0
local dizzyFolder: Folder? = nil
local dizzyStartedAt = 0
local activeTrack: AnimationTrack? = nil
local carryTrack: AnimationTrack? = nil
local carryClipName: string? = nil
local stanceTrack: AnimationTrack? = nil
local stanceClipName: string? = nil
local activeAttackClip = false
local activeBaseTrackSpeed = 1
local lastAppliedTrackSpeed = 1
local weaponTrailOn = false
local hitstopUntil = 0
local hitstopActive = false
local activeBladeSweep: ActiveBladeSweep? = nil
local predictedHitPending = 0
local predictedHitExpireAt = 0
function Present.resetFieldImpactState()
	audioState.lastFieldCueAt = nil
	audioState.lastFieldSparkAt = nil
	audioState.lastFieldCritCueAt = nil
	audioState.lastFieldCritSparkAt = nil
	predictedHitPending = 0
	predictedHitExpireAt = 0
end
local markerConns: { RBXScriptConnection } = {}
local combatAction: RemoteEvent? = nil
local animationCache: { [string]: Animation } = {}
local bossFadeModel: Model? = nil
local bossFadeParts: { BasePart } = {}
local bossFadeAlpha = 0
local bossFadeRebuildAt = 0
local bossUpperTorso: BasePart? = nil
local bossHead: BasePart? = nil
-- Packed onto Present so this LocalScript stays under Luau's 200 local-register limit.
Present.bossRigDesc = nil :: HumanoidRigDescription?
local bossPushCircles: { BossPoseRules.PushCircle } = {
	{ x = 0, z = 0, radius = 0 },
	{ x = 0, z = 0, radius = 0 },
	{ x = 0, z = 0, radius = 0 },
}
local bossFadeSpheres: { BossPoseRules.CameraFadeSphere } = {
	{ x = 0, y = 0, z = 0, innerRadius = 0, outerRadius = 0 },
	{ x = 0, y = 0, z = 0, innerRadius = 0, outerRadius = 0 },
	{ x = 0, y = 0, z = 0, innerRadius = 0, outerRadius = 0 },
}

local function isCarryingCage(): boolean
	return player:GetAttribute("CarryingCage") == true
end

local function currentBody(): (Humanoid?, BasePart?)
	local character = player.Character
	if character == nil then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart ~= nil and rootPart:IsA("BasePart") then
		return humanoid, rootPart
	end
	return humanoid, nil
end

function Present.clearStunDizzy()
	if dizzyFolder ~= nil then
		dizzyFolder:Destroy()
		dizzyFolder = nil
	end
	dizzyStartedAt = 0
end

function Present.updateStunDizzy()
	local stunned = ccState.phase == "Stunned" or ccState.phase == "RoarStun"
	local humanoid, rootPart = currentBody()
	if not stunned or humanoid == nil or rootPart == nil or humanoid.Health <= 0 then
		Present.clearStunDizzy()
		return
	end
	if dizzyFolder == nil or dizzyFolder.Parent == nil then
		local folder = Instance.new("Folder")
		folder.Name = "PlayerStunDizzyStars"
		for index = 1, 5 do
			local star = Instance.new("Part")
			star.Name = "Star" .. tostring(index)
			star.Size = Vector3.new(0.45, 0.45, 0.45)
			star.Color = Color3.fromRGB(250, 204, 21)
			star.Material = Enum.Material.Neon
			star.Anchored = true
			star.CanCollide = false
			star.CanQuery = false
			star.CanTouch = false
			star.CastShadow = false
			star.Parent = folder
		end
		folder.Parent = Workspace
		dizzyFolder = folder
		dizzyStartedAt = os.clock()
	end
	local character = player.Character
	local head = if character ~= nil then character:FindFirstChild("Head") else nil
	local origin = if head ~= nil and head:IsA("BasePart")
		then head.Position + Vector3.new(0, 1.4, 0)
		else rootPart.Position + Vector3.new(0, 3.2, 0)
	local elapsed = math.max(0, os.clock() - dizzyStartedAt)
	local folder = dizzyFolder
	if folder == nil then
		return
	end
	for index = 1, 5 do
		local star = folder:FindFirstChild("Star" .. tostring(index))
		if star ~= nil and star:IsA("BasePart") then
			local point = BossCutsceneRules.computeDizzyStarOffset(elapsed, index, 5, 1.35)
			star.CFrame = CFrame.new(origin + Vector3.new(point.x, point.y, point.z))
				* CFrame.Angles(0, math.rad(point.spinDeg), math.rad(45))
		end
	end
end

function Present.isAirborne(humanoid: Humanoid?, rootPart: BasePart?): boolean
	if humanoid == nil then
		return false
	end
	local state = humanoid:GetState()
	if state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall then
		return true
	end
	return humanoid.FloorMaterial == Enum.Material.Air
		and rootPart ~= nil
		and math.abs(rootPart.AssemblyLinearVelocity.Y) > 1.5
end

function Present.syncJumpLock(humanoid: Humanoid?)
	if humanoid == nil then
		return
	end
	local shouldLockJump = player:GetAttribute("InputLockedByCutscene") == true
		or fsmState.phase ~= "Idle"
		or ccState.phase ~= "None"
		or hitstopActive
	if shouldLockJump then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		humanoid.Jump = false
		Present.jumpLocked = true
	elseif Present.jumpLocked then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		Present.jumpLocked = false
	end
end

local function findOwnDummyPlot(): (Model?, BasePart?)
	local lobby = Workspace:FindFirstChild("WildHunterLobby")
	if lobby == nil then
		return nil, nil
	end
	for _, child in lobby:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == player.UserId then
			local dummy = child:FindFirstChild("TrainingDummy")
			if dummy ~= nil then
				local rootPart = dummy:FindFirstChild("HumanoidRootPart")
				if rootPart ~= nil and rootPart:IsA("BasePart") then
					return child, rootPart
				end
			end
		end
	end
	return nil, nil
end

local function findOwnDummy(): BasePart?
	local _, rootPart = findOwnDummyPlot()
	return rootPart
end

function Hud.playDummyTierVfx(plot: Model?, dummyPos: Vector3)
	if plot == nil then
		return
	end
	local rawLevel = plot:GetAttribute("DummyLevel")
	local dummyLevel = if type(rawLevel) == "number" and rawLevel == rawLevel then math.floor(rawLevel) else 1
	if dummyLevel < 3 then
		return
	end
	local ring = plot:FindFirstChild("DummyAutoRing", true)
	local groundCenter = Vector3.new(dummyPos.X, dummyPos.Y - 3, dummyPos.Z)
	local baseDiameter = 12
	if ring ~= nil and ring:IsA("BasePart") then
		groundCenter = ring.Position
		baseDiameter = math.max(ring.Size.Y, ring.Size.Z)
	else
		local radiusAttr = plot:GetAttribute("DummyAutoRadius")
		if type(radiusAttr) == "number" and radiusAttr == radiusAttr and radiusAttr > 0 then
			baseDiameter = radiusAttr * 2
		end
	end
	VfxManager.playDummyTierRingBurst(groundCenter, baseDiameter, dummyLevel)
end

local function bumpDummyReact()
	local serial = player:GetAttribute("DummyHitReactSerial")
	local nextSerial = 1
	if type(serial) == "number" and serial == serial and serial > -math.huge and serial < math.huge then
		nextSerial = serial + 1
	end
	player:SetAttribute("DummyHitReactSerial", nextSerial)
end

local function flatDistance(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function findLiveBoss(rootPos: Vector3?): (Model?, BasePart?)
	if rootPos == nil then
		return nil, nil
	end
	local folder = Workspace:FindFirstChild("WildHunterDungeons")
	if folder == nil then
		return nil, nil
	end
	local bestModel: Model? = nil
	local bestRoot: BasePart? = nil
	local bestDy = 80
	for _, floorModel in folder:GetChildren() do
		for _, child in floorModel:GetChildren() do
			if
				child:IsA("Model")
				and (child:GetAttribute("IsBoss") == true or child.Name == "Boss_AshWyvern")
				and child:GetAttribute("Alive") ~= false
			then
				local bossRoot = child.PrimaryPart or child:FindFirstChild("HumanoidRootPart")
				if bossRoot ~= nil and bossRoot:IsA("BasePart") then
					local dy = math.abs(bossRoot.Position.Y - rootPos.Y)
					if dy <= bestDy then
						bestDy = dy
						bestModel = child
						bestRoot = bossRoot
					end
				end
			end
		end
	end
	return bestModel, bestRoot
end

local function collectLiveFieldMobs(rootPos: Vector3?): { Model }
	local found: { Model } = {}
	if rootPos == nil then
		return found
	end
	local folder = Workspace:FindFirstChild("WildHunterFieldMobs")
	if folder == nil then
		return found
	end
	for _, child in folder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("Alive") == true then
			local mobRoot = child.PrimaryPart or child:FindFirstChild("HumanoidRootPart")
			if mobRoot ~= nil and mobRoot:IsA("BasePart") and math.abs(mobRoot.Position.Y - rootPos.Y) <= 80 then
				table.insert(found, child)
			end
		end
	end
	return found
end

type BossStrikeResult = {
	-- Single winning BreakPartId (BossHitboxRules.selectBestPart); nil means a plain 1.0x body hit.
	partId: string?,
	-- False when neither a part nor the boss body is within the strike volume / reach.
	hit: boolean,
	hitPos: Vector3?,
	hitZone: "Weak" | "Normal" | "Armored",
	isBroken: boolean,
}

local function isFiniteNumber(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function toVec3(position: Vector3): BossHitboxRules.Vec3
	return { x = position.X, y = position.Y, z = position.Z }
end

local function readHitZone(part: BasePart): "Weak" | "Normal" | "Armored"
	local zone = part:GetAttribute("HitZone")
	if zone == "Weak" or zone == "Armored" then
		return zone
	end
	return "Normal"
end

-- Builds the move's 3D strike volume in front of `root`. Height covers grounded swings (Y-1.5 .. Y+4.5) and is
-- expanded upward for ranged Staff / aerial (launching) moves.
local function computeStrikeBox(
	root: BasePart,
	facing: Vector3,
	move: CombatActionFSM.MoveConfig?
): (CFrame, Vector3, Vector3)
	local range = CombatTableLoader.reachFor(weaponType)
	local widthDeg = C.DEFAULT_STRIKE_WIDTH_DEG
	local aerial = weaponType == "Staff"
	if move ~= nil then
		if isFiniteNumber(move.hitboxRange) and (move.hitboxRange :: number) > 0 then
			range = move.hitboxRange :: number
		end
		if isFiniteNumber(move.hitboxWidthDeg) and (move.hitboxWidthDeg :: number) > 0 then
			widthDeg = move.hitboxWidthDeg :: number
		end
		if isFiniteNumber(move.launchHeight) and (move.launchHeight :: number) > 0 then
			aerial = true
		end
		if move.moveSlot == "Skill2" then
			local mult = config.modifiers.skill2RangeMult
			if isFiniteNumber(mult) and (mult :: number) > 0 then
				range *= mult :: number
			end
		end
	end
	local halfAngle = math.rad(math.clamp(widthDeg, 10, 170) * 0.5)
	local width = math.clamp(2 * range * math.tan(halfAngle), C.STRIKE_MIN_WIDTH, range * 2.5 + C.STRIKE_MIN_WIDTH)
	local below = C.STRIKE_BELOW_STUDS
	local above = C.STRIKE_ABOVE_STUDS + (if aerial then C.STRIKE_AERIAL_BONUS_STUDS else 0)
	local depth = range + C.STRIKE_BACK_PAD_STUDS
	local origin = root.Position
	local flatFacing = Vector3.new(facing.X, 0, facing.Z)
	if flatFacing.Magnitude < 1e-4 then
		flatFacing = Vector3.new(0, 0, -1)
	else
		flatFacing = flatFacing.Unit
	end
	local centerOffset = range * 0.5 - C.STRIKE_BACK_PAD_STUDS * 0.5
	local center = Vector3.new(origin.X, origin.Y + (above - below) * 0.5, origin.Z) + flatFacing * centerOffset
	local boxCFrame = CFrame.lookAt(center, center + flatFacing)
	return boxCFrame, Vector3.new(width, below + above, depth), flatFacing
end

-- True when the attacker stands in the boss' rear arc. A face-down boss points its LookVector at the floor,
-- so its UpVector carries the horizontal facing then.
function Present.preferRearTail(root: BasePart, bossRoot: BasePart): boolean
	local cf = bossRoot.CFrame
	local forward = cf.LookVector
	if math.abs(forward.Y) > 0.7 then
		forward = if forward.Y < 0 then cf.UpVector else -cf.UpVector
	end
	return BossHitboxRules.isAttackerBehindBoss(toVec3(root.Position), toVec3(cf.Position), toVec3(forward))
end

function Present.tailAllowed(boss: Model, bossRoot: BasePart, root: BasePart, part: BasePart, facing: Vector3): boolean
	return part:GetAttribute("PartBroken") ~= true
		and BossHitboxRules.canStrikeTail(
			toVec3(root.Position),
			toVec3(bossRoot.Position),
			toVec3(bossRoot.CFrame.LookVector),
			toVec3(part.Position),
			toVec3(facing),
			boss:GetAttribute("BossPhase") == "KnockedDown"
		)
end

-- 1 hit = 1 part: scans the live 3D strike box against the boss and lets BossHitboxRules pick one winner.
local function detectOverlappedBossPart(
	boss: Model,
	bossRoot: BasePart,
	root: BasePart,
	facing: Vector3,
	move: CombatActionFSM.MoveConfig?
): BossStrikeResult
	local boxCFrame, boxSize, attackDir = computeStrikeBox(root, facing, move)
	bossOverlapParams.FilterDescendantsInstances = { boss }
	local overlapped = Workspace:GetPartBoundsInBox(boxCFrame, boxSize, bossOverlapParams)
	local candidates: { BossHitboxRules.PartHitCandidate } = {}
	local candidateMeta: { [string]: { pos: Vector3, hitZone: "Weak" | "Normal" | "Armored", isBroken: boolean } } = {}
	local touchedBody = false
	local touchedBodyPos: Vector3? = nil
	for _, part in overlapped do
		local partId = part:GetAttribute("BreakPartId")
		if partId == "Tail" and not Present.tailAllowed(boss, bossRoot, root, part, attackDir) then
			continue
		end
		if type(partId) == "string" and partId ~= "" then
			local ratio = part:GetAttribute("BreakThresholdRatio")
			local hitZone = readHitZone(part)
			local isBroken = part:GetAttribute("PartBroken") == true
			table.insert(candidates, {
				partId = partId,
				partPos = toVec3(part.Position),
				hitZone = hitZone,
				isBreakable = type(ratio) == "number" and ratio > 0,
				isBroken = isBroken,
			})
			if candidateMeta[partId] == nil then
				candidateMeta[partId] = { pos = part.Position, hitZone = hitZone, isBroken = isBroken }
			end
		else
			touchedBody = true
			if touchedBodyPos == nil then
				touchedBodyPos = part.Position
			end
		end
	end
	if #candidates > 0 then
		local winner = BossHitboxRules.selectBestPart(
			candidates,
			toVec3(root.Position),
			{ x = attackDir.X, y = attackDir.Y, z = attackDir.Z },
			toVec3(boxCFrame.Position),
			Present.preferRearTail(root, bossRoot)
		)
		if winner ~= nil then
			local meta = candidateMeta[winner.partId]
			return {
				partId = winner.partId,
				hit = true,
				hitPos = if meta ~= nil then meta.pos else bossRoot.Position,
				hitZone = if meta ~= nil then meta.hitZone else "Normal",
				isBroken = if meta ~= nil then meta.isBroken else false,
			}
		end
	end
	if touchedBody then
		return {
			partId = nil,
			hit = true,
			hitPos = touchedBodyPos or bossRoot.Position,
			hitZone = "Normal",
			isBroken = false,
		}
	end
	-- Body fallback: root / torso inside reach (the server clamps to the boss body radius as well).
	local reach = CombatTableLoader.reachFor(weaponType)
		+ C.BOSS_BODY_RADIUS * (bossRoot:GetAttribute("BossScale") or 1)
	if flatDistance(root.Position, bossRoot.Position) <= reach then
		return {
			partId = nil,
			hit = true,
			hitPos = bossRoot.Position,
			hitZone = "Normal",
			isBroken = false,
		}
	end
	return { partId = nil, hit = false, hitPos = nil, hitZone = "Normal", isBroken = false }
end

local function findWeaponBladeAttachments(character: Model?): (Attachment?, Attachment?)
	if character == nil then
		return nil, nil
	end
	local startAtt = character:FindFirstChild("TrailStart", true)
	local endAtt = character:FindFirstChild("TrailEnd", true)
	if startAtt ~= nil and endAtt ~= nil and startAtt:IsA("Attachment") and endAtt:IsA("Attachment") then
		return startAtt, endAtt
	end
	return nil, nil
end

local function sampleBladeWorldPoints(startAtt: Attachment, endAtt: Attachment): ({ Vector3 }, number)
	local hilt = startAtt.WorldPosition
	local tip = endAtt.WorldPosition
	local raw = BossHitboxRules.sampleBladePoints(toVec3(hilt), toVec3(tip), 3)
	local points: { Vector3 } = {}
	for index, pt in raw do
		points[index] = Vector3.new(pt.x, pt.y, pt.z)
	end
	return points, (tip - hilt).Magnitude
end

-- Sweeps the live blade segment (TrailStart -> TrailEnd) against the boss with lightweight spherecasts so impacts
-- register on the exact frame and 3D point where the blade meets the monster.
local function sweepBladeAgainstBoss(
	boss: Model,
	root: BasePart,
	facing: Vector3,
	move: CombatActionFSM.MoveConfig?,
	prevSamples: { Vector3 }?,
	currSamples: { Vector3 },
	bladeLength: number,
	bossRoot: BasePart
): BossStrikeResult
	local radius = BossHitboxRules.computeBladeSweepRadius(bladeLength, if move ~= nil then move.hitCount else 1)
	bossSweepParams.FilterDescendantsInstances = { boss }
	bossOverlapParams.FilterDescendantsInstances = { boss }
	local candidates: { BossHitboxRules.PartHitCandidate } = {}
	local candidateMeta: { [string]: { pos: Vector3, hitZone: "Weak" | "Normal" | "Armored", isBroken: boolean } } = {}
	local touchedBody = false
	local touchedBodyPos: Vector3? = nil
	local strikeAnchor = currSamples[#currSamples] or root.Position

	local function recordPart(part: BasePart, contact: Vector3)
		local partId = part:GetAttribute("BreakPartId")
		if partId == "Tail" and not Present.tailAllowed(boss, bossRoot, root, part, facing) then
			return
		end
		if type(partId) == "string" and partId ~= "" then
			local ratio = part:GetAttribute("BreakThresholdRatio")
			local hitZone = readHitZone(part)
			local isBroken = part:GetAttribute("PartBroken") == true
			table.insert(candidates, {
				partId = partId,
				partPos = toVec3(contact),
				hitZone = hitZone,
				isBreakable = type(ratio) == "number" and ratio > 0,
				isBroken = isBroken,
			})
			if candidateMeta[partId] == nil then
				candidateMeta[partId] = { pos = contact, hitZone = hitZone, isBroken = isBroken }
			end
		else
			touchedBody = true
			if touchedBodyPos == nil then
				touchedBodyPos = contact
			end
		end
	end

	for index, curr in currSamples do
		local prev = if prevSamples ~= nil then prevSamples[index] else nil
		local moved = if prev ~= nil then curr - prev else Vector3.zero
		if prev ~= nil and moved.Magnitude >= 0.05 then
			local hitResult = Workspace:Spherecast(prev, radius, moved, bossSweepParams)
			if hitResult ~= nil and hitResult.Instance:IsA("BasePart") then
				recordPart(hitResult.Instance, hitResult.Position)
				strikeAnchor = hitResult.Position
			end
		end
		-- Immediate overlap check catches blades that start inside a hitbox on frame 0 or move slowly.
		local nearParts = Workspace:GetPartBoundsInRadius(curr, radius * 0.85, bossOverlapParams)
		for _, part in nearParts do
			recordPart(part, curr)
		end
	end

	local preferRearTail = (touchedBody or #candidates > 0) and Present.preferRearTail(root, bossRoot)
	if
		(preferRearTail or (touchedBody and boss:GetAttribute("BossPhase") == "KnockedDown"))
		and candidateMeta.Tail == nil
	then
		-- The sweep commits on first contact, which is often the body. Offer any unbroken Tail in reach.
		local boxCFrame, boxSize = computeStrikeBox(root, facing, move)
		for _, part in Workspace:GetPartBoundsInBox(boxCFrame, boxSize, bossOverlapParams) do
			if part:GetAttribute("BreakPartId") == "Tail" and part:GetAttribute("PartBroken") ~= true then
				recordPart(part, part.Position)
			end
		end
	end

	if #candidates > 0 then
		local winner = BossHitboxRules.selectBestPart(
			candidates,
			toVec3(root.Position),
			toVec3(facing),
			toVec3(strikeAnchor),
			preferRearTail
		)
		if winner ~= nil then
			local meta = candidateMeta[winner.partId]
			return {
				partId = winner.partId,
				hit = true,
				hitPos = if meta ~= nil then meta.pos else strikeAnchor,
				hitZone = if meta ~= nil then meta.hitZone else "Normal",
				isBroken = if meta ~= nil then meta.isBroken else false,
			}
		end
	end
	if touchedBody then
		return {
			partId = nil,
			hit = true,
			hitPos = touchedBodyPos or strikeAnchor,
			hitZone = "Normal",
			isBroken = false,
		}
	end
	return { partId = nil, hit = false, hitPos = nil, hitZone = "Normal", isBroken = false }
end

local function desiredDirection(root: BasePart?): SoftAimRules.Vec2
	local humanoid, bodyRoot = currentBody()
	if humanoid ~= nil and humanoid.MoveDirection.Magnitude > 0.05 then
		local move = humanoid.MoveDirection
		return { x = move.X, z = move.Z }
	end
	local facingRoot = root or bodyRoot
	if facingRoot ~= nil then
		local look = facingRoot.CFrame.LookVector
		return { x = look.X, z = look.Z }
	end
	return { x = fsmState.facing.x, z = fsmState.facing.z }
end

type LobbyPvpCandidate = {
	player: Player,
	root: BasePart,
}

local function collectLobbyPvpTargets(rootPos: Vector3?): { LobbyPvpCandidate }
	local found: { LobbyPvpCandidate } = {}
	if rootPos == nil or player:GetAttribute("LobbyPvpEnabled") ~= true then
		return found
	end
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute("LobbyPvpEnabled") == true then
			local character = other.Character
			local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
			local otherRoot = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
			if
				humanoid ~= nil
				and humanoid.Health > 0
				and otherRoot ~= nil
				and otherRoot:IsA("BasePart")
				and math.abs(otherRoot.Position.Y - rootPos.Y) <= 80
			then
				table.insert(found, {
					player = other,
					root = otherRoot,
				})
			end
		end
	end
	return found
end

local function aimContext(root: BasePart?): ({ SoftAimRules.AimTarget }, CombatActionFSM.AimConfig)
	local targets: { SoftAimRules.AimTarget } = {}
	local origin = { x = 0, z = 0 }
	if root ~= nil then
		origin = { x = root.Position.X, z = root.Position.Z }
	end
	local dummy = findOwnDummy()
	if dummy ~= nil and (root == nil or math.abs(dummy.Position.Y - root.Position.Y) <= 80) then
		table.insert(targets, {
			id = "TrainingDummy",
			pos = { x = dummy.Position.X, z = dummy.Position.Z },
			alive = true,
		})
	end
	local boss, bossRoot = findLiveBoss(if root ~= nil then root.Position else nil)
	if boss ~= nil and bossRoot ~= nil then
		table.insert(targets, {
			id = "Boss_AshWyvern",
			pos = { x = bossRoot.Position.X, z = bossRoot.Position.Z },
			alive = true,
		})
		for _, descendant in boss:GetDescendants() do
			if descendant:IsA("BasePart") then
				local partId = descendant:GetAttribute("BreakPartId")
				if type(partId) == "string" then
					table.insert(targets, {
						id = partId,
						pos = { x = descendant.Position.X, z = descendant.Position.Z },
						alive = true,
					})
				end
			end
		end
	end
	for _, mob in collectLiveFieldMobs(if root ~= nil then root.Position else nil) do
		local mobRoot = mob.PrimaryPart or mob:FindFirstChild("HumanoidRootPart")
		if mobRoot ~= nil and mobRoot:IsA("BasePart") then
			local mobId = mob:GetAttribute("MobId")
			local label = if type(mobId) == "number" then "FieldMob" .. tostring(mobId) else mob.Name
			table.insert(targets, {
				id = label,
				pos = { x = mobRoot.Position.X, z = mobRoot.Position.Z },
				alive = true,
			})
		end
	end
	for _, entry in collectLobbyPvpTargets(if root ~= nil then root.Position else nil) do
		table.insert(targets, {
			id = "PvpPlayer_" .. tostring(entry.player.UserId),
			pos = { x = entry.root.Position.X, z = entry.root.Position.Z },
			alive = true,
		})
	end
	return targets, {
		origin = origin,
		maxAngleDeg = softAimAngle,
		maxDist = softAimDist,
	}
end

local function withinReach(rootPos: Vector3, targetPos: Vector3): boolean
	local dx = rootPos.X - targetPos.X
	local dz = rootPos.Z - targetPos.Z
	local reach = CombatTableLoader.reachFor(weaponType)
	return dx * dx + dz * dz <= reach * reach + 1e-4
end

local fxFolder = Instance.new("Folder")
fxFolder.Name = "LocalCombatFx"
fxFolder.Parent = Workspace

local popups: { Popup } = {}

function Present.makePopup(): Popup
	local part = Instance.new("Part")
	part.Name = "DamagePopup"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)

	local gui = Instance.new("BillboardGui")
	gui.Name = "DamageBillboard"
	gui.Size = UDim2.fromScale(4, 1.2)
	gui.StudsOffset = Vector3.new(0, 0.4, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 90
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "Amount"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = ""
	label.TextScaled = true
	label.TextColor3 = C.TEXT_COLOR
	label.TextStrokeTransparency = 1
	label.AutoLocalize = false
	local stroke = UITheme.applyStroke(label, C.DARK_COLOR, UIThemeTokens.STROKES.text, 0)
	label.Parent = gui

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 36
	constraint.MinTextSize = 20
	constraint.Parent = label

	return {
		part = part,
		gui = gui,
		label = label,
		stroke = stroke,
		constraint = constraint,
		born = 0,
		base = Vector3.zero,
		active = false,
		life = C.POPUP_LIFE,
		width = 4,
		height = 1.2,
		textSize = 36,
		peak = 1,
	}
end

for _ = 1, 12 do
	table.insert(popups, Present.makePopup())
end

function Present.acquirePopup(): Popup
	local oldest = popups[1]
	for _, popup in popups do
		if not popup.active then
			return popup
		end
		if popup.born < oldest.born then
			oldest = popup
		end
	end
	return oldest
end

function Present.sizePopup(popup: Popup, scale: number)
	popup.gui.Size = UDim2.fromScale(popup.width * scale, popup.height * scale)
	popup.constraint.MaxTextSize = math.clamp(math.floor(popup.textSize * scale + 0.5), 20, 100)
end

function Present.openPopup(
	position: Vector3,
	text: string,
	color: Color3,
	style: CombatFeelRules.DamagePopupStyle?
): Popup
	local popup = Present.acquirePopup()
	popup.active = true
	popup.born = os.clock()
	popup.base = position
	popup.part.Position = position
	popup.label.Text = text
	popup.label.TextColor3 = color
	popup.label.TextTransparency = 0
	popup.stroke.Transparency = 0
	if style ~= nil then
		popup.life = style.lifetimeSec
		popup.width = C.POPUP_WIDTH * style.scaleMult
		popup.height = C.POPUP_HEIGHT * style.scaleMult
		popup.textSize = C.POPUP_TEXT_SIZE * style.scaleMult
		popup.peak = style.bounceScalePeak
		popup.stroke.Thickness = UIThemeTokens.STROKES.text * style.scaleMult
	else
		popup.life = C.POPUP_LIFE
		popup.width = 4
		popup.height = 1.2
		popup.textSize = 36
		popup.peak = 1
		popup.stroke.Thickness = UIThemeTokens.STROKES.text
	end
	Present.sizePopup(popup, popup.peak)
	popup.part.Parent = fxFolder
	return popup
end

function Present.showDamage(position: Vector3, amount: number, style: CombatFeelRules.DamagePopupStyle)
	local rgb = style.colorRgb
	Present.openPopup(position, tostring(math.floor(amount + 0.5)), Color3.fromRGB(rgb.r, rgb.g, rgb.b), style)
end

function Present.showTextPopup(position: Vector3, text: string, color: Color3)
	Present.openPopup(position, text, color, nil)
end

Present.fullChargeFx = {
	active = false,
	startedAt = 0,
	spec = nil :: CombatFeelRules.FullChargeBurstSpec?,
	scaledCharacter = nil :: Model?,
	baseScale = 1,
	appliedScale = 1,
	hostParent = nil :: GuiObject?,
	overlayRoot = nil :: Frame?,
	vignetteEdges = {} :: { Frame },
	speedLines = {} :: { { frame: Frame, dirX: number, dirY: number, baseRadius: number } },
	blur = nil :: BlurEffect?,
	colorCorrection = nil :: ColorCorrectionEffect?,
}

function Present.restoreFullChargeCharacterScale()
	local fx = Present.fullChargeFx
	local char = fx.scaledCharacter
	if char ~= nil and char.Parent ~= nil and math.abs(fx.appliedScale - fx.baseScale) > 1e-4 then
		pcall(function()
			char:ScaleTo(fx.baseScale)
		end)
	end
	fx.scaledCharacter = nil
	fx.baseScale = 1
	fx.appliedScale = 1
end

function Present.clearFullChargePostEffects()
	local fx = Present.fullChargeFx
	if fx.blur ~= nil then
		if fx.blur.Parent ~= nil then
			fx.blur:Destroy()
		end
		fx.blur = nil
	end
	if fx.colorCorrection ~= nil then
		if fx.colorCorrection.Parent ~= nil then
			fx.colorCorrection:Destroy()
		end
		fx.colorCorrection = nil
	end
end

function Present.resetFullChargeFx()
	local fx = Present.fullChargeFx
	fx.active = false
	fx.spec = nil
	Present.restoreFullChargeCharacterScale()
	Present.clearFullChargePostEffects()
	if fx.overlayRoot ~= nil then
		fx.overlayRoot.Visible = false
	end
end

function Present.ensureFullChargeOverlay(): Frame?
	local fx = Present.fullChargeFx
	if fx.overlayRoot ~= nil and fx.overlayRoot.Parent ~= nil then
		return fx.overlayRoot
	end
	local hostParent = fx.hostParent
	if hostParent == nil or hostParent.Parent == nil then
		return nil
	end
	table.clear(fx.vignetteEdges)
	table.clear(fx.speedLines)
	local overlay = Instance.new("Frame")
	overlay.Name = "FullChargeFocusOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundTransparency = 1
	overlay.BorderSizePixel = 0
	overlay.Active = false
	overlay.Visible = false
	overlay.ZIndex = 3
	overlay.Parent = hostParent

	local edgeDefs = {
		{ name = "Top", pos = UDim2.fromScale(0, 0), size = UDim2.fromScale(1, 0.24), rot = 90 },
		{ name = "Bottom", pos = UDim2.fromScale(0, 0.76), size = UDim2.fromScale(1, 0.24), rot = 270 },
		{ name = "Left", pos = UDim2.fromScale(0, 0), size = UDim2.fromScale(0.18, 1), rot = 0 },
		{ name = "Right", pos = UDim2.fromScale(0.82, 0), size = UDim2.fromScale(0.18, 1), rot = 180 },
	}
	for _, def in ipairs(edgeDefs) do
		local edge = Instance.new("Frame")
		edge.Name = "FocusVignette_" .. def.name
		edge.Position = def.pos
		edge.Size = def.size
		edge.BackgroundColor3 = Color3.fromRGB(255, 196, 68)
		edge.BackgroundTransparency = 1
		edge.BorderSizePixel = 0
		edge.Active = false
		edge.ZIndex = 3
		local grad = Instance.new("UIGradient")
		grad.Rotation = def.rot
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.45, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		})
		grad.Parent = edge
		edge.Parent = overlay
		table.insert(fx.vignetteEdges, edge)
	end

	local lineCount = 16
	for i = 1, lineCount do
		local angle = ((i - 1) / lineCount) * math.pi * 2 + (if i % 2 == 0 then 0.06 else -0.04)
		local dirX = math.cos(angle)
		local dirY = math.sin(angle)
		local baseRadius = if i % 2 == 0 then 0.42 else 0.46
		local line = Instance.new("Frame")
		line.Name = "SpeedLine_" .. tostring(i)
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Size = UDim2.fromScale(if i % 2 == 0 then 0.22 else 0.17, if i % 2 == 0 then 0.008 else 0.005)
		line.Position = UDim2.fromScale(0.5 + dirX * baseRadius, 0.5 + dirY * baseRadius)
		line.Rotation = math.deg(angle)
		line.BackgroundColor3 = if i % 2 == 0 then Color3.fromRGB(255, 245, 200) else Color3.fromRGB(255, 130, 64)
		line.BackgroundTransparency = 1
		line.BorderSizePixel = 0
		line.Active = false
		line.ZIndex = 4
		local grad = Instance.new("UIGradient")
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.1),
			NumberSequenceKeypoint.new(1, 0),
		})
		grad.Parent = line
		line.Parent = overlay
		table.insert(fx.speedLines, {
			frame = line,
			dirX = dirX,
			dirY = dirY,
			baseRadius = baseRadius,
		})
	end

	fx.overlayRoot = overlay
	return overlay
end

function Present.triggerFullChargeBurst()
	local settings = ClientSettingsStore.get()
	local spec = CombatFeelRules.getFullChargeBurstSpec(settings.reducedVfx)
	local fx = Present.fullChargeFx

	local character = player.Character
	if character ~= nil and character.Parent ~= nil then
		if fx.scaledCharacter ~= character then
			Present.restoreFullChargeCharacterScale()
			local ok, currentScale = pcall(function()
				return character:GetScale()
			end)
			if ok and type(currentScale) == "number" and currentScale == currentScale and currentScale > 0.1 then
				fx.scaledCharacter = character
				fx.baseScale = currentScale
				fx.appliedScale = currentScale
			end
		end
	end

	-- [Disabled for now] Full-charge converging speedlines & edge vignette overlay:
	-- local overlay = Present.ensureFullChargeOverlay()
	-- if overlay ~= nil then
	-- 	overlay.Visible = true
	-- end
	-- [Disabled for now] Full-charge post-process impact effects (Blur / ColorCorrection):
	-- if spec.blurPeakSize > 0 then
	-- 	if fx.blur == nil or fx.blur.Parent == nil then
	-- 		local blur = Instance.new("BlurEffect")
	-- 		blur.Name = "WildHunterFullChargeBlur"
	-- 		blur.Size = 0
	-- 		blur.Parent = C.Lighting
	-- 		fx.blur = blur
	-- 	end
	-- end
	-- if spec.contrastPeak > 0 or spec.saturationPeak > 0 then
	-- 	if fx.colorCorrection == nil or fx.colorCorrection.Parent == nil then
	-- 		local cc = Instance.new("ColorCorrectionEffect")
	-- 		cc.Name = "WildHunterFullChargeColor"
	-- 		cc.Contrast = 0
	-- 		cc.Saturation = 0
	-- 		cc.TintColor = Color3.fromRGB(255, 255, 255)
	-- 		cc.Parent = C.Lighting
	-- 		fx.colorCorrection = cc
	-- 	end
	-- end

	fx.active = true
	fx.startedAt = os.clock()
	fx.spec = spec

	-- [Disabled for now] Full-charge impact camera shake:
	-- CameraShakeDriver.triggerPreset(spec.shakePreset)
	CameraShakeDriver.triggerFovImpulse(spec.fovDeltaDeg, spec.fovDurationSec)
end

function Present.stepFullChargeFx(now: number)
	local fx = Present.fullChargeFx
	if not fx.active or fx.spec == nil then
		return
	end
	local spec = fx.spec
	local elapsed = math.max(0, now - fx.startedAt)
	local scaleTotal = spec.scaleExpandSec + spec.scaleRecoverSec
	local maxDuration = scaleTotal

	local char = fx.scaledCharacter
	if char ~= nil then
		if char.Parent == nil or char ~= player.Character then
			Present.restoreFullChargeCharacterScale()
		else
			local factor = CombatFeelRules.computeFullChargeScaleFactor(elapsed, spec)
			local targetScale = fx.baseScale * factor
			if math.abs(targetScale - fx.appliedScale) > 1e-4 then
				local ok = pcall(function()
					char:ScaleTo(targetScale)
				end)
				if ok then
					fx.appliedScale = targetScale
				end
			end
		end
	end

	-- [Disabled for now] Full-charge converging speedlines & edge vignette animation:
	-- local focusProgress = math.clamp(elapsed / math.max(0.05, spec.focusDurationSec), 0, 1)
	-- local focusEnvelope = if focusProgress < 0.2 then focusProgress / 0.2 else ((1 - focusProgress) / 0.8) ^ 1.7
	-- local vignetteAlpha = math.clamp(spec.focusVignetteAlpha * focusEnvelope, 0, 1)
	-- local vignetteTransparency = 1 - vignetteAlpha
	-- for _, edge in ipairs(fx.vignetteEdges) do
	-- 	edge.BackgroundTransparency = vignetteTransparency
	-- end
	-- local pullIn = 0.08 * math.sin(math.min(focusProgress * math.pi, math.pi))
	-- local lineTransparency = 1 - math.clamp(vignetteAlpha * 1.25, 0, 0.92)
	-- for _, entry in ipairs(fx.speedLines) do
	-- 	local radius = entry.baseRadius - pullIn
	-- 	entry.frame.Position = UDim2.fromScale(0.5 + entry.dirX * radius, 0.5 + entry.dirY * radius)
	-- 	entry.frame.BackgroundTransparency = lineTransparency
	-- end

	-- [Disabled for now] Full-charge post-process impact envelope:
	-- if fx.blur ~= nil and fx.blur.Parent ~= nil then
	-- 	local blurEnvelope = if focusProgress < 0.55 then focusEnvelope else 0
	-- 	fx.blur.Size = spec.blurPeakSize * blurEnvelope
	-- end
	-- if fx.colorCorrection ~= nil and fx.colorCorrection.Parent ~= nil then
	-- 	fx.colorCorrection.Contrast = spec.contrastPeak * focusEnvelope
	-- 	fx.colorCorrection.Saturation = spec.saturationPeak * focusEnvelope
	-- end

	if elapsed >= maxDuration then
		Present.resetFullChargeFx()
	end
end

Present.justDodgeFx = {
	label = nil :: TextLabel?,
	stroke = nil :: UIStroke?,
	scale = nil :: UIScale?,
	spec = nil :: CombatFeelRules.JustDodgeFeedbackSpec?,
	born = 0,
}

function Present.hideJustDodgeCallout()
	local fx = Present.justDodgeFx
	fx.spec = nil
	if fx.label ~= nil then
		fx.label.Visible = false
	end
end

function Present.showJustDodgeCallout(spec: CombatFeelRules.JustDodgeFeedbackSpec)
	local fx = Present.justDodgeFx
	local host = Present.fullChargeFx.hostParent
	if host == nil or host.Parent == nil then
		return
	end
	local layout = CombatFeelRules.BANNER_LAYOUT
	local label = fx.label
	if label == nil or label.Parent == nil then
		local created = Instance.new("TextLabel")
		created.Name = "JustDodgeCallout"
		created.AnchorPoint = Vector2.new(0.5, 0.5)
		created.Size = UDim2.fromOffset(layout.dodgeWidth, layout.dodgeHeight)
		created.BackgroundTransparency = 1
		created.Font = Enum.Font.GothamBlack
		created.AutoLocalize = false
		created.Active = false
		created.ZIndex = 20
		local scale = Instance.new("UIScale")
		scale.Parent = created
		fx.stroke = UITheme.applyStroke(created, C.DARK_COLOR, 4, 0)
		fx.scale = scale
		fx.label = created
		created.Parent = host
		label = created
	end
	local shown = label :: TextLabel
	ResponsiveCanvas.fitText(shown, spec.textSize, 24)
	shown.Text = Localization.getText(LocalizationKeys.Combat_JustDodge_Callout)
	shown.TextColor3 = Color3.fromRGB(spec.colorRgb.r, spec.colorRgb.g, spec.colorRgb.b)
	shown.Rotation = spec.tiltDeg
	shown.Visible = true
	fx.spec = spec
	fx.born = os.clock()
	Present.stepJustDodgeCallout(fx.born)
end

function Present.stepJustDodgeCallout(now: number)
	local fx = Present.justDodgeFx
	local spec, label = fx.spec, fx.label
	if spec == nil or label == nil then
		return
	end
	local elapsed = now - fx.born
	local alpha = elapsed / spec.lifetimeSec
	if alpha >= 1 or player:GetAttribute("FullSafeModalOpen") == true then
		Present.hideJustDodgeCallout()
		return
	end
	local fade = math.clamp((alpha - 0.7) / 0.3, 0, 1)
	label.Position = UDim2.new(0.5, 0, CombatFeelRules.BANNER_LAYOUT.dodgeCenterY, -math.floor(alpha * 24))
	label.TextTransparency = fade
	if fx.stroke ~= nil then
		fx.stroke.Transparency = fade
	end
	if fx.scale ~= nil then
		fx.scale.Scale = CombatFeelRules.computePopupBounceScale(elapsed, spec.bounceScalePeak, spec.settleSec)
	end
end

function Present.updateFx(now: number)
	Present.stepFullChargeFx(now)
	Present.stepJustDodgeCallout(now)
	for _, popup in popups do
		if popup.active then
			local alpha = (now - popup.born) / popup.life
			if alpha >= 1 then
				popup.active = false
				popup.part.Parent = nil
			else
				popup.part.Position = popup.base + Vector3.new(0, alpha * 2.2, 0)
				local fade = math.clamp((alpha - 0.55) / 0.45, 0, 1)
				popup.label.TextTransparency = fade
				popup.stroke.Transparency = fade
				if popup.peak > 1 then
					local scale = CombatFeelRules.computePopupBounceScale(now - popup.born, popup.peak)
					Present.sizePopup(popup, scale)
					if scale == 1 then
						popup.peak = 1
					end
				end
			end
		end
	end
end

local function readFinite(value: unknown): number?
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return nil
end

function Present.setTrailActive(active: boolean)
	if weaponTrailOn == active then
		return
	end
	weaponTrailOn = active
	VfxManager.setWeaponTrail(player.Character, weaponType, active)
end

local function stopTrack()
	Present.setTrailActive(false)
	activeAttackClip = false
	activeBaseTrackSpeed = 1
	lastAppliedTrackSpeed = 1
	activeBladeSweep = nil
	hitstopActive = false
	hitstopUntil = 0
	for _, connection in markerConns do
		connection:Disconnect()
	end
	table.clear(markerConns)
	player:SetAttribute("CombatMoveActive", false)
	if activeTrack ~= nil then
		activeTrack:Stop(0.05)
		activeTrack = nil
	end
end

local function currentAnimator(): Animator?
	local humanoid = currentBody()
	if humanoid == nil then
		return nil
	end
	local found = humanoid:FindFirstChildOfClass("Animator")
	if found ~= nil then
		return found
	end
	local created = Instance.new("Animator")
	created.Parent = humanoid
	return created
end

local function animationFromLocalKfs(folderName: string, clipName: string): Animation?
	local localFolder = ReplicatedStorage:FindFirstChild(folderName)
	if localFolder == nil then
		return nil
	end
	local kfs = localFolder:FindFirstChild(clipName, true)
	if kfs == nil or not kfs:IsA("KeyframeSequence") then
		return nil
	end
	local ok, hashId = pcall(function()
		return KeyframeSequenceProvider:RegisterKeyframeSequence(kfs)
	end)
	if not ok or type(hashId) ~= "string" or hashId == "" then
		return nil
	end
	local anim = Instance.new("Animation")
	anim.Name = clipName
	anim.AnimationId = hashId
	anim.Parent = script
	animationCache["__localKFS:" .. clipName] = anim
	return anim
end

local function resolveAnimation(clipName: string): Animation?
	if clipName == "" then
		return nil
	end
	if RunService:IsStudio() then
		local cachedLocal = animationCache["__localKFS:" .. clipName]
		if cachedLocal ~= nil then
			return cachedLocal
		end
		local greatsword = animationFromLocalKfs("LocalGreatswordKFS", clipName)
		if greatsword ~= nil then
			return greatsword
		end
		local monster = animationFromLocalKfs("LocalMonsterKFS", clipName)
		if monster ~= nil then
			return monster
		end
	end
	local folder = ReplicatedStorage:FindFirstChild("Animations")
	if folder ~= nil then
		local found = folder:FindFirstChild(clipName, true)
		if
			found ~= nil
			and found:IsA("Animation")
			and found.AnimationId ~= ""
			and found.AnimationId ~= "rbxassetid://0"
		then
			return found
		end
	end
	local assetId: string? = nil
	if string.sub(clipName, 1, 13) == "rbxassetid://" then
		local numeric = tonumber(string.sub(clipName, 14))
		if numeric ~= nil and numeric > 0 then
			assetId = clipName
		end
	else
		local numeric = tonumber(clipName)
		if numeric ~= nil and numeric > 0 then
			assetId = "rbxassetid://" .. tostring(math.floor(numeric))
		end
	end
	if assetId == nil then
		return nil
	end
	local cached = animationCache[clipName]
	if cached ~= nil then
		return cached
	end
	local animation = Instance.new("Animation")
	animation.Name = clipName
	animation.AnimationId = assetId
	animation.Parent = script
	animationCache[clipName] = animation
	return animation
end

local processEvents: (events: { string }, slotAtStart: CombatActionFSM.MoveSlot?) -> ()
local fireAction: (action: string, payload: { [string]: any }) -> ()
local submit: (inputType: CombatActionFSM.InputType) -> ()
local onHitWindow: (slot: CombatActionFSM.MoveSlot, serial: number, hitIndex: number) -> ()
local applyHitstop: (hitstop: CombatFeelRules.HitstopSpec) -> ()
local playClip: (
	clipName: string,
	slot: CombatActionFSM.MoveSlot?,
	targetDurationSec: number?,
	speedMult: number?
) -> boolean

local function attackSpeedMult(): number
	local value = config.modifiers.attackSpeedMult
	if value ~= value or value <= 0 or value == math.huge then
		value = 1
	end
	if player:GetAttribute("BossChillDebuff") == true then
		value *= 0.30
	end
	return value
end

local function desiredAttackTrackSpeed(): number
	if not activeAttackClip or fsmState.phase ~= "Attacking" or fsmState.activeMove == nil then
		return activeBaseTrackSpeed
	end
	local move = config.moves[fsmState.activeMove]
	if move == nil then
		return activeBaseTrackSpeed
	end
	local speed = attackSpeedMult()
	local curveMult = AnimationContractRules.computeAttackSpeedCurveMult(
		weaponType,
		fsmState.phaseElapsed * speed,
		move.hitStartSec,
		move.hitEndSec,
		move.recoveryEndSec
	)
	return math.clamp(activeBaseTrackSpeed * curveMult, 0.25, 4.0)
end

local function triggerPredictedImpact(
	_slot: CombatActionFSM.MoveSlot,
	move: CombatActionFSM.MoveConfig?,
	contactPos: Vector3,
	hitZone: "Weak" | "Normal" | "Armored",
	isBroken: boolean,
	isFieldMob: boolean?,
	targetKind: string?
)
	local settings = ClientSettingsStore.get()
	local effectiveWeak = hitZone == "Weak" or (hitZone == "Armored" and isBroken)
	local moveHitstop = if move ~= nil then move.hitstopSec else nil
	local hitstop = CombatFeelRules.getHitstopForHitZone(moveHitstop, hitZone, isBroken, false, settings.reducedVfx)
	if isFieldMob == true then
		local capped = CombatFeelRules.resolveFieldMobHitstop(
			if type(moveHitstop) == "number" then moveHitstop else 0,
			loaded.fieldMobHitstopSec,
			settings.reducedVfx
		)
		hitstop = CombatFeelRules.getHitstopForSeconds(capped, false)
	end
	applyHitstop(hitstop)
	local preset = if move ~= nil and type(move.cameraShakePreset) == "string"
		then move.cameraShakePreset
		elseif effectiveWeak then "Medium"
		else "Light"
	if hitZone == "Armored" and not isBroken then
		CameraShakeDriver.triggerPreset("Light")
		CameraShakeDriver.triggerFovPunch("Light")
	else
		CameraShakeDriver.triggerPreset(preset)
		CameraShakeDriver.triggerFovPunch(preset)
	end
	local field = targetKind == "FieldMob"
	local now = os.clock()
	if
		not field
		or CombatFeelRules.fieldImpactDecision(now, nil, audioState.lastFieldSparkAt, false, settings.reducedVfx).spark
	then
		local spawned =
			VfxManager.playAt(VfxContractRules.resolveHitVfx(false, effectiveWeak, false), CFrame.new(contactPos))
		if field and spawned then
			audioState.lastFieldSparkAt = now
		end
	end
	predictedHitPending += 1
	predictedHitExpireAt = os.clock() + C.PREDICTED_HIT_WINDOW_SEC
end

-- 0ms local hit confirm. Never waits on CombatHitBroadcast.
local function markLocalHitConnected(serial: number?)
	if serial ~= nil and serial ~= attackSerial then
		return
	end
	if fsmState.phase == "Attacking" and not fsmState.hitConnectedInPhase then
		fsmState = CombatActionFSM.markHitConnected(fsmState)
	end
end

local function commitBossStrike(
	slot: CombatActionFSM.MoveSlot,
	serial: number,
	hitIndex: number,
	chargeDamageMult: number,
	move: CombatActionFSM.MoveConfig?,
	strike: BossStrikeResult
)
	local action = combatAction
	if action == nil then
		return
	end
	markLocalHitConnected(serial)
	local payload: { [string]: any } = {
		moveSlot = slot,
		dirX = fsmState.facing.x,
		dirZ = fsmState.facing.z,
		chargeDamageMult = chargeDamageMult,
		attackSerial = serial,
		hitIndex = hitIndex,
	}
	if strike.partId ~= nil then
		payload.partId = strike.partId
	end
	if strike.hitPos ~= nil then
		payload.hitX = strike.hitPos.X
		payload.hitY = strike.hitPos.Y
		payload.hitZ = strike.hitPos.Z
		triggerPredictedImpact(slot, move, strike.hitPos, strike.hitZone, strike.isBroken)
		local _, root = currentBody()
		local boss = findLiveBoss(if root ~= nil then root.Position else strike.hitPos)
		if boss ~= nil then
			local settings = ClientSettingsStore.get()
			local effectiveWeak = strike.hitZone == "Weak" or (strike.hitZone == "Armored" and strike.isBroken)
			VfxManager.flashModel(
				boss,
				VfxContractRules.resolveHitFlashSpec(false, effectiveWeak, false, settings.reducedVfx)
			)
		end
	end
	action:FireServer("HitBoss", payload)
end

local function resolveNonBossTargets(
	slot: CombatActionFSM.MoveSlot,
	serial: number,
	hitIndex: number,
	chargeDamageMult: number,
	root: BasePart,
	facing: SoftAimRules.Vec2,
	move: CombatActionFSM.MoveConfig?
)
	local action = combatAction
	if action == nil then
		return
	end
	local cleave = CombatTableLoader.cleaveSpecFor(weaponType, slot, loaded.fieldCleaveMaxTargetsWide)
	local cleaveRange = cleave.range
	if slot == "Skill2" then
		local mult = config.modifiers.skill2RangeMult
		if isFiniteNumber(mult) and (mult :: number) > 0 then
			cleaveRange *= mult :: number
		end
	end
	local cleaveReach = cleaveRange + 4
	local settings = ClientSettingsStore.get()
	local struckMob = false
	for _, mob in collectLiveFieldMobs(root.Position) do
		local mobRoot = mob.PrimaryPart or mob:FindFirstChild("HumanoidRootPart")
		if mobRoot ~= nil and mobRoot:IsA("BasePart") then
			local dx = root.Position.X - mobRoot.Position.X
			local dz = root.Position.Z - mobRoot.Position.Z
			if dx * dx + dz * dz <= cleaveReach * cleaveReach then
				VfxManager.flashModel(
					mob,
					VfxContractRules.resolveHitFlashSpec(false, false, false, settings.reducedVfx)
				)
				if not struckMob then
					struckMob = true
					markLocalHitConnected(serial)
					triggerPredictedImpact(slot, move, mobRoot.Position, "Normal", false, true, "FieldMob")
					action:FireServer("HitMobs", {
						moveSlot = slot,
						dirX = facing.x,
						dirZ = facing.z,
						chargeDamageMult = chargeDamageMult,
						attackSerial = serial,
						hitIndex = hitIndex,
					})
				end
			end
		end
	end
	if struckMob then
		return
	end
	local gimmickReach = math.max(cleaveReach, 14)
	local struckGimmick = false
	for _, tagged in C.CollectionService:GetTagged("BossGimmickTarget") do
		if tagged:IsA("Model") and tagged.Parent ~= nil and tagged.PrimaryPart ~= nil then
			local pos = tagged.PrimaryPart.Position
			if
				math.abs(pos.Y - root.Position.Y) <= 40
				and C.BossGimmickRules.isTargetInAttackArc(
					root.Position.X,
					root.Position.Z,
					facing.x,
					facing.z,
					pos.X,
					pos.Z,
					gimmickReach
				)
			then
				VfxManager.flashModel(
					tagged,
					VfxContractRules.resolveHitFlashSpec(false, false, false, settings.reducedVfx)
				)
				if not struckGimmick then
					struckGimmick = true
					markLocalHitConnected(serial)
					triggerPredictedImpact(slot, move, pos, "Normal", false, true)
					action:FireServer("HitMobs", {
						moveSlot = slot,
						dirX = facing.x,
						dirZ = facing.z,
						chargeDamageMult = chargeDamageMult,
						attackSerial = serial,
						hitIndex = hitIndex,
					})
				end
			end
		end
	end
	if struckGimmick then
		return
	end
	local pvpReach = CombatTableLoader.reachFor(weaponType) + 4
	local nearest: LobbyPvpCandidate? = nil
	local nearestDist = math.huge
	-- Lobby PvP resolves a single full hit per attack; later ticks only feed the boss, mobs, and dummy.
	local pvpTargets: { LobbyPvpCandidate } = if hitIndex == 1 then collectLobbyPvpTargets(root.Position) else {}
	for _, entry in pvpTargets do
		local dx = root.Position.X - entry.root.Position.X
		local dz = root.Position.Z - entry.root.Position.Z
		local distSq = dx * dx + dz * dz
		if distSq <= pvpReach * pvpReach + 1e-4 and distSq < nearestDist then
			nearest = entry
			nearestDist = distSq
		end
	end
	if nearest ~= nil then
		markLocalHitConnected(serial)
		action:FireServer("HitPlayer", {
			moveSlot = slot,
			targetUserId = nearest.player.UserId,
			chargeDamageMult = chargeDamageMult,
		})
		return
	end
	local dummy = findOwnDummy()
	if
		dummy ~= nil
		and math.abs(dummy.Position.Y - root.Position.Y) <= 80
		and withinReach(root.Position, dummy.Position)
	then
		triggerPredictedImpact(slot, move, dummy.Position, "Normal", false, false, "Dummy")
		markLocalHitConnected(serial)
		bumpDummyReact()
		action:FireServer("HitDummy", {
			moveSlot = slot,
			chargeDamageMult = chargeDamageMult,
			attackSerial = serial,
			hitIndex = hitIndex,
		})
	end
end

local function stepBladeSweep(forceFallback: boolean)
	local sweep = activeBladeSweep
	if sweep == nil or sweep.resolved then
		return
	end
	if isCarryingCage() or sweep.serial ~= attackSerial then
		sweep.resolved = true
		activeBladeSweep = nil
		return
	end
	local _, root = currentBody()
	if root == nil then
		sweep.resolved = true
		activeBladeSweep = nil
		return
	end
	local move = config.moves[sweep.slot]
	local facing = fsmState.facing
	local facingVec = Vector3.new(facing.x, 0, facing.z)
	local boss, bossRoot = findLiveBoss(root.Position)
	local startAtt, endAtt = findWeaponBladeAttachments(player.Character)
	if boss ~= nil and bossRoot ~= nil and startAtt ~= nil and endAtt ~= nil then
		local currSamples, bladeLength = sampleBladeWorldPoints(startAtt, endAtt)
		local strike =
			sweepBladeAgainstBoss(boss, root, facingVec, move, sweep.prevSamples, currSamples, bladeLength, bossRoot)
		sweep.prevSamples = currSamples
		if strike.hit then
			sweep.resolved = true
			activeBladeSweep = nil
			commitBossStrike(sweep.slot, sweep.serial, sweep.hitIndex, sweep.chargeDamageMult, move, strike)
			return
		end
	end
	local windowClosed = forceFallback
		or fsmState.phase ~= "Attacking"
		or fsmState.activeMove ~= sweep.slot
		or fsmState.phaseElapsed >= sweep.endElapsed
	if windowClosed then
		sweep.resolved = true
		activeBladeSweep = nil
		if boss ~= nil and bossRoot ~= nil then
			local fallbackStrike = detectOverlappedBossPart(boss, bossRoot, root, facingVec, move)
			if fallbackStrike.hit then
				commitBossStrike(sweep.slot, sweep.serial, sweep.hitIndex, sweep.chargeDamageMult, move, fallbackStrike)
				return
			end
		end
		resolveNonBossTargets(sweep.slot, sweep.serial, sweep.hitIndex, sweep.chargeDamageMult, root, facing, move)
	end
end

-- Arms the multi-hit schedule for a freshly started attack. Tick 1 is driven by the HitStart event / marker;
-- ticks 2..HitCount fire from advanceHitTicks as the move clock (scaled by attack speed) crosses them.
local function beginAttackTicks(move: CombatActionFSM.MoveConfig)
	attackSerial += 1
	activeBladeSweep = nil
	local hitCount = if isFiniteNumber(move.hitCount) then math.max(1, math.floor(move.hitCount :: number)) else 1
	local times = BossHitboxRules.computeHitTickTimes(move.hitStartSec, move.hitEndSec, hitCount)
	local speed = attackSpeedMult()
	table.clear(pendingHitTicks)
	for index, seconds in times do
		pendingHitTicks[index] = seconds / speed
	end
	nextTickIndex = 1
	audioState.pendingSwingSlot = move.moveSlot
	audioState.pendingSwingCueSec = CombatFeelRules.computeSwingCueTimeSec(move.hitStartSec, move.moveStartSec)
		/ attackSpeedMult()
end

local function playSwingAudio(slot: CombatActionFSM.MoveSlot)
	if isCarryingCage() or audioState.swingAudioSerial == attackSerial then
		return
	end
	audioState.swingAudioSerial = attackSerial
	audioState.pendingSwingSlot = nil
	audioState.pendingSwingCueSec = nil
	local swing = CombatFeelRules.getSwingAudioSpec(weaponType, slot)
	if swing ~= nil then
		SoundManager.playCue(swing.cueId, { volumeMult = swing.volumeMult, playbackSpeed = swing.playbackSpeed })
	end
end

-- HitStart (FSM event or animation marker) always means tick 1; duplicates are dropped by onHitWindow.
local function playSwingVisuals(slot: CombatActionFSM.MoveSlot)
	if isCarryingCage() or lastSwingVisualSerial == attackSerial then
		return
	end
	lastSwingVisualSerial = attackSerial
	local _, root = currentBody()
	if root == nil then
		return
	end
	local settings = ClientSettingsStore.get()
	local facing = fsmState.facing
	local slashSpec = VfxContractRules.resolveSlashArcSpec(weaponType, slot, settings.reducedVfx)
	if slashSpec ~= nil then
		local origin = root.Position + Vector3.new(0, 0.35, 0)
		local lookAt = root.Position + Vector3.new(facing.x, 0.35, facing.z)
		VfxManager.playSlashArc(CFrame.lookAt(origin, lookAt), slashSpec)
	end
end

-- HitStart (FSM event or animation marker) always means tick 1; duplicates are dropped by onHitWindow.
local function onHitStart(slot: CombatActionFSM.MoveSlot)
	onHitWindow(slot, attackSerial, 1)
	if nextTickIndex < 2 then
		nextTickIndex = 2
	end
	playSwingVisuals(slot)
	if audioState.swingAudioSerial ~= attackSerial then
		playSwingAudio(slot)
	end
end

local function advanceHitTicks()
	local slot = fsmState.activeMove
	if fsmState.phase ~= "Attacking" or slot == nil then
		if activeBladeSweep ~= nil then
			stepBladeSweep(true)
		end
		return
	end
	while
		nextTickIndex >= 2
		and nextTickIndex <= #pendingHitTicks
		and fsmState.phaseElapsed >= pendingHitTicks[nextTickIndex]
	do
		if activeBladeSweep ~= nil then
			stepBladeSweep(true)
		end
		local index = nextTickIndex
		nextTickIndex += 1
		onHitWindow(slot, attackSerial, index)
	end
	if activeBladeSweep ~= nil then
		stepBladeSweep(false)
	end
end

onHitWindow = function(slot: CombatActionFSM.MoveSlot, serial: number, hitIndex: number)
	if isCarryingCage() or serial ~= attackSerial then
		return
	end
	if firedSerial == serial and firedIndex >= hitIndex then
		return
	end
	firedSerial = serial
	firedIndex = hitIndex
	player:SetAttribute("CombatHitActive", true)
	Present.setTrailActive(true)
	local _, root = currentBody()
	if root == nil then
		return
	end
	local facing = fsmState.facing
	local chargeDamageMult = fsmState.lastChargeDamageMult
	local move = config.moves[slot]
	local boss, bossRoot = findLiveBoss(root.Position)
	local startAtt, endAtt = findWeaponBladeAttachments(player.Character)
	if
		boss ~= nil
		and bossRoot ~= nil
		and move ~= nil
		and weaponType ~= "Staff"
		and startAtt ~= nil
		and endAtt ~= nil
	then
		local speed = attackSpeedMult()
		local nextTickAt = pendingHitTicks[hitIndex + 1]
		local windowEnd = if nextTickAt ~= nil then nextTickAt else (move.hitEndSec / speed)
		activeBladeSweep = {
			slot = slot,
			serial = serial,
			hitIndex = hitIndex,
			chargeDamageMult = chargeDamageMult,
			endElapsed = math.max(fsmState.phaseElapsed + 0.03, windowEnd),
			prevSamples = nil,
			resolved = false,
		}
		stepBladeSweep(false)
		return
	end
	if boss ~= nil and bossRoot ~= nil then
		-- Non-blade moves (Staff / whitebox) fall back to the 3D strike volume immediately.
		local strike = detectOverlappedBossPart(boss, bossRoot, root, Vector3.new(facing.x, 0, facing.z), move)
		if strike.hit then
			commitBossStrike(slot, serial, hitIndex, chargeDamageMult, move, strike)
			return
		end
	end
	resolveNonBossTargets(slot, serial, hitIndex, chargeDamageMult, root, facing, move)
end

function Present.ensureHighlight(existing: Highlight?, name: string, fill: Color3, fillTransparency: number): Highlight?
	local character = player.Character
	if character == nil then
		return nil
	end
	if existing ~= nil and existing.Parent == character then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local created = Instance.new("Highlight")
	created.Name = name
	created.FillColor = fill
	created.OutlineColor = C.DARK_COLOR
	created.FillTransparency = fillTransparency
	created.OutlineTransparency = 0.15
	created.Enabled = false
	created.Parent = character
	return created
end

function Present.setSuperArmorVisual(active: boolean)
	player:SetAttribute("CombatSuperArmor", active)
	if not active then
		if superArmorHighlight ~= nil then
			superArmorHighlight.Enabled = false
		end
		return
	end
	superArmorHighlight = Present.ensureHighlight(superArmorHighlight, "CombatSuperArmor", C.AMBER_COLOR, 0.6)
	if superArmorHighlight ~= nil then
		superArmorHighlight.Enabled = true
	end
end

function Present.clearFlash()
	flashUntil = 0
	if flashHighlight ~= nil then
		flashHighlight.Enabled = false
	end
end

function Present.flashCharge(color: Color3)
	if ClientSettingsStore.get().reducedVfx then
		return
	end
	flashHighlight = Present.ensureHighlight(flashHighlight, "CombatChargeFlash", color, 0.35)
	if flashHighlight ~= nil then
		flashHighlight.FillColor = color
		flashHighlight.Enabled = true
		flashUntil = os.clock() + C.CHARGE_FLASH_SEC
	end
end

function Present.triggerChargeStageFeedback(stage: number, isOvercharged: boolean)
	local settings = ClientSettingsStore.get()
	local fb = CombatFeelRules.getChargeStageFeedback(stage, settings.reducedVfx)
	local maxChargeStage = if config.moves.Charge3 ~= nil then 3 elseif config.moves.Charge2 ~= nil then 2 else 1
	local isFullCharge = fb.stage >= maxChargeStage and not isOvercharged
	local pulseSpec = VfxContractRules.resolveChargePulseSpec(if isFullCharge then 3 else stage, settings.reducedVfx)
	local stageColor = if isFullCharge or fb.stage >= 3
		then C.CRIMSON_COLOR
		elseif fb.stage == 2 then C.AMBER_COLOR
		else C.GOLD_COLOR
	Present.flashCharge(stageColor)
	local humanoid, root = currentBody()
	if root ~= nil then
		local feetY = VfxContractRules.computeGroundFeetY(
			root.Position.Y,
			root.Size.Y,
			if humanoid ~= nil then humanoid.HipHeight else nil,
			0.15
		)
		VfxManager.playChargePulse(Vector3.new(root.Position.X, feetY, root.Position.Z), pulseSpec)
	end
	if not SoundManager.playCue("ChargeTick", { volumeMult = fb.volumeMult, playbackSpeed = fb.pitchScale }) then
		SoundManager.playCue("Evade", { volumeMult = fb.volumeMult, playbackSpeed = fb.pitchScale })
	end
	if isFullCharge then
		-- [Disabled for now] Full-charge heavy impact SFX:
		-- SoundManager.playCue("HitHeavy", { volumeMult = 0.58, playbackSpeed = 1.28 })
		Present.triggerFullChargeBurst()
	else
		if fb.shakePreset ~= "None" then
			CameraShakeDriver.triggerPreset(fb.shakePreset)
		end
		if fb.fovPunchPreset ~= "None" then
			CameraShakeDriver.triggerFovPunch(fb.fovPunchPreset)
		end
	end
end

function Present.popupAbovePlayer(text: string, color: Color3)
	if not ClientSettingsStore.get().showDamageText then
		return
	end
	local _, bodyRoot = currentBody()
	if bodyRoot == nil then
		return
	end
	Present.showTextPopup(bodyRoot.Position + Vector3.new(0, 4.2, 0), text, color)
end

local function onMarker(name: string, param: string?, slot: CombatActionFSM.MoveSlot?, serial: number)
	if serial ~= clipSerial then
		return
	end
	local event = AnimationContractRules.parseMarkerEvent(name, param)
	if event == nil then
		return
	end
	local kind = event.kind
	if kind == "HitStart" then
		Present.setTrailActive(true)
		if slot ~= nil then
			onHitStart(slot)
		end
	elseif kind == "HitEnd" then
		Present.setTrailActive(false)
		player:SetAttribute("CombatHitActive", false)
		if activeBladeSweep ~= nil then
			stepBladeSweep(true)
		end
	elseif kind == "IFrameStart" then
		markerIFrame = true
	elseif kind == "IFrameEnd" then
		markerIFrame = false
	elseif kind == "ComboWindow" then
		player:SetAttribute("CombatComboReady", true)
	elseif kind == "DodgeCancel" then
		player:SetAttribute("CombatDodgeReady", true)
	elseif kind == "SuperArmorStart" then
		Present.setSuperArmorVisual(true)
	elseif kind == "SuperArmorEnd" then
		Present.setSuperArmorVisual(false)
	elseif kind == "ChargeFlash" then
		Present.triggerChargeStageFeedback(event.stage or 1, false)
	elseif kind == "MoveStart" then
		player:SetAttribute("CombatMoveActive", true)
	elseif kind == "MoveEnd" then
		player:SetAttribute("CombatMoveActive", false)
	elseif kind == "Footstep" then
		SoundManager.playCue(event.soundCue or "Footstep", { volumeMult = 0.35 })
	elseif kind == "SFX" then
		local cue = event.soundCue
		if cue ~= nil and cue ~= "" then
			local suppressSwing = CombatFeelRules.isSwingSfxCue(cue)
				and CombatFeelRules.shouldSuppressSwingAudio(player:GetAttribute("DummyAutoTraining") == true, nil)
			if not suppressSwing then
				SoundManager.playCue(cue)
			end
			if slot ~= nil then
				local isSwingCue = CombatFeelRules.isSwingSfxCue(cue)
				local inAttackWindow = fsmState.phase == "Attacking"
				if isSwingCue or inAttackWindow then
					audioState.swingAudioSerial = attackSerial
					audioState.pendingSwingSlot = nil
					audioState.pendingSwingCueSec = nil
				end
			end
		end
	end
	-- "Telegraph" is a boss-only marker; the player rig authors no telegraphs.
end

local function loadTrack(clipName: string): AnimationTrack?
	local animation = resolveAnimation(clipName)
	local animator = currentAnimator()
	if animation == nil or animator == nil then
		return nil
	end
	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok or track == nil then
		return nil
	end
	return track
end

playClip = function(
	clipName: string,
	slot: CombatActionFSM.MoveSlot?,
	targetDurationSec: number?,
	speedMult: number?,
	maxSpeed: number?
): boolean
	stopTrack()
	clipSerial += 1
	local serial = clipSerial
	local track = loadTrack(clipName)
	if track == nil then
		return false
	end
	activeTrack = track
	activeAttackClip = slot ~= nil
	track.Looped = AnimationContractRules.shouldLoopClip(clipName)
	track.Priority = Enum.AnimationPriority.Action2
	for _, name in AnimationContractRules.STANDARD_MARKERS do
		local connection = track:GetMarkerReachedSignal(name):Connect(function(param: string?)
			onMarker(name, param, slot, serial)
		end)
		table.insert(markerConns, connection)
	end
	local initialSpeed =
		AnimationContractRules.computePlaybackSpeed(track.Length, targetDurationSec, speedMult, maxSpeed)
	activeBaseTrackSpeed = initialSpeed
	local curvedInitial = if slot ~= nil then desiredAttackTrackSpeed() else initialSpeed
	lastAppliedTrackSpeed = curvedInitial
	track:Play(0.05, 1, curvedInitial)
	if targetDurationSec ~= nil and targetDurationSec > 0 and track.Length <= 0 then
		task.spawn(function()
			local deadline = os.clock() + 0.5
			while activeTrack == track and track.IsPlaying and track.Length <= 0 and os.clock() < deadline do
				task.wait()
			end
			if activeTrack == track and track.IsPlaying and track.Length > 0 then
				activeBaseTrackSpeed =
					AnimationContractRules.computePlaybackSpeed(track.Length, targetDurationSec, speedMult, maxSpeed)
				if not hitstopActive then
					local nextSpeed = if slot ~= nil then desiredAttackTrackSpeed() else activeBaseTrackSpeed
					lastAppliedTrackSpeed = nextSpeed
					track:AdjustSpeed(nextSpeed)
				end
			end
		end)
	end
	return true
end

local function stopCarryTrack()
	carryClipName = nil
	if carryTrack ~= nil then
		carryTrack:Stop(0.1)
		carryTrack = nil
	end
end

-- Dedicated looped carry track (arms raised) that never touches the combat clip slot.
local function updateCarryClip(humanoid: Humanoid?)
	local carrying = humanoid ~= nil
		and humanoid.Health > 0
		and isCarryingCage()
		and ccState.phase == "None"
		and fsmState.phase ~= "Dodging"
	local moving = humanoid ~= nil and humanoid.MoveDirection.Magnitude > 0.1
	local clip = AnimationContractRules.resolveCarryClip(carrying, moving)
	if clip == carryClipName then
		return
	end
	stopCarryTrack()
	carryClipName = clip
	if clip == nil then
		return
	end
	local track = loadTrack(clip)
	if track == nil then
		return
	end
	track.Looped = true
	track.Priority = Enum.AnimationPriority.Action
	track:Play(0.15, 1, 1)
	carryTrack = track
end

local function stopStanceTrack(fadeSec: number?)
	stanceClipName = nil
	if stanceTrack ~= nil then
		stanceTrack:Stop(fadeSec or 0.14)
		stanceTrack = nil
	end
end

-- Drawn-weapon combat Idle / Run and Charging Hold stances (Priority.Action; overridden by Action2 combat clips).
local function updateStanceClip(humanoid: Humanoid?)
	local eligible = humanoid ~= nil
		and humanoid.Health > 0
		and not isCarryingCage()
		and ccState.phase == "None"
		and fsmState.phase ~= "Attacking"
		and fsmState.phase ~= "Dodging"
	if not eligible then
		if stanceClipName ~= nil then
			stopStanceTrack(0.08)
		end
		return
	end
	local isCharging = fsmState.phase == "Charging"
	local isWeaponDrawn = player:GetAttribute("WeaponDrawn") == true
	local isMoving = humanoid ~= nil and humanoid.MoveDirection.Magnitude > 0.1
	local candidates = AnimationContractRules.resolveWeaponStanceClips(weaponType, isWeaponDrawn, isMoving, isCharging)
	local chosen: string? = nil
	for _, candidate in ipairs(candidates) do
		if resolveAnimation(candidate) ~= nil then
			chosen = candidate
			break
		end
	end
	if chosen == stanceClipName then
		return
	end
	stopStanceTrack(if isCharging then 0.08 else 0.16)
	stanceClipName = chosen
	if chosen == nil then
		return
	end
	local track = loadTrack(chosen)
	if track == nil then
		stanceClipName = nil
		return
	end
	track.Looped = true
	track.Priority = Enum.AnimationPriority.Action
	local stanceSpeed = if not isCharging and isMoving then C.DRAWN_RUN_ANIM_SPEED else 1
	track:Play(if isCharging then 0.08 else 0.16, 1, stanceSpeed)
	stanceTrack = track
end

-- Auto-train swings are fired by LobbySignboardController; this only plays the matching visual clip.
local function playDummyAutoSwing()
	if isCarryingCage() or not ccState.canAct or fsmState.phase ~= "Idle" then
		return
	end
	local clip = AnimationContractRules.resolveDummyAutoClip(weaponType)
	local normal1 = config.moves["Normal1" :: CombatActionFSM.MoveSlot]
	if resolveAnimation(clip) == nil then
		if normal1 == nil then
			return
		end
		clip = normal1.animClipName
	end
	playClip(
		clip,
		nil,
		if normal1 ~= nil then normal1.recoveryEndSec else nil,
		attackSpeedMult() * Hud.dummyAnimSpeedMult,
		6.0
	)
end

local function applyServerCombatGauge()
	local raw = player:GetAttribute("CombatGauge")
	if not isFiniteNumber(raw) then
		return
	end
	local serverGauge = raw :: number
	if gaugeSync.graceArmed and os.clock() < gaugeSync.specialGraceUntil and serverGauge > fsmState.combatGauge then
		return
	end
	fsmState = CombatActionFSM.syncGaugeFromServer(fsmState, config, serverGauge)
end

local function expireSpecialGaugeGrace()
	if not gaugeSync.graceArmed then
		return
	end
	if os.clock() < gaugeSync.specialGraceUntil then
		return
	end
	gaugeSync.graceArmed = false
	gaugeSync.specialGraceUntil = 0
	applyServerCombatGauge()
end

processEvents = function(events: { string }, slotAtStart: CombatActionFSM.MoveSlot?)
	local slotNow = slotAtStart
	for _, eventName in events do
		if string.sub(eventName, 1, 12) == "MoveStarted:" and not isCarryingCage() then
			local slotName = string.sub(eventName, 13)
			local move = config.moves[slotName :: CombatActionFSM.MoveSlot]
			if move ~= nil and move.moveSlot == slotName then
				slotNow = move.moveSlot
				beginAttackTicks(move)
				playClip(move.animClipName, move.moveSlot, move.recoveryEndSec, attackSpeedMult())
				if slotName == "Special" then
					fireAction("SpecialStart", { attackSerial = attackSerial })
					gaugeSync.specialGraceUntil = os.clock() + 0.5
					gaugeSync.graceArmed = true
				elseif slotName == "Skill1" and Hud.isInDungeon() then
					-- The server measures the cast distance now, before the gap closer moves the player.
					fireAction("SkillStart", { moveSlot = "Skill1", attackSerial = attackSerial })
				end
			end
		elseif string.sub(eventName, 1, 12) == "ChargeFlash:" then
			local stage = tonumber(string.sub(eventName, 13)) or 1
			Present.triggerChargeStageFeedback(stage, false)
		elseif eventName == "ChargeOvercharged" then
			Present.triggerChargeStageFeedback(3, true)
		elseif eventName == "ChargeCancelled" then
			chargeArmed = false
		elseif eventName == "SuperArmorStart" then
			Present.popupAbovePlayer(Localization.getText(LocalizationKeys.Combat_SuperArmor_Popup), C.AMBER_COLOR)
			Present.setSuperArmorVisual(true)
		elseif eventName == "SuperArmorEnd" then
			Present.setSuperArmorVisual(false)
		elseif eventName == "HitStart" then
			if slotNow ~= nil then
				onHitStart(slotNow)
			end
		elseif eventName == "DodgeEnded" then
			if player:GetAttribute("EvadePostHasteActive") == true then
				gaugeSync.evadeHasteUntil = os.clock() + 1.5
			end
		elseif eventName == "DodgeStarted" then
			SoundManager.playCue("Dodge")
			for _, dodgeClip in ipairs(AnimationContractRules.resolveDodgeClips(weaponType)) do
				if playClip(dodgeClip, nil, config.dodgeDurationSec, 1) then
					break
				end
			end
			local action = combatAction
			if action ~= nil then
				action:FireServer("Dodge", {})
			end
		end
	end
end

submit = function(inputType: CombatActionFSM.InputType)
	if player:GetAttribute("ClientAssetsLoaded") == false then
		return
	end
	if player:GetAttribute("InputLockedByCutscene") == true then
		return
	end
	if inputType ~= "Dodge" and inputType ~= "ChargeCancel" and not Hud.canAttackNow() then
		return
	end
	if Hud.skillInputLocked(inputType) then
		return
	end
	Hud.applySkillTreeAttributes()
	Hud.syncEquipmentCombatConfig()
	if inputType ~= "ChargeCancel" then
		local humanoid, rootPart = currentBody()
		if Present.isAirborne(humanoid, rootPart) then
			return
		end
	end
	if player:GetAttribute("BossDowned") == true then
		return
	end
	if not ccState.canAct and inputType ~= "ChargeCancel" then
		return
	end
	if isCarryingCage() and inputType ~= "Dodge" and inputType ~= "ChargeCancel" then
		return
	end
	local _, root = currentBody()
	local targets, aimConfig = aimContext(root)
	local slotAtStart = fsmState.activeMove
	local nextState, events =
		CombatActionFSM.submitInput(fsmState, config, inputType, desiredDirection(root), targets, aimConfig)
	fsmState = nextState
	processEvents(events, slotAtStart)
end

local function submitDodge()
	if player:GetAttribute("ClientAssetsLoaded") == false then
		return
	end
	if player:GetAttribute("InputLockedByCutscene") == true or player:GetAttribute("BossDowned") == true then
		return
	end
	local humanoid, rootPart = currentBody()
	if Present.isAirborne(humanoid, rootPart) then
		return
	end
	if not ccState.canAct then
		return
	end
	attackHeld = false
	chargeArmed = false
	pressConsumed = false
	heldInput = nil
	if fsmState.phase == "Charging" then
		submit("ChargeCancel")
	end
	submit("Dodge")
end

local function beginAttack(input: InputObject)
	if player:GetAttribute("InputLockedByCutscene") == true or player:GetAttribute("BossDowned") == true then
		return
	end
	if player:GetAttribute("ClientAssetsLoaded") == false or not Hud.canAttackNow() then
		return
	end
	local humanoid, rootPart = currentBody()
	if Present.isAirborne(humanoid, rootPart) then
		return
	end
	if isCarryingCage() or not ccState.canAct or attackHeld or fsmState.phase == "Charging" then
		return
	end
	heldInput = input
	attackHeld = true
	attackDownAt = os.clock()
	chargeArmed = false
	pressConsumed = false
	if fsmState.phase == "Attacking" then
		submit("NormalAttack")
		pressConsumed = true
		attackHeld = false
	end
end

local function releaseAttack()
	heldInput = nil
	if not attackHeld then
		pressConsumed = false
		return
	end
	attackHeld = false
	if pressConsumed then
		pressConsumed = false
		return
	end
	if chargeArmed or fsmState.phase == "Charging" then
		chargeArmed = false
		submit("ChargeRelease")
		return
	end
	submit("NormalAttack")
end

-- Drops any in-flight attack/charge and buffered input without resetting gauge or cooldowns.
local function forceIdleCombat()
	attackHeld = false
	chargeArmed = false
	pressConsumed = false
	heldInput = nil
	if fsmState.phase == "Attacking" or fsmState.phase == "Charging" or fsmState.phase == "Dodging" then
		-- Drop the in-flight move and any buffered attack without resetting gauge or cooldowns.
		fsmState.phase = "Idle"
		fsmState.activeMove = nil
		fsmState.phaseElapsed = 0
		fsmState.chargeElapsed = 0
		fsmState.buffered = nil
		fsmState.hitActive = false
		fsmState.hitConnectedInPhase = false
		fsmState.movedDistInPhase = 0
		fsmState.hasSuperArmor = false
		fsmState.superArmorDmgMult = 1
		fsmState.chargeStep = 0
		idleLatched = false
	end
	Present.setSuperArmorVisual(false)
	Present.clearFlash()
	activeBladeSweep = nil
	Present.setTrailActive(false)
	if activeAttackClip then
		clipSerial += 1
		stopTrack()
	end
	audioState.pendingSwingSlot = nil
	audioState.pendingSwingCueSec = nil
end

local function interruptAttackForCarry()
	if not isCarryingCage() then
		return
	end
	forceIdleCombat()
end

local function switchWeapon(nextWeapon: CombatActionFSM.WeaponType)
	if nextWeapon == weaponType then
		return
	end
	local nextConfig = loaded.configsByType[nextWeapon]
	if nextConfig == nil then
		return
	end
	weaponType = nextWeapon
	config = nextConfig
	Hud.applySkillTreeAttributes()
	local facing = fsmState.facing
	fsmState = CombatActionFSM.createInitial(facing, os.clock())
	gaugeSync.graceArmed = false
	gaugeSync.specialGraceUntil = 0
	applyServerCombatGauge()
	local switchedCharacter = player.Character
	if switchedCharacter ~= nil then
		VfxManager.setCharacterAura(switchedCharacter, nil)
	end
	attackHeld = false
	chargeArmed = false
	pressConsumed = false
	heldInput = nil
	stopTrack()
	audioState.pendingSwingSlot = nil
	audioState.pendingSwingCueSec = nil
end

function Present.setIFrameVisual(active: boolean)
	if not active then
		if iframeHighlight ~= nil then
			iframeHighlight.Enabled = false
		end
		return
	end
	local character = player.Character
	if character == nil then
		return
	end
	if iframeHighlight == nil or iframeHighlight.Parent ~= character then
		if iframeHighlight ~= nil then
			iframeHighlight:Destroy()
		end
		local created = Instance.new("Highlight")
		created.Name = "CombatIFrame"
		created.FillColor = C.CYAN_COLOR
		created.OutlineColor = C.DARK_COLOR
		created.FillTransparency = 0.72
		created.OutlineTransparency = 0.15
		created.Enabled = true
		created.Parent = character
		iframeHighlight = created
		return
	end
	iframeHighlight.Enabled = true
end

local function applyMovement(humanoid: Humanoid?, root: BasePart?, stepped: CombatActionFSM.StepResult, dt: number)
	if humanoid == nil or root == nil then
		return
	end
	if player:GetAttribute("InputLockedByCutscene") == true then
		humanoid.WalkSpeed = 0
		humanoid.AutoRotate = false
		humanoid.Jump = false
		local velocity = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(0, velocity.Y, 0)
		return
	end
	if player:GetAttribute("DummyAutoTraining") == true then
		humanoid.WalkSpeed = 0
		humanoid.AutoRotate = false
		local velocity = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(0, velocity.Y, 0)
		return
	end
	if stepped.canFreeMove then
		local moveValue = player:GetAttribute("MoveSpeedMult")
		local moveMult = if type(moveValue) == "number"
				and moveValue == moveValue
				and moveValue > 0
				and moveValue < math.huge
			then moveValue
			else 1
		local floorValue = player:GetAttribute("ActiveDungeonFloor")
		local floorNumber = if type(floorValue) == "number" then floorValue else 0
		local inLobbyNonCombat = floorNumber == 0
			and player:GetAttribute("LobbyPvpEnabled") ~= true
			and player:GetAttribute("InCombat") ~= true
		local bonusValue = player:GetAttribute("MoveSpeedNonCombatBonus")
		local nonCombatBonus = 0
		if
			inLobbyNonCombat
			and type(bonusValue) == "number"
			and bonusValue == bonusValue
			and bonusValue >= 0
			and bonusValue < math.huge
		then
			nonCombatBonus = bonusValue
		end
		local hasteBonus = if os.clock() < gaugeSync.evadeHasteUntil then 0.15 else 0
		local _, shrineMoveBonus = C.DungeonShrineRules.resolveActiveMultipliers(
			player:GetAttribute("ShrineAtkMult"),
			player:GetAttribute("ShrineMoveSpeedBonus"),
			player:GetAttribute("ShrineBuffActive")
		)
		local chillMult = if player:GetAttribute("BossChillDebuff") == true then 0.30 else 1
		humanoid.WalkSpeed = C.BASE_WALK_SPEED * (moveMult + nonCombatBonus + hasteBonus + shrineMoveBonus) * chillMult
		humanoid.AutoRotate = true
		return
	end
	humanoid.WalkSpeed = 0
	humanoid.AutoRotate = false
	local facing = Vector3.new(fsmState.facing.x, 0, fsmState.facing.z)
	if facing.Magnitude > 1e-4 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + facing.Unit)
	end
	if dt > 0 then
		local slide = Vector3.new(stepped.displacement.x, 0, stepped.displacement.z)
		local stepDist = slide.Magnitude
		if fsmState.phase == "Dodging" and stepDist > 1e-4 then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local excluded: { Instance } = {}
			local character = root.Parent
			if character ~= nil then
				table.insert(excluded, character)
			end
			local dodgeBoss = findLiveBoss(root.Position)
			if dodgeBoss ~= nil then
				table.insert(excluded, dodgeBoss)
			end
			params.FilterDescendantsInstances = excluded
			params.RespectCanCollide = true
			local hit = Workspace:Raycast(root.Position, slide.Unit * (stepDist + 1.5), params)
			if hit ~= nil then
				stepDist = math.max(0, hit.Distance - 1.5)
			end
			local dir = slide.Unit
			root.AssemblyLinearVelocity =
				Vector3.new(dir.X * stepDist / dt, root.AssemblyLinearVelocity.Y, dir.Z * stepDist / dt)
		else
			root.AssemblyLinearVelocity =
				Vector3.new(stepped.displacement.x / dt, root.AssemblyLinearVelocity.Y, stepped.displacement.z / dt)
		end
	end
end

Localization.preloadAsync()

local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
if remotes == nil then
	fxFolder:Destroy()
	warn("[Combat] Remotes folder missing")
	return
end
local actionRemote = remotes:WaitForChild(RemoteNames.CombatAction, 30)
local hitRemote = remotes:WaitForChild(RemoteNames.CombatHitBroadcast, 30)
if
	actionRemote == nil
	or not actionRemote:IsA("RemoteEvent")
	or hitRemote == nil
	or not hitRemote:IsA("RemoteEvent")
then
	fxFolder:Destroy()
	warn("[Combat] Combat remotes missing")
	return
end
combatAction = actionRemote :: RemoteEvent
local combatHits = hitRemote :: RemoteEvent
Present.idleAction = remotes:FindFirstChild(RemoteNames.IdleAction)
if Present.idleAction ~= nil and not Present.idleAction:IsA("RemoteEvent") then
	Present.idleAction = nil
end
-- Optional: whitebox/legacy servers without CC simply never fire it.
local ccRemoteInstance = remotes:WaitForChild(RemoteNames.PlayerCcEvent, 5)
local ccRemote: RemoteEvent? = if ccRemoteInstance ~= nil and ccRemoteInstance:IsA("RemoteEvent")
	then ccRemoteInstance
	else nil

fireAction = function(action: string, payload: { [string]: any })
	combatAction:FireServer(action, payload)
end

local canvas = ResponsiveCanvas.create(playerGui, "WildHunterCombatHud", {
	displayOrder = 21,
	resetOnSpawn = false,
	replaceExisting = true,
})
local root = canvas.root
Present.fullChargeFx.hostParent = root
local popHandles: { PopButton.PopButtonHandle } = {}
local shownVariant: { [Frame]: UIThemeTokens.ButtonVariant } = {}
local connections: { RBXScriptConnection } = {}

function Hud.track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

function Hud.ownButton(
	handle: PopButton.PopButtonHandle,
	variant: UIThemeTokens.ButtonVariant
): PopButton.PopButtonHandle
	shownVariant[handle.root] = variant
	table.insert(popHandles, handle)
	return handle
end

function Hud.finiteAttr(name: string, fallback: number): number
	local value = player:GetAttribute(name)
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge then
		return fallback
	end
	return value
end

function Hud.nonNegAttr(name: string, fallback: number): number
	local value = player:GetAttribute(name)
	if type(value) ~= "number" or value ~= value or value < 0 or value >= math.huge then
		return fallback
	end
	return value
end

function Hud.focusChargeScale(): number
	if config.weaponType == "DualBlades" then
		return 1
	end
	local reduce = config.focusChargeReduce
	if type(reduce) ~= "number" or reduce ~= reduce or reduce <= 0 or reduce >= math.huge then
		return 1
	end
	return math.max(0.50, 1 - math.min(reduce, 0.5))
end

function Hud.isInDungeon(): boolean
	local floor = player:GetAttribute("ActiveDungeonFloor")
	if type(floor) ~= "number" then
		floor = player:GetAttribute("ActiveFloor")
	end
	return type(floor) == "number" and floor == floor and floor > 0 and floor < math.huge
end

function Hud.canAttackNow(): boolean
	return C.LobbyLayoutRules.canPlayerAttack(
		Hud.isInDungeon(),
		player:GetAttribute("LobbyPvpEnabled") == true,
		isCarryingCage(),
		player:GetAttribute("DummyAutoTraining") == true
	)
end

function Hud.syncEquipmentCombatConfig()
	config.evadeDistanceMult = Hud.finiteAttr("EvadeDistMult", 1)
	config.focusChargeReduce = Hud.nonNegAttr("FocusChargeReduce", 0)
	local floorValue = player:GetAttribute("ActiveDungeonFloor")
	local floorNumber = if type(floorValue) == "number" and floorValue == floorValue then floorValue else 0
	local nearDummy = false
	local dummy = findOwnDummy()
	local _, rootPart = currentBody()
	if dummy ~= nil and rootPart ~= nil then
		local delta = rootPart.Position - dummy.Position
		local horizontal = Vector3.new(delta.X, 0, delta.Z).Magnitude
		nearDummy = horizontal <= 16 or delta.Magnitude <= 16
	end
	config.freeSpecial = player:GetAttribute("DummyFreeSpecialActive") == true
		and floorNumber == 0
		and player:GetAttribute("LobbyPvpEnabled") == true
		and nearDummy
end

function Hud.applySkillTreeAttributes()
	local mods = config.modifiers
	local skill1 = player:GetAttribute("Skill1Unlocked")
	local skill2 = player:GetAttribute("Skill2Unlocked")
	mods.skill1Unlocked = if type(skill1) == "boolean" then skill1 else true
	mods.skill2Unlocked = if type(skill2) == "boolean" then skill2 else true
	mods.skill1MoveDistMult = Hud.finiteAttr("Skill1MoveDistMult", 1)
	mods.skill1CooldownMult = Hud.finiteAttr("Skill1CooldownMult", 1)
	mods.skill2RangeMult = Hud.finiteAttr("Skill2RangeMult", 1)
	mods.skill2CooldownMult = Hud.finiteAttr("Skill2CooldownMult", 1)
end

function Hud.skillInputLocked(inputType: CombatActionFSM.InputType): boolean
	if inputType == "Skill1" then
		return player:GetAttribute("Skill1Unlocked") == false
	end
	if inputType == "Skill2" then
		return player:GetAttribute("Skill2Unlocked") == false
	end
	return false
end

function Hud.lockLevel(inputType: CombatActionFSM.InputType): number?
	if inputType == "Skill1" and player:GetAttribute("Skill1Unlocked") == false then
		return SkillTreeRules.SKILL1_UNLOCK_LEVEL
	end
	if inputType == "Skill2" and player:GetAttribute("Skill2Unlocked") == false then
		return SkillTreeRules.SKILL2_UNLOCK_LEVEL
	end
	return nil
end

function Hud.addLockLabel(parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = "LockLabel"
	label.AnchorPoint = Vector2.new(0, 1)
	label.Position = UDim2.new(0, 4, 1, -2)
	label.Size = UDim2.fromOffset(56, 16)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = C.GOLD_COLOR
	label.Text = ""
	label.Visible = false
	label.ZIndex = 6
	ResponsiveCanvas.fitText(label, 14, 8)
	UITheme.applyStroke(label, C.DARK_COLOR, UIThemeTokens.STROKES.text, 0)
	label.Parent = parent
	return label
end

function Hud.showVariant(handle: PopButton.PopButtonHandle, variant: UIThemeTokens.ButtonVariant)
	if shownVariant[handle.root] == variant then
		return
	end
	shownVariant[handle.root] = variant
	handle:setVariant(variant)
end

function Hud.clearShieldWatch()
	local healthConn = Hud.shieldHealthConn
	Hud.shieldHealthConn = nil
	if healthConn ~= nil then
		healthConn:Disconnect()
	end
	local childConn = Hud.shieldChildConn
	Hud.shieldChildConn = nil
	if childConn ~= nil then
		childConn:Disconnect()
	end
	Hud.shieldHumanoid = nil
end

function Hud.refreshShield()
	local maxHp = 100
	local watched = Hud.shieldHumanoid
	if watched ~= nil and watched.Parent ~= nil then
		maxHp = watched.MaxHealth
	else
		local currentHumanoid = currentBody()
		if currentHumanoid ~= nil then
			maxHp = currentHumanoid.MaxHealth
		end
	end
	local state = C.EquipmentUiRules.computeShieldHudState(player:GetAttribute("TempShield"), maxHp, 0.25)
	local panel = Hud.shieldPanel
	if panel == nil then
		return
	end
	panel.Visible = state.visible and player:GetAttribute("FullSafeModalOpen") ~= true
	local fill = Hud.shieldFill
	if fill ~= nil then
		fill.Size = UDim2.fromScale(state.fillRatio, 1)
	end
	local label = Hud.shieldLabel
	if label ~= nil then
		label.Text = Localization.getText(LocalizationKeys.Combat_Shield_Label, nil, {
			amount = state.displayText,
		})
	end
end

function Hud.bindShieldCharacter(character: Model)
	Hud.clearShieldWatch()
	local function attach(humanoid: Humanoid)
		local previous = Hud.shieldHealthConn
		Hud.shieldHealthConn = nil
		if previous ~= nil then
			previous:Disconnect()
		end
		Hud.shieldHumanoid = humanoid
		Hud.shieldHealthConn = humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
			Hud.refreshShield()
		end)
		Hud.refreshShield()
	end
	local existing = character:FindFirstChildOfClass("Humanoid")
	if existing ~= nil then
		attach(existing)
		return
	end
	Hud.shieldChildConn = character.ChildAdded:Connect(function(child: Instance)
		if not child:IsA("Humanoid") then
			return
		end
		local pending = Hud.shieldChildConn
		Hud.shieldChildConn = nil
		if pending ~= nil then
			pending:Disconnect()
		end
		attach(child)
	end)
end

function Hud.mountShieldBar()
	local panel = Instance.new("Frame")
	panel.Name = "ShieldPanel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -(C.HUD.bottomMargin + C.HUD.hotbarHeight + 8))
	panel.Size = UDim2.fromOffset(320, 30)
	panel.BackgroundColor3 = C.INSET_COLOR
	panel.BorderSizePixel = 0
	panel.Active = false
	panel.Visible = false
	panel.ClipsDescendants = true
	panel.ZIndex = 3
	UITheme.applyCorner(panel, UIThemeTokens.CORNERS.inset)
	UITheme.applyStroke(panel, C.DARK_COLOR, UIThemeTokens.STROKES.rim, 0)

	local fill = Instance.new("Frame")
	fill.Name = "ShieldFill"
	fill.BackgroundColor3 = UITheme.color("#38BDF8")
	fill.BorderSizePixel = 0
	fill.Active = false
	fill.Size = UDim2.fromScale(0, 1)
	fill.ZIndex = 3
	UITheme.applyCorner(fill, UIThemeTokens.CORNERS.badge)
	fill.Parent = panel

	local label = Instance.new("TextLabel")
	label.Name = "ShieldLabel"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.Text = ""
	label.TextColor3 = C.TEXT_COLOR
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.ZIndex = 4
	ResponsiveCanvas.fitText(label, 20, 20)
	UITheme.applyStroke(label, C.DARK_COLOR, UIThemeTokens.STROKES.text, 0)
	label.Parent = panel
	panel.Parent = root

	Hud.shieldPanel = panel
	Hud.shieldFill = fill
	Hud.shieldLabel = label
	Hud.refreshShield()
end

Hud.mountShieldBar()
Hud.track(player:GetAttributeChangedSignal("TempShield"):Connect(function()
	Hud.refreshShield()
end))

function Hud.refreshShrineBuff()
	local panel = Hud.shrinePanel
	local label = Hud.shrineLabel
	if panel == nil or label == nil then
		return
	end
	local atkMult, moveBonus, active = C.DungeonShrineRules.resolveActiveMultipliers(
		player:GetAttribute("ShrineAtkMult"),
		player:GetAttribute("ShrineMoveSpeedBonus"),
		player:GetAttribute("ShrineBuffActive")
	)
	if active ~= true then
		panel.Visible = false
		return
	end
	panel.Visible = player:GetAttribute("FullSafeModalOpen") ~= true
	label.Text = Localization.getText(LocalizationKeys.Combat_ShrineBuff_Label, nil, {
		atk = tostring(math.floor((atkMult - 1) * 100 + 0.5)),
		spd = tostring(math.floor(moveBonus * 100 + 0.5)),
	})
end

function Hud.mountShrineBuff()
	local panel = Instance.new("Frame")
	panel.Name = "ShrineBuffPanel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -(C.HUD.bottomMargin + C.HUD.hotbarHeight + 46))
	panel.Size = UDim2.fromOffset(360, 30)
	panel.BackgroundColor3 = C.INSET_COLOR
	panel.BorderSizePixel = 0
	panel.Active = false
	panel.Visible = false
	panel.ZIndex = 4
	UITheme.applyCorner(panel, UIThemeTokens.CORNERS.inset)
	UITheme.applyStroke(panel, C.GOLD_COLOR, UIThemeTokens.STROKES.rim, 0)

	local label = Instance.new("TextLabel")
	label.Name = "ShrineBuffLabel"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.Text = ""
	label.TextColor3 = C.GOLD_COLOR
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.ZIndex = 5
	ResponsiveCanvas.fitText(label, 20, 20)
	UITheme.applyStroke(label, C.DARK_COLOR, UIThemeTokens.STROKES.text, 0)
	label.Parent = panel
	panel.Parent = root

	Hud.shrinePanel = panel
	Hud.shrineLabel = label
	Hud.refreshShrineBuff()
end

function Hud.unmountShrineBuff()
	local panel = Hud.shrinePanel
	Hud.shrinePanel = nil
	Hud.shrineLabel = nil
	if panel ~= nil then
		panel:Destroy()
	end
end

Hud.mountShrineBuff()
function Hud.watchShrineAttribute(name: string)
	Hud.track(player:GetAttributeChangedSignal(name):Connect(function()
		Hud.refreshShrineBuff()
	end))
end
Hud.watchShrineAttribute("ShrineAtkMult")
Hud.watchShrineAttribute("ShrineMoveSpeedBonus")
Hud.watchShrineAttribute("ShrineBuffActive")

function Hud.activateSkill(slotId: DiabloHudRules.DiabloSkillSlotId)
	if slotId == "Dodge" then
		submitDodge()
		return
	end
	submit(slotId)
end

function Hud.fireTogglePvp()
	local remote = Present.idleAction
	if remote == nil or not remote:IsA("RemoteEvent") then
		local folder = ReplicatedStorage:FindFirstChild(RemoteNames.Folder)
		local found = if folder ~= nil then folder:FindFirstChild(RemoteNames.IdleAction) else nil
		if found ~= nil and found:IsA("RemoteEvent") then
			Present.idleAction = found
			remote = found
		else
			return
		end
	end
	remote:FireServer("TogglePvp")
end

Hud.diablo = nil :: DiabloHudBar.DiabloHudBarHandle?
Hud.diablo = DiabloHudBar.create({
	parent = root,
	onSkillActivated = function(slotId: DiabloHudRules.DiabloSkillSlotId)
		Hud.activateSkill(slotId)
	end,
	onPvpToggled = function()
		Hud.fireTogglePvp()
	end,
})

function Hud.clearHumanoidHealth()
	local healthConn = Hud.hpHealthConn
	Hud.hpHealthConn = nil
	if healthConn ~= nil then
		healthConn:Disconnect()
	end
	local maxConn = Hud.hpMaxConn
	Hud.hpMaxConn = nil
	if maxConn ~= nil then
		maxConn:Disconnect()
	end
end

function Hud.clearHpWatch()
	Hud.clearHumanoidHealth()
	local childConn = Hud.hpChildConn
	Hud.hpChildConn = nil
	if childConn ~= nil then
		childConn:Disconnect()
	end
end

function Hud.pushHealth(humanoid: Humanoid)
	local bar = Hud.diablo
	if bar == nil then
		return
	end
	local hp = if player:GetAttribute("BossDowned") == true then 0 else humanoid.Health
	local maxHp = humanoid.MaxHealth
	if hp ~= hp or hp <= -math.huge or hp >= math.huge then
		hp = 0
	end
	if maxHp ~= maxHp or maxHp <= -math.huge or maxHp >= math.huge then
		maxHp = 0
	end
	bar:setHealth(hp, maxHp)
end

function Hud.attachHumanoidHealth(humanoid: Humanoid)
	Hud.clearHumanoidHealth()
	Hud.hpHealthConn = humanoid.HealthChanged:Connect(function()
		Hud.pushHealth(humanoid)
	end)
	Hud.hpMaxConn = humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
		Hud.pushHealth(humanoid)
	end)
	Hud.pushHealth(humanoid)
end

function Hud.bindHealthCharacter(character: Model)
	Hud.clearHpWatch()
	local existing = character:FindFirstChildOfClass("Humanoid")
	if existing ~= nil then
		Hud.attachHumanoidHealth(existing)
	end
	Hud.hpChildConn = character.ChildAdded:Connect(function(child: Instance)
		if child:IsA("Humanoid") then
			Hud.attachHumanoidHealth(child)
		end
	end)
end

function Hud.readProgress(name: string, fallback: number): number
	local value = player:GetAttribute(name)
	if type(value) ~= "number" or value ~= value or value <= -math.huge or value >= math.huge then
		return fallback
	end
	return value
end

function Hud.pushHunterProgress()
	local bar = Hud.diablo
	if bar == nil then
		return
	end
	bar:setHunterProgress(
		Hud.readProgress("HunterLevel", 1),
		Hud.readProgress("HunterExp", 0),
		Hud.readProgress("HunterExpRequired", 0)
	)
end

function Hud.readLobbyFloor(): number?
	local floor = player:GetAttribute("ActiveDungeonFloor")
	if type(floor) ~= "number" or floor ~= floor or floor <= -math.huge or floor >= math.huge then
		floor = player:GetAttribute("ActiveFloor")
	end
	if type(floor) ~= "number" or floor ~= floor or floor <= -math.huge or floor >= math.huge then
		return nil
	end
	return floor
end

function Hud.pushLobbyPvp()
	local bar = Hud.diablo
	if bar == nil then
		return
	end
	bar:setLobbyPvpState(
		DiabloHudRules.computeLobbyPvpButton(
			Hud.readLobbyFloor(),
			player:GetAttribute("LobbyPvpEnabled") == true,
			player:GetAttribute("CarryingCage") == true,
			nil
		)
	)
end

function Hud.watchHudAttribute(name: string, callback: () -> ())
	Hud.track(player:GetAttributeChangedSignal(name):Connect(callback))
end

Hud.pushHunterProgress()
Hud.watchHudAttribute("HunterLevel", Hud.pushHunterProgress)
Hud.watchHudAttribute("HunterExp", Hud.pushHunterProgress)
Hud.watchHudAttribute("HunterExpRequired", Hud.pushHunterProgress)
Hud.pushLobbyPvp()
Hud.watchHudAttribute("ActiveFloor", Hud.pushLobbyPvp)
Hud.watchHudAttribute("ActiveDungeonFloor", Hud.pushLobbyPvp)
Hud.watchHudAttribute("ActiveFloor", Present.resetFieldImpactState)
Hud.watchHudAttribute("ActiveDungeonFloor", Present.resetFieldImpactState)
Hud.watchHudAttribute("LobbyPvpEnabled", Hud.pushLobbyPvp)
Hud.watchHudAttribute("CarryingCage", Hud.pushLobbyPvp)

function Hud.bindEquippedWeapon()
	local idleState = remotes:FindFirstChild(RemoteNames.IdleStateSync)
	if idleState == nil or not idleState:IsA("RemoteEvent") then
		return
	end
	Hud.track(idleState.OnClientEvent:Connect(function(payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local nextWeapon = (payload :: { [string]: any }).activeWeaponType
		if
			nextWeapon == "Greatsword"
			or nextWeapon == "Hammer"
			or nextWeapon == "DualBlades"
			or nextWeapon == "Staff"
		then
			switchWeapon(nextWeapon)
		end
	end))
end

Hud.bindEquippedWeapon()

function Hud.placeStatusChips()
	local touch = InputMode.get() == "Touch"
	local barHeight = if touch then C.HUD.touchBarHeight else C.HUD.pcBarHeight
	local base = C.HUD.bottomMargin + barHeight
	local shield = Hud.shieldPanel
	if shield ~= nil then
		shield.Position = UDim2.new(0.5, 0, 1, -(base + 8))
	end
	local shrine = Hud.shrinePanel
	if shrine ~= nil then
		shrine.Position = UDim2.new(0.5, 0, 1, -(base + 46))
	end
end

local touchPad = Instance.new("Frame")
touchPad.Name = "TouchCombatPad"
touchPad.AnchorPoint = Vector2.new(1, 1)
touchPad.Position = UDim2.new(1, -C.HUD.touchPadMarginX, 1, -C.HUD.touchPadMarginY)
touchPad.Size = UDim2.fromOffset(C.HUD.touchPadWidth, C.HUD.touchPadHeight)
touchPad.BackgroundTransparency = 1
touchPad.BorderSizePixel = 0
touchPad.Active = false
touchPad.Visible = InputMode.get() == "Touch"
touchPad.ZIndex = 4
touchPad.Parent = root

function Hud.makeTouchButton(
	name: string,
	position: UDim2,
	size: Vector2,
	variant: UIThemeTokens.ButtonVariant,
	onActivated: (() -> ())?
): PopButton.PopButtonHandle
	local handle = Hud.ownButton(
		PopButton.create({
			name = name,
			parent = touchPad,
			anchorPoint = Vector2.new(1, 1),
			position = position,
			size = UDim2.fromOffset(size.X, size.Y),
			variant = variant,
			maxTextSize = 22,
			minTextSize = 8,
			onActivated = onActivated,
		}),
		variant
	)
	handle.root.ZIndex = 5
	return handle
end

function Hud.placeTouchButton(
	name: string,
	rect: ResponsiveUiRules.Rect,
	variant: UIThemeTokens.ButtonVariant,
	onActivated: (() -> ())?
): PopButton.PopButtonHandle
	return Hud.makeTouchButton(
		name,
		UDim2.fromOffset(rect.x + rect.w, rect.y + rect.h),
		Vector2.new(rect.w, rect.h),
		variant,
		onActivated
	)
end

Hud.touchButtons = ResponsiveUiRules.computeMobileTouchButtons({
	x = 0,
	y = 0,
	w = C.HUD.touchPadWidth,
	h = C.HUD.touchPadHeight,
})

local touchAtlasButtons: { TextButton } = {}

local function mountTouchIcon(handle: PopButton.PopButtonHandle, iconId: number)
	local icon = Instance.new("ImageLabel")
	icon.Name = "HudIcon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	local iconPx = 58
	local iconName = handle.root.Name
	if iconName == "Attack" then
		iconPx = 84
	elseif iconName == "Jump" or iconName == "Dodge" then
		iconPx = 64
	elseif iconName == "TouchSpecial" then
		iconPx = 62
	end
	icon.Size = UDim2.fromOffset(iconPx, iconPx)
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Active = false
	icon.ZIndex = 4
	icon.Parent = handle.button
	local applied = HudIconUtil.applyIcon(icon, iconId)
	icon.Visible = applied
	if not applied then
		return
	end
	handle:setText("")
	handle.button.TextTransparency = 1
	handle.button:SetAttribute("HudIconOnly", true)
	local textStroke = handle.button:FindFirstChild("ThemeStroke")
	if textStroke ~= nil and textStroke:IsA("UIStroke") then
		textStroke.Transparency = 1
	end
	local function roundGui(gui: Instance?)
		if gui == nil then
			return
		end
		local corner = gui:FindFirstChildOfClass("UICorner")
		if corner == nil or not corner:IsA("UICorner") then
			local created = Instance.new("UICorner")
			created.Parent = gui
			corner = created
		end
		if corner ~= nil and corner:IsA("UICorner") then
			corner.CornerRadius = UDim.new(1, 0)
		end
	end
	roundGui(handle.root)
	roundGui(handle.root:FindFirstChild("Lip"))
	local mover = handle.button.Parent
	if mover ~= nil then
		roundGui(mover:FindFirstChild("Face"))
	end
	roundGui(handle.button)
	local padding = handle.button:FindFirstChildOfClass("UIPadding")
	if padding ~= nil and padding:IsA("UIPadding") then
		padding.PaddingTop = UDim.new(0, 0)
		padding.PaddingBottom = UDim.new(0, 0)
		padding.PaddingLeft = UDim.new(0, 0)
		padding.PaddingRight = UDim.new(0, 0)
	end
	table.insert(touchAtlasButtons, handle.button)
end

local attackButton = Hud.placeTouchButton("Attack", Hud.touchButtons.attack, "Danger", nil)
local dodgeButton = Hud.placeTouchButton("Dodge", Hud.touchButtons.dodge, "Action", function()
	submitDodge()
end)
Hud.touchJump = Hud.placeTouchButton("Jump", Hud.touchButtons.jump, "Primary", function()
	Hud.tryTouchJump()
end)
local touchSpecial = Hud.placeTouchButton("TouchSpecial", Hud.touchButtons.special, C.SKILLS[1].variant, function()
	submit("Special")
end)
local touchSkill1 = Hud.placeTouchButton("TouchSkill1", Hud.touchButtons.skill1, C.SKILLS[2].variant, function()
	submit("Skill1")
end)
local touchSkill2 = Hud.placeTouchButton("TouchSkill2", Hud.touchButtons.skill2, C.SKILLS[3].variant, function()
	submit("Skill2")
end)
mountTouchIcon(attackButton, HudIconUtil.Ids.Attack)
mountTouchIcon(Hud.touchJump, HudIconUtil.Ids.Jump)
mountTouchIcon(touchSpecial, HudIconUtil.Ids.SkillSpecial)
mountTouchIcon(touchSkill1, HudIconUtil.Ids.Skill1)
mountTouchIcon(touchSkill2, HudIconUtil.Ids.Skill2)
mountTouchIcon(dodgeButton, HudIconUtil.Ids.SkillDodge)
Hud.touchLockLabels = {
	Skill1 = Hud.addLockLabel(touchSkill1.root),
	Skill2 = Hud.addLockLabel(touchSkill2.root),
}

function Hud.syncDefaultTouchJump(hideDefault: boolean)
	local touchGui = playerGui:FindFirstChild("TouchGui")
	if touchGui == nil then
		return
	end
	local touchControlFrame = touchGui:FindFirstChild("TouchControlFrame")
	if touchControlFrame == nil then
		return
	end
	local jumpButton = touchControlFrame:FindFirstChild("JumpButton")
	if jumpButton ~= nil and jumpButton:IsA("GuiObject") then
		jumpButton.Visible = not hideDefault
	end
end

function Hud.bindTouchGui(touchGui: Instance)
	Hud.syncDefaultTouchJump(InputMode.get() == "Touch")
	Hud.track(touchGui.DescendantAdded:Connect(function(desc: Instance)
		if desc.Name == "JumpButton" or desc.Name == "TouchControlFrame" then
			Hud.syncDefaultTouchJump(InputMode.get() == "Touch")
		end
	end))
end

function Hud.tryTouchJump()
	if player:GetAttribute("DummyAutoTraining") == true then
		local serial = player:GetAttribute("DummyAutoExitRequestSerial")
		local nextSerial = 1
		if type(serial) == "number" and serial == serial and serial > -math.huge and serial < math.huge then
			nextSerial = serial + 1
		end
		player:SetAttribute("DummyAutoExitRequestSerial", nextSerial)
		local trainingHumanoid = currentBody()
		if trainingHumanoid ~= nil then
			trainingHumanoid.Jump = true
		end
		return
	end
	local humanoid, rootPart = currentBody()
	if
		fsmState.phase == "Idle"
		and ccState.phase == "None"
		and not hitstopActive
		and not Present.isAirborne(humanoid, rootPart)
		and humanoid ~= nil
		and humanoid.Health > 0
	then
		humanoid.Jump = true
	end
end

function Hud.isPointer(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end

Hud.track(attackButton.button.InputBegan:Connect(function(input: InputObject)
	if Hud.isPointer(input) then
		beginAttack(input)
	end
end))
Hud.track(attackButton.button.InputEnded:Connect(function(input: InputObject)
	if heldInput ~= nil and input == heldInput then
		releaseAttack()
	end
end))

type TouchSlotFeedback = {
	curtain: Frame,
	timer: TextLabel,
	glow: UIStroke,
	lockOverlay: Frame,
	lockLabel: TextLabel,
	unlockGlowUntil: number,
}

Hud.touchSlots = {} :: { [string]: TouchSlotFeedback }

function Hud.attachTouchFeedback(name: string, handle: PopButton.PopButtonHandle)
	local curtain = Instance.new("Frame")
	curtain.Name = "CooldownCurtain"
	curtain.Size = UDim2.fromScale(1, 0)
	curtain.BackgroundColor3 = C.DARK_COLOR
	curtain.BackgroundTransparency = 0.32
	curtain.BorderSizePixel = 0
	curtain.Active = false
	curtain.Visible = false
	curtain.ZIndex = 6
	curtain.Parent = handle.button

	local timer = Instance.new("TextLabel")
	timer.Name = "CooldownText"
	timer.BackgroundTransparency = 1
	timer.Size = UDim2.fromScale(1, 1)
	timer.Font = Enum.Font.GothamBlack
	timer.Text = ""
	timer.TextColor3 = C.TEXT_COLOR
	timer.Visible = false
	timer.ZIndex = 7
	ResponsiveCanvas.fitText(timer, 22, 8)
	UITheme.applyStroke(timer, C.DARK_COLOR, UIThemeTokens.STROKES.text, 0)
	timer.Parent = handle.button

	local glow = Instance.new("UIStroke")
	glow.Name = "FullGaugeGlow"
	glow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	glow.Thickness = 3.5
	glow.Enabled = false
	glow.Parent = handle.root

	local lockOverlay = Instance.new("Frame")
	lockOverlay.Name = "LockOverlay"
	lockOverlay.Size = UDim2.fromScale(1, 1)
	lockOverlay.BackgroundColor3 = C.DARK_COLOR
	lockOverlay.BackgroundTransparency = 0.32
	lockOverlay.BorderSizePixel = 0
	lockOverlay.Active = false
	lockOverlay.Visible = false
	lockOverlay.ZIndex = 8
	UITheme.applyCorner(lockOverlay, UIThemeTokens.CORNERS.button)
	lockOverlay.Parent = handle.button

	local lockLabel = Instance.new("TextLabel")
	lockLabel.Name = "LockLevel"
	lockLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	lockLabel.Position = UDim2.fromScale(0.5, 0.5)
	lockLabel.Size = UDim2.new(1, -6, 0, 26)
	lockLabel.BackgroundTransparency = 1
	lockLabel.BorderSizePixel = 0
	lockLabel.Font = Enum.Font.GothamBlack
	lockLabel.Text = ""
	lockLabel.TextColor3 = C.GOLD_COLOR
	lockLabel.TextXAlignment = Enum.TextXAlignment.Center
	lockLabel.TextYAlignment = Enum.TextYAlignment.Center
	lockLabel.Visible = false
	lockLabel.ZIndex = 9
	ResponsiveCanvas.fitText(lockLabel, 22, 8)
	UITheme.applyStroke(lockLabel, C.DARK_COLOR, UIThemeTokens.STROKES.text, 0)
	lockLabel.Parent = lockOverlay

	local slots = Hud.touchSlots
	if slots ~= nil then
		slots[name] = {
			curtain = curtain,
			timer = timer,
			glow = glow,
			lockOverlay = lockOverlay,
			lockLabel = lockLabel,
			unlockGlowUntil = 0,
		}
	end
end

Hud.attachTouchFeedback("Special", touchSpecial)
Hud.attachTouchFeedback("Skill1", touchSkill1)
Hud.attachTouchFeedback("Skill2", touchSkill2)
Hud.attachTouchFeedback("Dodge", dodgeButton)

function Hud.paintTouchSlot(name: string, snapshot: DiabloHudRules.SkillSlotSnapshot, glow: boolean, glowColor: Color3)
	local slots = Hud.touchSlots
	local slot = if slots ~= nil then slots[name] else nil
	if slot == nil then
		return
	end
	local ratio = if snapshot.isUnlocked then snapshot.cooldownRatio else 0
	slot.curtain.Size = UDim2.fromScale(1, ratio)
	slot.curtain.Visible = ratio > 0
	local text = if snapshot.isUnlocked then snapshot.cooldownText else ""
	slot.timer.Visible = text ~= ""
	if text ~= "" and slot.timer.Text ~= text then
		slot.timer.Text = text
	end
	local pulsing = os.clock() < slot.unlockGlowUntil
	if pulsing then
		slot.glow.Enabled = true
		slot.glow.Color = UITheme.color("#FDE047")
		slot.glow.Thickness = 4.5
	else
		slot.glow.Enabled = glow
		slot.glow.Thickness = 3.5
		if glow then
			slot.glow.Color = glowColor
		end
	end
	if snapshot.isUnlocked then
		slot.lockOverlay.Visible = false
		slot.lockLabel.Visible = false
	else
		slot.lockOverlay.Visible = true
		slot.lockLabel.Visible = true
		local level = if type(snapshot.unlockLevel) == "number" then snapshot.unlockLevel else 1
		local lockText = Localization.getText(LocalizationKeys.Equip_Req_Level, player, { level = level })
		if slot.lockLabel.Text ~= lockText then
			slot.lockLabel.Text = lockText
		end
	end
end

function Hud.playTouchUnlockFx(slotId: string, reducedVfx: boolean)
	local slots = Hud.touchSlots
	local slot = if slots ~= nil then slots[slotId] else nil
	if slot == nil then
		return
	end
	slot.lockOverlay.Visible = false
	slot.lockLabel.Visible = false
	local host = slot.lockOverlay.Parent
	if host == nil or not host:IsA("GuiObject") then
		return
	end
	local flash = Instance.new("Frame")
	flash.Name = "UnlockFlash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = UITheme.color("#FEF08A")
	flash.BackgroundTransparency = 0.15
	flash.BorderSizePixel = 0
	flash.Active = false
	flash.ZIndex = 10
	UITheme.applyCorner(flash, UIThemeTokens.CORNERS.button)
	flash.Parent = host
	local tweenService = game:GetService("TweenService")
	local fade = tweenService:Create(
		flash,
		TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	)
	fade.Completed:Connect(function()
		if flash.Parent ~= nil then
			flash:Destroy()
		end
	end)
	fade:Play()
	slot.glow.Color = UITheme.color("#FDE047")
	slot.glow.Thickness = 4.5
	slot.glow.Enabled = true
	slot.unlockGlowUntil = os.clock() + 0.6
	if reducedVfx then
		return
	end
end

function Hud.cooldownRemaining(readyAt: number): number
	local remain = readyAt - fsmState.now
	if remain ~= remain or remain <= 0 or remain >= math.huge then
		return 0
	end
	return remain
end

function Hud.scaledCooldown(base: number, mult: number?): number
	if type(base) ~= "number" or base ~= base or base <= 0 or base >= math.huge then
		return 0
	end
	local scale = 1
	if type(mult) == "number" and mult == mult and mult > 0 and mult < math.huge then
		scale = mult
	end
	return base * scale
end

function Hud.showLock(label: TextLabel?, unlockLevel: number?)
	if label == nil then
		return
	end
	label.Visible = unlockLevel ~= nil
	if unlockLevel ~= nil then
		label.Text = Localization.getText(LocalizationKeys.Equip_Req_Level, player, { level = unlockLevel })
	end
end

function Hud.refreshTouchLabels()
	local function paint(handle: PopButton.PopButtonHandle, key: string)
		if handle.button:GetAttribute("HudIconOnly") == true then
			handle:setText("")
			return
		end
		handle:setText(Localization.getText(key))
	end
	paint(attackButton, LocalizationKeys.Combat_Attack_Btn)
	paint(dodgeButton, LocalizationKeys.Combat_Dodge_Btn)
	paint(Hud.touchJump, LocalizationKeys.Combat_Jump_Btn)
	paint(touchSpecial, LocalizationKeys.Combat_Special_Btn)
	paint(touchSkill1, LocalizationKeys.Combat_Skill1_Btn)
	paint(touchSkill2, LocalizationKeys.Combat_Skill2_Btn)
	for _, button in touchAtlasButtons do
		button.Text = ""
		button.TextTransparency = 1
	end
end

local cleaned = false

function Hud.updateHud()
	if cleaned then
		return
	end
	if Hud.coreHealthHidden ~= true then
		Hud.coreHealthHidden = true
		task.spawn(function()
			local starterGui = game:GetService("StarterGui")
			for _ = 1, 10 do
				local ok = pcall(function()
					starterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
				end)
				if ok then
					break
				end
				task.wait(0.25)
			end
		end)
	end
	local maxGauge = config.gaugeMax
	local gauge = fsmState.combatGauge
	local bar = Hud.diablo
	if bar ~= nil then
		bar:setEnergy(gauge, maxGauge, weaponType)
	end
	local skill1 = config.moves.Skill1
	local skill2 = config.moves.Skill2
	local skill1Lock = Hud.lockLevel("Skill1")
	local skill2Lock = Hud.lockLevel("Skill2")
	local special = DiabloHudRules.computeSkillSlot({
		slotId = "Special",
		isUnlocked = true,
		gaugeCurrent = gauge,
		gaugeMax = maxGauge,
	})
	local skill1Snap = DiabloHudRules.computeSkillSlot({
		slotId = "Skill1",
		cooldownRemainingSec = if skill1Lock ~= nil then 0 else Hud.cooldownRemaining(fsmState.skill1CooldownEnd),
		cooldownTotalSec = if skill1 ~= nil
			then Hud.scaledCooldown(skill1.cooldownSec, config.modifiers.skill1CooldownMult)
			else 0,
		isUnlocked = skill1Lock == nil,
		unlockLevel = skill1Lock,
	})
	local skill2Snap = DiabloHudRules.computeSkillSlot({
		slotId = "Skill2",
		cooldownRemainingSec = if skill2Lock ~= nil then 0 else Hud.cooldownRemaining(fsmState.skill2CooldownEnd),
		cooldownTotalSec = if skill2 ~= nil
			then Hud.scaledCooldown(skill2.cooldownSec, config.modifiers.skill2CooldownMult)
			else 0,
		isUnlocked = skill2Lock == nil,
		unlockLevel = skill2Lock,
	})
	local dodgeSnap = DiabloHudRules.computeSkillSlot({
		slotId = "Dodge",
		cooldownRemainingSec = Hud.cooldownRemaining(fsmState.dodgeCooldownEnd),
		cooldownTotalSec = Hud.scaledCooldown(config.baseDodgeCooldownSec, config.modifiers.dodgeCooldownMult),
		isUnlocked = true,
	})
	if bar ~= nil then
		bar:setSkillSlot(special)
		bar:setSkillSlot(skill1Snap)
		bar:setSkillSlot(skill2Snap)
		bar:setSkillSlot(dodgeSnap)
	end
	local glow = UITheme.color(UIThemeTokens.getWeaponEnergyOrbPalette(weaponType).glow)
	Hud.paintTouchSlot("Special", special, special.isSpecialFull, glow)
	Hud.paintTouchSlot("Skill1", skill1Snap, false, glow)
	Hud.paintTouchSlot("Skill2", skill2Snap, false, glow)
	Hud.paintTouchSlot("Dodge", dodgeSnap, false, glow)
	Hud.showVariant(touchSpecial, if special.isSpecialFull then "Reward" else C.SKILLS[1].variant)
	Hud.showVariant(touchSkill1, if skill1Lock ~= nil then "Neutral" else C.SKILLS[2].variant)
	Hud.showVariant(touchSkill2, if skill2Lock ~= nil then "Neutral" else C.SKILLS[3].variant)
	Hud.showVariant(dodgeButton, if dodgeSnap.cooldownRatio > 0 then "Neutral" else "Action")
	local touchLocks = Hud.touchLockLabels
	if touchLocks ~= nil then
		Hud.showLock(touchLocks.Skill1, nil)
		Hud.showLock(touchLocks.Skill2, nil)
	end
	local skill1Attr = player:GetAttribute("Skill1Unlocked")
	local skill2Attr = player:GetAttribute("Skill2Unlocked")
	if type(skill1Attr) == "boolean" or type(skill2Attr) == "boolean" then
		local nextUnlocks: DiabloHudRules.SkillUnlockMap = {
			Skill1 = skill1Lock == nil,
			Skill2 = skill2Lock == nil,
		}
		local prevUnlocks: DiabloHudRules.SkillUnlockMap? = Hud.prevSkillUnlocks
		local unlockedNow = DiabloHudRules.detectSkillUnlockTransitions(prevUnlocks, nextUnlocks)
		Hud.prevSkillUnlocks = nextUnlocks
		if #unlockedNow > 0 then
			SoundManager.playCue("SkillUnlock")
			local reducedVfx = ClientSettingsStore.get().reducedVfx
			for _, slotId in unlockedNow do
				if bar ~= nil then
					bar:playSkillUnlockFx(slotId, reducedVfx)
				end
				Hud.playTouchUnlockFx(slotId, reducedVfx)
			end
		end
	end
end

function Hud.applyInputMode(mode: InputMode.Mode)
	local fullSafe = player:GetAttribute("FullSafeModalOpen") == true
	touchPad.Visible = mode == "Touch" and not fullSafe
	Hud.syncDefaultTouchJump(mode == "Touch")
	local bar = Hud.diablo
	if bar ~= nil then
		bar:setInputMode(mode)
		bar.root.Visible = not fullSafe
	end
	Hud.placeStatusChips()
end

local stopInputMode = InputMode.onChanged(Hud.applyInputMode)
Hud.track(player:GetAttributeChangedSignal("FullSafeModalOpen"):Connect(function()
	Hud.applyInputMode(InputMode.get())
	Hud.refreshShield()
	Hud.refreshShrineBuff()
end))
Hud.applyInputMode(InputMode.get())
if playerGui:FindFirstChild("TouchGui") ~= nil then
	Hud.bindTouchGui(playerGui:FindFirstChild("TouchGui") :: Instance)
end
Hud.track(playerGui.ChildAdded:Connect(function(child: Instance)
	if child.Name == "TouchGui" then
		Hud.bindTouchGui(child)
	end
end))
Hud.watchHudAttribute("Skill1Unlocked", Hud.updateHud)
Hud.watchHudAttribute("Skill2Unlocked", Hud.updateHud)
Hud.refreshTouchLabels()
Hud.updateHud()

local stopLocale = Localization.onChanged(function()
	Hud.refreshTouchLabels()
	Hud.updateHud()
	Hud.refreshShield()
	Hud.refreshShrineBuff()
end)

-- Slows the active clip to hitstop.timeScale (meaty drag on weakpoints) plus freezes FSM/movement until it ends.
applyHitstop = function(hitstop: CombatFeelRules.HitstopSpec)
	if hitstop.durationSec <= 0 then
		return
	end
	local trackPlaying = activeTrack ~= nil and activeTrack.IsPlaying
	if not trackPlaying and fsmState.phase == "Idle" and ccState.phase == "None" then
		return
	end
	if activeTrack ~= nil and trackPlaying then
		local crawlSpeed = math.clamp(hitstop.timeScale, 0, 0.35)
		activeTrack:AdjustSpeed(crawlSpeed)
		lastAppliedTrackSpeed = crawlSpeed
	end
	hitstopUntil = math.max(hitstopUntil, os.clock() + hitstop.durationSec)
	hitstopActive = true
end

function Present.triggerHitstop(event: CombatFeelRules.FeedbackEvent)
	applyHitstop(CombatFeelRules.getHitstop(event, ClientSettingsStore.get().reducedVfx))
end

function Present.triggerShake(event: CombatFeelRules.FeedbackEvent)
	CameraShakeDriver.trigger(event)
end

function Present.restoreHitstopMotion()
	hitstopActive = false
	hitstopUntil = 0
	if activeTrack ~= nil and activeTrack.IsPlaying then
		local restoredSpeed = desiredAttackTrackSpeed()
		activeTrack:AdjustSpeed(restoredSpeed)
		lastAppliedTrackSpeed = restoredSpeed
	end
end

function Present.resetCameraOffset(extra: Humanoid?)
	Present.restoreHitstopMotion()
	CameraShakeDriver.reset(extra)
end

-- Boss-kill finish slow-mo uses the spec duration as-is (never clamped to the 0.16s zone hitstop cap).
function Present.applyBossKillSlowMo(slowMo: CombatFeelRules.BossKillSlowMoSpec)
	if slowMo.durationSec <= 0 then
		return
	end
	if activeTrack ~= nil and activeTrack.IsPlaying then
		activeTrack:AdjustSpeed(slowMo.animTimeScale)
		lastAppliedTrackSpeed = slowMo.animTimeScale
	end
	hitstopUntil = math.max(hitstopUntil, os.clock() + slowMo.durationSec)
	hitstopActive = true
end

function Present.showEvadePopup(position: Vector3)
	Present.showTextPopup(position, Localization.getText(LocalizationKeys.Combat_Evaded_Popup), C.CYAN_COLOR)
end

function Present.syncCharacterAuras()
	local nowServer = Workspace:GetServerTimeNow()
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if character ~= nil then
			local untilServer = other:GetAttribute("FullChargeBuffUntilServer")
			local vfxName = other:GetAttribute("FullChargeBuffVfx")
			if
				type(untilServer) == "number"
				and untilServer == untilServer
				and nowServer < untilServer
				and type(vfxName) == "string"
				and vfxName ~= ""
			then
				VfxManager.setCharacterAura(character, vfxName)
			else
				VfxManager.setCharacterAura(character, nil)
			end
		end
	end
end

function Present.showOverdriveFeedback(body: { [string]: any })
	if body.fullChargeBuffTriggered == true then
		local mult = body.fullChargeBuffMult
		if type(mult) ~= "number" or mult ~= mult then
			mult = 1.5
		end
		Present.popupAbovePlayer(
			Localization.getText(LocalizationKeys.Combat_Overdrive_Popup, nil, { mult = string.format("%.2g", mult) }),
			C.GOLD_COLOR
		)
		CameraShakeDriver.triggerFovPunch("Medium")
	end
	if body.isOverdriveFinish == true then
		Present.popupAbovePlayer(Localization.getText(LocalizationKeys.Combat_OverdriveFinish_Popup), C.CRIMSON_COLOR)
		CameraShakeDriver.triggerPreset("Ultra")
		CameraShakeDriver.triggerFovPunch("Ultra")
	end
end

function Present.applySkill1SoftStop(rootPart: BasePart?, liveBoss: Model?, liveBossRoot: BasePart?, dt: number)
	if rootPart == nil or liveBoss == nil or liveBossRoot == nil or dt <= 0 then
		return
	end
	if fsmState.phase ~= "Attacking" or fsmState.activeMove ~= "Skill1" then
		return
	end
	local dx = liveBossRoot.Position.X - rootPart.Position.X
	local dz = liveBossRoot.Position.Z - rootPart.Position.Z
	local facingX = fsmState.facing.x
	local facingZ = fsmState.facing.z
	local facingMag = math.sqrt(facingX * facingX + facingZ * facingZ)
	if facingMag <= 1e-4 then
		return
	end
	facingX /= facingMag
	facingZ /= facingMag
	local forward = dx * facingX + dz * facingZ
	local lateral = math.abs(dx * -facingZ + dz * facingX)
	if lateral > 10 or forward <= 0 then
		return
	end
	local velocity = rootPart.AssemblyLinearVelocity
	local desiredDist = math.sqrt(velocity.X * velocity.X + velocity.Z * velocity.Z) * dt
	local stopMargin = math.max(5.5, Present.readBossCoreRadius(liveBoss) + 1.5)
	local allowed = CombatFeelRules.computeSoftStopMoveDist(desiredDist, forward, stopMargin)
	if desiredDist > 1e-4 and allowed < desiredDist then
		local scale = allowed / desiredDist
		rootPart.AssemblyLinearVelocity = Vector3.new(velocity.X * scale, velocity.Y, velocity.Z * scale)
	end
end

local function onHitBroadcast(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local body = payload :: { [string]: any }
	if body.event == "Lifesteal" then
		local amount = body.amount
		if
			body.attackerUserId == player.UserId
			and type(amount) == "number"
			and amount == amount
			and amount > 0
			and amount < math.huge
		then
			Present.popupAbovePlayer(
				Localization.getText(LocalizationKeys.Combat_Lifesteal_Popup, nil, {
					amount = tostring(math.floor(amount + 0.5)),
				}),
				C.CRIMSON_COLOR
			)
		end
		return
	end
	if body.event == "FieldKillCooldown" then
		local reduceSec = body.reduceSec
		if
			body.attackerUserId == player.UserId
			and type(reduceSec) == "number"
			and reduceSec == reduceSec
			and reduceSec > 0
		then
			fsmState = CombatActionFSM.reduceSkillCooldowns(fsmState, reduceSec)
		end
		return
	end
	local settings = ClientSettingsStore.get()
	local isLocalAttacker = body.attackerUserId == player.UserId
	local isLocalDefender = body.targetUserId == player.UserId
	if body.evaded == true then
		local x = readFinite(body.x)
		local y = readFinite(body.y)
		local z = readFinite(body.z)
		if x ~= nil and y ~= nil and z ~= nil and settings.showDamageText then
			Present.showEvadePopup(Vector3.new(x, y, z))
		end
		if isLocalAttacker or isLocalDefender then
			SoundManager.playCue("Evade")
			Present.triggerShake("PvpEvade")
		end
		return
	end
	local x = readFinite(body.x)
	local y = readFinite(body.y)
	local z = readFinite(body.z)
	local damage = readFinite(body.damage)
	if x == nil or y == nil or z == nil or damage == nil then
		return
	end
	local position = Vector3.new(x, y, z)
	local isCrit = body.isCritical == true
	local isHeavyHit = body.isMaxChargeOrSpecial == true
		or (
			isLocalAttacker
			and CombatFeelRules.isFullChargeOrSpecial(
				if type(body.moveSlot) == "string" then body.moveSlot else nil,
				weaponType
			)
		)
	local popupStyle = CombatFeelRules.resolveDamagePopupTier(
		body.isWeakTail == true or body.isWeakPoint == true,
		isCrit,
		body.isBurstWindow == true,
		isHeavyHit
	)
	if damage > 0 and settings.showDamageText then
		Present.showDamage(position, damage, popupStyle)
	end
	local function tierHitstop(base: CombatFeelRules.HitstopSpec)
		applyHitstop(CombatFeelRules.boostHitstop(base, popupStyle.hitstopBoostSec, settings.reducedVfx))
	end
	local hitCFrame = CFrame.new(position)
	local brokenPartId: string? = if type(body.brokenPartId) == "string" and body.brokenPartId ~= ""
		then body.brokenPartId
		else nil
	local isPartBreak = brokenPartId ~= nil
	local staggered = body.triggeredPartBreakStagger == true
	local alreadyPredicted = false
	if isLocalAttacker and predictedHitPending > 0 and os.clock() <= predictedHitExpireAt then
		predictedHitPending -= 1
		alreadyPredicted = true
	end
	local fieldImpact: CombatFeelRules.FieldImpactDecision? = nil
	local impactNow = os.clock()
	if body.isFieldMob == true and isLocalAttacker and damage > 0 then
		fieldImpact = CombatFeelRules.fieldImpactDecision(
			impactNow,
			if isCrit then audioState.lastFieldCritCueAt else audioState.lastFieldCueAt,
			if isCrit then audioState.lastFieldCritSparkAt else audioState.lastFieldSparkAt,
			isCrit,
			settings.reducedVfx
		)
	end
	if damage > 0 and (not alreadyPredicted or isPartBreak or isCrit) and (fieldImpact == nil or fieldImpact.spark) then
		local spawned =
			VfxManager.playAt(VfxContractRules.resolveHitVfx(isCrit, body.isWeakPoint == true, isPartBreak), hitCFrame)
		if spawned and fieldImpact then
			audioState.lastFieldSparkAt = impactNow
			if isCrit then
				audioState.lastFieldCritSparkAt = impactNow
			end
		end
	end
	if brokenPartId ~= nil then
		-- Restraint seal shatters: style-specific burst on top of the generic PartBreak impact.
		local sealVfx = C.SEAL_SHATTER_VFX[brokenPartId]
		if sealVfx ~= nil then
			VfxManager.playAt(sealVfx, hitCFrame)
		end
		SoundManager.playCue("BossPartBreak", { position = position })
		if settings.showDamageText then
			local keyName = C.PART_NAME_KEYS[brokenPartId]
			local sealBroken = Localization.getText(LocalizationKeys.Boss_Phase_PartBreak)
			local label = if keyName ~= nil
				then string.format("%s %s", Localization.getText(keyName), sealBroken)
				else sealBroken
			Present.showTextPopup(position + Vector3.new(0, 2.2, 0), label, C.AMBER_COLOR)
		end
	end
	if damage > 0 and isLocalAttacker then
		local ownPlot, dummy = findOwnDummyPlot()
		if dummy ~= nil and (dummy.Position - position).Magnitude <= C.DUMMY_HIT_VFX_RADIUS then
			VfxManager.playAt("VFX_Dummy_HitSpark", hitCFrame)
			Hud.playDummyTierVfx(ownPlot, dummy.Position)
		end
	end
	local event: CombatFeelRules.FeedbackEvent = if isCrit then "CritHit" else "NormalHit"
	local moveSlot = body.moveSlot
	local isDummyTarget = body.targetKind == "Dummy"
	local hitZone: string? = if body.isWeakPoint == true then "Weak" else nil
	local isBroken = brokenPartId ~= nil
	local cue: CombatFeelRules.SfxCueId = CombatFeelRules.resolveHitImpactCue(
		if isDummyTarget then "Dummy" else nil,
		isCrit,
		if type(moveSlot) == "string" then moveSlot else nil,
		hitZone,
		isBroken
	)
	local playConfirmedSfx = if fieldImpact
		then fieldImpact.sound
		else CombatFeelRules.shouldPlayConfirmedHitSfx(
			damage,
			isLocalAttacker,
			if isDummyTarget then false else isCrit,
			audioState.lastLocalImpactAt,
			impactNow
		)
	if playConfirmedSfx then
		local played = SoundManager.playCue(cue, {
			volumeMult = if isLocalAttacker then 1.0 else 0.55,
			position = position,
		})
		if fieldImpact then
			if played then
				audioState.lastFieldCueAt = impactNow
				if isCrit then
					audioState.lastFieldCritCueAt = impactNow
				end
			end
		elseif isLocalAttacker then
			audioState.lastLocalImpactAt = os.clock()
		end
	end
	if isLocalAttacker then
		-- Per-move feel from the server (HitstopSec / CameraShakePreset); upgrades local 0ms prediction on
		-- PartBreak / Flinch / Critical without double-firing ordinary hits.
		local moveHitstop = readFinite(body.hitstopSec)
		if isPartBreak then
			-- Visceral break: heavy hitstop (never shorter than the move's own) plus Heavy / Ultra shake & FOV punch.
			local breakHitstop = math.max(C.PART_BREAK_HITSTOP_SEC, moveHitstop or 0)
			tierHitstop(CombatFeelRules.getHitstopForHitZone(breakHitstop, "Weak", false, true, settings.reducedVfx))
			local breakPreset = if staggered then "Ultra" else "Heavy"
			CameraShakeDriver.triggerPreset(breakPreset)
			CameraShakeDriver.triggerFovPunch(breakPreset)
		elseif body.triggeredFlinch == true then
			-- MHW damage stagger flinch: punchy hitstop + Heavy camera shake & FOV punch.
			local flinchHitstop = math.max(0.08, moveHitstop or 0)
			tierHitstop(CombatFeelRules.getHitstopForHitZone(flinchHitstop, "Weak", false, isCrit, settings.reducedVfx))
			CameraShakeDriver.triggerPreset("Heavy")
			CameraShakeDriver.triggerFovPunch("Heavy")
		elseif not alreadyPredicted then
			if body.isFieldMob == true then
				local capped = CombatFeelRules.resolveFieldMobHitstop(
					if moveHitstop ~= nil then moveHitstop else 0,
					loaded.fieldMobHitstopSec,
					settings.reducedVfx
				)
				applyHitstop(CombatFeelRules.getHitstopForSeconds(capped, false))
			elseif moveHitstop ~= nil then
				local zone: "Weak" | "Normal" = if body.isWeakPoint == true then "Weak" else "Normal"
				tierHitstop(CombatFeelRules.getHitstopForHitZone(moveHitstop, zone, false, isCrit, settings.reducedVfx))
			else
				tierHitstop(CombatFeelRules.getHitstop(event, settings.reducedVfx))
			end
			if type(body.cameraShakePreset) == "string" then
				CameraShakeDriver.triggerPreset(body.cameraShakePreset)
				CameraShakeDriver.triggerFovPunch(body.cameraShakePreset)
			else
				Present.triggerShake(event)
			end
		else
			if isCrit then
				-- Upgrade local hit with extra crit punch when server confirms a critical strike.
				CameraShakeDriver.triggerFovPunch("Medium")
			end
			if damage > 0 then
				-- Prediction already played the base hitstop, so only the tier boost is added here.
				tierHitstop({ durationSec = math.max(0, hitstopUntil - os.clock()), timeScale = 0.12 })
			end
		end
		if damage > 0 and popupStyle.fovPunchPreset ~= "None" then
			CameraShakeDriver.triggerFovPunch(popupStyle.fovPunchPreset)
		end
	end
	if isLocalAttacker then
		Present.showOverdriveFeedback(body)
	end
	if isLocalDefender then
		Present.triggerShake("PlayerDamaged")
		SoundManager.playCue("PlayerDamaged")
	end
	local skipNormalPredictedFlash = alreadyPredicted
		and isLocalAttacker
		and not isPartBreak
		and not isCrit
		and body.isWeakPoint ~= true
	if body.isFieldMob ~= true and not skipNormalPredictedFlash then
		local flashBoss, flashRoot = findLiveBoss(position)
		if flashBoss ~= nil and flashRoot ~= nil and (flashRoot.Position - position).Magnitude <= 26 then
			VfxManager.flashModel(
				flashBoss,
				VfxContractRules.resolveHitFlashSpec(isCrit, body.isWeakPoint == true, isPartBreak, settings.reducedVfx)
			)
		end
	end
	if body.bossKilled == true then
		local _, witnessRoot = currentBody()
		local isNearbyWitness = isLocalAttacker
		if not isNearbyWitness and witnessRoot ~= nil then
			isNearbyWitness = (witnessRoot.Position - position).Magnitude <= 90
		end
		if isNearbyWitness then
			local slowMo = CombatFeelRules.getBossKillSlowMo(settings.reducedVfx)
			Present.applyBossKillSlowMo(slowMo)
			CameraShakeDriver.triggerPreset(slowMo.shakePreset)
			CameraShakeDriver.triggerFovPunch(slowMo.shakePreset)
			SoundManager.playCue("BossPartBreak", { position = position, volumeMult = 1.15 })
		end
	end
end

local ccClipShown = ""

local function ccImpactTypeFor(body: { [string]: any }): CombatCcRules.ImpactType
	local impactType = body.impactType
	if
		impactType == "Flinch"
		or impactType == "Knockback"
		or impactType == "Launch"
		or impactType == "Knockdown"
		or impactType == "RoarStun"
		or impactType == "Stun"
	then
		return impactType :: CombatCcRules.ImpactType
	end
	local phase = body.phase
	if phase == "Launched" then
		return "Launch"
	elseif phase == "KnockedDown" then
		return "Knockdown"
	elseif phase == "Knockback" then
		return "Knockback"
	elseif phase == "Stunned" then
		return "Stun"
	elseif phase == "RoarStun" then
		return "RoarStun"
	end
	return "Flinch"
end

-- Server-authoritative boss impact on this player: evade / super-armor popups or a mirrored CC state.
local function onCcEvent(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local body = payload :: { [string]: any }
	local settings = ClientSettingsStore.get()
	if body.justDodged == true then
		local _, hitRoot = currentBody()
		local perfect = body.triggerBlockableVuln == true
		local spec = CombatFeelRules.resolveJustDodgeFeedbackSpec(perfect, settings.reducedVfx)
		if hitRoot ~= nil then
			VfxManager.playAt("VFX_JustDodge_Flash", hitRoot.CFrame)
			VfxManager.playChargePulse(hitRoot.Position, {
				stage = if perfect then 3 else 2,
				color = spec.colorRgb,
				durationSec = 0.45,
				sparkCount = spec.sparkCount,
				ringDiameter = spec.ringDiameter,
				essential = true,
			})
		end
		if settings.showDamageText then
			Present.showJustDodgeCallout(spec)
		end
		applyHitstop(CombatFeelRules.getHitstopForSeconds(spec.hitstopSec, false))
		CameraShakeDriver.triggerPreset(spec.shakePreset)
		CameraShakeDriver.triggerFovPunch(spec.fovPunchPreset)
		SoundManager.playCue("Evade", { volumeMult = spec.volumeMult })
		local nextGauge = readFinite(body.nextGauge)
		if nextGauge ~= nil then
			fsmState = CombatActionFSM.syncGaugeFromServer(fsmState, config, nextGauge)
		end
		return
	end
	if body.evaded == true then
		Present.popupAbovePlayer(Localization.getText(LocalizationKeys.Combat_Evaded_Popup), C.CYAN_COLOR)
		SoundManager.playCue("Evade")
		return
	end
	if body.damageOnly == true then
		-- Boss basic attacks show lightweight hit VFX/SFX, subtle shake/hitstop, and damage popup without interrupting attacks or applying knockback.
		-- Ground DoT / residual ticks stay non-disruptive (no shake/hitstop/interrupt) while still showing damage numbers.
		local dmg = readFinite(body.appliedDamage)
		local hitCue = FieldShotRules.damageSound(readFinite(body.fieldWeaponId))
		-- Each ranged weapon has a dedicated sound budget, independent of the shared flash.
		if hitCue and dmg and dmg > 0 then
			SoundManager.playCue(hitCue)
		end
		if body.playHitVfx == true then
			local basicPreset = if type(body.cameraShakePreset) == "string" then body.cameraShakePreset else "None"
			if basicPreset ~= "None" then
				CameraShakeDriver.triggerPreset(basicPreset)
			end
			local basicHitstop = CombatFeelRules.getHitstopForSeconds(readFinite(body.hitstopSec), settings.reducedVfx)
			if basicHitstop.durationSec > 0 then
				applyHitstop(basicHitstop)
			end
			if not hitCue then
				SoundManager.playCue("PlayerDamaged")
			end
			Present.flashCharge(C.CRIMSON_COLOR)
			local _, hitRoot = currentBody()
			if hitRoot ~= nil then
				VfxManager.playAt("VFX_Player_Hit", hitRoot.CFrame)
			end
		end

		if dmg ~= nil and dmg > 0 then
			Present.popupAbovePlayer("-" .. tostring(math.max(1, math.floor(dmg + 0.5))), C.CRIMSON_COLOR)
		end
		return
	end
	local preset = if type(body.cameraShakePreset) == "string" then body.cameraShakePreset else "Medium"
	local hitstop = CombatFeelRules.getHitstopForSeconds(readFinite(body.hitstopSec), settings.reducedVfx)
	local dmg = readFinite(body.appliedDamage)
	if body.resistedBySuperArmor == true then
		Present.popupAbovePlayer(Localization.getText(LocalizationKeys.Combat_SuperArmor_Popup), C.AMBER_COLOR)
		if dmg ~= nil and dmg > 0 then
			local _, armorRoot = currentBody()
			if armorRoot ~= nil then
				Present.showTextPopup(
					armorRoot.Position + Vector3.new(0, 5.4, 0),
					"-" .. tostring(math.max(1, math.floor(dmg + 0.5))),
					C.CRIMSON_COLOR
				)
			end
		end
		CameraShakeDriver.triggerPreset(preset)
		SoundManager.playCue("PlayerDamaged")
		applyHitstop(hitstop)
		return
	end
	if dmg ~= nil and dmg > 0 then
		Present.popupAbovePlayer("-" .. tostring(math.max(1, math.floor(dmg + 0.5))), C.CRIMSON_COLOR)
	end
	CameraShakeDriver.triggerPreset(preset)
	SoundManager.playCue("PlayerDamaged")
	local _, hitRoot = currentBody()
	if hitRoot ~= nil then
		VfxManager.playAt("VFX_Player_Hit", hitRoot.CFrame)
	end
	if body.interruptedAction ~= true then
		return
	end
	local outcome = CombatCcRules.applyImpact(CombatCcRules.createNone(), {
		impactType = ccImpactTypeFor(body),
		rawDamage = readFinite(body.appliedDamage) or 0,
		impactDir = { x = readFinite(body.impactDirX) or 0, z = readFinite(body.impactDirZ) or 1 },
		knockbackDist = readFinite(body.knockbackDist),
		launchHeight = readFinite(body.launchHeight),
		downDurationSec = readFinite(body.downDurationSec),
		stunDurationSec = readFinite(body.stunDurationSec),
	})
	if not outcome.interruptedAction then
		return
	end
	ccState = outcome.state
	local _, bodyRoot = currentBody()
	ccGroundY = if bodyRoot ~= nil then bodyRoot.Position.Y else 0
	if bodyRoot ~= nil and ccState.phase == "Launched" then
		VfxManager.playAt("VFX_Player_LaunchDust", bodyRoot.CFrame)
	end
	forceIdleCombat()
	ccClipShown = ccState.animClipName
	playClip(ccClipShown, nil)
	applyHitstop(hitstop)
end

Hud.track(combatHits.OnClientEvent:Connect(onHitBroadcast))
if ccRemote ~= nil then
	Hud.track(ccRemote.OnClientEvent:Connect(onCcEvent))
end
Hud.track(player:GetAttributeChangedSignal("CarryingCage"):Connect(interruptAttackForCarry))
Hud.track(player:GetAttributeChangedSignal("DummyAutoSwingSerial"):Connect(playDummyAutoSwing))
Hud.track(player:GetAttributeChangedSignal("CombatGauge"):Connect(applyServerCombatGauge))
applyServerCombatGauge()

Hud.track(player:GetAttributeChangedSignal("BossDowned"):Connect(function()
	if player:GetAttribute("BossDowned") == true then
		attackHeld = false
		chargeArmed = false
		pressConsumed = false
		heldInput = nil
	end
	local humanoid = currentBody()
	if humanoid ~= nil then
		Hud.pushHealth(humanoid)
	end
end))

Hud.track(UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if player:GetAttribute("InputLockedByCutscene") == true or player:GetAttribute("BossDowned") == true then
		return
	end
	if gameProcessed or UserInputService:GetFocusedTextBox() ~= nil then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		beginAttack(input)
		return
	end
	if input.KeyCode == Enum.KeyCode.Q then
		submit("Special")
	elseif input.KeyCode == Enum.KeyCode.E then
		submit("Skill1")
	elseif input.KeyCode == Enum.KeyCode.R then
		submit("Skill2")
	end
end))

Hud.track(UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or (heldInput ~= nil and input == heldInput) then
		releaseAttack()
	end
end))

ContextActionService:BindActionAtPriority(
	"WildHunterCombatDodge",
	function(_actionName: string, state: Enum.UserInputState, _input: InputObject)
		if player:GetAttribute("InputLockedByCutscene") == true or player:GetAttribute("BossDowned") == true then
			return Enum.ContextActionResult.Sink
		end
		if player:GetAttribute("DummyAutoTraining") == true then
			return Enum.ContextActionResult.Pass
		end
		if UserInputService:GetFocusedTextBox() ~= nil then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			submitDodge()
		end
		return Enum.ContextActionResult.Sink
	end,
	false,
	Enum.ContextActionPriority.High.Value,
	Enum.KeyCode.LeftShift
)

-- Hides the local weapon during the Boss KO cutscene and restores each saved value afterward.
Present.koWeapon = {
	active = false,
	dismissed = false,
	character = nil :: Model?,
	origin = Vector3.zero,
	floor = nil :: any,
	saved = {} :: { [Instance]: number },
	effects = {} :: { [Instance]: boolean },
}

function Present.isKoCutsceneActive(): boolean
	if player:GetAttribute("BossCutsceneActive") ~= true then
		return false
	end
	-- BossCutsceneActive covers both shots; only the defeat shot builds this banner.
	local overlay = playerGui:FindFirstChild("WildHunterBossCutscene")
	return overlay ~= nil and overlay:FindFirstChild("DefeatBanner", true) ~= nil
end

function Present.restoreKoWeapon()
	local state = Present.koWeapon
	for item, value in state.saved do
		if item.Parent ~= nil then
			(item :: any).LocalTransparencyModifier = value
		end
	end
	for item, enabled in state.effects do
		if item.Parent ~= nil then
			(item :: any).Enabled = enabled
		end
	end
	table.clear(state.saved)
	table.clear(state.effects)
	state.active = false
	state.character = nil
end

function Present.dismissKoWeapon()
	if Present.koWeapon.active then
		Present.koWeapon.dismissed = true
	end
	Present.restoreKoWeapon()
end

function Present.stepKoWeapon(rootPart: BasePart?)
	local state = Present.koWeapon
	if not Present.isKoCutsceneActive() then
		state.dismissed = false
		if state.active then
			Present.restoreKoWeapon()
		end
		return
	end
	if state.dismissed then
		return
	end
	local character = player.Character
	local floor = player:GetAttribute("ActiveDungeonFloor")
	if not state.active then
		if character == nil or rootPart == nil then
			return
		end
		state.active = true
		state.character = character
		state.origin = rootPart.Position
		state.floor = floor
	elseif
		character ~= state.character
		or rootPart == nil
		or floor ~= state.floor
		or (rootPart.Position - state.origin).Magnitude > C.KO_WEAPON_TELEPORT_STUDS
	then
		Present.dismissKoWeapon()
		return
	end
	local weapon = if character ~= nil then character:FindFirstChild("EquippedWeapon") else nil
	if weapon == nil then
		return
	end
	-- Re-applied every frame so late-replicated parts hide too and camera fading cannot undo it.
	for _, item in weapon:GetDescendants() do
		if item:IsA("BasePart") or item:IsA("Decal") then
			local surface = item :: any
			if state.saved[item] == nil then
				state.saved[item] = surface.LocalTransparencyModifier
			end
			surface.LocalTransparencyModifier = 1
		elseif item:IsA("ParticleEmitter") or item:IsA("Beam") or item:IsA("Light") then
			local effect = item :: any
			if state.effects[item] == nil then
				state.effects[item] = effect.Enabled
			end
			effect.Enabled = false
		end
	end
end

Hud.track(player:GetAttributeChangedSignal("BossCutsceneActive"):Connect(function()
	if player:GetAttribute("BossCutsceneActive") ~= true then
		Present.koWeapon.dismissed = false
		Present.restoreKoWeapon()
	end
end))
Hud.track(player.CharacterRemoving:Connect(function()
	Present.dismissKoWeapon()
	Present.hideJustDodgeCallout()
	Present.resetFieldImpactState()
end))

Hud.track(player.CharacterAdded:Connect(function(character: Model)
	Present.dismissKoWeapon()
	VfxManager.setCharacterAura(character, nil)
	Present.jumpLocked = false
	stopTrack()
	stopCarryTrack()
	stopStanceTrack(0)
	markerIFrame = false
	shownIFrame = false
	if iframeHighlight ~= nil then
		iframeHighlight:Destroy()
		iframeHighlight = nil
	end
	if superArmorHighlight ~= nil then
		superArmorHighlight:Destroy()
		superArmorHighlight = nil
	end
	if flashHighlight ~= nil then
		flashHighlight:Destroy()
		flashHighlight = nil
	end
	shownSuperArmor = false
	flashUntil = 0
	ccState = CombatCcRules.createNone()
	ccClipShown = ""
	Present.clearStunDizzy()
	forceIdleCombat()
	audioState.observedBossModel = nil
	audioState.lastObservedBossMarkerSeq = 0
	Present.resetFieldImpactState()
	gaugeSync.graceArmed = false
	gaugeSync.specialGraceUntil = 0
	applyServerCombatGauge()
	Present.resetCameraOffset(character:FindFirstChildOfClass("Humanoid"))
	Hud.bindShieldCharacter(character)
	Hud.bindHealthCharacter(character)
end))
if player.Character ~= nil then
	Hud.bindShieldCharacter(player.Character)
	Hud.bindHealthCharacter(player.Character)
end

function Present.readBossCoreRadius(boss: Model): number
	local attribute = boss:GetAttribute("BossCoreRadius")
	if type(attribute) == "number" and attribute == attribute and attribute > 0 and attribute < math.huge then
		return attribute
	end
	return C.FALLBACK_BOSS_CORE_RADIUS
end

function Present.applyBossFade(alpha: number)
	local index = 1
	local parts = bossFadeParts
	while index <= #parts do
		local part = parts[index]
		if part.Parent == nil then
			table.remove(parts, index)
		else
			part.LocalTransparencyModifier = alpha
			index += 1
		end
	end
	bossFadeAlpha = alpha
end

function Present.resetBossCameraFade()
	if bossFadeModel ~= nil then
		Present.applyBossFade(0)
	end
	bossFadeModel = nil
	table.clear(bossFadeParts)
	bossFadeAlpha = 0
	bossUpperTorso = nil
	bossHead = nil
	Present.bossRigDesc = nil
end

function Present.collectBossFadeParts(boss: Model)
	table.clear(bossFadeParts)
	for _, descendant in boss:GetDescendants() do
		-- Invisible hitboxes/root keep their own transparency; only visible body surfaces fade.
		if descendant:IsA("BasePart") and descendant.Transparency < 0.99 then
			table.insert(bossFadeParts, descendant)
		end
	end
	local upper = boss:FindFirstChild("UpperTorso", true)
	bossUpperTorso = if upper ~= nil and upper:IsA("BasePart") then upper else nil
	local head = boss:FindFirstChild("Head", true)
	bossHead = if head ~= nil and head:IsA("BasePart") then head else nil
	Present.bossRigDesc = boss:FindFirstChildOfClass("HumanoidRigDescription")
	bossFadeRebuildAt = os.clock() + C.BOSS_FADE_REBUILD_SEC
end

local function liveBossPart(part: BasePart?): BasePart?
	if part ~= nil and part.Parent ~= nil then
		return part
	end
	return nil
end

local function writeFadeSphere(index: number, part: BasePart, partRadius: number)
	local sphere = bossFadeSpheres[index]
	local pos = part.Position
	sphere.x = pos.X
	sphere.y = pos.Y
	sphere.z = pos.Z
	sphere.innerRadius = partRadius * 0.95
	sphere.outerRadius = partRadius * 1.65
end

function Present.writeFadeSphereAt(index: number, pos: Vector3, partRadius: number)
	local sphere = bossFadeSpheres[index]
	sphere.x = pos.X
	sphere.y = pos.Y
	sphere.z = pos.Z
	sphere.innerRadius = partRadius * 0.95
	sphere.outerRadius = partRadius * 1.65
end

function Present.rigBonePosition(bone: Instance?): Vector3?
	if bone ~= nil and bone:IsA("Bone") then
		return bone.TransformedWorldCFrame.Position
	end
	return nil
end

-- Fades the boss body when the camera enters its torso core so players never see the hollow interior.
function Present.updateBossCameraFade(boss: Model?, bossRoot: BasePart?)
	if boss == nil or bossRoot == nil then
		Present.resetBossCameraFade()
		return
	end
	if boss ~= bossFadeModel then
		Present.resetBossCameraFade()
		bossFadeModel = boss
		Present.collectBossFadeParts(boss)
	elseif os.clock() >= bossFadeRebuildAt then
		Present.collectBossFadeParts(boss)
		bossFadeAlpha = -1 -- force re-apply onto newly collected parts
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local coreRadius = Present.readBossCoreRadius(boss)
	local camPos = camera.CFrame.Position
	writeFadeSphere(1, bossRoot, coreRadius)
	local sphereCount = 1
	local upper = liveBossPart(bossUpperTorso)
	if upper ~= nil then
		sphereCount += 1
		writeFadeSphere(sphereCount, upper, math.max(upper.Size.X, upper.Size.Y, upper.Size.Z) * 0.5)
	elseif Present.bossRigDesc ~= nil then
		local chestPos = Present.rigBonePosition((Present.bossRigDesc :: any).Chest)
		if chestPos ~= nil then
			sphereCount += 1
			Present.writeFadeSphereAt(sphereCount, chestPos, math.clamp(coreRadius * 0.85, 3.0, 5.2))
		end
	end
	local head = liveBossPart(bossHead)
	if head ~= nil then
		sphereCount += 1
		writeFadeSphere(sphereCount, head, math.max(head.Size.X, head.Size.Y, head.Size.Z) * 0.5)
	elseif Present.bossRigDesc ~= nil then
		local headPos = Present.rigBonePosition((Present.bossRigDesc :: any).HeadBase)
		if headPos ~= nil then
			sphereCount += 1
			Present.writeFadeSphereAt(sphereCount, headPos, 2.6)
		end
	end
	for index = sphereCount + 1, #bossFadeSpheres do
		local unused = bossFadeSpheres[index]
		unused.outerRadius = 0
	end
	local alpha = BossPoseRules.resolveMultiPointCameraFadeAlpha(camPos.X, camPos.Y, camPos.Z, bossFadeSpheres)
	if alpha ~= bossFadeAlpha then
		Present.applyBossFade(alpha)
	end
end

-- Hard multi-circle XZ barrier. Runs during CC, lets dodge rolls pass through; never changes Y or rotation.
function Present.applyBossSoftBody(
	humanoid: Humanoid?,
	rootPart: BasePart?,
	boss: Model?,
	bossRoot: BasePart?,
	dt: number
)
	if humanoid == nil or rootPart == nil or boss == nil or bossRoot == nil then
		return
	end
	if humanoid.Health <= 0 or rootPart.Anchored then
		return
	end
	local rootPos = rootPart.Position
	local bossPos = bossRoot.Position
	if math.abs(rootPos.Y - bossPos.Y) > C.BOSS_SOFT_BODY_MAX_DY then
		return
	end
	local _ = dt
	local rootCircle = bossPushCircles[1]
	rootCircle.x = bossPos.X
	rootCircle.z = bossPos.Z
	rootCircle.radius = math.max(3.0, Present.readBossCoreRadius(boss))
	local circleCount = 1
	local upper = liveBossPart(bossUpperTorso)
	if upper ~= nil then
		circleCount += 1
		local torsoCircle = bossPushCircles[circleCount]
		local torsoPos = upper.Position
		torsoCircle.x = torsoPos.X
		torsoCircle.z = torsoPos.Z
		torsoCircle.radius = math.clamp(math.max(upper.Size.X, upper.Size.Z) * 0.5 + 0.7, 3.0, 5.8)
	elseif Present.bossRigDesc ~= nil then
		local chestPos = Present.rigBonePosition((Present.bossRigDesc :: any).Chest)
		if chestPos ~= nil then
			circleCount += 1
			local torsoCircle = bossPushCircles[circleCount]
			torsoCircle.x = chestPos.X
			torsoCircle.z = chestPos.Z
			torsoCircle.radius = math.clamp(Present.readBossCoreRadius(boss) * 0.85, 3.0, 5.2)
		end
	end
	local head = liveBossPart(bossHead)
	if head ~= nil and head.Position.Y <= rootPos.Y + 5.5 then
		circleCount += 1
		local headCircle = bossPushCircles[circleCount]
		local headPos = head.Position
		headCircle.x = headPos.X
		headCircle.z = headPos.Z
		headCircle.radius = math.clamp(math.max(head.Size.X, head.Size.Z) * 0.5 + 0.5, 2.5, 4.2)
	elseif Present.bossRigDesc ~= nil then
		local headPos = Present.rigBonePosition((Present.bossRigDesc :: any).HeadBase)
		if headPos ~= nil and headPos.Y <= rootPos.Y + 5.5 then
			circleCount += 1
			local headCircle = bossPushCircles[circleCount]
			headCircle.x = headPos.X
			headCircle.z = headPos.Z
			headCircle.radius = 2.6
		end
	end
	for index = circleCount + 1, #bossPushCircles do
		bossPushCircles[index].radius = 0
	end
	local nextX, nextZ, pushed = BossPoseRules.computeMultiCirclePushout(
		rootPos.X,
		rootPos.Z,
		bossPushCircles,
		fsmState.phase == "Dodging" and ccState.phase == "None"
	)
	if not pushed then
		return
	end
	rootPart.CFrame = rootPart.CFrame + Vector3.new(nextX - rootPos.X, 0, nextZ - rootPos.Z)
	local nearestX = bossPos.X
	local nearestZ = bossPos.Z
	local nearestDist = math.huge
	for index = 1, circleCount do
		local circle = bossPushCircles[index]
		local dx = rootPos.X - circle.x
		local dz = rootPos.Z - circle.z
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist < circle.radius and dist < nearestDist then
			nearestDist = dist
			nearestX = circle.x
			nearestZ = circle.z
		end
	end
	local velocity = rootPart.AssemblyLinearVelocity
	local vx, vz = BossPoseRules.stripInwardVelocity(velocity.X, velocity.Z, nextX, nextZ, nearestX, nearestZ)
	rootPart.AssemblyLinearVelocity = Vector3.new(vx, velocity.Y, vz)
end

-- One table so this LocalScript stays under Luau's 200 local-register limit.
local autoCombo: {
	slots: { CombatActionFSM.MoveSlot },
	index: number,
	weapon: CombatActionFSM.WeaponType?,
	active: boolean,
	elapsed: number,
	hitFired: boolean,
} =
	{
		slots = { "Normal1", "Normal2", "Normal3" },
		index = 1,
		weapon = nil,
		active = false,
		elapsed = 0,
		hitFired = false,
	}

local function resetAutoCombo()
	autoCombo.index = 1
	autoCombo.active = false
	autoCombo.elapsed = 0
	autoCombo.hitFired = false
end

local function fireAutoDummyStrike(_move: CombatActionFSM.MoveConfig, plot: Model?, dummyPos: Vector3)
	if autoCombo.hitFired then
		return
	end
	autoCombo.hitFired = true
	local cue: CombatFeelRules.SfxCueId = CombatFeelRules.resolveHitImpactCue("Dummy", false, nil, nil, false)
	SoundManager.playCue(cue, { position = dummyPos })
	VfxManager.playAt("VFX_Dummy_HitSpark", CFrame.new(dummyPos + Vector3.new(0, 1.2, 0)))
	Hud.playDummyTierVfx(plot, dummyPos)
	bumpDummyReact()
end

local function stepDummyAutoCombo(dt: number)
	if player:GetAttribute("DummyAutoTraining") ~= true or isCarryingCage() then
		if autoCombo.active or autoCombo.weapon ~= nil then
			resetAutoCombo()
			autoCombo.weapon = nil
			stopTrack()
		end
		return
	end
	if autoCombo.weapon ~= weaponType then
		autoCombo.weapon = weaponType
		resetAutoCombo()
	end
	local slot = autoCombo.slots[autoCombo.index]
	local move = config.moves[slot]
	if move == nil then
		return
	end
	local speed = attackSpeedMult() * Hud.dummyAnimSpeedMult
	if speed < 0.05 then
		speed = 0.05
	end
	if not autoCombo.active then
		autoCombo.active = true
		autoCombo.elapsed = 0
		autoCombo.hitFired = false
		playClip(move.animClipName, nil, move.recoveryEndSec, speed, 6.0)
	end
	local stepDt = dt
	if stepDt ~= stepDt or stepDt < 0 then
		stepDt = 0
	elseif stepDt > 0.1 then
		stepDt = 0.1
	end
	autoCombo.elapsed += stepDt
	local hitAt = math.max(0, move.hitStartSec) / speed
	local recoveryAt = math.max(hitAt, math.max(move.recoveryEndSec, 0.05) / speed)
	local advanceAt = recoveryAt
	if move.comboWindowSec > 0 then
		advanceAt = math.max(hitAt, move.comboWindowSec / speed)
	end
	if advanceAt <= 0 then
		advanceAt = 0.05
	end
	local plot, dummy = findOwnDummyPlot()
	local dummyPos = if dummy ~= nil then dummy.Position else nil
	-- Item 1: Do not play weapon swing SFX when striking the Training Dummy.
	if dummyPos ~= nil and autoCombo.elapsed >= hitAt then
		fireAutoDummyStrike(move, plot, dummyPos)
	end
	if autoCombo.elapsed >= advanceAt then
		autoCombo.index = (autoCombo.index % 3) + 1
		autoCombo.active = false
	end
end

Hud.track(RunService.RenderStepped:Connect(function(dt: number)
	Hud.applySkillTreeAttributes()
	expireSpecialGaugeGrace()
	if dt ~= dt or dt < 0 then
		dt = 0
	elseif dt > 0.1 then
		dt = 0.1
	end
	stepDummyAutoCombo(dt)
	if hitstopActive and os.clock() >= hitstopUntil then
		hitstopActive = false
		if activeTrack ~= nil and activeTrack.IsPlaying then
			local restoredSpeed = desiredAttackTrackSpeed()
			activeTrack:AdjustSpeed(restoredSpeed)
			lastAppliedTrackSpeed = restoredSpeed
		end
	end
	if flashHighlight ~= nil and flashHighlight.Enabled and os.clock() >= flashUntil then
		flashHighlight.Enabled = false
	end
	local humanoid, rootPart = currentBody()
	Present.stepKoWeapon(rootPart)
	if player:GetAttribute("InputLockedByCutscene") == true then
		attackHeld = false
		chargeArmed = false
		pressConsumed = false
		heldInput = nil
		if humanoid ~= nil then
			humanoid.WalkSpeed = 0
			humanoid.Jump = false
		end
		if rootPart ~= nil then
			local velocity = rootPart.AssemblyLinearVelocity
			rootPart.AssemblyLinearVelocity = Vector3.new(0, velocity.Y, 0)
		end
		if fsmState.phase ~= "Idle" then
			forceIdleCombat()
			fsmState.phase = "Idle"
			fsmState.activeMove = nil
			fsmState.buffered = nil
			fsmState.hitActive = false
		end
	end
	Present.syncJumpLock(humanoid)
	if attackHeld and Present.isAirborne(humanoid, rootPart) then
		attackHeld = false
		chargeArmed = false
		heldInput = nil
	end
	local liveBoss, liveBossRoot = findLiveBoss(if rootPart ~= nil then rootPart.Position else nil)
	if liveBoss ~= audioState.observedBossModel then
		audioState.observedBossModel = liveBoss
		if liveBoss ~= nil then
			local seq = liveBoss:GetAttribute("BossMarkerSeq")
			audioState.lastObservedBossMarkerSeq = if type(seq) == "number" then seq else 0
		else
			audioState.lastObservedBossMarkerSeq = 0
		end
	end
	if liveBoss ~= nil then
		local seqValue = tonumber(liveBoss:GetAttribute("BossMarkerSeq"))
		if seqValue ~= nil and seqValue > audioState.lastObservedBossMarkerSeq then
			audioState.lastObservedBossMarkerSeq = seqValue
			local markerKind = liveBoss:GetAttribute("BossLastMarker")
			local markerParam = liveBoss:GetAttribute("BossMarkerParam")
			local cue, volMult = CombatFeelRules.resolveBossMarkerCue(
				if type(markerKind) == "string" then markerKind else nil,
				if type(markerParam) == "string" then markerParam else nil
			)
			if cue ~= nil and liveBossRoot ~= nil then
				SoundManager.playCue(cue, {
					volumeMult = if volMult ~= nil then volMult else 1,
					position = liveBossRoot.Position,
				})
			end
		end
	end
	Present.updateBossCameraFade(liveBoss, liveBossRoot)
	Present.syncCharacterAuras()
	updateCarryClip(humanoid)
	updateStanceClip(humanoid)
	if hitstopActive then
		-- Hitstop: the clip is slowed above; FSM, CC and movement stepping all freeze until it ends.
		if rootPart ~= nil then
			local velocity = rootPart.AssemblyLinearVelocity
			rootPart.AssemblyLinearVelocity = Vector3.new(0, velocity.Y, 0)
		end
		CameraShakeDriver.step(dt, humanoid)
		Hud.updateHud()
		Present.updateFx(os.clock())
		return
	end
	if fsmState.phase == "Idle" and rootPart ~= nil then
		local targets, aimConfig = aimContext(rootPart)
		if aimConfig.origin ~= nil then
			local aimed = SoftAimRules.resolveAim(
				aimConfig.origin,
				desiredDirection(rootPart),
				targets,
				softAimAngle,
				softAimDist
			)
			if aimed.assisted then
				fsmState.facing = { x = aimed.dir.x, z = aimed.dir.z }
			end
		end
	end
	if attackHeld and not chargeArmed and not pressConsumed and ccState.canAct then
		if fsmState.phase == "Idle" and os.clock() - attackDownAt >= C.HOLD_SEC then
			submit("ChargeStart")
			chargeArmed = fsmState.phase == "Charging"
		end
	end
	Hud.syncEquipmentCombatConfig()
	local slotAtStart = fsmState.activeMove
	local targets, aimConfig = aimContext(rootPart)
	local stepped = CombatActionFSM.step(fsmState, config, dt, targets, aimConfig)
	fsmState = stepped.state
	processEvents(stepped.events, slotAtStart)
	advanceHitTicks()
	if
		fsmState.phase == "Attacking"
		and audioState.pendingSwingSlot ~= nil
		and audioState.swingAudioSerial ~= attackSerial
		and audioState.pendingSwingCueSec ~= nil
		and fsmState.phaseElapsed >= audioState.pendingSwingCueSec
	then
		playSwingAudio(audioState.pendingSwingSlot)
		audioState.pendingSwingSlot = nil
		audioState.pendingSwingCueSec = nil
	end
	if activeAttackClip and activeTrack ~= nil and activeTrack.IsPlaying and fsmState.phase == "Attacking" then
		local desiredSpeed = desiredAttackTrackSpeed()
		if math.abs(desiredSpeed - lastAppliedTrackSpeed) > 0.015 then
			activeTrack:AdjustSpeed(desiredSpeed)
			lastAppliedTrackSpeed = desiredSpeed
		end
		local activeSlot = fsmState.activeMove
		local activeMove = if activeSlot ~= nil then config.moves[activeSlot] else nil
		if activeMove ~= nil then
			local speed = attackSpeedMult()
			local inTrailWindow = fsmState.phaseElapsed >= (activeMove.hitStartSec / speed)
				and fsmState.phaseElapsed <= (activeMove.hitEndSec / speed)
			Present.setTrailActive(inTrailWindow)
		end
	elseif weaponTrailOn then
		Present.setTrailActive(false)
	end
	steppedIFrame = stepped.hasIFrame
	local isDodging = fsmState.phase == "Dodging"
	if isDodging ~= shownDodging then
		shownDodging = isDodging
		player:SetAttribute("CombatDodging", isDodging)
	end
	if fsmState.phase ~= "Dodging" then
		markerIFrame = false
	end
	if fsmState.phase == "Idle" then
		if not idleLatched then
			idleLatched = true
			player:SetAttribute("CombatComboReady", false)
			player:SetAttribute("CombatDodgeReady", false)
			player:SetAttribute("CombatHitActive", false)
		end
	else
		idleLatched = false
	end
	local iframe = markerIFrame or steppedIFrame or ccState.hasIFrame
	if iframe ~= shownIFrame then
		shownIFrame = iframe
		Present.setIFrameVisual(iframe)
	end
	if stepped.hasSuperArmor ~= shownSuperArmor then
		shownSuperArmor = stepped.hasSuperArmor
		Present.setSuperArmorVisual(shownSuperArmor)
	end
	if ccState.phase ~= "None" then
		local cc = CombatCcRules.step(ccState, dt)
		ccState = cc.state
		Present.updateStunDizzy()
		if ccState.animClipName ~= ccClipShown then
			ccClipShown = ccState.animClipName
			if ccClipShown ~= "" then
				playClip(ccClipShown, nil)
			else
				stopTrack()
			end
		end
		if humanoid ~= nil and rootPart ~= nil then
			humanoid.WalkSpeed = 0
			humanoid.AutoRotate = false
			if dt > 0 then
				local velocityY = rootPart.AssemblyLinearVelocity.Y
				if ccState.phase == "Launched" then
					velocityY = math.clamp((ccGroundY + cc.heightY - rootPart.Position.Y) / dt, -120, 120)
				end
				rootPart.AssemblyLinearVelocity = Vector3.new(cc.displacementX / dt, velocityY, cc.displacementZ / dt)
			end
		end
	else
		applyMovement(humanoid, rootPart, stepped, dt)
		Present.applySkill1SoftStop(rootPart, liveBoss, liveBossRoot, dt)
	end
	Present.applyBossSoftBody(humanoid, rootPart, liveBoss, liveBossRoot, dt)
	Present.updateStunDizzy()
	CameraShakeDriver.step(dt, humanoid)
	Hud.updateHud()
	Present.updateFx(os.clock())
end))

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	Hud.clearShieldWatch()
	Hud.clearHpWatch()
	local diablo = Hud.diablo
	Hud.diablo = nil
	if diablo ~= nil then
		diablo:destroy()
	end
	Hud.unmountShrineBuff()
	player:SetAttribute("CombatDodging", false)
	shownDodging = false
	local cleanupHumanoid = currentBody()
	if cleanupHumanoid ~= nil then
		cleanupHumanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	end
	Present.jumpLocked = false
	Hud.syncDefaultTouchJump(false)
	audioState.observedBossModel = nil
	audioState.lastObservedBossMarkerSeq = 0
	Present.resetFieldImpactState()
	stopInputMode()
	stopLocale()
	Present.resetBossCameraFade()
	Present.restoreKoWeapon()
	Present.hideJustDodgeCallout()
	Present.resetFullChargeFx()
	Present.resetCameraOffset(currentBody())
	CameraShakeDriver.cleanup()
	SoundManager.cleanup()
	VfxManager.cleanup()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	ContextActionService:UnbindAction("WildHunterCombatDodge")
	stopTrack()
	stopCarryTrack()
	stopStanceTrack(0)
	for _, handle in popHandles do
		handle:destroy()
	end
	table.clear(popHandles)
	canvas.destroy()
	if iframeHighlight ~= nil then
		iframeHighlight:Destroy()
		iframeHighlight = nil
	end
	if superArmorHighlight ~= nil then
		superArmorHighlight:Destroy()
		superArmorHighlight = nil
	end
	if flashHighlight ~= nil then
		flashHighlight:Destroy()
		flashHighlight = nil
	end
	if fxFolder.Parent ~= nil then
		fxFolder:Destroy()
	end
	Present.clearStunDizzy()
end

script.Destroying:Connect(cleanup)
