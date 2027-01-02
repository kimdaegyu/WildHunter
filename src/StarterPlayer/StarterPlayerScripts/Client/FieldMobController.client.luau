--!strict
-- Client field-mob interpolator. Server never creates these parts.
-- Nameplates and loot popups are stud-scaled BillboardGuis.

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
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local AnimationContractRules = require(ReplicatedStorage.Shared.Rules.AnimationContractRules)
local DungeonLayoutRules = require(ReplicatedStorage.Shared.Rules.DungeonLayoutRules)
local FieldMobLodRules = require(ReplicatedStorage.Shared.Rules.FieldMobLodRules)
local MobCollisionRules = require(ReplicatedStorage.Shared.Rules.MobCollisionRules)
local PrefabContractRules = require(ReplicatedStorage.Shared.Rules.PrefabContractRules)
local SettingsRules = require(ReplicatedStorage.Shared.Rules.SettingsRules)
local BigNumberRules = require(ReplicatedStorage.Shared.Rules.BigNumberRules)
local EquipmentUiRules = require(ReplicatedStorage.Shared.Rules.EquipmentUiRules)
local MobMotionBuffer = require(ReplicatedStorage.Shared.Util.MobMotionBuffer)
local MobMotionCodec = require(ReplicatedStorage.Shared.Util.MobMotionCodec)
local FieldShotRules = require(ReplicatedStorage.Shared.Rules.FieldShotRules)
local FieldReplication = require(ReplicatedStorage.Shared.Util.FieldReplication)
local UITheme = require(script.Parent.UI.UITheme)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local FieldShotPool = require(script.Parent.Systems.FieldShotPool)
local FieldVisualAssembly = require(script.Parent.Systems.FieldVisualAssembly)
local FieldWeaponCue = require(script.Parent.Systems.FieldWeaponCue)
local MobR15AnimFallback = require(script.Parent.Systems.MobR15AnimFallback)
local VfxManager = require(script.Parent.Systems.VfxManager)
local SoundManager = require(script.Parent.Systems.SoundManager)

local LOOT_LIFE = 1.1
local BOSS_LOOT_LIFE = 2.6
local LOOT_RISE = 3.2
local FLASH_SEC = 0.12
local ATTACK_LUNGE = 0.85
local ATTACK_SCALE = 1.06
local PARK_Y = -20000
local MAX_PROJECTILES = 128
local DEAD_GRACE_SEC = 0.6
local LIVE_STALE_SEC = 0.95 -- tolerate a missed 3-tick distant snapshot plus jitter
local DEATH_KNOCK_DURATION = 0.35
local DEATH_KNOCK_DIST = 6.5
local DEATH_KNOCK_DIST_REDUCED = 3.5
local DEATH_KNOCK_HOP = 1.6

type Piece = {
	name: string,
	size: Vector3,
	offset: Vector3,
	shape: Enum.PartType,
}

type Silhouette = {
	color: Color3,
	overhead: number,
	parts: { Piece },
}

type MobVisual = {
	model: Model,
	root: BasePart,
	monsterId: number,
	nameKey: string,
	nameLabel: TextLabel,
	hpFill: Frame,
	billboard: BillboardGui,
	parts: { BasePart },
	baseColor: { Color3 },
	baseTransparency: { number },
	baseSize: { Vector3 },
	lastHp: number?,
	flashUntil: number,
	footOffset: number,
	isRigged: boolean,
	isVisible: boolean,
	isFlashing: boolean,
	lastAttackSeq: number,
	weaponCue: FieldWeaponCue.Cue?,
	attackMarker: string?,
	lastAnimState: string,
	animPaused: boolean,
	lastSeen: number,
	isWhitebox: boolean,
	deathKnockAt: number?,
	deathDirX: number,
	deathDirZ: number,
	deathOrigin: Vector3,
}

type LootPopup = {
	part: Part,
	gui: BillboardGui,
	label: TextLabel,
	born: number,
	life: number,
	base: Vector3,
	active: boolean,
}

type LootLine = {
	text: string,
	color: Color3,
}

type ActiveProjectile = {
	projectileId: number,
	part: BasePart,
	x: number,
	y: number,
	z: number,
	vx: number,
	vz: number,
	spawnTime: number,
	muzzle: Vector3?,
	visibleAt: number?,
	wand: boolean,
	aimDistance: number?,
	wandVelocity: Vector3?,
	speed: number,
	expiresAt: number,
	landing: BasePart?,
}

local TEXT_COLOR = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
local GOLD_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentGold)
local CYAN_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentCyan)
local EMERALD_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentEmerald)
local AMBER_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentAmber)
local CRIMSON_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentCrimson)
local INSET_COLOR = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
local DARK_COLOR = UITheme.color(UIThemeTokens.COLORS.StrokeDark)
local CARD_COLOR = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
local FLASH_COLOR = TEXT_COLOR

local SILHOUETTES: { [string]: Silhouette } = {
	Mob_MossSlime = {
		color = EMERALD_COLOR,
		overhead = 2.8,
		parts = {
			{
				name = "Body",
				size = Vector3.new(3.4, 3.4, 3.4),
				offset = Vector3.new(0, 1.6, 0),
				shape = Enum.PartType.Ball,
			},
		},
	},
	Mob_FangBoar = {
		color = AMBER_COLOR,
		overhead = 2.6,
		parts = {
			{
				name = "Body",
				size = Vector3.new(2.2, 1.5, 3.8),
				offset = Vector3.new(0, 1.2, 0.2),
				shape = Enum.PartType.Block,
			},
			{
				name = "Head",
				size = Vector3.new(1.3, 1.15, 1.5),
				offset = Vector3.new(0, 1.45, -1.9),
				shape = Enum.PartType.Block,
			},
		},
	},
	Mob_CaveStalker = {
		color = CRIMSON_COLOR,
		overhead = 4.8,
		parts = {
			{
				name = "Body",
				size = Vector3.new(1.15, 3.5, 1.05),
				offset = Vector3.new(0, 2.15, 0),
				shape = Enum.PartType.Block,
			},
			{
				name = "Head",
				size = Vector3.new(0.95, 0.95, 0.95),
				offset = Vector3.new(0, 4.2, -0.15),
				shape = Enum.PartType.Block,
			},
			{
				name = "ArmL",
				size = Vector3.new(0.4, 2.1, 0.4),
				offset = Vector3.new(-0.95, 2.4, 0),
				shape = Enum.PartType.Block,
			},
			{
				name = "ArmR",
				size = Vector3.new(0.4, 2.1, 0.4),
				offset = Vector3.new(0.95, 2.4, 0),
				shape = Enum.PartType.Block,
			},
		},
	},
}

local player = Players.LocalPlayer
local cleaned = false
local activeFloor: number? = nil
local syncFloor: number? = nil
local haveSync = false
local revision = 1
local frameIndex = 0
local histories: { [number]: MobMotionBuffer.History } = {}
local trackedMonsters: { [number]: number } = {}
local visuals: { [number]: MobVisual } = {}
local lootPopups: { LootPopup } = {}
local connections: { RBXScriptConnection } = {}
local mobPoolByMonsterId: { [number]: { MobVisual } } = {}
local footOffsetByPath: { [string]: number } = {}
local combatProfileByMonsterId: { [number]: DungeonTableLoader.MobCombatProfile } = {}
local mobCollisionRadiusByMonsterId: { [number]: number } = {}
local lastSeenByMobId: { [number]: number } = {}
local nearbyMobCircles: { MobCollisionRules.MobCircle } = {}
local nearbyMobDistSq: { number } = {}
for neighborIndex = 1, MobCollisionRules.MAX_SOLVER_NEIGHBORS do
	nearbyMobCircles[neighborIndex] = {
		x = 0,
		z = 0,
		radius = MobCollisionRules.DEFAULT_MOB_RADIUS,
	}
	nearbyMobDistSq[neighborIndex] = 0
