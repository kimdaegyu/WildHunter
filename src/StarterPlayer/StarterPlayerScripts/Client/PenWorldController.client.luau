--!strict
-- Client-only companion motion and income feedback; the server owns all Pen state and earnings.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnimationDriver = require(ReplicatedStorage.Core.AnimationDriver)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local TableData = require(ReplicatedStorage.Core.TableData)
local DungeonTableLoader = require(ReplicatedStorage.Shared.Config.DungeonTableLoader)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local AnimationContractRules = require(ReplicatedStorage.Shared.Rules.AnimationContractRules)
local BigNumberRules = require(ReplicatedStorage.Shared.Rules.BigNumberRules)
local OfflineGoldPileRules = require(ReplicatedStorage.Shared.Rules.OfflineGoldPileRules)
local PenIdleRules = require(ReplicatedStorage.Shared.Rules.PenIdleRules)
local PenWorkoutRules = require(ReplicatedStorage.Shared.Rules.PenWorkoutRules)
local PenWorldRules = require(ReplicatedStorage.Shared.Rules.PenWorldRules)
local PrefabContractRules = require(ReplicatedStorage.Shared.Rules.PrefabContractRules)
local CagePlaceCutsceneDriver = require(script.Parent.Systems.CagePlaceCutsceneDriver)
local CageHatchCutsceneDriver = require(script.Parent.Systems.CageHatchCutsceneDriver)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local MobR15AnimFallback = require(script.Parent.Systems.MobR15AnimFallback)
local Gym = require(script.Parent.Systems.PenWorkoutDriver)
local SoundManager = require(script.Parent.Systems.SoundManager)
local VfxManager = require(script.Parent.Systems.VfxManager)
local UITheme = require(script.Parent.UI.UITheme)

local LOBBY_NAME = "WildHunterLobby"
local DYNAMIC_NAME = "IdleDynamic"
local PREFABS_NAME = "Prefabs"
local GROUND_NAME = "PlotGround"
local MIN_BOUND_NAME = "PenBoundsMin"
local MAX_BOUND_NAME = "PenBoundsMax"
local CULL_DISTANCE = 170
local WALL_CLEARANCE = 2.5
local RAW_FALLBACK_MIN = { x = -25, z = -65 }
local RAW_FALLBACK_MAX = { x = 25, z = 65 }
local POPUP_COUNT = 24
local GOLD_TICK_INTERVAL = 1.0
local CAGE_TIMER_INTERVAL = 0.25
local POPUP_LIFE = 0.95
local FADE_START = 0.45
local GOLD_OFFSET = Vector3.new(0, 2.2, 0)
local FALLBACK_BOUNDS = PenWorldRules.computeRoamBounds(RAW_FALLBACK_MIN, RAW_FALLBACK_MAX)

type Connections = { RBXScriptConnection }
type Companion = {
	uid: string?,
	agent: PenWorldRules.WanderAgent?,
	baseHeight: number,
	uidConnection: RBXScriptConnection?,
	prefabConnection: RBXScriptConnection?,
	overheadConnections: Connections,
	-- Local-only monster prefab clone; the whitebox cube stays server-side and is just hidden locally.
	visual: Model?,
	prefabName: string,
	footOffset: number,
	bodyRadius: number,
	isBoss: boolean,
	rigged: boolean,
	visualRoot: BasePart?,
	rootBones: { Bone },
	rootMotor: Motor6D?,
	targetScale: number,
	hatchPopElapsed: number?,
	hatchPopDuration: number,
	hatchPlayed: boolean,
	cutsceneHold: boolean,
	cutscenePosing: boolean,
	legacyPoofPlayed: boolean,
	spawnSeq: number,
}
type CageWatch = {
	model: Model,
	core: BasePart?,
	label: TextLabel?,
	nameLabel: TextLabel?,
	timerLabel: TextLabel?,
	progressFill: Frame?,
	connections: Connections,
}
type Plot = {
	model: Model,
	ground: BasePart?,
	dynamic: Folder?,
	bounds: PenWorldRules.RoamBounds,
	rawBoundsMin: PenWorldRules.Vec2,
	rawBoundsMax: PenWorldRules.Vec2,
	companions: { [BasePart]: Companion },
	cages: { [Model]: CageWatch },
	connections: Connections,
	groundConnections: Connections,
	dynamicConnections: Connections,
	lastPenLevel: number,
	lastDummyLevel: number,
	dummyUpgradeToken: number,
	dummyUpgradePending: boolean,
	dummyConcealConn: RBXScriptConnection?,
	dummyWatchConn: RBXScriptConnection?,
	concealedDummy: Model?,
	fenceUpgradeToken: number,
	lastCompanionHatchAt: number,
	activeDummyCloud: VfxManager.PoofCloudHandle?,
	activeFenceCloud: VfxManager.PoofCloudHandle?,
	lastDummyVisual: Model?,
	lastFenceAssembly: Model?,
	fenceRestore: (() -> ())?,
}
type Popup = {
	anchor: Part,
	gui: BillboardGui,
	label: TextLabel,
	stroke: UIStroke,
	origin: Vector3,
	amount: string,
}

local player = Players.LocalPlayer
if player.Parent == nil then
	return
end

local fx = Instance.new("Folder")
fx.Name = "PenWorldFx"

local gold = UITheme.color(UIThemeTokens.COLORS.AccentGold)
local dark = UITheme.color(UIThemeTokens.COLORS.StrokeDark)
local popups: { Popup } = {}
for _ = 1, POPUP_COUNT do
	local anchor = Instance.new("Part")
	anchor.Name = "GoldPopupAnchor"
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.Anchored = true
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.CastShadow = false

	local gui = Instance.new("BillboardGui")
	gui.Name = "GoldPopup"
	gui.Size = UDim2.fromScale(4.4, 1.3)
	gui.MaxDistance = 65
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.AutoLocalize = false
	gui.Enabled = false
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = UITheme.resolveFont("display")
	label.Text = ""
	label.TextColor3 = gold
	ResponsiveCanvas.fitText(label, 32, 14)
	label.Parent = gui
	UITheme.applyGradientText(label, "Gold", 2.5)
	local strokeChild = label:FindFirstChild("ThemeStroke")
	local stroke = if strokeChild ~= nil and strokeChild:IsA("UIStroke")
		then strokeChild
		else UITheme.applyStroke(label, dark, UIThemeTokens.STROKES.text, 0)

	anchor.Parent = fx
	table.insert(
		popups,
		{ anchor = anchor, gui = gui, label = label, stroke = stroke, origin = Vector3.zero, amount = "" }
	)
end
fx.Parent = Workspace

local activePopups = 0
local nextCompanionSpawnSeq = 0
local popupAge = 0
local goldTickAccum = 0
local cageTimerAccum = 0
local earners: { PenWorldRules.GoldEarner } = {}
local plots: { [Model]: Plot } = {}
local connections: Connections = {}
local lobbyConnections: Connections = {}
local lobby: Folder? = nil
local ownedPlot: Plot? = nil
local warmedDummyTiers: { [number]: boolean } = {}
local cleaned = false
type HatchClaim = {
	uid: string,
	monsterId: number,
	gradeId: number,
	slotIndex: number?,
	destination: "Pen" | "Inventory",
	finished: boolean,
}
local activeHatch: HatchClaim? = nil
local releasedHatchUids: { [string]: boolean } = {}
local cutscenePlayedUids: { [string]: boolean } = {}
local legacyReleaseTokens: { [string]: number } = {}
local hiddenCageParts: { { part: BasePart, modifier: number } } = {}
local random = Random.new()
local wanderConfig = PenWorldRules.defaultWanderConfig()
local bossWanderConfig = PenWorldRules.bossWanderConfig()
local dungeonData = DungeonTableLoader.build({
	consts = TableData.rows("ConstDataSheet"),
	dungeons = TableData.rows("DungeonDataSheet"),
	monsters = TableData.rows("MonsterDataSheet"),
	bossParts = TableData.rows("BossPartDataSheet"),
	bossPatterns = TableData.rows("BossPatternDataSheet"),
	mobWeapons = TableData.rows("MobWeaponDataSheet"),
})
local useTempCombatPrefabs = dungeonData.useTempCombatPrefabs
MobR15AnimFallback.init()

local function rng(): number
	return random:NextNumber()
end

local function disconnectAll(list: Connections)
	for _, connection in list do
		connection:Disconnect()
	end
	table.clear(list)
end

local function clearPopups()
	for index = 1, activePopups do
		popups[index].gui.Enabled = false
	end
	activePopups = 0
end

local function refreshPopupText(popup: Popup)
	local key = LocalizationKeys.Pen_Popup_GoldTick
	local text = Localization.getText(key, nil, { amount = popup.amount })
	popup.label.Text = if text ~= key then text else ""
end

local function animatePopups()
	local alpha = popupAge / POPUP_LIFE
	local fade = math.clamp((alpha - FADE_START) / (1 - FADE_START), 0, 1)
	local transparency = fade * fade * (3 - 2 * fade)
	local offset = GOLD_OFFSET * alpha
	for index = 1, activePopups do
		local popup = popups[index]
		popup.anchor.Position = popup.origin + offset
		popup.label.TextTransparency = transparency
		popup.stroke.Transparency = transparency
	end
end

local function isOwned(plot: Plot): boolean
	local currentLobby = lobby
	return currentLobby ~= nil
		and currentLobby.Parent == Workspace
		and plot.model.Parent == currentLobby
		and plot.model:GetAttribute("OwnerUserId") == player.UserId
end

local function readPlotDummyLevel(plot: Plot): number
	local value = plot.model:GetAttribute("DummyLevel")
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return 1
end

local warmUpcomingDummyAssets: (number) -> ()

local function setOwnedPlot(plot: Plot?)
	if ownedPlot ~= plot then
		ownedPlot = plot
		goldTickAccum = 0
		clearPopups()
		if plot ~= nil then
			warmUpcomingDummyAssets(readPlotDummyLevel(plot))
		end
	end
end

local function refreshOwnedPlot()
	local current = ownedPlot
	if current ~= nil and plots[current.model] == current and isOwned(current) then
		return
	end
	for _, plot in plots do
		if isOwned(plot) then
			setOwnedPlot(plot)
			return
		end
	end
	setOwnedPlot(nil)
end

local function updateBounds(plot: Plot)
	local ground = plot.ground
	local min = ground and ground:FindFirstChild(MIN_BOUND_NAME)
	local max = ground and ground:FindFirstChild(MAX_BOUND_NAME)
	if min ~= nil and min:IsA("Attachment") and max ~= nil and max:IsA("Attachment") then
		local pivot = plot.model:GetPivot()
		local lo = pivot:PointToObjectSpace(min.WorldPosition)
		local hi = pivot:PointToObjectSpace(max.WorldPosition)
		plot.rawBoundsMin = { x = lo.X, z = lo.Z }
		plot.rawBoundsMax = { x = hi.X, z = hi.Z }
		plot.bounds = PenWorldRules.computeRoamBounds(plot.rawBoundsMin, plot.rawBoundsMax)
	else
		local side = plot.model:GetAttribute("PlotSideLength")
		local depth = plot.model:GetAttribute("PlotDepth")
		local halfX = if type(side) == "number" and side == side and side > 0 then side * 0.5 else RAW_FALLBACK_MAX.x
		local halfZ = if type(depth) == "number"
				and depth == depth
				and depth > 0
			then depth * 0.5
			else RAW_FALLBACK_MAX.z
		plot.rawBoundsMin = { x = -halfX, z = -halfZ }
		plot.rawBoundsMax = { x = halfX, z = halfZ }
		plot.bounds = PenWorldRules.computeRoamBounds(plot.rawBoundsMin, plot.rawBoundsMax)
	end
end

local function refreshGround(plot: Plot)
	local child = plot.model:FindFirstChild(GROUND_NAME)
	local ground = if child ~= nil and child:IsA("BasePart") then child else nil
	if plot.ground == ground then
		return
	end
	disconnectAll(plot.groundConnections)
	plot.ground = ground
	if ownedPlot == plot then
		clearPopups()
	end
	if ground ~= nil then
		local function onBoundChanged(bound: Instance)
			if plot.ground == ground and (bound.Name == MIN_BOUND_NAME or bound.Name == MAX_BOUND_NAME) then
				updateBounds(plot)
			end
		end
		table.insert(plot.groundConnections, ground.ChildAdded:Connect(onBoundChanged))
		table.insert(plot.groundConnections, ground.ChildRemoved:Connect(onBoundChanged))
	end
	updateBounds(plot)
end

local function isRigged(model: Model): boolean
	return model:FindFirstChildWhichIsA("AnimationController", true) ~= nil
		or model:FindFirstChildWhichIsA("Motor6D", true) ~= nil
		or model:FindFirstChildWhichIsA("HumanoidRigDescription", true) ~= nil
		or model:FindFirstChildWhichIsA("Bone", true) ~= nil
end

local function resolveVisualRoot(visual: Model): BasePart?
	if visual.PrimaryPart ~= nil then
		return visual.PrimaryPart
	end
	local named = visual:FindFirstChild("HumanoidRootPart", true)
	if named ~= nil and named:IsA("BasePart") then
		return named
	end
	local boneMesh: MeshPart? = nil
	local largest: BasePart? = nil
	local largestVolume = -1
	for _, descendant in visual:GetDescendants() do
		if descendant:IsA("MeshPart") and boneMesh == nil then
			for _, child in descendant:GetDescendants() do
				if child:IsA("Bone") then
					boneMesh = descendant
					break
				end
			end
		end
		if descendant:IsA("BasePart") then
			local size = descendant.Size
			local volume = size.X * size.Y * size.Z
			if volume > largestVolume then
				largestVolume = volume
				largest = descendant
			end
		end
	end
	if boneMesh ~= nil then
		return boneMesh
	end
	return largest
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

local function stripPenBossTailParts(model: Model)
	local doomedParts: { [Instance]: boolean } = {}
	local doomed: { Instance } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			local breakId = descendant:GetAttribute("BreakPartId")
			if
				PenWorldRules.shouldStripPenBossPart(
					descendant.Name,
					if type(breakId) == "string" then breakId else nil
				)
			then
				doomedParts[descendant] = true
				table.insert(doomed, descendant)
			end
		end
	end
	if #doomed == 0 then
		return
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("RigidConstraint") then
			local a0 = descendant.Attachment0
			local a1 = descendant.Attachment1
			if
				(a0 ~= nil and a0.Parent ~= nil and doomedParts[a0.Parent])
				or (a1 ~= nil and a1.Parent ~= nil and doomedParts[a1.Parent])
			then
				table.insert(doomed, descendant)
			end
		elseif descendant:IsA("WeldConstraint") or descendant:IsA("JointInstance") then
			local p0 = (descendant :: any).Part0
			local p1 = (descendant :: any).Part1
			if (p0 ~= nil and doomedParts[p0]) or (p1 ~= nil and doomedParts[p1]) then
				table.insert(doomed, descendant)
			end
		end
	end
	for _, instance in doomed do
		if instance.Parent ~= nil then
			instance:Destroy()
		end
	end
end

local function easeOutBack(t: number): number
	local alpha = math.clamp(t, 0, 1)
	local c1 = 1.70158
	local c3 = c1 + 1
	return 1 + c3 * ((alpha - 1) ^ 3) + c1 * ((alpha - 1) ^ 2)
end

local function easeInQuad(t: number): number
	local alpha = math.clamp(t, 0, 1)
	return alpha * alpha
end

local function preloadModelWithBudget(model: Instance, minHoldSec: number, maxWaitSec: number)
	local startedAt = os.clock()
	local done = false
	local assets: { Instance } = { model }
	for _, desc in model:GetDescendants() do
		if desc:IsA("MeshPart") or desc:IsA("SurfaceAppearance") or desc:IsA("Decal") or desc:IsA("Texture") then
			table.insert(assets, desc)
		end
	end
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(assets)
		end)
		done = true
	end)
	local deadline = startedAt + maxWaitSec
	local minUntil = startedAt + minHoldSec
	while os.clock() < deadline do
		if done and os.clock() >= minUntil then
			break
		end
		RunService.Heartbeat:Wait()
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

local function collectRootMotionTargets(visual: Model, root: BasePart?): ({ Bone }, Motor6D?)
	local bones: { Bone } = {}
	local seen: { [Bone]: boolean } = {}
	local function addBone(bone: Bone?)
		if bone ~= nil and not seen[bone] and bone:IsDescendantOf(visual) then
			seen[bone] = true
			table.insert(bones, bone)
		end
	end
	local rigDesc = visual:FindFirstChildOfClass("HumanoidRigDescription")
	if rigDesc ~= nil then
		local ok, rootJoint = pcall(function()
			return (rigDesc :: any).Root
		end)
		if ok and typeof(rootJoint) == "Instance" and rootJoint:IsA("Bone") then
			addBone(rootJoint)
		end
	end
	local rootMotor: Motor6D? = nil
	for _, descendant in visual:GetDescendants() do
		if descendant:IsA("Bone") then
			local parent = descendant.Parent
			local lower = string.lower(descendant.Name)
			if
				(parent ~= nil and parent:IsA("BasePart"))
				or lower == "root"
				or lower == "lowertorso"
				or string.sub(lower, -4) == "hips"
			then
				addBone(descendant)
			end
		elseif rootMotor == nil and descendant:IsA("Motor6D") and root ~= nil then
			if descendant.Part0 == root or descendant.Name == "Root" then
				rootMotor = descendant
			end
		end
	end
	-- Sort shallowest ancestor first so parent bone transforms are stripped before child bones.
	table.sort(bones, function(a, b)
		local depthA = 0
		local curA: Instance? = a.Parent
		while curA ~= nil and curA ~= visual do
			depthA += 1
			curA = curA.Parent
		end
		local depthB = 0
		local curB: Instance? = b.Parent
		while curB ~= nil and curB ~= visual do
			depthB += 1
			curB = curB.Parent
		end
		return depthA < depthB
	end)
	return bones, rootMotor
end

local function stripRootMotionXZ(companion: Companion)
	local root = companion.visualRoot
	if root == nil or root.Parent == nil then
		return
	end
	local up = root.CFrame.UpVector
	for _, bone in companion.rootBones do
		if bone.Parent ~= nil then
			local t = bone.Transform
			local pos = t.Position
			if pos.X * pos.X + pos.Y * pos.Y + pos.Z * pos.Z > 1e-8 then
				local parent = bone.Parent
				local parentWorldCf: CFrame? = nil
				if parent:IsA("Bone") then
					parentWorldCf = parent.TransformedWorldCFrame
				elseif parent:IsA("BasePart") then
					parentWorldCf = parent.CFrame
				end
				if parentWorldCf ~= nil then
					local baseWorldCf = parentWorldCf * bone.CFrame
					local worldShift = baseWorldCf:VectorToWorldSpace(pos)
					local verticalShift = up * worldShift:Dot(up)
					local keptPos = baseWorldCf:VectorToObjectSpace(verticalShift)
					bone.Transform = CFrame.new(keptPos) * t.Rotation
				end
			end
		end
	end
	local motor = companion.rootMotor
	if motor ~= nil and motor.Parent ~= nil and motor.Part0 ~= nil then
		local t = motor.Transform
		local pos = t.Position
		if pos.X * pos.X + pos.Y * pos.Y + pos.Z * pos.Z > 1e-8 then
			local baseWorldCf = motor.Part0.CFrame * motor.C0
			local worldShift = baseWorldCf:VectorToWorldSpace(pos)
			local verticalShift = up * worldShift:Dot(up)
			local keptPos = baseWorldCf:VectorToObjectSpace(verticalShift)
			motor.Transform = CFrame.new(keptPos) * t.Rotation
		end
	end
end

local function clearCompanionVisual(part: BasePart, companion: Companion)
	local visual = companion.visual
	companion.visual = nil
	companion.visualRoot = nil
	table.clear(companion.rootBones)
	companion.rootMotor = nil
	if visual ~= nil then
		VfxManager.detachCompanionGradeAura(visual)
		Gym.release(visual)
		AnimationDriver.cleanup(visual)
		visual:Destroy()
	end
	part.LocalTransparencyModifier = 0
end

local function findPrefabTemplate(prefabName: string): Model?
	if prefabName == "" and useTempCombatPrefabs ~= true then
		return nil
	end
	local prefabs = ReplicatedStorage:FindFirstChild(PREFABS_NAME)
	local category = PrefabContractRules.inferCategory(prefabName)
	local combatCategory = if category == "Boss" then "Boss" else "FieldMob"
	local path = PrefabContractRules.resolveCombatPrefabPath(combatCategory, prefabName, useTempCombatPrefabs)
	local template = findPath(prefabs, path)
	if template == nil then
		local fallbackPath = PrefabContractRules.resolveStageFallbackPath(path)
		if fallbackPath ~= nil then
			template = findPath(prefabs, fallbackPath)
		end
	end
	if template ~= nil and template:IsA("Model") then
		return template
	end
	return nil
end

local function concealCompanion(companion: Companion)
	local visual = companion.visual
	if visual == nil then
		return
	end
	for _, descendant in visual:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = 1
		end
	end
	VfxManager.setCompanionGradeAuraVisible(visual, false)
end

local function showCompanion(companion: Companion)
	local visual = companion.visual
	if visual == nil then
		return
	end
	for _, descendant in visual:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = 0
		end
	end
	VfxManager.setCompanionGradeAuraVisible(visual, true)
end

local function hatchIsRecent(part: BasePart): boolean
	local hatchedAt = part:GetAttribute("HatchedAt")
	return PenWorldRules.isRecentHatch(
		if type(hatchedAt) == "number" then hatchedAt else nil,
		Workspace:GetServerTimeNow(),
		4
	)
end

local function shouldHoldFreshHatch(plot: Plot, part: BasePart, companion: Companion): boolean
	if not isOwned(plot) then
		return false
	end
	if activeHatch ~= nil and not activeHatch.finished and activeHatch.destination == "Pen" then
		if companion.uid == activeHatch.uid then
			return true
		end
	end
	if companion.uid ~= nil and releasedHatchUids[companion.uid] == true then
		return false
	end
	if companion.uid ~= nil and cutscenePlayedUids[companion.uid] == true then
		return false
	end
	return hatchIsRecent(part)
end

local function findCompanion(uid: string): (Plot?, BasePart?, Companion?)
	for _, plot in plots do
		for part, companion in plot.companions do
			if companion.uid == uid then
				return plot, part, companion
			end
		end
	end
	return nil, nil, nil
end

local function playLegacyHatchPoof(plot: Plot, part: BasePart, companion: Companion)
	if companion.legacyPoofPlayed then
		return
	end
	companion.legacyPoofPlayed = true
	companion.hatchPopElapsed = 0
	companion.hatchPopDuration = 0.52
	local visual = companion.visual
	if visual ~= nil then
		visual:ScaleTo(math.max(0.01, companion.targetScale * 0.05))
	end
	plot.lastCompanionHatchAt = os.clock()
	local groundY = plot.model:GetPivot().Position.Y
	local poofPos = Vector3.new(part.Position.X, groundY, part.Position.Z)
	local cloud = VfxManager.spawnPoofCloud(poofPos, 2.8, Color3.fromRGB(255, 248, 224))
	VfxManager.playAt("VFX_Cage_Open", CFrame.new(poofPos + Vector3.new(0, 1.0, 0)))
	SoundManager.playCue("CageOpen", { position = poofPos })
	task.delay(0.24, function()
		cloud.fadeOut(0.42)
	end)
end

local function releaseHeldCompanion(uid: string, playLegacy: boolean)
	releasedHatchUids[uid] = true
	local plot, part, companion = findCompanion(uid)
	if plot == nil or part == nil or companion == nil then
		return
	end
	companion.cutsceneHold = false
	companion.cutscenePosing = false
	part.LocalTransparencyModifier = if companion.visual ~= nil then 1 else 0
	showCompanion(companion)
	if playLegacy then
		playLegacyHatchPoof(plot, part, companion)
	end
end

local function armLegacyRelease(uid: string)
	if activeHatch ~= nil and activeHatch.uid == uid and not activeHatch.finished then
		return
	end
	if releasedHatchUids[uid] == true then
		return
	end
	local token = (legacyReleaseTokens[uid] or 0) + 1
	legacyReleaseTokens[uid] = token
	task.delay(0.75, function()
		if cleaned or legacyReleaseTokens[uid] ~= token or releasedHatchUids[uid] == true then
			return
		end
		if activeHatch ~= nil and activeHatch.uid == uid and not activeHatch.finished then
			return
		end
		releaseHeldCompanion(uid, true)
	end)
end

local function cancelLegacyRelease(uid: string)
	legacyReleaseTokens[uid] = (legacyReleaseTokens[uid] or 0) + 1
end

local function holdCompanionNow(part: BasePart, companion: Companion)
	companion.cutsceneHold = true
	companion.hatchPlayed = true
	companion.cutscenePosing = false
	companion.hatchPopElapsed = nil
	part.LocalTransparencyModifier = 1
	concealCompanion(companion)
	if companion.uid ~= nil then
		armLegacyRelease(companion.uid)
	end
end

-- Replaces the whitebox cube with the mirrored monster prefab when one exists; otherwise nothing changes.
local function refreshCompanionVisual(plot: Plot, part: BasePart, companion: Companion)
	clearCompanionVisual(part, companion)
	local attribute = part:GetAttribute("PrefabName")
	local prefabName = if type(attribute) == "string" then attribute else ""
	companion.prefabName = prefabName
	companion.footOffset = 0
	companion.bodyRadius = 1.5
	companion.isBoss = PrefabContractRules.inferCategory(prefabName) == "Boss"
	companion.rigged = false
	companion.targetScale = 1
	companion.hatchPopElapsed = nil
	local template = findPrefabTemplate(prefabName)
	if template == nil and companion.isBoss and (prefabName == "Stage14/Boss" or prefabName == "Stage15/Boss") then
		template = findPrefabTemplate("Stage13/Boss") or findPrefabTemplate("Stage1/Boss")
	end
	if template == nil then
		if shouldHoldFreshHatch(plot, part, companion) then
			holdCompanionNow(part, companion)
		end
		return
	end
	local visual = template:Clone()
	stripUnsafe(visual)
	if prefabName ~= "" then
		visual:SetAttribute("PrefabName", prefabName)
	end
	-- Item 15: Remove breakable Tail part from tamed Boss companions in 1F Pen before measuring bounds.
	if companion.isBoss then
		stripPenBossTailParts(visual)
		require(ReplicatedStorage.Core.BossVisual).applyPen(visual, prefabName, part:GetAttribute("GradeId") or 1)
	end
	local targetScale = visual:GetScale()
	if targetScale ~= targetScale or targetScale <= 0 then
		targetScale = 1
	end
	companion.targetScale = targetScale
	local root = resolveVisualRoot(visual)
	if root ~= nil then
		root.PivotOffset = CFrame.identity
		visual.PrimaryPart = root
		visual.WorldPivot = root.CFrame
		visual:PivotTo(CFrame.new(0, 0, 0))
		local ok, boxCf, boxSize = pcall(visual.GetBoundingBox, visual)
		local bodyMinY = root.Position.Y - 0.5
		local horizontal = 1.5
		if ok and typeof(boxCf) == "CFrame" and typeof(boxSize) == "Vector3" then
			bodyMinY = boxCf.Position.Y - boxSize.Y * 0.5
			horizontal = math.max(boxSize.X, boxSize.Z) * 0.5 * 1.1
		end
		companion.footOffset = math.max(0.5, root.Position.Y - bodyMinY)
		companion.bodyRadius = math.max(1.5, horizontal)
	end
	local rigged = root ~= nil and isRigged(visual)
	companion.rigged = rigged
	companion.visualRoot = root
	if rigged then
		ensureAnimController(visual)
		companion.rootBones, companion.rootMotor = collectRootMotionTargets(visual, root)
	end
	for _, descendant in visual:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = not rigged or descendant == root
			if rigged then
				descendant.Massless = descendant ~= root
			end
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
		end
	end
	visual.Name = "CompanionVisual"
	local lift = if root ~= nil then companion.footOffset - companion.baseHeight else -companion.baseHeight
	local agent = companion.agent
	if agent ~= nil then
		local updatedBounds = PenWorldRules.computeAgentRoamBounds(
			plot.rawBoundsMin,
			plot.rawBoundsMax,
			companion.bodyRadius,
			WALL_CLEARANCE
		)
		local clamped = PenWorldRules.clampToBounds({ x = agent.x, z = agent.z }, updatedBounds)
		agent.x = clamped.x
		agent.z = clamped.z
		visual:PivotTo(
			plot.model:GetPivot() * CFrame.new(agent.x, companion.footOffset, agent.z) * CFrame.Angles(0, agent.yaw, 0)
		)
	else
		visual:PivotTo(part.CFrame * CFrame.new(0, lift, 0))
	end
	visual.Parent = fx
	companion.visual = visual
	part.LocalTransparencyModifier = 1
	-- Attach at full scale, before any hatch pop-in shrinks the model.
	VfxManager.attachCompanionGradeAura(visual, part:GetAttribute("GradeId") or 1)

	if shouldHoldFreshHatch(plot, part, companion) then
		holdCompanionNow(part, companion)
		return
	end

	-- Item 11: Poof VFX + scale-up pop-in Tween when newly hatched from a Capture Cage.
	local hatchedAt = part:GetAttribute("HatchedAt")
	if
		not companion.hatchPlayed
		and PenWorldRules.isRecentHatch(
			if type(hatchedAt) == "number" then hatchedAt else nil,
			Workspace:GetServerTimeNow(),
			4.0
		)
	then
		companion.hatchPlayed = true
		companion.hatchPopElapsed = 0
		companion.hatchPopDuration = 0.52
		plot.lastCompanionHatchAt = os.clock()
		visual:ScaleTo(math.max(0.01, targetScale * 0.05))
		local groundY = plot.model:GetPivot().Position.Y
		local poofPos = Vector3.new(part.Position.X, groundY, part.Position.Z)
		local poofRadius = math.clamp(companion.bodyRadius * 0.85, 2.2, 6.5)
		local cloud = VfxManager.spawnPoofCloud(poofPos, poofRadius, Color3.fromRGB(255, 248, 224))
		VfxManager.playAt("VFX_Cage_Open", CFrame.new(poofPos + Vector3.new(0, 1.0, 0)))
		SoundManager.playCue("CageOpen", { position = poofPos })
		task.delay(0.24, function()
			cloud.fadeOut(0.42)
		end)
	end