end
local activeProjectiles: { [number]: ActiveProjectile } = {}
local activeProjectileCount = 0

local moveRoots: { BasePart } = {}
local moveCFrames: { CFrame } = {}
local projParts: { BasePart } = {}
local projCFrames: { CFrame } = {}

local monsterNames: { [number]: string } = {}
local monsterElite: { [number]: boolean } = {}
local monsterPrefabs: { [number]: string } = {}
local itemNames: { [number]: string } = {}
local eggNames: { [number]: string } = {}
local accessoryNames: { [number]: string } = {}
local weaponNames: { [number]: string } = {}
local armorNames: { [number]: string } = {}
local gradeNames: { [number]: string } = {}

local stale = Workspace:FindFirstChild("WildHunterFieldMobs")
if stale ~= nil then
	stale:Destroy()
end
local mobFolder = Instance.new("Folder")
mobFolder.Name = "WildHunterFieldMobs"
mobFolder.Parent = Workspace
local shotPool = FieldShotPool.new(mobFolder, MAX_PROJECTILES, function(center: Vector3)
	VfxManager.playAt("VFX_Field_KettleImpact", CFrame.new(center))
	SoundManager.playCue("BossSlam", { position = center, volumeMult = 0.65 })
end)

MobR15AnimFallback.init()

local function readFinite(value: unknown): number?
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return nil
end

local function rememberName(map: { [number]: string }, row: { [string]: string })
	local id = tonumber(row.Id)
	local key = row.NameKey
	if id ~= nil and id == math.floor(id) and id > 0 and type(key) == "string" and key ~= "" then
		map[id] = key
	end
end

local dungeonData = DungeonTableLoader.build({
	consts = TableData.rows("ConstDataSheet"),
	dungeons = TableData.rows("DungeonDataSheet"),
	monsters = TableData.rows("MonsterDataSheet"),
	bossParts = TableData.rows("BossPartDataSheet"),
	bossPatterns = TableData.rows("BossPatternDataSheet"),
	mobWeapons = TableData.rows("MobWeaponDataSheet"),
})
-- Protection and collision use the same XZ boundaries as server aggro.
-- Slot elevation never changes the footprint.
local layouts: { [number]: DungeonLayoutRules.FloorLayout } = {}
for floor, cfg in dungeonData.floorsByNumber do
	layouts[floor] = DungeonLayoutRules.computeFloorLayout(floor, 0, dungeonData.dungeonSizeStuds, {
		bossArenaDiameter = cfg.bossArenaDiameter,
		portalToBossDist = cfg.portalToBossDist,
		arenaShape = cfg.arenaShape,
	})
end
local useTempCombatPrefabs = dungeonData.useTempCombatPrefabs
for monsterId, monster in dungeonData.monstersById do
	monsterNames[monsterId] = monster.nameKey
	monsterElite[monsterId] = monster.isElite == true
	monsterPrefabs[monsterId] = monster.prefabName
	combatProfileByMonsterId[monsterId] =
		DungeonTableLoader.resolveMobCombatProfile(monster, dungeonData.mobWeaponsById)
	mobCollisionRadiusByMonsterId[monsterId] =
		MobCollisionRules.resolveMobCollisionRadius(nil, monster.headHitHeightStuds)
end
for _, row in TableData.rows("ItemDataSheet") do
	rememberName(itemNames, row)
end
for _, row in TableData.rows("EggDataSheet") do
	rememberName(eggNames, row)
end
for _, row in TableData.rows("AccessoryDataSheet") do
	rememberName(accessoryNames, row)
end
for _, row in TableData.rows("WeaponDataSheet") do
	rememberName(weaponNames, row)
end
for _, row in TableData.rows("ArmorPartDataSheet") do
	rememberName(armorNames, row)
end
for _, row in TableData.rows("GradeDataSheet") do
	rememberName(gradeNames, row)
end