end

local function untrackCompanion(plot: Plot, part: BasePart)
	local companion = plot.companions[part]
	if companion ~= nil then
		if companion.uidConnection ~= nil then
			companion.uidConnection:Disconnect()
		end
		if companion.prefabConnection ~= nil then
			companion.prefabConnection:Disconnect()
		end
		disconnectAll(companion.overheadConnections)
		clearCompanionVisual(part, companion)
		plot.companions[part] = nil
	end
end

local function resolveCageCore(model: Model): BasePart?
	if model.Parent == nil then
		return nil
	end
	local primary = model.PrimaryPart
	if primary ~= nil and type(primary:GetAttribute("CageUid")) == "string" then
		return primary
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and type(descendant:GetAttribute("CageUid")) == "string" then
			return descendant
		end
	end
	if model.Name == "CaptureCage" then
		return primary
	end
	return nil
end

local function isCageModel(inst: Instance): boolean
	if not inst:IsA("Model") then
		return false
	end
	return inst.Name == "CaptureCage" or type(inst:GetAttribute("CageUid")) == "string" or resolveCageCore(inst) ~= nil
end

local function resolveCageWidgets(model: Model): (TextLabel?, TextLabel?, TextLabel?, Frame?)
	local plate = model:FindFirstChild("Nameplate", true)
	if plate == nil or not plate:IsA("BillboardGui") then
		return nil, nil, nil, nil
	end
	local legacy = plate:FindFirstChild("Label", true)
	local nameLabel = plate:FindFirstChild("NameLabel", true)
	local timerLabel = plate:FindFirstChild("TimerLabel", true)
	local fill = plate:FindFirstChild("ProgressFill", true)
	return if legacy ~= nil and legacy:IsA("TextLabel") then legacy else nil,
		if nameLabel ~= nil and nameLabel:IsA("TextLabel") then nameLabel else nil,
		if timerLabel ~= nil and timerLabel:IsA("TextLabel") then timerLabel else nil,
		if fill ~= nil and fill:IsA("Frame") then fill else nil
end

local function bindCageWidgets(cage: CageWatch)
	local legacy, nameLabel, timerLabel, fill = resolveCageWidgets(cage.model)
	if nameLabel ~= nil then
		cage.nameLabel = nameLabel
	end
	if timerLabel ~= nil then
		cage.timerLabel = timerLabel
	end
	if fill ~= nil then
		cage.progressFill = fill
	end
	if legacy ~= nil then
		cage.label = legacy
	end
end

local function widgetMissing(widget: Instance?): boolean
	return widget == nil or widget.Parent == nil
end

local function readCageAttribute(cage: CageWatch, attributeName: string): any
	local core = cage.core
	if core ~= nil then
		local value = core:GetAttribute(attributeName)
		if value ~= nil then
			return value
		end
	end
	return cage.model:GetAttribute(attributeName)
end

local function readCageNumber(cage: CageWatch, attributeName: string): number?
	local value = readCageAttribute(cage, attributeName)
	if type(value) == "number" then
		return value
	end
	return nil
end

local function colorFromHex(hex: string): Color3
	local red = tonumber(string.sub(hex, 2, 3), 16) or 184
	local green = tonumber(string.sub(hex, 4, 5), 16) or 192
	local blue = tonumber(string.sub(hex, 6, 7), 16) or 204
	return Color3.fromRGB(red, green, blue)
end

local CAGE_GRADE_COLORS: { [number]: Color3 } = {}
for _, row in TableData.rows("GradeDataSheet") do
	local gradeId = tonumber(row.Id)
	if gradeId ~= nil and type(row.ColorHex) == "string" then
		CAGE_GRADE_COLORS[gradeId] = colorFromHex(row.ColorHex)
	end
end

local MONSTER_NAME_KEYS: { [string]: string } = {}
local MONSTER_PREFABS: { [number]: string } = {}
local GRADE_NAME_KEYS: { [number]: string } = {}
local PEN_GOLD_CONFIG: PenIdleRules.PenConfig = {
	maxEggQueue = 8,
	offlineCapSeconds = 0,
	grades = {},
	monsters = {},
	eggs = {},
	penLevels = {},
}
local HATCH_CUTSCENE_SEC = 2.25

local function sheetNumber(row: { [string]: string }, key: string): number?
	local parsed = tonumber(row[key])
	if parsed == nil or parsed ~= parsed or parsed >= math.huge or parsed <= -math.huge then
		return nil
	end
	return parsed
end

for _, row in TableData.rows("GradeDataSheet") do
	local id = sheetNumber(row, "Id")
	local mult = if id ~= nil then sheetNumber(row, "PenGoldMult") else nil
	if id ~= nil and mult ~= nil then
		local weight = sheetNumber(row, "DefaultRollWeight")
		local gradeId = math.floor(id)
		PEN_GOLD_CONFIG.grades[gradeId] = {
			penGoldMult = mult,
			defaultRollWeight = if weight ~= nil then weight else 0,
		}
		if row.NameKey ~= nil and row.NameKey ~= "" then
			GRADE_NAME_KEYS[gradeId] = row.NameKey
		end
	end
end
for _, row in TableData.rows("MonsterDataSheet") do
	local id = sheetNumber(row, "Id")
	local rate = if id ~= nil then sheetNumber(row, "PenGoldPerSec") else nil
	if id ~= nil and rate ~= nil then
		local monsterId = math.floor(id)
		PEN_GOLD_CONFIG.monsters[monsterId] = { penGoldPerSec = rate }
		if row.NameKey ~= nil and row.NameKey ~= "" then
			MONSTER_NAME_KEYS[tostring(monsterId)] = row.NameKey
		end
		if row.PrefabName ~= nil and row.PrefabName ~= "" then
			MONSTER_PREFABS[monsterId] = row.PrefabName
		end
	end
end
for _, row in TableData.rows("FacilityUpgradeDataSheet") do
	if row.FacilityType == "Pen" then
		local level = sheetNumber(row, "Level")
		local cost = if level ~= nil then sheetNumber(row, "UpgradeGoldCost") else nil
		local slots = if level ~= nil then sheetNumber(row, "PenSlots") else nil
		local goldMult = if level ~= nil then sheetNumber(row, "PenGoldMult") else nil
		local hatchMult = if level ~= nil then sheetNumber(row, "PenHatchSpeedMult") else nil
		if level ~= nil and cost ~= nil and slots ~= nil and goldMult ~= nil and hatchMult ~= nil then
			PEN_GOLD_CONFIG.penLevels[math.floor(level)] = {
				upgradeGoldCost = cost,
				penSlots = slots,
				penGoldMult = goldMult,
				penHatchSpeedMult = hatchMult,
			}
		end
	end
end
for _, row in TableData.rows("ConstDataSheet") do
	if row.Key == "CageHatchCutsceneDurationSec" then
		local parsed = tonumber(row.Value)
		if parsed ~= nil and parsed == parsed and parsed > 0 and parsed < math.huge then
			HATCH_CUTSCENE_SEC = parsed
		end
	end
end

local GRADE_TEXT_PRESETS: { [number]: UIThemeTokens.TextGradientKey } = {
	[1] = "Primary",
	[2] = "Rare",
	[3] = "Epic",
	[4] = "Legendary",
	[5] = "Mythic",
}

local function applyWorldGradient(label: TextLabel, preset: UIThemeTokens.TextGradientKey, thickness: number)
	if label:GetAttribute("WorldTextPreset") == preset and label:FindFirstChild("ThemeGradient") ~= nil then
		label.Font = UITheme.resolveFont("display")
		return
	end
	label:SetAttribute("WorldTextPreset", preset)
	label.Font = UITheme.resolveFont("display")
	label.TextStrokeTransparency = 1
	UITheme.applyGradientText(label, preset, thickness)
end

local function gradePreset(gradeId: number?): UIThemeTokens.TextGradientKey
	if gradeId == nil then
		return "Primary"
	end
	return GRADE_TEXT_PRESETS[math.clamp(math.floor(gradeId), 1, 5)] or "Primary"
end

local function styleCompanionOverhead(part: BasePart)
	local plate = part:FindFirstChild("Nameplate")
	if plate == nil or not plate:IsA("BillboardGui") then
		return
	end
	-- Preserve stud Size / MaxDistance from the server plate.
	local label = plate:FindFirstChild("Label")
	if label ~= nil and label:IsA("TextLabel") then
		label.BackgroundTransparency = 1
		label.Visible = false
		label.Text = ""
	end

	local existingFrame = plate:FindFirstChild("GradeFrame")
	local gradeFrame: Frame
	if existingFrame ~= nil and existingFrame:IsA("Frame") then
		gradeFrame = existingFrame
	else
		gradeFrame = Instance.new("Frame")
		gradeFrame.Name = "GradeFrame"
		gradeFrame.Size = UDim2.fromScale(0.96, 0.86)
		gradeFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		gradeFrame.Position = UDim2.fromScale(0.5, 0.5)
		gradeFrame.BorderSizePixel = 0
		Instance.new("UICorner").Parent = gradeFrame
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Transparency = 0.05
		stroke.Parent = gradeFrame
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0.08, 0)
		padding.PaddingRight = UDim.new(0.08, 0)
		padding.PaddingTop = UDim.new(0.12, 0)
		padding.PaddingBottom = UDim.new(0.12, 0)
		padding.Parent = gradeFrame
		gradeFrame.Parent = plate
	end

	-- This runs on a timer, so restyle only when the grade actually changes.
	local gradeRules = require(ReplicatedStorage.Shared.Rules.CompanionGradeVisualRules)
	local gradeId = gradeRules.sanitizeGradeId(part:GetAttribute("GradeId"))
	if gradeFrame:GetAttribute("StyledGradeId") ~= gradeId then
		gradeFrame:SetAttribute("StyledGradeId", gradeId)
		local borderSpec = gradeRules.getOverheadBorder(gradeId)
		local bg, rim = borderSpec.bgColor, borderSpec.strokeColor
		gradeFrame.BackgroundColor3 = Color3.fromRGB(bg.r, bg.g, bg.b)
		gradeFrame.BackgroundTransparency = borderSpec.bgTransparency
		local corner = gradeFrame:FindFirstChildOfClass("UICorner")
		if corner ~= nil then
			corner.CornerRadius = UDim.new(borderSpec.cornerRadiusScale, 0)
		end
		local stroke = gradeFrame:FindFirstChildOfClass("UIStroke")
		if stroke ~= nil then
			stroke.Color = Color3.fromRGB(rim.r, rim.g, rim.b)
			stroke.Thickness = borderSpec.strokeThickness
		end
	end

	local income = gradeFrame:FindFirstChild("IncomeLabel") or plate:FindFirstChild("IncomeLabel")
	if income == nil or not income:IsA("TextLabel") then
		local created = Instance.new("TextLabel")
		created.Name = "IncomeLabel"
		created.BackgroundTransparency = 1
		created.BorderSizePixel = 0
		created.TextScaled = true
		created.AutoLocalize = false
		created.Parent = gradeFrame
		local constraint = Instance.new("UITextSizeConstraint")
		constraint.MaxTextSize = 26
		constraint.MinTextSize = 12
		constraint.Parent = created
		income = created
	end
	local incomeLabel = income :: TextLabel
	if incomeLabel.Parent ~= gradeFrame then
		incomeLabel.Parent = gradeFrame
	end
	incomeLabel.Position = UDim2.fromScale(0, 0)
	incomeLabel.Size = UDim2.fromScale(1, 1)
	local goldPerSec = part:GetAttribute("GoldPerSec")
	local amount = if type(goldPerSec) == "number" and goldPerSec == goldPerSec then goldPerSec else 0
	incomeLabel.Text = Localization.getText(LocalizationKeys.Hud_GoldPerSec, nil, {
		amount = BigNumberRules.format(amount),
	})
	applyWorldGradient(incomeLabel, "Gold", 2.5)
end

local function applyCageGradeTint(cage: CageWatch)
	local gradeId = readCageNumber(cage, "CageGradeId")
	if gradeId == nil or gradeId ~= gradeId or gradeId % 1 ~= 0 or gradeId < 1 or gradeId > 5 then
		return
	end
	local color = CAGE_GRADE_COLORS[gradeId]
	if color == nil then
		return
	end
	local plate = cage.model:FindFirstChild("Nameplate", true)
	if plate ~= nil then
		local stroke = plate:FindFirstChildWhichIsA("UIStroke", true)
		if stroke ~= nil then
			stroke.Color = color
			stroke.Thickness = 3
			stroke.Transparency = 0.08
		end
		local backdrop = plate:FindFirstChild("Backdrop")
		if backdrop ~= nil and backdrop:IsA("Frame") then
			backdrop.BackgroundTransparency = 0.42
		end
	end
	local nameLabel = cage.nameLabel
	if nameLabel ~= nil and nameLabel.Parent ~= nil then
		applyWorldGradient(nameLabel, gradePreset(gradeId), 3)
	end
end

local function writeCageTimer(cage: CageWatch)
	if cage.model.Parent == nil then
		return
	end
	if cage.core == nil or cage.core.Parent == nil then
		cage.core = resolveCageCore(cage.model)
	end
	if
		widgetMissing(cage.nameLabel)
		or widgetMissing(cage.timerLabel)
		or widgetMissing(cage.progressFill)
		or widgetMissing(cage.label)
	then
		bindCageWidgets(cage)
	end

	local readyAt = readCageNumber(cage, "HatchReadyAt")
	local placedAt = readCageNumber(cage, "HatchPlacedAt")
	local durationAttr = readCageNumber(cage, "HatchDurationSec")
	local syncedAt = readCageNumber(cage, "HatchSyncedAt")
	local remainingAtSync = readCageNumber(cage, "HatchRemainingAtSync")
	local now = Workspace:GetServerTimeNow()
	local remaining = PenWorldRules.computeCageRemainingSeconds(readyAt, now, syncedAt, remainingAtSync)
	local totalDuration = if durationAttr ~= nil and durationAttr > 0
		then durationAttr
		elseif readyAt ~= nil and placedAt ~= nil then math.max(1, readyAt - placedAt)
		else 1
	local progress = PenWorldRules.computeCageProgress(totalDuration, remaining)

	local nameLabel = cage.nameLabel
	local timerLabel = cage.timerLabel
	local legacy = cage.label
	local fill = cage.progressFill
	local hasTimer = timerLabel ~= nil and timerLabel.Parent ~= nil
	local hasLegacy = legacy ~= nil and legacy.Parent ~= nil
	local hasName = nameLabel ~= nil and nameLabel.Parent ~= nil
	local hasFill = fill ~= nil and fill.Parent ~= nil
	if not hasTimer and not hasLegacy and not hasName and not hasFill then
		return
	end

	local nameKeyAttr = readCageAttribute(cage, "EggNameKey")
	local nameKey = if type(nameKeyAttr) == "string" then nameKeyAttr else ""
	local nameText = if nameKey ~= "" then Localization.getText(nameKey, nil) else ""
	if hasName and nameLabel ~= nil then
		nameLabel.Text = nameText
	end

	if remaining > 0 then
		local timeText = PenWorldRules.formatRemainingTime(remaining)
		if hasTimer and timerLabel ~= nil then
			timerLabel.Text = timeText
			timerLabel.TextTransparency = 0
			applyWorldGradient(timerLabel, "Gold", 3)
		elseif hasLegacy and legacy ~= nil then
			if nameText ~= "" then
				legacy.Text = nameText .. "\n" .. timeText
			else
				legacy.Text = timeText
			end
			legacy.TextTransparency = 0
			applyWorldGradient(legacy, "Gold", 3)
		end
	else
		local readyText = Localization.getText(LocalizationKeys.Common_Ready, nil)
		if hasTimer and timerLabel ~= nil then
			timerLabel.Text = readyText
			applyWorldGradient(timerLabel, "Friend", 3)
		elseif hasLegacy and legacy ~= nil then
			if nameText ~= "" then
				legacy.Text = nameText .. "\n" .. readyText
			else
				legacy.Text = readyText
			end
			applyWorldGradient(legacy, "Friend", 3)
		end
	end
	if hasFill and fill ~= nil then
		fill.Size = UDim2.fromScale(progress, 1)
	end
	applyCageGradeTint(cage)
	if hasName and nameLabel ~= nil then
		nameLabel.Font = UITheme.resolveFont("display")
	end
end

-- Server feedback can arrive before the corresponding plot model or its parts.
local hideIncomingPlacement: ((Plot, CageWatch) -> ())? = nil

local function relinkCage(plot: Plot, model: Model, watch: CageWatch)
	if plot.cages[model] ~= watch then
		return
	end
	watch.core = resolveCageCore(model)
	if hideIncomingPlacement then
		hideIncomingPlacement(plot, watch)
	end
	bindCageWidgets(watch)
	writeCageTimer(watch)
end

local function trackCage(plot: Plot, model: Model)
	if plot.cages[model] ~= nil or not isCageModel(model) then
		return
	end
	local legacy, nameLabel, timerLabel, fill = resolveCageWidgets(model)
	local watch: CageWatch = {
		model = model,
		core = resolveCageCore(model),
		label = legacy,
		nameLabel = nameLabel,
		timerLabel = timerLabel,
		progressFill = fill,
		connections = {},
	}
	plot.cages[model] = watch
	if hideIncomingPlacement then
		hideIncomingPlacement(plot, watch)
	end
	table.insert(
		watch.connections,
		model.DescendantAdded:Connect(function()
			relinkCage(plot, model, watch)
		end)
	)
	table.insert(
		watch.connections,
		model:GetPropertyChangedSignal("PrimaryPart"):Connect(function()
			relinkCage(plot, model, watch)
		end)
	)
	writeCageTimer(watch)
end

local function untrackCage(plot: Plot, model: Model)
	local watch = plot.cages[model]
	if watch == nil then
		return
	end
	disconnectAll(watch.connections)
	plot.cages[model] = nil
end

local function trackCompanion(plot: Plot, dynamic: Folder, child: Instance)
	if isCageModel(child) then
		return
	end
	if not child:IsA("BasePart") or child.Parent ~= dynamic or plot.companions[child] ~= nil then
		return
	end
	nextCompanionSpawnSeq += 1
	local companion: Companion = {
		uid = nil,
		agent = nil,
		baseHeight = 1.5,
		uidConnection = nil,
		prefabConnection = nil,
		overheadConnections = {},
		visual = nil,
		prefabName = "",
		footOffset = 0,
		bodyRadius = 1.5,
		isBoss = false,
		rigged = false,
		visualRoot = nil,
		rootBones = {},
		rootMotor = nil,
		targetScale = 1,
		hatchPopElapsed = nil,
		hatchPopDuration = 0.52,
		hatchPlayed = false,
		cutsceneHold = false,
		cutscenePosing = false,
		legacyPoofPlayed = false,
		spawnSeq = nextCompanionSpawnSeq,
	}
	plot.companions[child] = companion
	local function readUid()
		if plot.companions[child] ~= companion then
			return
		end
		local attribute = child:GetAttribute("CompanionUid")
		local uid = if type(attribute) == "string" then attribute else nil
		if companion.uid ~= uid then
			local hadUid = companion.uid ~= nil
			companion.uid = uid
			if hadUid then
				companion.agent = nil
			end
		end
	end
	companion.uidConnection = child:GetAttributeChangedSignal("CompanionUid"):Connect(readUid)
	companion.prefabConnection = child:GetAttributeChangedSignal("PrefabName"):Connect(function()
		if plot.companions[child] == companion then
			refreshCompanionVisual(plot, child, companion)
		end
	end)
	readUid()
	refreshCompanionVisual(plot, child, companion)
	styleCompanionOverhead(child)
	table.insert(
		companion.overheadConnections,
		child:GetAttributeChangedSignal("GoldPerSec"):Connect(function()
			if plot.companions[child] == companion then
				styleCompanionOverhead(child)
			end
		end)
	)
	table.insert(
		companion.overheadConnections,
		child:GetAttributeChangedSignal("GradeId"):Connect(function()
			if plot.companions[child] == companion then
				styleCompanionOverhead(child)
				local visual = companion.visual
				if visual ~= nil then
					VfxManager.attachCompanionGradeAura(visual, child:GetAttribute("GradeId") or 1)
					if companion.cutsceneHold and not companion.cutscenePosing then
						VfxManager.setCompanionGradeAuraVisible(visual, false)
					end
				end
			end
		end)
	)
	table.insert(
		companion.overheadConnections,
		child.ChildAdded:Connect(function(added)
			if added.Name == "Nameplate" and plot.companions[child] == companion then
				styleCompanionOverhead(child)
			end
		end)
	)
end

local function clearDynamic(plot: Plot)
	Gym.clear(plot)
	disconnectAll(plot.dynamicConnections)
	for part in plot.companions do
		untrackCompanion(plot, part)
	end
	local cages: { Model } = {}
	for model in plot.cages do
		table.insert(cages, model)
	end
	for _, model in cages do
		untrackCage(plot, model)
	end
	plot.dynamic = nil
end

local function refreshDynamic(plot: Plot)
	local child = plot.model:FindFirstChild(DYNAMIC_NAME)
	local dynamic = if child ~= nil and child:IsA("Folder") then child else nil
	if plot.dynamic == dynamic then
		return
	end
	clearDynamic(plot)
	plot.dynamic = dynamic
	if ownedPlot == plot then
		clearPopups()
	end
	if dynamic == nil then
		return
	end
	table.insert(
		plot.dynamicConnections,
		dynamic.ChildAdded:Connect(function(added)
			if plot.dynamic ~= dynamic then
				return
			end
			if isCageModel(added) then
				trackCage(plot, added)
				return
			end
			trackCompanion(plot, dynamic, added)
		end)
	)
	table.insert(
		plot.dynamicConnections,
		dynamic.ChildRemoved:Connect(function(removed)
			if plot.dynamic ~= dynamic then
				return
			end
			if removed:IsA("Model") and (removed.Name == "CaptureCage" or plot.cages[removed] ~= nil) then
				untrackCage(plot, removed)
				return
			end
			if removed:IsA("BasePart") and removed.Parent ~= dynamic then
				untrackCompanion(plot, removed)
			end
		end)
	)
	for _, added in dynamic:GetChildren() do
		if isCageModel(added) then
			trackCage(plot, added)
		else
			trackCompanion(plot, dynamic, added)
		end
	end
end

local fenceVfxDirty = true

local function applyFenceVfx(model: Model, reduced: boolean, nearby: boolean)
	local assembly = model:FindFirstChild("FenceAssembly")
	if assembly == nil then
		return
	end
	for _, descendant in assembly:GetDescendants() do
		if descendant:IsA("ParticleEmitter") and descendant:GetAttribute("PenFenceVfx") == true then
			local stored = descendant:GetAttribute("BaseVfxRate")
			local baseRate = if type(stored) == "number"
					and stored == stored
					and stored > -math.huge
					and stored < math.huge
				then stored
				else descendant.Rate
			if type(stored) ~= "number" then
				descendant:SetAttribute("BaseVfxRate", baseRate)
			end
			local spark = string.find(descendant.Name, "Spark", 1, true) ~= nil
			descendant.Enabled = nearby and not (reduced and spark)
			descendant.Rate = if reduced then baseRate * 0.25 else baseRate
		elseif descendant:IsA("PointLight") or descendant:IsA("SpotLight") then
			descendant.Enabled = nearby
			descendant.Shadows = false
		elseif
			descendant:IsA("BasePart") and (descendant.Name == "RuneCrystal" or descendant.Name == "SearchlightCone")
		then
			descendant.LocalTransparencyModifier = if nearby then 0 else 1
		end
	end
end

local revealDummyVisual: (Plot, Model?) -> ()

local function untrackPlot(plot: Plot)
	plots[plot.model] = nil
	revealDummyVisual(plot, nil)
	plot.dummyUpgradePending = false
	if plot.dummyWatchConn ~= nil then
		plot.dummyWatchConn:Disconnect()
		plot.dummyWatchConn = nil
	end
	plot.dummyUpgradeToken += 1
	plot.fenceUpgradeToken += 1
	if plot.activeDummyCloud ~= nil then
		plot.activeDummyCloud.destroy()
		plot.activeDummyCloud = nil
	end
	if plot.activeFenceCloud ~= nil then
		plot.activeFenceCloud.destroy()
		plot.activeFenceCloud = nil
	end
	if plot.fenceRestore ~= nil then
		plot.fenceRestore()
		plot.fenceRestore = nil
	end
	disconnectAll(plot.connections)
	disconnectAll(plot.groundConnections)
	clearDynamic(plot)
	plot.ground = nil
end

local function dummyGroundPosition(plot: Plot): Vector3
	local ground = plot.model:FindFirstChild(GROUND_NAME)
	if ground ~= nil and ground:IsA("BasePart") then
		local anchor = ground:FindFirstChild("DummyAnchor")
		if anchor ~= nil and anchor:IsA("Attachment") then
			return anchor.WorldPosition
		end
	end
	local ring = plot.model:FindFirstChild("DummyAutoRing", true)
	if ring ~= nil and ring:IsA("BasePart") then
		return ring.Position
	end
	local dummy = plot.model:FindFirstChild("TrainingDummy", true)
	if dummy ~= nil and dummy:IsA("Model") then
		local pivot = dummy:GetPivot().Position
		return Vector3.new(pivot.X, plot.model:GetPivot().Position.Y, pivot.Z)
	end
	return plot.model:GetPivot().Position
end

local function seatScaledModelBottom(model: Model, groundY: number)
	local ok, boxCf, boxSize = pcall(model.GetBoundingBox, model)
	if not ok or typeof(boxCf) ~= "CFrame" or typeof(boxSize) ~= "Vector3" then
		return
	end
	local bottomY = boxCf.Position.Y - boxSize.Y * 0.5
	local dy = groundY - bottomY
	if math.abs(dy) > 1e-4 then
		model:PivotTo(model:GetPivot() + Vector3.new(0, dy, 0))
	end
end

local function hideDummyPart(inst: Instance)
	if inst:IsA("BasePart") then
		inst.LocalTransparencyModifier = 1
	end
end

local function concealDummyVisual(plot: Plot, visual: Model)
	if plot.dummyConcealConn ~= nil then
		plot.dummyConcealConn:Disconnect()
		plot.dummyConcealConn = nil
	end
	for _, desc in visual:GetDescendants() do
		hideDummyPart(desc)
	end
	plot.concealedDummy = visual
	plot.dummyConcealConn = visual.DescendantAdded:Connect(hideDummyPart)
end

revealDummyVisual = function(plot: Plot, visual: Model?)
	local target = if visual ~= nil then visual else plot.concealedDummy
	if plot.dummyConcealConn ~= nil and (visual == nil or visual == plot.concealedDummy) then
		plot.dummyConcealConn:Disconnect()
		plot.dummyConcealConn = nil
		plot.concealedDummy = nil
	end
	if target == nil then
		return
	end
	for _, desc in target:GetDescendants() do
		if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" then
			desc.LocalTransparencyModifier = 0
		end
	end
end

local function shouldConcealDummy(plot: Plot): boolean
	local seqAttr = plot.model:GetAttribute("DummyUpgradeSeq")
	local nextSeq = if type(seqAttr) == "number" then seqAttr else nil
	return PenWorldRules.shouldConcealDummyVisual(plot.dummyUpgradePending, nextSeq, plot.lastDummyLevel)