local function configurePart(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
end

local function configureRiggedPart(part: BasePart, root: BasePart)
	part.Anchored = part == root
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
end

local function findPath(root: Instance?, path: string): Instance?
	if root == nil or path == "" then
		return nil
	end
	local current: Instance = root
	for segment in string.gmatch(path, "[^/]+") do
		local nextChild = current:FindFirstChild(segment)
		if nextChild == nil then
			return nil
		end
		current = nextChild
	end
	return current
end

local function ensureOverhead(root: BasePart, height: number): Attachment
	local existing = root:FindFirstChild("UI_Overhead")
	if existing ~= nil and existing:IsA("Attachment") then
		return existing
	end
	local parentModel = root.Parent
	if parentModel ~= nil then
		local found = parentModel:FindFirstChild("UI_Overhead", true)
		if found ~= nil and found:IsA("Attachment") then
			return found
		end
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "UI_Overhead"
	attachment.Position = Vector3.new(0, height, 0)
	attachment.Parent = root
	return attachment
end

local function makeNameplate(adornee: Attachment): (BillboardGui, TextLabel, Frame)
	local gui = Instance.new("BillboardGui")
	gui.Name = "MobOverhead"
	gui.Size = UDim2.fromScale(4.8, 1.3)
	gui.StudsOffset = Vector3.new(0, 0.35, 0)
	gui.MaxDistance = 75
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.AutoLocalize = false
	gui.Adornee = adornee
	gui.Parent = adornee

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "Name"
	-- Overhead monster names are hidden; HP bars stay on the same billboard.
	-- nameLabel.BackgroundTransparency = 1
	-- nameLabel.Size = UDim2.fromScale(1, 0.58)
	-- nameLabel.Font = Enum.Font.GothamBold
	-- nameLabel.Text = ""
	-- nameLabel.TextScaled = true
	-- nameLabel.TextColor3 = TEXT_COLOR
	-- nameLabel.AutoLocalize = false
	-- UITheme.applyStroke(nameLabel, DARK_COLOR, UIThemeTokens.STROKES.text, 0)
	nameLabel.Visible = false
	nameLabel.BackgroundTransparency = 1
	nameLabel.Parent = gui

	local track = Instance.new("Frame")
	track.Name = "HpTrack"
	track.BackgroundColor3 = INSET_COLOR
	track.BorderSizePixel = 0
	track.Size = UDim2.fromScale(0.84, 0.26)
	track.Position = UDim2.fromScale(0.08, 0.66)
	track.Parent = gui

	local fill = Instance.new("Frame")
	fill.Name = "HpFill"
	fill.BackgroundColor3 = CRIMSON_COLOR
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = track
	return gui, nameLabel, fill
end

local function weldToRoot(root: BasePart, part: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
end

local function buildWhitebox(prefabName: string): Model
	local style = SILHOUETTES[prefabName]
	local model = Instance.new("Model")
	model.Name = string.gsub(prefabName, "/", "_")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	root.CFrame = CFrame.new()
	configurePart(root)
	root.Parent = model
	model.PrimaryPart = root

	local pieces = if style ~= nil
		then style.parts
		else {
			{
				name = "Body",
				size = Vector3.new(2.2, 2.4, 2.2),
				offset = Vector3.new(0, 1.4, 0),
				shape = Enum.PartType.Block,
			},
		}
	local color = if style ~= nil then style.color else CARD_COLOR
	for _, piece in pieces do
		local part = Instance.new("Part")
		part.Name = piece.name
		part.Shape = piece.shape
		part.Size = piece.size
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.CFrame = CFrame.new(piece.offset)
		part.Anchored = false
		part.Massless = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Parent = model
		weldToRoot(root, part)
	end
	local overhead = if style ~= nil then style.overhead else 2.6
	ensureOverhead(root, overhead)
	return model
end

local function stripUnsafe(model: Model)
	local doomed: { Instance } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Humanoid") or descendant:IsA("LuaSourceContainer") then
			table.insert(doomed, descendant)
		end
	end
	for _, instance in doomed do
		instance:Destroy()
	end
end

local function ensureAnimController(model: Model)
	local controller = model:FindFirstChildWhichIsA("AnimationController")
	if controller == nil then
		controller = Instance.new("AnimationController")
		controller.Parent = model
	end
	if controller:FindFirstChildWhichIsA("Animator") == nil then
		local animator = Instance.new("Animator")
		animator.Parent = controller
	end
end

local function measureFootOffset(model: Model, root: BasePart): number
	local minY = math.huge
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			local bottom = descendant.Position.Y - descendant.Size.Y * 0.5
			if bottom < minY then
				minY = bottom
			end
		end
	end
	if minY == math.huge then
		return 3
	end
	local offset = root.Position.Y - minY
	if offset ~= offset or offset <= 0 then
		return 3
	end
	return offset
end

local function adoptPrefab(prefabName: string): (Model?, number, boolean)
	local prefabs = ReplicatedStorage:FindFirstChild("Prefabs")
	local path = PrefabContractRules.resolveCombatPrefabPath("FieldMob", prefabName, useTempCombatPrefabs)
	local template = findPath(prefabs, path)
	if template == nil then
		local fallbackPath = PrefabContractRules.resolveStageFallbackPath(path)
		if fallbackPath ~= nil then
			template = findPath(prefabs, fallbackPath)
			if template ~= nil then
				path = fallbackPath
			end
		end
	end
	if template == nil or not template:IsA("Model") then
		return nil, 3, false
	end
	local clone = template:Clone()
	clone.Name = string.gsub(prefabName, "/", "_")
	stripUnsafe(clone)
	ensureAnimController(clone)
	local root = clone.PrimaryPart
	if root == nil then
		local found = clone:FindFirstChild("HumanoidRootPart", true)
		if found ~= nil and found:IsA("BasePart") then
			root = found
			clone.PrimaryPart = found
		end
	end
	if root == nil then
		clone:Destroy()
		return nil, 3, false
	end
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			configureRiggedPart(descendant, root)
		end
	end
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	ensureOverhead(root, 2.6)
	local cached = footOffsetByPath[path]
	if cached == nil then
		cached = measureFootOffset(clone, root)
		footOffsetByPath[path] = cached
	end
	return clone, cached, true
end

local function configureWeaponPart(part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
end

local function findWeaponGrip(weapon: Instance): Attachment?
	local named = weapon:FindFirstChild("WeaponGrip", true)
	if named ~= nil and named:IsA("Attachment") then
		return named
	end
	local grip = weapon:FindFirstChild("Grip", true)
	if grip ~= nil and grip:IsA("Attachment") then
		return grip
	end
	return nil
end

local function weaponPrimary(weapon: Instance): BasePart?
	if weapon:IsA("BasePart") then
		return weapon
	end
	if weapon:IsA("Model") then
		if weapon.PrimaryPart ~= nil then
			return weapon.PrimaryPart
		end
		local found = weapon:FindFirstChildWhichIsA("BasePart", true)
		if found ~= nil then
			weapon.PrimaryPart = found
			return found
		end
	end
	return nil
end

local function mountMobWeapon(model: Model, profile: DungeonTableLoader.MobCombatProfile): FieldWeaponCue.Cue?
	local rightHand = model:FindFirstChild("RightHand", true)
	if rightHand == nil or not rightHand:IsA("BasePart") then
		return nil
	end
	if profile.weaponPrefabName == "" and profile.weaponId == 0 then
		return nil
	end
	local prefabs = ReplicatedStorage:FindFirstChild("Prefabs")
	local path =
		PrefabContractRules.resolveCombatPrefabPath("MobWeapon", profile.weaponPrefabName, useTempCombatPrefabs)
	local template = findPath(prefabs, path)
	if template == nil then
		return nil
	end
	local clone = template:Clone()
	local primary = weaponPrimary(clone)
	if primary == nil then
		clone:Destroy()
		return nil
	end
	local parts: { BasePart } = { primary }
	configureWeaponPart(primary)
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= primary then
			configureWeaponPart(descendant)
			table.insert(parts, descendant)
		elseif descendant:IsA("LuaSourceContainer") then
			descendant:Destroy()
		end
	end

	local handGrip = CFrame.identity
	local weaponAtt = findWeaponGrip(clone)
	if weaponAtt ~= nil then
		local handAtt = rightHand:FindFirstChild("RightGripAttachment")
		if handAtt ~= nil and handAtt:IsA("Attachment") then
			handGrip = handAtt.CFrame
		end
	else
		local weapon = dungeonData.mobWeaponsById[profile.weaponId]
		local px, py, pz = FieldMobLodRules.parseVec3Csv(if weapon then weapon.gripOffsetPos else nil)
		local rx, ry, rz = FieldMobLodRules.parseVec3Csv(if weapon then weapon.gripOffsetRotDeg else nil)
		handGrip = CFrame.new(px, py, pz) * CFrame.Angles(math.rad(rx), math.rad(ry), math.rad(rz))
	end
	FieldVisualAssembly.mount(rightHand, primary, parts, handGrip, weaponAtt)
	clone.Parent = model
	return FieldWeaponCue.new(profile.weaponId, primary, parts)
end

local function parkRoot(root: BasePart)
	root.CFrame = CFrame.new(0, PARK_Y, 0)
end

local function releaseVisual(mobId: number)
	local visual = visuals[mobId]
	if visual == nil then
		return
	end
	visuals[mobId] = nil
	AnimationDriver.stop(visual.model)
	visual.billboard.Enabled = false
	FieldWeaponCue.set(visual.weaponCue, 0)
	visual.attackMarker = nil
	visual.model:SetAttribute("Alive", false)
	visual.isVisible = false
	visual.animPaused = true
	if visual.isWhitebox then
		AnimationDriver.cleanup(visual.model)
		visual.model:Destroy()
		return
	end
	parkRoot(visual.root)
	local pool = mobPoolByMonsterId[visual.monsterId]
	if pool == nil then
		pool = {}
		mobPoolByMonsterId[visual.monsterId] = pool
	end
	table.insert(pool, visual)
end

local function releaseProjectile(projectileId: number, reason: ("Hit" | "Natural")?)
	local active = activeProjectiles[projectileId]
	if active == nil then
		return
	end
	activeProjectiles[projectileId] = nil
	if activeProjectileCount > 0 then
		activeProjectileCount -= 1
	end
	if reason == "Hit" then
		shotPool:playImpact(active.part.Position, activeFloor or 1)
	end
	if active.landing then
		shotPool:release(active.landing, if reason == "Natural" then activeFloor or 1 else nil)
	end
	shotPool:release(active.part)
end

local function clearProjectiles()
	local ids: { number } = {}
	for projectileId in activeProjectiles do
		table.insert(ids, projectileId)
	end
	for _, projectileId in ids do
		releaseProjectile(projectileId)
	end
	activeProjectileCount = 0
end

local function clearMobs()
	local ids: { number } = {}
	for mobId in visuals do
		table.insert(ids, mobId)
	end
	for _, mobId in ids do
		releaseVisual(mobId)
	end
	-- Pool only inside the current floor. Parked rigs still hold tracks and mesh references.
	for _, pool in mobPoolByMonsterId do
		for _, visual in pool do
			AnimationDriver.cleanup(visual.model)
			visual.model:Destroy()
		end
	end
	table.clear(mobPoolByMonsterId)
	table.clear(moveRoots)
	table.clear(moveCFrames)
	table.clear(histories)
	table.clear(trackedMonsters)
	table.clear(lastSeenByMobId)
	clearProjectiles()
end

local function collectParts(model: Model): ({ BasePart }, { Color3 }, { number }, { Vector3 })
	local parts: { BasePart } = {}
	local baseColor: { Color3 } = {}
	local baseTransparency: { number } = {}
	local baseSize: { Vector3 } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
			table.insert(baseColor, descendant.Color)
			table.insert(baseTransparency, descendant.Transparency)
			table.insert(baseSize, descendant.Size)
		end
	end
	return parts, baseColor, baseTransparency, baseSize
end

local function takePooled(monsterId: number): MobVisual?
	local pool = mobPoolByMonsterId[monsterId]
	if pool == nil or #pool == 0 then
		return nil
	end
	return table.remove(pool)
end

local function prefabTemplateReady(prefabName: string): boolean
	local prefabs = ReplicatedStorage:FindFirstChild("Prefabs")
	if prefabs == nil then
		return false
	end
	local path = PrefabContractRules.resolveCombatPrefabPath("FieldMob", prefabName, useTempCombatPrefabs)
	if findPath(prefabs, path) ~= nil then
		return true
	end
	local fallbackPath = PrefabContractRules.resolveStageFallbackPath(path)
	return fallbackPath ~= nil and findPath(prefabs, fallbackPath) ~= nil
end

-- local function applyMobName(nameLabel: TextLabel, monsterId: number, nameKey: string)
-- 	local name = if nameKey ~= "" then Localization.getText(nameKey, player) else ""
-- 	if monsterElite[monsterId] == true then
-- 		nameLabel.Text = Localization.getText(LocalizationKeys.Monster_ElitePrefix, player) .. name
-- 		nameLabel.TextColor3 = GOLD_COLOR
-- 	else
-- 		nameLabel.Text = name
-- 		nameLabel.TextColor3 = TEXT_COLOR
-- 	end
-- end

local function ensureVisual(mobId: number, monsterId: number): MobVisual?
	local existing = visuals[mobId]
	if existing ~= nil and existing.monsterId == monsterId then
		if existing.isWhitebox then
			local prefabName = monsterPrefabs[monsterId]
			if prefabName == nil or prefabName == "" then
				prefabName = "Mob_MossSlime"
			end
			if prefabTemplateReady(prefabName) then
				releaseVisual(mobId)
				existing = nil
			else
				return existing
			end
		else
			return existing
		end
	end
	if existing ~= nil then
		releaseVisual(mobId)
	end
	local pooled = takePooled(monsterId)
	if pooled ~= nil then
		visuals[mobId] = pooled
		pooled.model:SetAttribute("MobId", mobId)
		pooled.model:SetAttribute("Alive", true)
		pooled.lastHp = nil
		pooled.flashUntil = 0
		pooled.isVisible = false
		pooled.isFlashing = false
		pooled.lastAttackSeq = -1
		pooled.lastAnimState = ""
		pooled.animPaused = false
		pooled.deathKnockAt = nil
		pooled.deathDirX = 0
		pooled.deathDirZ = 1
		pooled.deathOrigin = Vector3.zero
		-- applyMobName(pooled.nameLabel, pooled.monsterId, pooled.nameKey)
		return pooled
	end

	local prefabName = monsterPrefabs[monsterId]
	if prefabName == nil or prefabName == "" then
		prefabName = "Mob_MossSlime"
	end
	local model, footOffset, isRigged = adoptPrefab(prefabName)
	local isWhitebox = false
	if model == nil then
		model = buildWhitebox(prefabName)
		footOffset = 3
		isRigged = false
		isWhitebox = true
	end
	if monsterElite[monsterId] == true then
		model:ScaleTo(1.35)
		footOffset *= 1.35
	end
	local root = model.PrimaryPart
	if root == nil then
		model:Destroy()
		return nil
	end
	model.Name = string.gsub(prefabName, "/", "_")
	model:SetAttribute("MobId", mobId)
	model:SetAttribute("MonsterId", monsterId)
	model:SetAttribute("Alive", true)
	model:SetAttribute("Floor", activeFloor)
	local profile = combatProfileByMonsterId[monsterId]
	local weaponCue = if profile then mountMobWeapon(model, profile) else nil
	local nameKey = monsterNames[monsterId] or ""
	local attachment = ensureOverhead(root, 2.6)
	local billboard, nameLabel, hpFill = makeNameplate(attachment)
	local parts, baseColor, baseTransparency, baseSize = collectParts(model)
	model.Parent = mobFolder
	local visual: MobVisual = {
		model = model,
		root = root,
		monsterId = monsterId,
		nameKey = nameKey,
		nameLabel = nameLabel,
		hpFill = hpFill,
		billboard = billboard,
		parts = parts,
		baseColor = baseColor,
		baseTransparency = baseTransparency,
		baseSize = baseSize,
		lastHp = nil,
		flashUntil = 0,
		footOffset = footOffset,
		isRigged = isRigged,
		isVisible = false,
		isFlashing = false,
		lastAttackSeq = -1,
		weaponCue = weaponCue,
		lastAnimState = "",
		animPaused = false,
		lastSeen = os.clock(),
		isWhitebox = isWhitebox,
		deathKnockAt = nil,
		deathDirX = 0,
		deathDirZ = 1,
		deathOrigin = Vector3.zero,
	}
	-- applyMobName(visual.nameLabel, monsterId, nameKey)
	visuals[mobId] = visual
	return visual
end

local ATTACK_MARKERS = { "Telegraph", "HitStart" }
local function playCandidateClips(
	visual: MobVisual,
	state: string,
	moving: boolean,
	restart: boolean,
	targetDurationSec: number?
): boolean
	local prefabName = monsterPrefabs[visual.monsterId] or visual.model.Name
	local profile = combatProfileByMonsterId[visual.monsterId]
	local overrides: AnimationContractRules.MobAnimOverrides? = nil
	local attackMode: string? = nil
	if profile ~= nil then
		overrides = {
			idleAnimClip = profile.idleAnimClip,
			moveAnimClip = profile.moveAnimClip,
			attackAnimClip = profile.attackAnimClip,
		}
		attackMode = profile.attackMode
	end
	local candidates = AnimationContractRules.resolveMobClipCandidates(prefabName, state, moving, overrides, attackMode)
	local onMarker: ((AnimationContractRules.MarkerEvent) -> ())? = nil
	if state == "Attack" and visual.weaponCue then
		local seq = visual.lastAttackSeq
		onMarker = function(event)
			if visual.lastAttackSeq == seq and visual.lastAnimState == "Attack" then
				visual.attackMarker = event.kind
			end
		end
	end
	for _, clip in candidates do
		local looped = AnimationContractRules.shouldLoopClip(clip)
		if
			AnimationDriver.playClip(visual.model, clip, {
				looped = looped,
				restart = restart,
				targetDurationSec = targetDurationSec,
				markers = ATTACK_MARKERS,
				onMarker = onMarker,
			})
		then
			return true
		end
	end
	AnimationDriver.stop(visual.model)
	return false
end

local function applyVisibility(visual: MobVisual, flashing: boolean)
	if visual.isVisible and visual.isFlashing == flashing then
		return
	end
	visual.isVisible = true
	visual.isFlashing = flashing
	for index, part in visual.parts do
		part.Transparency = visual.baseTransparency[index]
		part.Color = if flashing then FLASH_COLOR else visual.baseColor[index]
		if not visual.isRigged then
			part.Size = visual.baseSize[index]
		end
	end
end

local function viewPosition(): Vector3?
	local character = player.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if root ~= nil and root:IsA("BasePart") then
		return root.Position
	end
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		return camera.CFrame.Position
	end
	return nil
end

local function presentMob(
	visual: MobVisual,
	pose: MobMotionBuffer.SampledPose,
	now: number,
	origin: Vector3?,
	serverNow: number,
	history: MobMotionBuffer.History,
	renderTime: number
)
	if visual.isWhitebox then
		local mobIdAttr = visual.model:GetAttribute("MobId")
		if type(mobIdAttr) == "number" then
			local upgraded = ensureVisual(mobIdAttr, visual.monsterId)
			if upgraded ~= nil then
				visual = upgraded
			end
		end
	end
	local previous = visual.lastHp
	if previous ~= nil and pose.hpRatio < previous - 0.001 and not ClientSettingsStore.get().reducedVfx then
		visual.flashUntil = now + FLASH_SEC
	end
	visual.lastHp = pose.hpRatio

	local dx = 0
	local dz = 0
	if origin ~= nil then
		dx = pose.x - origin.X
		dz = pose.z - origin.Z
	end
	local distance = math.sqrt(dx * dx + dz * dz)
	local damaged = pose.hpRatio < 0.999 or now < visual.flashUntil
	local lod = FieldMobLodRules.resolveLod(distance, damaged)
	visual.billboard.Enabled = lod.showBillboard

	local profile = combatProfileByMonsterId[visual.monsterId]
	if not lod.animate then
		if not visual.animPaused then
			AnimationDriver.stop(visual.model)
			visual.animPaused = true
		end
	else
		visual.animPaused = false
		if pose.state == "Attack" and pose.attackSeq ~= visual.lastAttackSeq then
			visual.attackMarker = nil
			visual.lastAttackSeq = pose.attackSeq
			visual.lastAnimState = "Attack"
			local duration = if profile ~= nil then profile.attackDurationSec else nil
			playCandidateClips(visual, "Attack", false, true, duration)
		elseif pose.state ~= "Attack" or not AnimationDriver.isPlaying(visual.model) then
			local moving = pose.state == "Chase"
				and MobMotionBuffer.isWalking(history, renderTime, visual.lastAnimState == "Chase")
			local nextState = if moving then "Chase" else "Idle"
			if visual.lastAnimState ~= nextState or not AnimationDriver.isPlaying(visual.model) then
				visual.lastAnimState = nextState
				playCandidateClips(visual, nextState, moving, false, nil)
			end
		end
	end

	local flashing = now < visual.flashUntil
	local refresh = visual.isFlashing ~= flashing or not visual.isVisible
	applyVisibility(visual, flashing)
	local phase = 0
	if
		lod.animate
		and profile
		and visual.attackMarker ~= "HitStart"
		and MobMotionBuffer.inWindup(pose, serverNow, profile.hitTimingSec)
	then
		phase = if visual.attackMarker == "Telegraph" and not ClientSettingsStore.get().reducedVfx then 2 else 1
	end
	FieldWeaponCue.set(visual.weaponCue, phase, refresh and phase > 0)
	if not visual.isRigged and pose.state == "Attack" then
		for index, part in visual.parts do
			part.Size = visual.baseSize[index] * ATTACK_SCALE
		end
	end
	visual.hpFill.Size = UDim2.fromScale(math.clamp(pose.hpRatio, 0, 1), 1)
	visual.deathKnockAt = nil
	visual.model:SetAttribute("Alive", true)
	visual.model:SetAttribute("MonsterId", visual.monsterId)
	if activeFloor ~= nil then
		visual.model:SetAttribute("Floor", activeFloor)
	end

	local mobIdAttr = visual.model:GetAttribute("MobId")
	local mobId = if type(mobIdAttr) == "number" then mobIdAttr else 0
	if FieldMobLodRules.shouldStepFrame(frameIndex, mobId, lod.moveStride) then
		local rootY = FieldMobLodRules.resolveMobRootY(pose.y, visual.footOffset)
		local yaw = if visual.isRigged then pose.yawRad + math.pi else pose.yawRad
		local lunge = if (not visual.isRigged) and pose.state == "Attack" then ATTACK_LUNGE else 0
		table.insert(moveRoots, visual.root)
		table.insert(
			moveCFrames,
			CFrame.new(pose.x, rootY, pose.z) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 0, -lunge)
		)
	end
end

local function deathKnockDirection(visual: MobVisual, playerRoot: BasePart?): (number, number)
	if playerRoot ~= nil then
		local dx = visual.root.Position.X - playerRoot.Position.X
		local dz = visual.root.Position.Z - playerRoot.Position.Z
		local mag = math.sqrt(dx * dx + dz * dz)
		if mag > 1e-4 then
			return dx / mag, dz / mag
		end
		local look = playerRoot.CFrame.LookVector
		local lookMag = math.sqrt(look.X * look.X + look.Z * look.Z)
		if lookMag > 1e-4 then
			return -look.X / lookMag, -look.Z / lookMag
		end
	end
	local fallback = visual.root.CFrame.LookVector
	local fallbackMag = math.sqrt(fallback.X * fallback.X + fallback.Z * fallback.Z)
	if fallbackMag > 1e-4 then
		return -fallback.X / fallbackMag, -fallback.Z / fallbackMag
	end
	return 0, -1
end

local function presentDeathKnock(
	visual: MobVisual,
	pose: MobMotionBuffer.SampledPose,
	now: number,
	playerRoot: BasePart?
)
	if visual.deathKnockAt == nil then
		FieldWeaponCue.set(visual.weaponCue, 0)
		visual.deathKnockAt = now
		visual.deathOrigin = visual.root.Position
		if visual.deathOrigin.Y <= PARK_Y + 10 then
			visual.deathOrigin =
				Vector3.new(pose.x, FieldMobLodRules.resolveMobRootY(pose.y, visual.footOffset), pose.z)
		end
		local dirX, dirZ = deathKnockDirection(visual, playerRoot)
		visual.deathDirX = dirX
		visual.deathDirZ = dirZ
	end
	local reduced = ClientSettingsStore.get().reducedVfx
	local elapsed = now - (visual.deathKnockAt :: number)
	local u = math.clamp(elapsed / DEATH_KNOCK_DURATION, 0, 1)
	local ease = 1 - (1 - u) * (1 - u)
	local dist = if reduced then DEATH_KNOCK_DIST_REDUCED else DEATH_KNOCK_DIST
	local hop = if reduced then 0 else math.sin(u * math.pi) * DEATH_KNOCK_HOP
	local origin = visual.deathOrigin
	local pos = Vector3.new(
		origin.X + visual.deathDirX * dist * ease,
		origin.Y + hop,
		origin.Z + visual.deathDirZ * dist * ease
	)
	local yaw = if visual.isRigged then pose.yawRad + math.pi else pose.yawRad
	applyVisibility(visual, false)
	visual.billboard.Enabled = false
	visual.hpFill.Size = UDim2.fromScale(0, 1)
	visual.model:SetAttribute("Alive", false)
	visual.model:SetAttribute("MonsterId", visual.monsterId)
	if activeFloor ~= nil then
		visual.model:SetAttribute("Floor", activeFloor)
	end
	table.insert(moveRoots, visual.root)
	table.insert(moveCFrames, CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(u * math.rad(75), 0, 0))
end

local function shotMuzzle(mobId: number?, monsterId: number?, origin: Vector3): Vector3?
	local visual = if mobId then visuals[mobId] else nil
	if not visual or not visual.isVisible or visual.monsterId ~= monsterId then
		return nil
	end
	local cue = visual.weaponCue
	local muzzle = if cue then cue.muzzle else nil
	if not muzzle or not muzzle:IsDescendantOf(visual.model) then
		return nil
	end
	local tip = muzzle.WorldPosition
	-- Ignore a parked or stale rig during a pool or floor transition.
	return if (tip - origin).Magnitude <= 12 then tip else nil
end

local function shotPose(shot: ActiveProjectile, now: number): CFrame
	local age = math.max(0, now - shot.spawnTime)
	local pos = Vector3.new(shot.x + shot.vx * age, shot.y, shot.z + shot.vz * age)
	local rotation = CFrame.lookAlong(Vector3.zero, Vector3.new(shot.vx, 0, shot.vz))
	if shot.landing then
		local t = math.clamp(age / (shot.expiresAt - shot.spawnTime), 0, 1)
		pos += Vector3.new(0, 32 * t * (1 - t) - 2.75 * t, 0)
		rotation *= CFrame.Angles(-2 * math.pi * t, 0, 0)
		shot.landing.Transparency = 0.72 - 0.38 * t
	end
	local muzzle = shot.muzzle
	if muzzle and shot.wand then
		local velocity = shot.wandVelocity
		local start = shot.visibleAt or now
		if not velocity then
			local vx, vy, vz = FieldShotRules.wandVelocity(
				shot.vx,
				shot.vz,
				shot.aimDistance,
				muzzle.X - shot.x,
				muzzle.Y - shot.y,
				muzzle.Z - shot.z,
				start - shot.spawnTime
			)
			velocity = Vector3.new(vx, vy, vz)
			shot.wandVelocity = velocity
			shot.visibleAt = start
		end
		return CFrame.lookAlong(muzzle + velocity * math.max(0, now - start), velocity)
	elseif muzzle then
		local start = shot.visibleAt
		if not start then
			shot.visibleAt = now
			pos = muzzle
		else
			local weight = FieldShotRules.muzzleWeight(now - start, shot.expiresAt - start, shot.speed)
			local launchPosition = Vector3.new(
				shot.x + shot.vx * (start - shot.spawnTime),
				shot.y,
				shot.z + shot.vz * (start - shot.spawnTime)
			)
			pos += (muzzle - launchPosition) * weight
			if weight <= 0 then
				shot.muzzle = nil
			end
		end
	end
	return CFrame.new(pos) * rotation
end

local function onProjectile(payload: unknown)
	if typeof(payload) ~= "buffer" then
		return
	end
	local body = FieldReplication.decode(payload :: buffer)
	if not body then
		return
	end
	local floor = readFinite(body.floor)
	if floor == nil or (haveSync and floor ~= syncFloor) or (activeFloor ~= nil and floor ~= activeFloor) then
		return
	end
	if type(body.events) ~= "table" then
		return
	end
	local spawnTime = readFinite(body.serverTime)
	local now = Workspace:GetServerTimeNow()
	if spawnTime == nil or spawnTime > now + 1 then
		return
	end
	for _, raw in body.events :: { any } do
		if type(raw) == "table" then
			local event = raw :: { [string]: any }
			local projectileId = readFinite(event.projectileId)
			local kind = event.kind
			if projectileId ~= nil and type(kind) == "string" then
				local id = math.floor(projectileId)
				if kind == "Hit" or kind == "Expire" then
					releaseProjectile(id, if kind == "Hit" then "Hit" else nil)
				elseif kind == "Spawn" then
					local x = readFinite(event.x)
					local y = readFinite(event.y)
					local z = readFinite(event.z)
					local monsterId = readFinite(event.monsterId)
					if x ~= nil and y ~= nil and z ~= nil then
						if activeProjectiles[id] ~= nil then
							releaseProjectile(id)
						end
						if not FieldMobLodRules.canActivateShot(activeProjectileCount, MAX_PROJECTILES) then
							continue
						end
						local profile = if monsterId ~= nil
							then combatProfileByMonsterId[math.floor(monsterId)]
							else nil
						local vx = readFinite(event.vx)
						local vz = readFinite(event.vz)
						local maxRange = readFinite(event.maxRange)
						if not vx or not vz or not maxRange or maxRange <= 0 then
							continue
						end
						local speed = math.sqrt(vx * vx + vz * vz)
						if speed <= 0 or now >= spawnTime + maxRange / speed then
							continue
						end
						local prefabName = if profile ~= nil then profile.projectilePrefabName else ""
						local weaponId = if profile then profile.weaponId else nil
						local originPosition = Vector3.new(x, y, z)
						local muzzle = shotMuzzle(readFinite(event.mobId), monsterId, originPosition)
						local cue = FieldShotRules.launchSound(weaponId)
						if cue then
							SoundManager.playCue(cue, { position = muzzle or originPosition })
						end
						local part = shotPool:acquire(prefabName)
						local tintFloor = activeFloor or 1
						shotPool:applyShotStyle(
							part,
							prefabName,
							tintFloor,
							speed,
							ClientSettingsStore.get().reducedVfx
						)
						local duration = maxRange / speed
						local landing = nil
						if profile and profile.attackMode == "Lob" then
							landing = shotPool:acquireLanding(
								Vector3.new(x + vx * duration, y - 3.39, z + vz * duration),
								profile.hitRadius
							)
						end
						local shot: ActiveProjectile = {
							muzzle = if landing then nil else muzzle,
							wand = weaponId == 3,
							aimDistance = readFinite(event.aimDistance),
							speed = speed,
							landing = landing,
							projectileId = id,
							part = part,
							x = x,
							y = y,
							z = z,
							vx = vx,
							vz = vz,
							spawnTime = spawnTime,
							expiresAt = spawnTime + duration,
						}
						activeProjectiles[id] = shot
						activeProjectileCount += 1
						-- Start the muzzle clock on the first rendered frame.
						part.CFrame = if shot.muzzle
							then CFrame.lookAlong(shot.muzzle, Vector3.new(vx, 0, vz))
							else shotPose(shot, now)
						shotPool:enableAfterPlace(part)
						local origin = viewPosition()
						if origin ~= nil then
							shotPool:applyLod(part, (part.Position - origin).Magnitude)
						end
					end
				end
			end
		end
	end
end

local function stepProjectiles(now: number)
	table.clear(projParts)
	table.clear(projCFrames)
	local expired: { number } = {}
	local origin = viewPosition()
	for projectileId, active in activeProjectiles do
		if now >= active.expiresAt then
			table.insert(expired, projectileId)
		else
			table.insert(projParts, active.part)
			table.insert(projCFrames, shotPose(active, now))
			if origin ~= nil then
				shotPool:applyLod(active.part, (active.part.Position - origin).Magnitude)
			end
		end
	end
	for _, projectileId in expired do
		-- Natural lob expiry is local. Server cancellations and floor cleanup stay silent.
		releaseProjectile(projectileId, "Natural")
	end
	if #projParts > 0 then
		Workspace:BulkMoveTo(projParts, projCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function makeLootPopup(): LootPopup
	local part = Instance.new("Part")
	part.Name = "LootPopup"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Parent = mobFolder

	local gui = Instance.new("BillboardGui")
	gui.Name = "LootBillboard"
	gui.Size = UDim2.fromScale(6.2, 1.35)
	gui.StudsOffset = Vector3.new(0, 0.2, 0)
	gui.MaxDistance = 90
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.AutoLocalize = false
	gui.Enabled = false
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "LootText"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = ""
	label.TextScaled = true
	label.TextColor3 = TEXT_COLOR
	label.AutoLocalize = false
	UITheme.applyStroke(label, DARK_COLOR, UIThemeTokens.STROKES.text, 0)
	label.Parent = gui

	return {
		part = part,
		gui = gui,
		label = label,
		born = 0,
		life = LOOT_LIFE,
		base = Vector3.zero,
		active = false,
	}
end

local function acquireLoot(): LootPopup
	for _, popup in lootPopups do
		if not popup.active then
			return popup
		end
	end
	if #lootPopups >= 24 then
		return lootPopups[1]
	end
	local created = makeLootPopup()
	table.insert(lootPopups, created)
	return created
end

local function showLootLines(origin: Vector3, lines: { LootLine }, life: number)
	local now = os.clock()
	for index, line in lines do
		local popup = acquireLoot()
		popup.active = true
		popup.born = now
		popup.life = life
		popup.base = origin + Vector3.new(0, (index - 1) * 1.45, 0)
		popup.label.Text = line.text
		popup.label.TextColor3 = line.color
		popup.label.TextTransparency = 0
		popup.gui.Enabled = true
		popup.part.Position = popup.base
	end
end

local fieldBatch: { origin: Vector3, deadline: number, gold: number, exp: number }? = nil

local function flushFieldRewards(now: number)
	local batch = fieldBatch
	if not batch or now < batch.deadline then
		return
	end
	fieldBatch = nil
	local lines: { LootLine } = {}
	if batch.exp > 0 then
		table.insert(lines, {
			text = Localization.getText(LocalizationKeys.Loot_ExpGain, player, { amount = batch.exp }),
			color = GOLD_COLOR,
		})
	end
	if batch.gold > 0 then
		table.insert(lines, {
			text = Localization.getText(
				LocalizationKeys.Loot_GoldGain,
				player,
				{ amount = BigNumberRules.format(batch.gold) }
			),
			color = GOLD_COLOR,
		})
	end
	showLootLines(batch.origin, lines, LOOT_LIFE)
end

local function updateLoot(now: number)
	flushFieldRewards(now)
	for _, popup in lootPopups do
		if popup.active then
			local life = if popup.life > 0 then popup.life else LOOT_LIFE
			local alpha = math.clamp((now - popup.born) / life, 0, 1)
			popup.part.Position = popup.base + Vector3.new(0, alpha * LOOT_RISE, 0)
			popup.label.TextTransparency = alpha
			if alpha >= 1 then
				popup.active = false
				popup.gui.Enabled = false
			end
		end
	end
end

-- local function refreshNames()
-- 	for _, visual in visuals do
-- 		applyMobName(visual.nameLabel, visual.monsterId, visual.nameKey)
-- 	end
-- end

local function renderMobs()
	local now = os.clock()
	frameIndex += 1
	updateLoot(now)
	local serverNow = Workspace:GetServerTimeNow()
	stepProjectiles(serverNow)
	if activeFloor == nil then
		return
	end
	table.clear(moveRoots)
	table.clear(moveCFrames)
	local origin = viewPosition()
	local renderTime = serverNow - MobMotionBuffer.DEFAULT_INTERP_DELAY_SEC
	local staleIds: { number } = {}
	local character = player.Character
	local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
	local playerRoot: BasePart? = nil
	if character ~= nil then
		local foundRoot = character:FindFirstChild("HumanoidRootPart")
		if foundRoot ~= nil and foundRoot:IsA("BasePart") and not foundRoot.Anchored then
			playerRoot = foundRoot
		end
	end
	local playerAlive = humanoid ~= nil and humanoid.Health > 0 and playerRoot ~= nil
	local playerPos = if playerAlive and playerRoot ~= nil then playerRoot.Position else nil
	local nearbyCount = 0
	for mobId, history in histories do
		local pose = MobMotionBuffer.sample(history, renderTime, MobMotionBuffer.DEFAULT_MAX_EXTRAPOLATION_SEC)
		if pose ~= nil then
			local monsterId = trackedMonsters[mobId] or 0
			local seenAt = lastSeenByMobId[mobId]
			local timeout = if pose.state == "Dead" then DEAD_GRACE_SEC else LIVE_STALE_SEC
			if seenAt ~= nil and now - seenAt > timeout then
				table.insert(staleIds, mobId)
			elseif pose.state == "Dead" or pose.hpRatio <= 0 then
				local ensured = ensureVisual(mobId, monsterId)
				if ensured ~= nil then
					presentDeathKnock(ensured, pose, now, playerRoot)
				end
			else
				if playerPos ~= nil then
					local dx = pose.x - playerPos.X
					local dz = pose.z - playerPos.Z
					local dy = math.abs(pose.y - playerPos.Y)
					if dy <= MobCollisionRules.CLIENT_MAX_DY and math.abs(dx) <= 8 and math.abs(dz) <= 8 then
						local distSq = dx * dx + dz * dz
						local radius = mobCollisionRadiusByMonsterId[monsterId] or MobCollisionRules.DEFAULT_MOB_RADIUS
						if nearbyCount < MobCollisionRules.MAX_SOLVER_NEIGHBORS then
							nearbyCount += 1
							local circle = nearbyMobCircles[nearbyCount]
							circle.x = pose.x
							circle.z = pose.z
							circle.radius = radius
							nearbyMobDistSq[nearbyCount] = distSq
						else
							local farthestIndex = 1
							local farthestDistSq = nearbyMobDistSq[1]
							for index = 2, MobCollisionRules.MAX_SOLVER_NEIGHBORS do
								if nearbyMobDistSq[index] > farthestDistSq then
									farthestDistSq = nearbyMobDistSq[index]
									farthestIndex = index
								end
							end
							if distSq < farthestDistSq then
								local circle = nearbyMobCircles[farthestIndex]
								circle.x = pose.x
								circle.z = pose.z
								circle.radius = radius
								nearbyMobDistSq[farthestIndex] = distSq
							end
						end
					end
				end
				local ensured = ensureVisual(mobId, monsterId)
				if ensured ~= nil then
					presentMob(ensured, pose, now, origin, serverNow, history, renderTime)
				end
			end
		end
	end
	for _, mobId in staleIds do
		releaseVisual(mobId)
		histories[mobId] = nil
		trackedMonsters[mobId] = nil
		lastSeenByMobId[mobId] = nil
	end
	if #moveRoots > 0 then
		Workspace:BulkMoveTo(moveRoots, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if playerRoot ~= nil and playerPos ~= nil and nearbyCount > 0 then
		local layout = layouts[activeFloor]
		local allowPassThrough = player:GetAttribute("CombatDodging") == true
			or (layout ~= nil and DungeonLayoutRules.isSafeFromFieldMobs(playerPos.X, playerPos.Z, layout))
		local nextX, nextZ, pushed, nx, nz = MobCollisionRules.resolvePlayerMobPushout(
			playerPos.X,
			playerPos.Z,
			nearbyMobCircles,
			nearbyCount,
			MobCollisionRules.PLAYER_RADIUS,
			allowPassThrough
		)
		if pushed then
			playerRoot.CFrame = playerRoot.CFrame + Vector3.new(nextX - playerPos.X, 0, nextZ - playerPos.Z)
			local vel = playerRoot.AssemblyLinearVelocity
			local vx, vz = MobCollisionRules.stripInwardVelocity(vel.X, vel.Z, nx, nz)
			playerRoot.AssemblyLinearVelocity = Vector3.new(vx, vel.Y, vz)
		end
	end
end

local function onMotion(packet: unknown)
	if typeof(packet) ~= "buffer" then
		return
	end
	local packetFloor, serverTime, entries = MobMotionCodec.decode(packet :: buffer)
	if packetFloor == nil or serverTime == nil or entries == nil then
		return
	end
	if haveSync and packetFloor ~= syncFloor then
		return
	end
	if packetFloor ~= activeFloor then
		clearMobs()
		revision += 1
		activeFloor = packetFloor
	end
	local seenAt = os.clock()
	for _, entry in entries do
		local history, _reset = MobMotionBuffer.push(
			histories[entry.mobId],
			revision,
			serverTime,
			entry.x,
			entry.y,
			entry.z,
			entry.yawRad,
			entry.hpRatio,
			entry.state,
			entry.attackSeq
		)
		histories[entry.mobId] = history
		trackedMonsters[entry.mobId] = entry.monsterId
		lastSeenByMobId[entry.mobId] = seenAt
		local visual = visuals[entry.mobId]
		if visual ~= nil then
			visual.lastSeen = seenAt
		end
	end
end

local function onDungeonSync(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local body = payload :: { [string]: any }
	local nextFloor: number? = nil
	if body.activeFloor ~= nil then
		local parsed = readFinite(body.activeFloor)
		if parsed == nil then
			return
		end
		nextFloor = parsed
	end
	if nextFloor ~= activeFloor then
		clearMobs()
		revision += 1
	end
	activeFloor = nextFloor
	syncFloor = nextFloor
	haveSync = true
end

local function localizedName(map: { [number]: string }, id: number): string?
	local key = map[id]
	if key == nil or key == "" then
		return nil
	end
	return Localization.getText(key, player)
end

local function appendCounted(lines: { LootLine }, value: unknown, color: Color3)
	if type(value) ~= "table" then
		return
	end
	for _, entry in value :: { any } do
		if type(entry) == "table" then
			local row = entry :: { [string]: any }
			local itemId = readFinite(row.itemId)
			local count = readFinite(row.count)
			if itemId ~= nil and count ~= nil and count > 0 then
				local name = localizedName(itemNames, math.floor(itemId))
				if name ~= nil then
					table.insert(lines, {
						text = Localization.getText(LocalizationKeys.Loot_ItemGain, player, {
							count = math.floor(count),
							name = name,
						}),
						color = color,
					})
				end
			end
		end
	end
end

local function appendEggs(lines: { LootLine }, value: unknown, key: string, color: Color3)
	if type(value) ~= "table" then
		return
	end
	for _, eggId in value :: { any } do
		local parsed = readFinite(eggId)
		if parsed ~= nil then
			local name = localizedName(eggNames, math.floor(parsed))
			if name ~= nil then
				table.insert(lines, {
					text = Localization.getText(key, player, { name = name }),
					color = color,
				})
			end
		end
	end
end

local function gearDropName(entry: EquipmentUiRules.GearDropDisplayEntry): string?
	local explicitKey = entry.nameKey
	if type(explicitKey) == "string" and explicitKey ~= "" then
		return Localization.getText(explicitKey, player)
	end
	local nameMap = accessoryNames
	if entry.category == "Weapon" then
		nameMap = weaponNames
	elseif entry.category == "Armor" then
		nameMap = armorNames
	end
	return localizedName(nameMap, entry.templateId)
end

local function onLoot(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local body = payload :: { [string]: any }
	local x = readFinite(body.x)
	local y = readFinite(body.y)
	local z = readFinite(body.z)
	if x == nil or y == nil or z == nil then
		return
	end
	SoundManager.playCue("Reward")
	local lines: { LootLine } = {}
	local gearEntries = EquipmentUiRules.extractGearDropEntries(body.droppedGear, body.accessory)
	for _, entry in gearEntries do
		local gradeText = localizedName(gradeNames, entry.gradeId)
		local gearName = gearDropName(entry)
		if gradeText ~= nil and gearName ~= nil then
			table.insert(lines, {
				text = Localization.getText(LocalizationKeys.Loot_GearDrop, player, {
					grade = gradeText,
					name = gearName,
				}),
				color = UITheme.color(UIThemeTokens.getGradeStyle(entry.gradeId).textHex),
			})
		end
	end
	if body.equipInventoryFull == true then
		table.insert(lines, {
			text = Localization.getText(LocalizationKeys.Loot_BagFull, player),
			color = CRIMSON_COLOR,
		})
	end
	appendEggs(lines, body.placedEggIds, LocalizationKeys.Loot_EggToPen, EMERALD_COLOR)
	appendEggs(lines, body.penFullEggIds, LocalizationKeys.Loot_EggPenFull, AMBER_COLOR)
	appendCounted(lines, body.items, CYAN_COLOR)
	local exp = readFinite(body.hunterExp)
	local isBossKill = body.isBossKill == true
	if isBossKill and exp ~= nil and exp > 0 then
		table.insert(lines, {
			text = Localization.getText(LocalizationKeys.Loot_ExpGain, player, { amount = exp }),
			color = GOLD_COLOR,
		})
	end
	local carriedEggId = readFinite(body.carriedEggId)
	if carriedEggId ~= nil and carriedEggId > 0 and carriedEggId == math.floor(carriedEggId) then
		local cageName = localizedName(eggNames, math.floor(carriedEggId))
		if cageName ~= nil then
			table.insert(lines, {
				text = Localization.getText(LocalizationKeys.Loot_CageDrop, player, { name = cageName }),
				color = EMERALD_COLOR,
			})
		end
	end
	local gold = readFinite(body.gold)
	if not isBossKill and ((gold or 0) > 0 or (exp or 0) > 0) then
		local now = os.clock()
		flushFieldRewards(now)
		-- Anchor above the first drop. A fixed deadline keeps continuous kills responsive.
		local batch = fieldBatch
			or {
				origin = Vector3.new(x, y + 3 + #lines * 1.45, z),
				deadline = now + 0.25,
				gold = 0,
				exp = 0,
			}
		batch.gold += math.max(0, gold or 0)
		batch.exp += math.max(0, exp or 0)
		fieldBatch = batch
	elseif isBossKill and gold ~= nil and gold > 0 then
		table.insert(lines, {
			text = Localization.getText(LocalizationKeys.Loot_GoldGain, player, {
				amount = BigNumberRules.format(gold),
			}),
			color = GOLD_COLOR,
		})
	end
	if ClientSettingsStore.get().reducedVfx then
		local cap = math.max(if isBossKill then 4 else 1, SettingsRules.effectiveVfxCount(#lines, true))
		while #lines > cap do
			table.remove(lines)
		end
	end
	if #lines > 0 then
		local origin = if isBossKill then Vector3.new(x, y, z) else Vector3.new(x, y + 3, z)
		local life = if isBossKill then BOSS_LOOT_LIFE else LOOT_LIFE
		if isBossKill then
			-- Defer boss loot floating text until after the KO fall-back cutscene finishes so it never covers the boss.
			task.spawn(function()
				local waitUntil = os.clock() + 0.18
				while not cleaned and os.clock() < waitUntil and player:GetAttribute("BossCutsceneActive") ~= true do
					task.wait(0.03)
				end
				local deadline = os.clock() + 3.6
				while not cleaned and os.clock() < deadline and player:GetAttribute("BossCutsceneActive") == true do
					task.wait(0.05)
				end
				if not cleaned then
					showLootLines(origin, lines, life)
				end
			end)
		else
			showLootLines(origin, lines, life)
		end
	end
end

local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local stopLocale: (() -> ())? = nil

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	fieldBatch = nil
	local stop = stopLocale
	stopLocale = nil
	if stop ~= nil then
		stop()
	end
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	clearMobs()
	shotPool:destroy()
	if mobFolder.Parent ~= nil then
		mobFolder:Destroy()
	end
end

-- stopLocale = Localization.onChanged(refreshNames)
local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
if remotes == nil then
	warn("[FieldMob] Remotes folder missing")
	cleanup()
	return
end
local motionInstance = remotes:WaitForChild(RemoteNames.MobMotionSync, 30)
local syncInstance = remotes:WaitForChild(RemoteNames.DungeonStateSync, 30)
local lootInstance = remotes:WaitForChild(RemoteNames.FieldLootNotify, 30)
local projectileInstance = remotes:WaitForChild(RemoteNames.MobProjectileEvent, 30)
if
	motionInstance == nil
	or syncInstance == nil
	or lootInstance == nil
	or projectileInstance == nil
	or not motionInstance:IsA("UnreliableRemoteEvent")
	or not syncInstance:IsA("RemoteEvent")
	or not lootInstance:IsA("RemoteEvent")
	or not projectileInstance:IsA("RemoteEvent")
then
	warn("[FieldMob] Motion remotes missing")
	cleanup()
	return
end

local motionRemote = motionInstance :: UnreliableRemoteEvent
local syncRemote = syncInstance :: RemoteEvent
local lootRemote = lootInstance :: RemoteEvent
local projectileRemote = projectileInstance :: RemoteEvent
track(motionRemote.OnClientEvent:Connect(onMotion))
track(syncRemote.OnClientEvent:Connect(onDungeonSync))
track(lootRemote.OnClientEvent:Connect(onLoot))
track(player:GetAttributeChangedSignal("ActiveDungeonFloor"):Connect(function()
	fieldBatch = nil
end))
track(projectileRemote.OnClientEvent:Connect(onProjectile))
track(RunService.RenderStepped:Connect(renderMobs))
script.Destroying:Connect(cleanup)