end

local function watchTrainingDummy(plot: Plot)
	local dummy = plot.model:FindFirstChild("TrainingDummy", true)
	if dummy == nil or not dummy:IsA("Model") then
		return
	end
	if plot.dummyWatchConn ~= nil then
		return
	end
	plot.dummyWatchConn = dummy.ChildAdded:Connect(function(child)
		if not child:IsA("Model") or child.Name ~= "DummyPrefabVisual" then
			return
		end
		if shouldConcealDummy(plot) then
			concealDummyVisual(plot, child)
		else
			-- Save-load / vacate swaps change the model without an upgrade; keep the owner's dummy visible.
			plot.lastDummyVisual = child
			revealDummyVisual(plot, child)
		end
	end)
end

local function countDummyReplication(visual: Model): (number, number, number)
	local meshes = 0
	local parts = 0
	local surfaces = 0
	for _, desc in visual:GetDescendants() do
		if desc:IsA("MeshPart") then
			meshes += 1
		end
		if desc:IsA("BasePart") then
			parts += 1
		end
		if desc:IsA("SurfaceAppearance") or desc:IsA("Decal") or desc:IsA("Texture") then
			surfaces += 1
		end
	end
	return meshes, parts, surfaces
end

local function waitForDummyReplication(visual: Model, stillCurrent: () -> boolean)
	local deadline = os.clock() + 2.5
	local expectedMesh = visual:GetAttribute("ExpectedMeshCount")
	local expectedParts = visual:GetAttribute("ExpectedBasePartCount")
	local expectedSurfaces = visual:GetAttribute("ExpectedSurfaceCount")
	local hasExpected = type(expectedMesh) == "number"
		and type(expectedParts) == "number"
		and type(expectedSurfaces) == "number"
	local lastSignature = ""
	local stableSince = os.clock()
	while stillCurrent() and visual.Parent ~= nil and os.clock() < deadline do
		local meshes, parts, surfaces = countDummyReplication(visual)
		if
			hasExpected
			and meshes >= (expectedMesh :: number)
			and parts >= (expectedParts :: number)
			and surfaces >= (expectedSurfaces :: number)
		then
			return
		end
		local signature = tostring(meshes) .. ":" .. tostring(parts) .. ":" .. tostring(surfaces)
		if signature ~= lastSignature then
			lastSignature = signature
			stableSince = os.clock()
		elseif not hasExpected and os.clock() - stableSince >= 0.2 then
			return
		end
		RunService.Heartbeat:Wait()
	end
end

local function collectDummyPreloadTargets(visual: Model): { Instance }
	-- Pass Instances (not raw MeshId strings) so ContentProvider resolves Mesh vs Image asset types cleanly.
	local targets: { Instance } = { visual }
	for _, desc in visual:GetDescendants() do
		if desc:IsA("MeshPart") or desc:IsA("SurfaceAppearance") or desc:IsA("Decal") or desc:IsA("Texture") then
			table.insert(targets, desc)
		end
	end
	return targets
end

local function preloadDummyAssets(visual: Model, minHoldSec: number, maxWaitSec: number, stillCurrent: () -> boolean)
	local startedAt = os.clock()
	local done = false
	local targets = collectDummyPreloadTargets(visual)
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(targets)
		end)
		done = true
	end)
	local deadline = startedAt + maxWaitSec
	local minUntil = startedAt + minHoldSec
	while stillCurrent() and os.clock() < deadline do
		if done and os.clock() >= minUntil then
			break
		end
		RunService.Heartbeat:Wait()
	end
	if stillCurrent() and visual.Parent ~= nil then
		RunService.RenderStepped:Wait()
		RunService.RenderStepped:Wait()
	end
end

warmUpcomingDummyAssets = function(dummyLevel: number)
	local currentLobby = lobby
	if currentLobby == nil then
		return
	end
	local level = if dummyLevel == dummyLevel then math.floor(dummyLevel) else 1
	for offset = 1, 2 do
		local nextLevel = level + offset
		if nextLevel >= 1 and nextLevel <= 10 and warmedDummyTiers[nextLevel] ~= true then
			local raw = currentLobby:GetAttribute("DummyAssets_Lv" .. tostring(nextLevel))
			if type(raw) == "string" and raw ~= "" then
				local ids: { string } = {}
				for line in string.gmatch(raw, "[^\r\n]+") do
					if line ~= "" then
						table.insert(ids, line)
					end
				end
				if #ids > 0 then
					warmedDummyTiers[nextLevel] = true
					task.spawn(function()
						pcall(function()
							ContentProvider:PreloadAsync(ids)
						end)
					end)
				end
			end
		end
	end
end

-- Item 6: Training Dummy upgrade transition: shrink -> Poof -> PreloadAsync -> Back.Out pop-in + Poof fadeOut.
local function playDummyUpgradeTransition(plot: Plot)
	plot.dummyUpgradePending = true
	plot.dummyUpgradeToken += 1
	local token = plot.dummyUpgradeToken
	if plot.activeDummyCloud ~= nil then
		plot.activeDummyCloud.destroy()
		plot.activeDummyCloud = nil
	end

	local groundPos = dummyGroundPosition(plot)
	local dummy = plot.model:FindFirstChild("TrainingDummy", true)
	local prevVisual = plot.lastDummyVisual

	-- Clone a lightweight local ghost of the previous dummy if it is still replicated so we can shrink it cleanly.
	local ghost: Model? = nil
	if prevVisual ~= nil and prevVisual.Parent ~= nil then
		local prevArchivable = prevVisual.Archivable
		prevVisual.Archivable = true
		local ok, cloned = pcall(prevVisual.Clone, prevVisual)
		prevVisual.Archivable = prevArchivable
		if ok and cloned ~= nil and cloned:IsA("Model") then
			for _, desc in cloned:GetDescendants() do
				if desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
					desc.CanTouch = false
					desc.CanQuery = false
				elseif desc:IsA("LuaSourceContainer") then
					desc:Destroy()
				end
			end
			cloned.Name = "DummyUpgradeGhost"
			cloned.Parent = fx
			ghost = cloned
		end
	end

	task.spawn(function()
		-- Phase 1: Shrink old dummy down before the poof.
		if ghost ~= nil and ghost.Parent ~= nil then
			local ghostBaseScale = ghost:GetScale()
			local shrinkDur = 0.18
			local elapsed = 0
			while elapsed < shrinkDur and plot.dummyUpgradeToken == token and ghost.Parent ~= nil do
				elapsed += RunService.Heartbeat:Wait()
				local factor = math.max(0.05, 1 - 0.94 * easeInQuad(elapsed / shrinkDur))
				ghost:ScaleTo(math.max(0.01, ghostBaseScale * factor))
				seatScaledModelBottom(ghost, groundPos.Y)
			end
			if ghost.Parent ~= nil then
				ghost:Destroy()
			end
		else
			task.wait(0.08)
		end
		local function stillCurrent(): boolean
			return plot.dummyUpgradeToken == token and plot.model.Parent ~= nil
		end
		if not stillCurrent() then
			if plot.dummyUpgradeToken == token then
				revealDummyVisual(plot, nil)
				plot.dummyUpgradePending = false
			end
			return
		end

		-- Phase 2: Spawn persistent Poof cloud while waiting for the new tier model to replicate & load.
		local cloud = VfxManager.spawnPoofCloud(groundPos, 3.6, Color3.fromRGB(255, 246, 224))
		plot.activeDummyCloud = cloud
		VfxManager.playAt("VFX_Facility_Upgrade", CFrame.new(groundPos))

		local targetVisual: Model? = nil
		local waitDeadline = os.clock() + 1.4
		while os.clock() < waitDeadline and plot.dummyUpgradeToken == token do
			if dummy == nil or dummy.Parent == nil then
				dummy = plot.model:FindFirstChild("TrainingDummy", true)
			end
			local candidate = if dummy ~= nil then dummy:FindFirstChild("DummyPrefabVisual") else nil
			if candidate ~= nil and candidate:IsA("Model") and candidate ~= prevVisual then
				targetVisual = candidate
				break
			end
			RunService.Heartbeat:Wait()
		end
		if targetVisual == nil and dummy ~= nil then
			local fallback = dummy:FindFirstChild("DummyPrefabVisual")
			if fallback ~= nil and fallback:IsA("Model") then
				targetVisual = fallback
			end
		end

		if targetVisual == nil or not stillCurrent() then
			task.wait(0.35)
			cloud.fadeOut(0.45)
			if plot.activeDummyCloud == cloud then
				plot.activeDummyCloud = nil
			end
			if plot.dummyUpgradeToken == token then
				revealDummyVisual(plot, targetVisual)
				plot.dummyUpgradePending = false
			end
			return
		end

		concealDummyVisual(plot, targetVisual)
		plot.lastDummyVisual = targetVisual
		targetVisual:SetAttribute("UpgradeAnimating", true)
		local baseScale = targetVisual:GetScale()
		if baseScale ~= baseScale or baseScale <= 0 then
			baseScale = 1
		end

		waitForDummyReplication(targetVisual, stillCurrent)
		preloadDummyAssets(targetVisual, 0.35, 5.5, stillCurrent)
		if not stillCurrent() or targetVisual.Parent == nil then
			if targetVisual.Parent ~= nil and plot.dummyUpgradeToken == token then
				targetVisual:ScaleTo(baseScale)
				seatScaledModelBottom(targetVisual, groundPos.Y)
				revealDummyVisual(plot, targetVisual)
				targetVisual:SetAttribute("UpgradeAnimating", nil)
				plot.dummyUpgradePending = false
			elseif plot.dummyUpgradeToken == token then
				revealDummyVisual(plot, targetVisual)
				plot.dummyUpgradePending = false
			end
			cloud.fadeOut(0.35)
			return
		end

		-- Scale while still hidden, then reveal into the Back.Out pop.
		targetVisual:ScaleTo(math.max(0.01, baseScale * 0.05))
		seatScaledModelBottom(targetVisual, groundPos.Y)
		revealDummyVisual(plot, targetVisual)
		plot.dummyUpgradePending = false

		cloud.fadeOut(0.48)
		if plot.activeDummyCloud == cloud then
			plot.activeDummyCloud = nil
		end
		local popDur = 0.38
		local elapsed = 0
		while elapsed < popDur and plot.dummyUpgradeToken == token and targetVisual.Parent ~= nil do
			elapsed += RunService.Heartbeat:Wait()
			local factor = math.max(0.05, 0.05 + 0.95 * easeOutBack(elapsed / popDur))
			targetVisual:ScaleTo(math.max(0.01, baseScale * factor))
			seatScaledModelBottom(targetVisual, groundPos.Y)
		end
		if targetVisual.Parent ~= nil then
			targetVisual:ScaleTo(baseScale)
			seatScaledModelBottom(targetVisual, groundPos.Y)
			revealDummyVisual(plot, targetVisual)
			targetVisual:SetAttribute("UpgradeAnimating", nil)
		elseif plot.dummyUpgradeToken == token then
			revealDummyVisual(plot, targetVisual)
		end
		if plot.dummyUpgradeToken == token then
			plot.dummyUpgradePending = false
		end
	end)
end

-- Item 7: Pen Fence upgrade transition: perimeter Poof -> PreloadAsync -> CanCollide-safe Back.Out pop-in + Poof fadeOut.
local function playFenceUpgradeTransition(plot: Plot)
	plot.fenceUpgradeToken += 1
	local token = plot.fenceUpgradeToken
	if plot.fenceRestore ~= nil then
		plot.fenceRestore()
		plot.fenceRestore = nil
	end
	if plot.activeFenceCloud ~= nil then
		plot.activeFenceCloud.destroy()
		plot.activeFenceCloud = nil
	end

	local pivot = plot.model:GetPivot()
	local sideAttr = plot.model:GetAttribute("PlotSideLength")
	local depthAttr = plot.model:GetAttribute("PlotDepth")
	local halfX = (if type(sideAttr) == "number" and sideAttr > 0 then sideAttr else 50) * 0.5
	local halfZ = (if type(depthAttr) == "number" and depthAttr > 0 then depthAttr else 100) * 0.5
	local tierAttr = plot.model:GetAttribute("PenLevel")
	local nextTier = if type(tierAttr) == "number" then tierAttr else 1
	local fenceSpec = PenWorldRules.getPenFenceTierSpec(nextTier)
	local coverHeight = if fenceSpec.gateStyle == "TallArch" then 22 else fenceSpec.wallHeight

	local cloud = VfxManager.spawnFenceUpgradePoof(pivot, halfX, halfZ, coverHeight, Color3.fromRGB(242, 238, 228))
	plot.activeFenceCloud = cloud
	VfxManager.playAt("VFX_Facility_Upgrade", pivot)
	local prevAssembly = plot.lastFenceAssembly

	task.spawn(function()
		local assembly: Model? = nil
		local waitDeadline = os.clock() + 1.4
		while os.clock() < waitDeadline and plot.fenceUpgradeToken == token do
			local candidate = plot.model:FindFirstChild("FenceAssembly")
			if candidate ~= nil and candidate:IsA("Model") and candidate ~= prevAssembly then
				assembly = candidate
				break
			end
			RunService.Heartbeat:Wait()
		end
		if assembly == nil then
			local fallback = plot.model:FindFirstChild("FenceAssembly")
			if fallback ~= nil and fallback:IsA("Model") then
				assembly = fallback
			end
		end
		if assembly == nil or plot.fenceUpgradeToken ~= token then
			task.wait(0.4)
			cloud.fadeOut(0.5)
			if plot.activeFenceCloud == cloud then
				plot.activeFenceCloud = nil
			end
			return
		end

		plot.lastFenceAssembly = assembly
		local baseScale = assembly:GetScale()
		if baseScale ~= baseScale or baseScale <= 0 then
			baseScale = 1
		end
		local basePivot = assembly:GetPivot()

		-- Disable local wall collision during scale-up so players inside the pen are never flung.
		local savedCollide: { [BasePart]: boolean } = {}
		for _, desc in assembly:GetDescendants() do
			if desc:IsA("BasePart") then
				savedCollide[desc] = desc.CanCollide
				desc.CanCollide = false
			end
		end
		local restored = false
		local function restoreFence()
			if restored then
				return
			end
			restored = true
			if assembly ~= nil and assembly.Parent ~= nil then
				assembly:ScaleTo(baseScale)
				assembly:PivotTo(basePivot)
			end
			for part, canCollide in savedCollide do
				if part.Parent ~= nil then
					part.CanCollide = canCollide
				end
			end
		end
		plot.fenceRestore = restoreFence

		assembly:ScaleTo(math.max(0.01, baseScale * 0.05))
		assembly:PivotTo(basePivot)

		-- Hold behind the perimeter Poof clouds while tier meshes/props preload.
		preloadModelWithBudget(assembly, 0.42, 1.8)
		if plot.fenceUpgradeToken ~= token or assembly.Parent == nil then
			restoreFence()
			if plot.fenceRestore == restoreFence then
				plot.fenceRestore = nil
			end
			cloud.fadeOut(0.4)
			return
		end

		cloud.fadeOut(0.5)
		if plot.activeFenceCloud == cloud then
			plot.activeFenceCloud = nil
		end
		local popDur = 0.45
		local elapsed = 0
		while elapsed < popDur and plot.fenceUpgradeToken == token and assembly.Parent ~= nil do
			elapsed += RunService.Heartbeat:Wait()
			local factor = math.max(0.05, 0.05 + 0.95 * easeOutBack(elapsed / popDur))
			assembly:ScaleTo(math.max(0.01, baseScale * factor))
			assembly:PivotTo(basePivot)
		end
		restoreFence()
		if plot.fenceRestore == restoreFence then
			plot.fenceRestore = nil
		end
		fenceVfxDirty = true
	end)
end

local function trackPlot(currentLobby: Folder, child: Instance)
	if not child:IsA("Model") or child.Parent ~= currentLobby or string.match(child.Name, "^Plot_") == nil then
		return
	end
	if plots[child] ~= nil then
		return
	end
	local initialPenSeqAttr = child:GetAttribute("PenUpgradeSeq")
	local initialDummySeqAttr = child:GetAttribute("DummyUpgradeSeq")
	local initialDummy = child:FindFirstChild("TrainingDummy", true)
	local initialDummyVisual = if initialDummy ~= nil then initialDummy:FindFirstChild("DummyPrefabVisual") else nil
	local initialFence = child:FindFirstChild("FenceAssembly")
	local plot: Plot = {
		model = child,
		ground = nil,
		dynamic = nil,
		bounds = FALLBACK_BOUNDS,
		rawBoundsMin = RAW_FALLBACK_MIN,
		rawBoundsMax = RAW_FALLBACK_MAX,
		companions = {},
		cages = {},
		connections = {},
		groundConnections = {},
		dynamicConnections = {},
		lastPenLevel = if type(initialPenSeqAttr) == "number" then initialPenSeqAttr else 0,
		lastDummyLevel = if type(initialDummySeqAttr) == "number" then initialDummySeqAttr else 0,
		dummyUpgradeToken = 0,
		dummyUpgradePending = false,
		dummyConcealConn = nil,
		dummyWatchConn = nil,
		concealedDummy = nil,
		fenceUpgradeToken = 0,
		lastCompanionHatchAt = 0,
		activeDummyCloud = nil,
		activeFenceCloud = nil,
		lastDummyVisual = if initialDummyVisual ~= nil and initialDummyVisual:IsA("Model")
			then initialDummyVisual
			else nil,
		lastFenceAssembly = if initialFence ~= nil and initialFence:IsA("Model") then initialFence else nil,
		fenceRestore = nil,
	}
	plots[child] = plot
	local function onPlotChildChanged(changed: Instance)
		if plots[child] == plot then
			if changed.Name == DYNAMIC_NAME or changed == plot.dynamic then
				refreshDynamic(plot)
			elseif changed.Name == GROUND_NAME or changed == plot.ground then
				refreshGround(plot)
			elseif changed.Name == "FenceAssembly" and changed:IsA("Model") then
				fenceVfxDirty = true
			elseif changed.Name == "TrainingDummy" then
				watchTrainingDummy(plot)
			end
		end
	end
	table.insert(plot.connections, child.ChildAdded:Connect(onPlotChildChanged))
	table.insert(plot.connections, child.ChildRemoved:Connect(onPlotChildChanged))
	table.insert(
		plot.connections,
		child:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			local penSeqAttr = child:GetAttribute("PenUpgradeSeq")
			local dummySeqAttr = child:GetAttribute("DummyUpgradeSeq")
			plot.lastPenLevel = if type(penSeqAttr) == "number" then penSeqAttr else 0
			plot.lastDummyLevel = if type(dummySeqAttr) == "number" then dummySeqAttr else 0
			-- New owner or vacate: nothing is mid-upgrade, so never leave a dummy concealed.
			plot.dummyUpgradePending = false
			revealDummyVisual(plot, nil)
			local dummyModel = child:FindFirstChild("TrainingDummy", true)
			local liveVisual = if dummyModel ~= nil then dummyModel:FindFirstChild("DummyPrefabVisual") else nil
			if liveVisual ~= nil and liveVisual:IsA("Model") then
				plot.lastDummyVisual = liveVisual
				revealDummyVisual(plot, liveVisual)
			end
			watchTrainingDummy(plot)
			refreshOwnedPlot()
		end)
	)
	table.insert(
		plot.connections,
		child:GetAttributeChangedSignal("DummyLevel"):Connect(function()
			if ownedPlot == plot then
				warmUpcomingDummyAssets(readPlotDummyLevel(plot))
			end
		end)
	)
	table.insert(
		plot.connections,
		child:GetAttributeChangedSignal("PenUpgradeSeq"):Connect(function()
			local nextSeq = child:GetAttribute("PenUpgradeSeq")
			if type(nextSeq) ~= "number" then
				return
			end
			local prev = plot.lastPenLevel
			plot.lastPenLevel = nextSeq
			if nextSeq > prev and child:GetAttribute("OwnerUserId") ~= 0 then
				playFenceUpgradeTransition(plot)
			end
		end)
	)
	table.insert(
		plot.connections,
		child:GetAttributeChangedSignal("DummyUpgradeSeq"):Connect(function()
			local nextSeq = child:GetAttribute("DummyUpgradeSeq")
			if type(nextSeq) ~= "number" then
				return
			end
			local prev = plot.lastDummyLevel
			plot.lastDummyLevel = nextSeq
			if nextSeq > prev and child:GetAttribute("OwnerUserId") ~= 0 then
				plot.dummyUpgradePending = true
				local dummyModel = child:FindFirstChild("TrainingDummy", true)
				local liveVisual = if dummyModel ~= nil then dummyModel:FindFirstChild("DummyPrefabVisual") else nil
				if liveVisual ~= nil and liveVisual:IsA("Model") and liveVisual ~= plot.lastDummyVisual then
					concealDummyVisual(plot, liveVisual)
				end
				if liveVisual ~= nil and liveVisual:IsA("Model") then
					plot.lastDummyVisual = liveVisual
				end
				playDummyUpgradeTransition(plot)
			end
		end)
	)
	-- Fallback poof for cages hatched directly into Inventory (when Pen slots are full).
	table.insert(
		plot.connections,
		child:GetAttributeChangedSignal("LastHatchAt"):Connect(function()
			local slot = child:GetAttribute("LastHatchSlot")
			if type(slot) ~= "number" then
				return
			end
			task.delay(0.45, function()
				if plots[child] ~= plot or CageHatchCutsceneDriver.isPlaying() then
					return
				end
				if activeHatch ~= nil and not activeHatch.finished and activeHatch.slotIndex == slot then
					return
				end
				if os.clock() - plot.lastCompanionHatchAt < 0.6 then
					return
				end
				local pad = child:FindFirstChild("EggSlot_" .. tostring(slot), true)
				if pad ~= nil and pad:IsA("BasePart") then
					local poofPos = pad.Position
					local cloud = VfxManager.spawnPoofCloud(poofPos, 2.8, Color3.fromRGB(255, 248, 224))
					VfxManager.playAt("VFX_Cage_Open", CFrame.new(poofPos + Vector3.new(0, 1.0, 0)))
					SoundManager.playCue("CageOpen", { position = poofPos })
					task.delay(0.24, function()
						cloud.fadeOut(0.42)
					end)
				end
			end)
		end)
	)
	watchTrainingDummy(plot)
	if initialDummyVisual ~= nil and initialDummyVisual:IsA("Model") then
		revealDummyVisual(plot, initialDummyVisual)
	end
	refreshGround(plot)
	refreshDynamic(plot)
	refreshOwnedPlot()
end

local function bindLobby(nextLobby: Folder?)
	if lobby == nextLobby then
		return
	end
	disconnectAll(lobbyConnections)
	setOwnedPlot(nil)
	for _, plot in plots do
		untrackPlot(plot)
	end
	lobby = nextLobby
	if nextLobby == nil then
		return
	end
	table.insert(
		lobbyConnections,
		nextLobby.ChildAdded:Connect(function(child)
			if lobby == nextLobby then
				trackPlot(nextLobby, child)
			end
		end)
	)
	table.insert(
		lobbyConnections,
		nextLobby.ChildRemoved:Connect(function(child)
			local plot = if child:IsA("Model") then plots[child] else nil
			if lobby == nextLobby and plot ~= nil and child.Parent ~= nextLobby then
				untrackPlot(plot)
				refreshOwnedPlot()
			end
		end)
	)
	for _, child in nextLobby:GetChildren() do
		trackPlot(nextLobby, child)
	end
end

local function refreshLobby()
	local found = Workspace:FindFirstChild(LOBBY_NAME)
	bindLobby(if found ~= nil and found:IsA("Folder") then found else nil)
end

local function viewPosition(): Vector3?
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		return camera.CFrame.Position
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root ~= nil and root:IsA("BasePart") then root.Position else nil
end

local function stepCompanions(plot: Plot, dynamic: Folder, pivot: CFrame, dt: number)
	local now = workspace:GetServerTimeNow()
	local prevPosByPart: { [BasePart]: { x: number, z: number } } = {}
	for part, companion in plot.companions do
		local agent = companion.agent
		if agent ~= nil then
			prevPosByPart[part] = { x = agent.x, z = agent.z }
		end
	end
	local gym = Gym.prepare(plot, pivot, now, dt, WALL_CLEARANCE)
	for part, companion in plot.companions do
		if part.Name == "CaptureCage" then
			continue
		end
		if companion.cutsceneHold then
			if companion.visual then
				Gym.release(companion.visual)
			end
			part.LocalTransparencyModifier = 1
			if not companion.cutscenePosing then
				concealCompanion(companion)
			end
			continue
		end
		local uid = companion.uid
		if uid == nil or part.Parent ~= dynamic then
			continue
		end
		local cfg = if companion.isBoss then bossWanderConfig else wanderConfig
		local agent = companion.agent
		if agent == nil then
			local p = pivot:PointToObjectSpace(part.Position)
			local height = part:GetAttribute("BaseHeight")
			companion.baseHeight = if type(height) == "number" and BigNumberRules.isFinite(height) then height else 1.5
			agent = PenWorldRules.createWanderAgent(uid, { x = p.X, z = p.Z }, rng, cfg)
		end
		if prevPosByPart[part] == nil then
			prevPosByPart[part] = { x = agent.x, z = agent.z }
		end
		local agentBounds = PenWorldRules.computeAgentRoamBounds(
			plot.rawBoundsMin,
			plot.rawBoundsMax,
			companion.bodyRadius,
			WALL_CLEARANCE
		)
		local nextAgent, zone = agent, nil
		if companion.hatchPopElapsed == nil then
			nextAgent, zone = Gym.move(gym, part, agent, agentBounds, dt, rng, cfg, now, companion.bodyRadius)
			if zone == nil then
				local prev = prevPosByPart[part]
				local maxStep = math.max(cfg.walkSpeedMax, PenWorkoutRules.UNIFORM_WALK_SPEED, 6.0) * math.min(dt, 0.1)
					+ 0.05
				if prev ~= nil then
					nextAgent.x, nextAgent.z =
						PenWorkoutRules.limitStep(prev.x, prev.z, nextAgent.x, nextAgent.z, maxStep)
				end
				-- Always keep roaming companions strictly inside the pen fence bounds.
				local clamped = PenWorldRules.clampToBounds({ x = nextAgent.x, z = nextAgent.z }, agentBounds)
				nextAgent.x = clamped.x
				nextAgent.z = clamped.z
			end
		end
		companion.agent = nextAgent
		part.CFrame = pivot
			* CFrame.new(nextAgent.x, companion.baseHeight + nextAgent.bobY, nextAgent.z)
			* CFrame.Angles(0, nextAgent.yaw, 0)
		local visual = companion.visual
		if visual ~= nil then
			local popElapsed = companion.hatchPopElapsed
			if popElapsed ~= nil then
				popElapsed += dt
				local duration = math.max(0.1, companion.hatchPopDuration)
				local alpha = math.clamp(popElapsed / duration, 0, 1)
				local factor = math.max(0.05, 0.05 + 0.95 * easeOutBack(alpha))
				if alpha >= 1 then
					companion.hatchPopElapsed = nil
					visual:ScaleTo(companion.targetScale)
					factor = 1
				else
					companion.hatchPopElapsed = popElapsed
					visual:ScaleTo(math.max(0.01, companion.targetScale * factor))
				end
				-- Hold companion idle at hatch pad while growing to full size.
				local scaledFoot = companion.footOffset * math.min(factor, 1)
				visual:PivotTo(pivot * CFrame.new(agent.x, scaledFoot, agent.z) * CFrame.Angles(0, agent.yaw, 0))
				local idleClips =
					AnimationContractRules.resolvePenCompanionClips(companion.prefabName, companion.isBoss, false)
				for _, clip in idleClips do
					if
						AnimationDriver.playClip(visual, clip, {
							looped = AnimationContractRules.shouldLoopClip(clip),
						})
					then
						break
					end
				end
				continue
			end

			local groundY = if companion.rigged then companion.footOffset else companion.footOffset + nextAgent.bobY
			if companion.footOffset > 0 or companion.rigged or companion.isBoss then
				visual:PivotTo(
					pivot * CFrame.new(nextAgent.x, groundY, nextAgent.z) * CFrame.Angles(0, nextAgent.yaw, 0)
				)
			else
				visual:PivotTo(part.CFrame * CFrame.new(0, -(companion.baseHeight + nextAgent.bobY), 0))
			end
			if Gym.animate(gym, part, visual, zone, now) then
				continue
			end
			local prev = prevPosByPart[part]
			local movedDist = if prev ~= nil
				then math.sqrt((nextAgent.x - prev.x) ^ 2 + (nextAgent.z - prev.z) ^ 2)
				else 0
			local moving = if zone ~= nil
				then false
				elseif prev ~= nil then PenWorkoutRules.isVisuallyMoving(nextAgent.state, movedDist, dt)
				else nextAgent.state == "Walk"
			local clips =
				AnimationContractRules.resolvePenCompanionClips(companion.prefabName, companion.isBoss, moving)
			local played = false
			for _, clip in clips do
				if
					AnimationDriver.playClip(visual, clip, {
						looped = AnimationContractRules.shouldLoopClip(clip),
					})
				then
					played = true
					break
				end
			end
			if not played then
				AnimationDriver.stop(visual)
			end
			-- Strip baked horizontal XZ root motion from locomotion clips (e.g. Boss_Pen_Walk)
			-- so the mesh stays anchored to its Pivot and never teleports backward on loop wrap.
			stripRootMotionXZ(companion)
		end
	end
end

local function emitGoldTick(plot: Plot, dynamic: Folder, age: number)
	local settings = ClientSettingsStore.get()
	if not settings.showDamageText then
		return
	end
	table.clear(earners)
	for part, companion in plot.companions do
		local uid = companion.uid
		if uid ~= nil and part.Parent == dynamic then
			local amount = part:GetAttribute("GoldPerSec")
			if type(amount) == "number" and amount > 0 then
				local p = part.Position + GOLD_OFFSET
				table.insert(earners, { uid = uid, x = p.X, y = p.Y, z = p.Z, goldPerSec = amount })
			end
		end
	end
	local specs = PenWorldRules.selectGoldPopups(earners, settings.reducedVfx, POPUP_COUNT)
	activePopups = #specs
	popupAge = age
	for index, spec in specs do
		local popup = popups[index]
		popup.origin = Vector3.new(spec.x, spec.y, spec.z)
		popup.amount = BigNumberRules.format(spec.amount)
		refreshPopupText(popup)
	end
	animatePopups()
	for index = 1, activePopups do
		popups[index].gui.Enabled = true
	end
end

local function restoreHiddenCages()
	for _, entry in hiddenCageParts do
		if entry.part.Parent ~= nil then
			entry.part.LocalTransparencyModifier = entry.modifier
		end
	end
	table.clear(hiddenCageParts)
end

local function hidePlotCages(plot: Plot, targetSlotIndex: number?)
	restoreHiddenCages()
	if targetSlotIndex == nil or targetSlotIndex ~= targetSlotIndex then
		return
	end
	local targetSlot = math.floor(targetSlotIndex)
	for model in plot.cages do
		local modelSlot = model:GetAttribute("CageSlotIndex")
		if type(modelSlot) ~= "number" then
			local core = resolveCageCore(model)
			if core ~= nil then
				modelSlot = core:GetAttribute("CageSlotIndex")
			end
		end
		if type(modelSlot) == "number" and modelSlot == modelSlot and math.floor(modelSlot) == targetSlot then
			for _, descendant in model:GetDescendants() do
				if descendant:IsA("BasePart") then
					table.insert(hiddenCageParts, {
						part = descendant,
						modifier = descendant.LocalTransparencyModifier,
					})
					descendant.LocalTransparencyModifier = 1
				end
			end
		end
	end
end

local function localized(key: string?): string
	if key == nil or key == "" then
		return ""
	end
	return Localization.getText(key)
end

local function cutsceneForward(plot: Plot, padPos: Vector3): Vector3
	local pivot = plot.model:GetPivot()
	local interior = Vector3.new(pivot.RightVector.X, 0, pivot.RightVector.Z)
	local towardGate = Vector3.new(pivot.LookVector.X, 0, pivot.LookVector.Z)
	if interior.Magnitude > 0.05 then
		interior = interior.Unit
	else
		interior = Vector3.zero
	end
	if towardGate.Magnitude > 0.05 then
		towardGate = towardGate.Unit
	else
		towardGate = Vector3.zero
	end
	local mixed = interior * 0.82 + towardGate * 0.4
	if mixed.Magnitude < 0.2 then
		local character = player.Character
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if root ~= nil and root:IsA("BasePart") then
			local toPlayer = Vector3.new(root.Position.X - padPos.X, 0, root.Position.Z - padPos.Z)
			if toPlayer.Magnitude > 1 then
				return toPlayer.Unit
			end
		end
		return Vector3.new(0, 0, -1)
	end
	return mixed.Unit
end

local function poseForUid(uid: string): CageHatchCutsceneDriver.BeastPose?
	local _plot, part, companion = findCompanion(uid)
	if part == nil or companion == nil or companion.visual == nil then
		return nil
	end
	companion.cutsceneHold = true
	companion.cutscenePosing = true
	companion.hatchPlayed = true
	companion.hatchPopElapsed = nil
	part.LocalTransparencyModifier = 1
	showCompanion(companion)
	local visual = companion.visual
	if visual == nil then
		return nil
	end
	pcall(function()
		visual:ScaleTo(math.max(0.01, companion.targetScale * 0.05))
	end)
	return {
		model = visual,
		footOffset = math.max(0.5, companion.footOffset),
		baseScale = if companion.targetScale > 0 then companion.targetScale else 1,
	}
end

local function finishHatchClaim(uid: string)
	if activeHatch ~= nil and activeHatch.uid == uid then
		activeHatch.finished = true
	end
	restoreHiddenCages()
	releaseHeldCompanion(uid, false)
end

local function startHatchCutscene(claim: HatchClaim)
	refreshOwnedPlot()
	local plot = ownedPlot
	if plot == nil or not isOwned(plot) then
		return
	end
	CagePlaceCutsceneDriver.finish()
	cutscenePlayedUids[claim.uid] = true
	activeHatch = claim
	cancelLegacyRelease(claim.uid)
	local _foundPlot, part, companion = findCompanion(claim.uid)
	if part ~= nil and companion ~= nil then
		holdCompanionNow(part, companion)
	end
	clearPopups()
	hidePlotCages(plot, claim.slotIndex)
	plot.lastCompanionHatchAt = os.clock()

	-- NoCameraHatchUntil is left to expire so rapid consecutive claims all skip the camera move.
	local noCamUntil = player:GetAttribute("NoCameraHatchUntil")
	local penModalOpen = player:GetAttribute("FullSafeModalOwner") == "Pen"
	local skipCameraMove = penModalOpen
		or (type(noCamUntil) == "number" and noCamUntil == noCamUntil and noCamUntil >= os.clock())

	local pad: BasePart? = nil
	if claim.slotIndex ~= nil then
		local found = plot.model:FindFirstChild("EggSlot_" .. tostring(math.floor(claim.slotIndex)), true)
		if found ~= nil and found:IsA("BasePart") then
			pad = found
		end
	end
	local padCf = if pad ~= nil then pad.CFrame else plot.model:GetPivot()
	local gradeId = math.clamp(math.floor(claim.gradeId), 1, 5)
	local monsterId = math.floor(claim.monsterId)
	local gradeColor = CAGE_GRADE_COLORS[gradeId] or Color3.fromRGB(184, 192, 204)
	local penLevelAttr = plot.model:GetAttribute("PenLevel")
	local penLevel = if type(penLevelAttr) == "number" and penLevelAttr >= 1 then math.floor(penLevelAttr) else 1
	local goldPerSec = PenIdleRules.getMonsterGoldPerSec({
		uid = claim.uid,
		monsterId = monsterId,
		gradeId = gradeId,
	}, PEN_GOLD_CONFIG, penLevel)
	local amount = BigNumberRules.format(goldPerSec, 2)
	local destKey = if claim.destination == "Pen"
		then LocalizationKeys.Cutscene_Cage_DestPen
		else LocalizationKeys.Cutscene_Cage_DestStorage
	local uid = claim.uid
	CageHatchCutsceneDriver.play({
		padCFrame = padCf,
		gradeId = gradeId,
		prefabName = MONSTER_PREFABS[monsterId] or "",
		gradeColor = gradeColor,
		destination = claim.destination,
		durationSec = HATCH_CUTSCENE_SEC,
		cameraForward = cutsceneForward(plot, padCf.Position),
		billboardRoot = plot.model,
		useTempPrefabs = useTempCombatPrefabs == true,
		skipCameraMove = skipCameraMove,
		captionTitle = Localization.getText(LocalizationKeys.Cutscene_Cage_TamedTitle),
		captionBeast = Localization.getText(LocalizationKeys.Cutscene_Cage_BeastLine, nil, {
			grade = localized(GRADE_NAME_KEYS[gradeId]),
			name = localized(MONSTER_NAME_KEYS[tostring(monsterId)]),
		}),
		captionDest = Localization.getText(destKey, nil, { amount = amount }),
		onReveal = function(): CageHatchCutsceneDriver.BeastPose?
			if claim.destination ~= "Pen" then
				return nil
			end
			return poseForUid(uid)
		end,
		onFinish = function()
			finishHatchClaim(uid)
		end,
	})
end

local function readHatchClaim(payload: unknown): HatchClaim?
	if typeof(payload) ~= "table" then
		return nil
	end
	local row = payload :: { [string]: any }
	if row.lastAction ~= "HatchEgg" or row.actionOk ~= true or typeof(row.hatchedResult) ~= "table" then
		return nil
	end
	local result = row.hatchedResult :: { [string]: any }
	local uid = result.uid
	local monsterId = result.monsterId
	local gradeId = result.gradeId
	local destination = result.destination
	if type(uid) ~= "string" or uid == "" then
		return nil
	end
	if type(monsterId) ~= "number" or monsterId ~= monsterId then
		return nil
	end
	if type(gradeId) ~= "number" or gradeId ~= gradeId then
		return nil
	end
	if destination ~= "Pen" and destination ~= "Inventory" then
		return nil
	end
	local slot = result.slotIndex
	return {
		uid = uid,
		monsterId = monsterId,
		gradeId = gradeId,
		slotIndex = if type(slot) == "number" and slot == slot then slot else nil,
		destination = destination,
		finished = false,
	}
end

local placeCutscenePlayedUids: { [string]: boolean } = {}
local function startPlacement(row: { [string]: any })
	if
		row.actionOk ~= true
		or (
			row.lastAction ~= "PlaceCarriedCage"
			and row.lastAction ~= "PlaceStoredCage"
			and row.lastAction ~= "PlaceStarterEgg"
		)
	then
		return
	end
	local result = row.placedResult
	if type(result) ~= "table" then
		return
	end
	local uid = result.uid
	if type(uid) ~= "string" or uid == "" or placeCutscenePlayedUids[uid] then
		return
	end
	for _, key in { "gradeId", "eggId", "slotIndex", "hatchDurationSec" } do
		local value = result[key]
		if type(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
			return
		end
	end
	refreshOwnedPlot()
	local plot = ownedPlot
	if not plot or not isOwned(plot) then
		return
	end
	local slotIndex = math.floor(result.slotIndex)
	local pad = plot.model:FindFirstChild("EggSlot_" .. tostring(slotIndex), true)
	local padCf = if pad and pad:IsA("BasePart")
		then pad.CFrame
		else plot.model:GetPivot() * CFrame.new((slotIndex - 2.5) * 4, 0, 4)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local grade = math.clamp(math.floor(result.gradeId), 1, 5)
	local name = ""
	for _, egg in TableData.rows("EggDataSheet") do
		if tonumber(egg.Id) == result.eggId then
			name = localized(egg.NameKey)
			break
		end
	end
	local timeText = PenWorldRules.formatRemainingTime(result.hatchDurationSec)
	placeCutscenePlayedUids[uid] = true
	if CageHatchCutsceneDriver.isPlaying() then
		CageHatchCutsceneDriver.finish()
	end
	CagePlaceCutsceneDriver.finish()
	clearPopups()
	local hiddenEffects: { [ParticleEmitter | PointLight]: boolean } = {}
	local function conceal(owner: Plot, watch: CageWatch)
		if owner ~= plot or readCageAttribute(watch, "CageSlotIndex") ~= slotIndex then
			return
		end
		hidePlotCages(plot, slotIndex)
		for _, effect in watch.model:GetDescendants() do
			if (effect:IsA("ParticleEmitter") or effect:IsA("PointLight")) and effect.Enabled then
				hiddenEffects[effect] = true
				effect.Enabled = false
				if effect:IsA("ParticleEmitter") then
					effect:Clear()
				end
			end
		end
	end
	hideIncomingPlacement = conceal
	for _, watch in plot.cages do
		conceal(plot, watch)
	end
	CagePlaceCutsceneDriver.play({
		padCFrame = padCf * CFrame.new(0, 0.175, 0),
		startWorldPos = if root and root:IsA("BasePart") then root.Position else nil,
		gradeId = grade,
		gradeColor = CAGE_GRADE_COLORS[grade] or Color3.fromRGB(184, 192, 204),
		cameraForward = cutsceneForward(plot, padCf.Position),
		billboardRoot = plot.model,
		captionTitle = Localization.getText(LocalizationKeys.Cutscene_Cage_PlaceTitle),
		captionCage = Localization.getText(
			LocalizationKeys.Cutscene_Cage_BeastLine,
			nil,
			{ grade = localized(GRADE_NAME_KEYS[grade]), name = name }
		),
		captionDuration = Localization.getText(
			LocalizationKeys.Cutscene_Cage_PlaceDuration,
			nil,
			{ time = if timeText ~= "" then timeText else "0:00" }
		),
		onFinish = function()
			hideIncomingPlacement = nil
			restoreHiddenCages()
			for effect in hiddenEffects do
				if effect.Parent then
					effect.Enabled = true
				end
			end
		end,
	})
end

local function onIdleState(payload: unknown)
	if cleaned then
		return
	end
	if typeof(payload) == "table" then
		startPlacement(payload :: { [string]: any })
	end
	local claim = readHatchClaim(payload)
	if claim == nil or cutscenePlayedUids[claim.uid] == true then
		return
	end
	if activeHatch ~= nil and activeHatch.uid == claim.uid and not activeHatch.finished then
		return
	end
	startHatchCutscene(claim)
end

local idleActionRemote: RemoteEvent? = nil
local offlinePileFolder: Folder? = nil
local offlinePilePlot: Model? = nil
local offlinePileGold = 0
local offlinePileElapsed = -1
local offlinePileTopY = 0
local offlinePileCount = 0
local offlinePileFillRatio = 0
local offlinePilePos: Vector3? = nil
local offlinePileRadius = OfflineGoldPileRules.DEFAULT_PICKUP_RADIUS
local offlineClaimCooldownUntil = 0

local function clearOfflineGoldPile()
	if offlinePileFolder ~= nil then
		offlinePileFolder:Destroy()
		offlinePileFolder = nil
	end
	offlinePilePlot = nil
	offlinePileGold = 0
	offlinePileElapsed = -1
	offlinePileTopY = 0
	offlinePileCount = 0
	offlinePileFillRatio = 0
	offlinePilePos = nil
end

local function createFallbackGoldDumbbell(): Model
	local model = Instance.new("Model")
	model.Name = "OfflineGoldDumbbell"
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Shape = Enum.PartType.Cylinder
	handle.Size = Vector3.new(1.5, 0.28, 0.28)
	handle.Material = Enum.Material.Metal
	handle.Color = Color3.fromRGB(250, 204, 21)
	handle.Anchored = true
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Parent = model
	for _, side in { -0.7, 0.7 } do
		local plate = Instance.new("Part")
		plate.Name = if side < 0 then "PlateL" else "PlateR"
		plate.Shape = Enum.PartType.Cylinder
		plate.Size = Vector3.new(0.42, 0.92, 0.92)
		plate.Material = Enum.Material.Neon
		plate.Color = Color3.fromRGB(245, 197, 66)
		plate.Anchored = true
		plate.CanCollide = false
		plate.CanQuery = false
		plate.CanTouch = false
		plate.CFrame = CFrame.new(side, 0, 0)
		plate.Parent = model
	end
	model.PrimaryPart = handle
	return model
end

local function findOfflinePileAnchorCFrame(plot: Plot): CFrame
	local anchor = plot.model:FindFirstChild("OfflineGoldPileAnchor", true)
	if anchor ~= nil and anchor:IsA("BasePart") then
		return CFrame.new(anchor.Position)
	elseif anchor ~= nil and anchor:IsA("Attachment") then
		return CFrame.new(anchor.WorldPosition)
	end
	local pivot = plot.model:GetPivot()
	local sign = plot.model:FindFirstChild("PenUpgradeSign", true)
	if sign ~= nil and sign:IsA("BasePart") then
		local pos = sign.Position - pivot.RightVector * 8 - pivot.LookVector * 8
		return CFrame.new(Vector3.new(pos.X, pivot.Position.Y, pos.Z))
	end
	local depthAttr = plot.model:GetAttribute("PlotDepth")
	local depth = if type(depthAttr) == "number" and depthAttr > 0 then depthAttr else 130
	return CFrame.new(pivot:PointToWorldSpace(Vector3.new(-15, 0, -(depth * 0.5 + 10))))
end

local function syncOfflineGoldPile(owner: Plot?)
	if owner == nil or owner.model.Parent == nil then
		clearOfflineGoldPile()
		return
	end
	local attrGold = owner.model:GetAttribute("PendingOfflineGold")
	if type(attrGold) ~= "number" or attrGold ~= attrGold then
		attrGold = player:GetAttribute("PendingOfflineGold")
	end
	local pending = if type(attrGold) == "number"
			and attrGold == attrGold
			and attrGold > 0
			and attrGold < math.huge
		then attrGold
		else 0
	if pending <= 0 then
		clearOfflineGoldPile()
		return
	end
	local attrElapsed = owner.model:GetAttribute("PendingOfflineElapsedSec")
	if type(attrElapsed) ~= "number" or attrElapsed ~= attrElapsed then
		attrElapsed = player:GetAttribute("PendingOfflineElapsedSec")
	end
	local elapsedSec: number? = if type(attrElapsed) == "number"
			and attrElapsed == attrElapsed
			and attrElapsed > 0
			and attrElapsed < math.huge
		then attrElapsed
		else nil
	local attrCap = owner.model:GetAttribute("OfflineGoldCapSec")
	if type(attrCap) ~= "number" or attrCap ~= attrCap then
		attrCap = player:GetAttribute("OfflineGoldCapSec")
	end
	local capSec: number? = if type(attrCap) == "number"
			and attrCap == attrCap
			and attrCap > 0
			and attrCap < math.huge
		then attrCap
		else nil
	local elapsedKey = if elapsedSec ~= nil then elapsedSec else 0
	if
		offlinePilePlot == owner.model
		and math.abs(pending - offlinePileGold) <= math.max(1e-3, pending * 1e-6)
		and math.abs(elapsedKey - offlinePileElapsed) <= 1
	then
		return
	end
	clearOfflineGoldPile()
	local pile = OfflineGoldPileRules.computePile(pending, nil, elapsedSec, capSec)
	if not pile.visible or #pile.placements == 0 then
		return
	end
	local baseCf = findOfflinePileAnchorCFrame(owner)
	local folder = Instance.new("Folder")
	folder.Name = "OfflineGoldDumbbellPile"
	folder.Parent = fx
	local prefabs = ReplicatedStorage:FindFirstChild(PREFABS_NAME)
	local gymProps = if prefabs ~= nil then prefabs:FindFirstChild("GymProps") else nil
	local template = if gymProps ~= nil then gymProps:FindFirstChild("OfflineGoldDumbbell") else nil
	for _, entry in pile.placements do
		local item: Instance
		if template ~= nil and (template:IsA("Model") or template:IsA("BasePart")) then
			item = template:Clone()
		else
			item = createFallbackGoldDumbbell()
		end
		local cf = baseCf * CFrame.new(entry.x, entry.y, entry.z) * CFrame.Angles(0, entry.yawRad, entry.tiltRad)
		if item:IsA("Model") then
			for _, desc in item:GetDescendants() do
				if desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
					desc.CanQuery = false
					desc.CanTouch = false
				end
			end
			pcall(function()
				item:ScaleTo(entry.scale)
			end)
			item:PivotTo(cf)
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CFrame = cf
		end
		item.Parent = folder
	end

	local signPart = Instance.new("Part")
	signPart.Name = "PileOverheadAnchor"
	signPart.Anchored = true
	signPart.CanCollide = false
	signPart.CanQuery = false
	signPart.CanTouch = false
	signPart.Transparency = 1
	signPart.Size = Vector3.new(0.2, 0.2, 0.2)
	signPart.CFrame = baseCf * CFrame.new(0, math.max(3.6, pile.topY + 2.2), 0)
	signPart.Parent = folder

	local gui = Instance.new("BillboardGui")
	gui.Name = "OfflineGoldLabel"
	gui.Adornee = signPart
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromScale(7.5, 2.4)
	gui.MaxDistance = 90
	gui.Parent = signPart
	local textLabel = Instance.new("TextLabel")
	textLabel.Name = "Text"
	textLabel.BackgroundTransparency = 1
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.Font = Enum.Font.GothamBlack
	textLabel.TextScaled = true
	textLabel.TextColor3 = Color3.fromRGB(253, 224, 71)
	textLabel.TextStrokeColor3 = Color3.fromRGB(15, 23, 42)
	textLabel.TextStrokeTransparency = 0.1
	textLabel.Text = Localization.getText(LocalizationKeys.Offline_Dumbbell_Overhead, nil, {
		amount = BigNumberRules.format(pending),
	})
	textLabel.Parent = gui

	offlinePileFolder = folder
	offlinePilePlot = owner.model
	offlinePileGold = pending
	offlinePileElapsed = elapsedKey
	offlinePileTopY = pile.topY
	offlinePileCount = pile.dumbbellCount
	offlinePileFillRatio = pile.fillRatio
	offlinePilePos = baseCf.Position
	offlinePileRadius = pile.pickupRadius
end

local function checkOfflinePilePickup(owner: Plot?)
	syncOfflineGoldPile(owner)
	local pos = offlinePilePos
	if owner == nil or pos == nil or offlinePileGold <= 0 or idleActionRemote == nil then
		return
	end
	local now = os.clock()
	if now < offlineClaimCooldownUntil then
		return
	end
	local character = player.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local dx = root.Position.X - pos.X
	local dz = root.Position.Z - pos.Z
	if dx * dx + dz * dz <= offlinePileRadius * offlinePileRadius then
		offlineClaimCooldownUntil = now + 1.0
		local originHeight = math.clamp(offlinePileTopY * 0.45, 1.8, 9.0)
		player:SetAttribute("OfflineClaimOrigin", pos + Vector3.new(0, originHeight, 0))
		player:SetAttribute("OfflineClaimDumbbellCount", offlinePileCount)
		player:SetAttribute("OfflineClaimFillRatio", offlinePileFillRatio)
		VfxManager.playAt("VFX_Cage_Open", CFrame.new(pos + Vector3.new(0, 1.4, 0)), {
			color = Color3.fromRGB(253, 224, 71),
		})
		SoundManager.playCue("CageOpen", { position = pos })
		idleActionRemote:FireServer("ClaimOfflineGold")
	end
end

local function onHeartbeat(dt: number)
	if cleaned or dt ~= dt or dt <= 0 or dt == math.huge then
		return
	end
	local currentLobby = lobby
	if currentLobby == nil or currentLobby.Parent ~= Workspace then
		clearPopups()
		return
	end
	local owner = ownedPlot
	if owner ~= nil and not isOwned(owner) then
		refreshOwnedPlot()
		owner = ownedPlot
	end
	if activePopups > 0 then
		popupAge += dt
		if popupAge >= POPUP_LIFE then
			clearPopups()
		else
			animatePopups()
		end
	end

	cageTimerAccum += dt
	local refreshCages = cageTimerAccum >= CAGE_TIMER_INTERVAL
	if refreshCages then
		while cageTimerAccum >= CAGE_TIMER_INTERVAL do
			cageTimerAccum -= CAGE_TIMER_INTERVAL
		end
	end

	local view = viewPosition()
	local reducedVfx = ClientSettingsStore.get().reducedVfx
	local refreshFenceVfx = refreshCages or fenceVfxDirty
	fenceVfxDirty = false
	for model, plot in plots do
		local ground = plot.ground
		local dynamic = plot.dynamic
		-- An incomplete streamed model may not have a stable pivot yet.
		if
			model.Parent ~= currentLobby
			or ground == nil
			or ground.Parent ~= model
			or dynamic == nil
			or dynamic.Parent ~= model
		then
			continue
		end
		local pivot = model:GetPivot()
		local nearby = plot == owner
		if not nearby and view ~= nil then
			local offset = pivot.Position - view
			nearby = offset:Dot(offset) <= CULL_DISTANCE * CULL_DISTANCE
		end
		if refreshFenceVfx then
			applyFenceVfx(model, reducedVfx, nearby)
			for _, companion in plot.companions do
				local visual = companion.visual
				if visual ~= nil then
					local concealed = companion.cutsceneHold and not companion.cutscenePosing
					VfxManager.setCompanionGradeAuraVisible(visual, nearby and not concealed)
				end
			end
		end
		if plot ~= owner and not nearby then
			Gym.clear(plot)
			continue
		end
		if refreshCages then
			for _, child in dynamic:GetChildren() do
				if child:IsA("Model") and plot.cages[child] == nil then
					trackCage(plot, child)
				end
			end
			for _, cage in plot.cages do
				writeCageTimer(cage)
			end
			for part in plot.companions do
				styleCompanionOverhead(part)
			end
		end
		local pulseReady = not reducedVfx
		for _, cage in plot.cages do
			local timerLabel = cage.timerLabel
			local legacy = cage.label
			local target = if timerLabel ~= nil and timerLabel.Parent ~= nil
				then timerLabel
				elseif legacy ~= nil and legacy.Parent ~= nil then legacy
				else nil
			if target ~= nil then
				if pulseReady and target:GetAttribute("WorldTextPreset") == "Friend" then
					local wave = 0.5 + 0.5 * math.sin(os.clock() * 5.2)
					target.TextTransparency = 0.08 + 0.28 * wave
				else
					target.TextTransparency = 0
				end
			end
		end
		stepCompanions(plot, dynamic, pivot, dt)
	end
	checkOfflinePilePickup(owner)

	-- A stall can cross several ticks; older popups would already have expired.
	goldTickAccum += dt
	if goldTickAccum >= GOLD_TICK_INTERVAL * 2 then
		goldTickAccum = GOLD_TICK_INTERVAL + goldTickAccum % GOLD_TICK_INTERVAL
	end
	if player:GetAttribute("InputLockedByCutscene") == true then
		if activePopups > 0 then
			clearPopups()
		end
		goldTickAccum = 0
	else
		while goldTickAccum >= GOLD_TICK_INTERVAL do
			goldTickAccum -= GOLD_TICK_INTERVAL
			if goldTickAccum < POPUP_LIFE and owner ~= nil then
				local dynamic = owner.dynamic
				local ground = owner.ground
				if
					dynamic ~= nil
					and dynamic.Parent == owner.model
					and ground ~= nil
					and ground.Parent == owner.model
				then
					emitGoldTick(owner, dynamic, goldTickAccum)
				end
			end
		end
	end
end

local stopLocale = Localization.onChanged(function()
	for index = 1, activePopups do
		refreshPopupText(popups[index])
	end
	for _, plot in plots do
		for _, cage in plot.cages do
			writeCageTimer(cage)
		end
	end
end)
local stopSettings = ClientSettingsStore.onChanged(function(settings)
	fenceVfxDirty = true
	if not settings.showDamageText then
		clearPopups()
	end
end)

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	CagePlaceCutsceneDriver.finish()
	CageHatchCutsceneDriver.finish()
	restoreHiddenCages()
	clearOfflineGoldPile()
	disconnectAll(connections)
	stopLocale()
	stopSettings()
	bindLobby(nil)
	clearPopups()
	fx:Destroy()
end

local function onWorkspaceChildChanged(child: Instance)
	if not cleaned and (child.Name == LOBBY_NAME or child == lobby) then
		refreshLobby()
	end
end

table.insert(
	connections,
	player.AncestryChanged:Connect(function()
		if player.Parent ~= Players then
			cleanup()
		end
	end)
)
table.insert(connections, script.Destroying:Connect(cleanup))
table.insert(connections, Workspace.ChildAdded:Connect(onWorkspaceChildChanged))
table.insert(connections, Workspace.ChildRemoved:Connect(onWorkspaceChildChanged))
table.insert(connections, RunService.Heartbeat:Connect(onHeartbeat))
task.spawn(function()
	local folder = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
	if cleaned or folder == nil then
		return
	end
	local idleState = folder:WaitForChild(RemoteNames.IdleStateSync, 30)
	local idleAction = folder:FindFirstChild(RemoteNames.IdleAction)
	if idleAction ~= nil and idleAction:IsA("RemoteEvent") then
		idleActionRemote = idleAction
	end
	if cleaned or idleState == nil or not idleState:IsA("RemoteEvent") then
		return
	end
	local connection = idleState.OnClientEvent:Connect(onIdleState)
	if cleaned then
		connection:Disconnect()
		return
	end
	table.insert(connections, connection)
end)
refreshLobby()
Localization.preloadAsync()
