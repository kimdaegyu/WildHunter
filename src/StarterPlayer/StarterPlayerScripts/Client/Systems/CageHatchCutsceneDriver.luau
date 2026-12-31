--!strict
-- Local 2.25s Capture Cage hatch cutscene.
-- Hides HUD, locks movement and combat, then restores every lock on the way out.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnimationDriver = require(ReplicatedStorage.Core.AnimationDriver)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local AnimationContractRules = require(ReplicatedStorage.Shared.Rules.AnimationContractRules)
local CageHatchCutsceneRules = require(ReplicatedStorage.Shared.Rules.CageHatchCutsceneRules)
local PrefabContractRules = require(ReplicatedStorage.Shared.Rules.PrefabContractRules)
local CameraShakeDriver = require(script.Parent.CameraShakeDriver)
local ClientSettingsStore = require(script.Parent.ClientSettingsStore)
local SoundManager = require(script.Parent.SoundManager)
local VfxManager = require(script.Parent.VfxManager)
local UITheme = require(script.Parent.Parent.UI.UITheme)

local SINK_ACTION = "WildHunterCageCutsceneSink"
local RENDER_NAME = "WildHunterCageHatchCutscene"
local RENDER_PRIORITY = Enum.RenderPriority.Camera.Value + 50

local CageHatchCutsceneDriver = {}

export type BeastPose = {
	model: Model,
	footOffset: number,
	baseScale: number,
}

export type CutsceneRequest = {
	padCFrame: CFrame,
	gradeId: number,
	prefabName: string,
	gradeColor: Color3,
	destination: "Pen" | "Inventory",
	durationSec: number?,
	cameraForward: Vector3?,
	billboardRoot: Instance?,
	useTempPrefabs: boolean?,
	skipCameraMove: boolean?,
	captionTitle: string,
	captionBeast: string,
	captionDest: string,
	onReveal: (() -> BeastPose?)?,
	onFinish: (() -> ())?,
}

type BillboardState = {
	gui: BillboardGui,
	enabled: boolean,
}

type Spark = {
	part: BasePart,
	origin: Vector3,
	angle: number,
	born: number,
}

type Shot = {
	token: number,
	request: CutsceneRequest,
	config: CageHatchCutsceneRules.CutsceneConfig,
	startedAt: number,
	finished: boolean,
	reducedVfx: boolean,
	cameraShake: boolean,
	gradeId: number,
	gradeColor: Color3,
	savedCameraType: Enum.CameraType,
	savedFov: number,
	savedCFrame: CFrame,
	followOffset: CFrame?,
	savedPrompts: boolean,
	controls: any,
	billboards: { BillboardState },
	knownBillboards: { [BillboardGui]: boolean },
	connections: { RBXScriptConnection },
	host: Folder,
	canvas: ResponsiveCanvas.CanvasHandle?,
	topBar: Frame?,
	bottomBar: Frame?,
	banner: CanvasGroup?,
	cage: Model?,
	cageBaseScale: number,
	beast: BeastPose?,
	beastOwned: boolean,
	beastIdlePlayed: boolean,
	lastBeat: number,
	popFxPlayed: boolean,
	beastSearchDone: boolean,
	poof: VfxManager.PoofCloudHandle?,
	shockwave: BasePart?,
	shockBorn: number,
	pillar: BasePart?,
	sparks: { Spark },
	jitterUntil: number,
}

local player = Players.LocalPlayer
local activeShot: Shot? = nil
local nextToken = 0

local SINK_INPUTS = {
	Enum.KeyCode.W,
	Enum.KeyCode.A,
	Enum.KeyCode.S,
	Enum.KeyCode.D,
	Enum.KeyCode.Space,
	Enum.KeyCode.Up,
	Enum.KeyCode.Down,
	Enum.KeyCode.Left,
	Enum.KeyCode.Right,
	Enum.KeyCode.E,
	Enum.KeyCode.Q,
	Enum.KeyCode.R,
	Enum.KeyCode.LeftShift,
	Enum.KeyCode.ButtonA,
	Enum.KeyCode.ButtonB,
	Enum.KeyCode.ButtonX,
	Enum.KeyCode.ButtonY,
	Enum.KeyCode.ButtonR2,
	Enum.KeyCode.ButtonL2,
	Enum.KeyCode.Thumbstick1,
	Enum.UserInputType.MouseButton1,
	Enum.UserInputType.MouseButton2,
}

local function finiteNumber(value: number?): boolean
	return type(value) == "number" and value == value and value < math.huge and value > -math.huge
end

local function flatUnit(vector: Vector3, fallback: Vector3): Vector3
	local flat = Vector3.new(vector.X, 0, vector.Z)
	if flat.Magnitude > 0.05 then
		return flat.Unit
	end
	local fallbackFlat = Vector3.new(fallback.X, 0, fallback.Z)
	if fallbackFlat.Magnitude > 0.05 then
		return fallbackFlat.Unit
	end
	return Vector3.new(0, 0, -1)
end

local function sinkInput(): Enum.ContextActionResult
	return Enum.ContextActionResult.Sink
end

local function playerControls(): any?
	local ok, controls = pcall(function()
		local scripts = player:FindFirstChild("PlayerScripts")
		if scripts == nil then
			return nil
		end
		local moduleScript = scripts:FindFirstChild("PlayerModule")
		if moduleScript == nil or not moduleScript:IsA("ModuleScript") then
			return nil
		end
		local playerModule = require(moduleScript :: ModuleScript)
		return playerModule:GetControls()
	end)
	if ok then
		return controls
	end
	return nil
end

local function setControlsEnabled(controls: any, enabled: boolean)
	if controls == nil then
		return
	end
	pcall(function()
		if enabled then
			controls:Enable()
		else
			controls:Disable()
		end
	end)
end

local function freezeBody()
	local character = player.Character
	if character == nil then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid ~= nil then
		humanoid.WalkSpeed = 0
		humanoid.Jump = false
	end
	if root ~= nil and root:IsA("BasePart") then
		local velocity = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(0, velocity.Y, 0)
	end
end

local function floorActive(): boolean
	local floor = player:GetAttribute("ActiveFloor")
	if not finiteNumber(floor) then
		floor = player:GetAttribute("ActiveDungeonFloor")
	end
	return finiteNumber(floor) and (floor :: number) > 0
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

local function findNamedModel(prefabs: Instance, name: string): Model?
	local direct = prefabs:FindFirstChild(name, true)
	if direct ~= nil and direct:IsA("Model") then
		return direct
	end
	local walked = findPath(prefabs, name)
	if walked ~= nil and walked:IsA("Model") then
		return walked
	end
	return nil
end

local function prepareModel(model: Model)
	local doomed: { Instance } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") or descendant:IsA("Humanoid") then
			table.insert(doomed, descendant)
		end
	end
	for _, instance in doomed do
		instance:Destroy()
	end
	if model.PrimaryPart == nil then
		local primary = model:FindFirstChildWhichIsA("BasePart", true)
		if primary ~= nil then
			model.PrimaryPart = primary
		end
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
		elseif descendant:IsA("BillboardGui") or descendant:IsA("ProximityPrompt") then
			descendant.Enabled = false
		end
	end
end

local function inertPart(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	return part
end

local function buildFallbackCage(color: Color3): Model
	local model = Instance.new("Model")
	model.Name = "CutsceneCage"
	local core = inertPart("CageCore", Vector3.new(2.2, 2.4, 2.2), color, Enum.Material.SmoothPlastic)
	core.Transparency = 1
	core.CFrame = CFrame.identity
	core.Parent = model
	model.PrimaryPart = core

	local metal = Color3.fromRGB(168, 176, 188)
	local base = inertPart("Base", Vector3.new(2.7, 0.18, 2.7), metal, Enum.Material.Metal)
	base.CFrame = CFrame.new(0, -1.25, 0)
	base.Parent = model
	local corners = {
		Vector3.new(1.05, 0, 1.05),
		Vector3.new(1.05, 0, -1.05),
		Vector3.new(-1.05, 0, 1.05),
		Vector3.new(-1.05, 0, -1.05),
	}
	for _, corner in corners do
		local post = inertPart("Post", Vector3.new(0.16, 2.5, 0.16), metal, Enum.Material.Metal)
		post.CFrame = CFrame.new(corner)
		post.Parent = model
	end
	local gem = inertPart("RuneCore", Vector3.new(0.72, 0.72, 0.72), color, Enum.Material.Neon)
	gem.Shape = Enum.PartType.Ball
	gem.CFrame = CFrame.new(0, 0.15, 0)
	gem.Parent = model
	local light = Instance.new("PointLight")
	light.Name = "CageLight"
	light.Color = color
	light.Brightness = 1
	light.Range = 8
	light.Shadows = false
	light.Parent = gem
	return model
end

local function buildFallbackBeast(color: Color3): Model
	local model = Instance.new("Model")
	model.Name = "CutsceneBeast"
	local root = inertPart("HumanoidRootPart", Vector3.new(1.6, 2.2, 1.1), color, Enum.Material.SmoothPlastic)
	root.CFrame = CFrame.new(0, 1.4, 0)
	root.Parent = model
	model.PrimaryPart = root
	local head = inertPart("Head", Vector3.new(1.1, 1.1, 1.1), color, Enum.Material.SmoothPlastic)
	head.CFrame = CFrame.new(0, 2.9, 0)
	head.Parent = model
	return model
end

local function cloneCage(gradeId: number): Model
	local grade = math.clamp(math.floor(if finiteNumber(gradeId) then gradeId else 1), 1, 5)
	local prefabs = ReplicatedStorage:FindFirstChild("Prefabs")
	local template = if prefabs ~= nil
		then findNamedModel(prefabs, PrefabContractRules.resolveCagePrefabName(grade))
		else nil
	if template ~= nil then
		local clone = template:Clone()
		prepareModel(clone)
		clone.Name = "CutsceneCage"
		return clone
	end
	return buildFallbackCage(Color3.new(1, 1, 1))
end

local function cloneBeast(prefabName: string, useTempPrefabs: boolean?, color: Color3): Model
	local prefabs = ReplicatedStorage:FindFirstChild("Prefabs")
	local category = PrefabContractRules.inferCategory(prefabName)
	local combatCategory: PrefabContractRules.PrefabCategory = if category == "Boss" then "Boss" else "FieldMob"
	local path = PrefabContractRules.resolveCombatPrefabPath(combatCategory, prefabName, useTempPrefabs == true)
	local template = if prefabs ~= nil then findNamedModel(prefabs, path) else nil
	if template == nil and prefabs ~= nil and prefabName ~= "" then
		template = findNamedModel(prefabs, prefabName)
	end
	if template ~= nil then
		local clone = template:Clone()
		prepareModel(clone)
		clone.Name = "CutsceneBeast"
		return clone
	end
	return buildFallbackBeast(color)
end

local function measureFoot(model: Model): (number, number)
	local scale = model:GetScale()
	if not finiteNumber(scale) or scale <= 0 then
		scale = 1
	end
	local root = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if root == nil or not root:IsA("BasePart") then
		return 1.6, scale
	end
	if model:GetAttribute("BossScale") then
		root.PivotOffset = CFrame.identity
	end
	model.PrimaryPart = root
	local ok, boxCf, boxSize = pcall(model.GetBoundingBox, model)
	if ok and typeof(boxCf) == "CFrame" and typeof(boxSize) == "Vector3" then
		local minY = boxCf.Position.Y - boxSize.Y * 0.5
		return math.max(0.5, root.Position.Y - minY), scale
	end
	return 1.6, scale
end

local function hideFreshBillboards(shot: Shot)
	local root = shot.request.billboardRoot
	if root == nil then
		return
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BillboardGui") and not shot.knownBillboards[descendant] then
			shot.knownBillboards[descendant] = true
			table.insert(shot.billboards, { gui = descendant, enabled = descendant.Enabled })
			descendant.Enabled = false
		end
	end
end

local function restoreBillboards(shot: Shot)
	for _, entry in shot.billboards do
		if entry.gui.Parent ~= nil then
			entry.gui.Enabled = entry.enabled
		end
	end
	table.clear(shot.billboards)
	table.clear(shot.knownBillboards)
end

local function disconnectAll(shot: Shot)
	for _, connection in shot.connections do
		connection:Disconnect()
	end
	table.clear(shot.connections)
end

local function applyGlow(cage: Model, alpha: number, color: Color3, highGrade: boolean)
	local brightness = 0.35 + alpha * (if highGrade then 7.5 else 3.2)
	local range = 6 + alpha * (if highGrade then 16 else 8)
	for _, descendant in cage:GetDescendants() do
		if descendant:IsA("PointLight") then
			descendant.Color = color
			descendant.Brightness = brightness
			descendant.Range = range
		end
	end
end

local function poseModel(model: Model, pivot: CFrame, scale: number)
	local safeScale = math.max(0.01, scale)
	pcall(function()
		model:ScaleTo(safeScale)
	end)
	model:PivotTo(pivot)
end

local function playBeastIdle(model: Model, prefabName: string)
	if not model:IsDescendantOf(Workspace) then
		return
	end
	local controller = model:FindFirstChildWhichIsA("AnimationController")
	if controller == nil then
		controller = Instance.new("AnimationController")
		controller.Parent = model
	end
	if controller:FindFirstChildWhichIsA("Animator") == nil then
		local animator = Instance.new("Animator")
		animator.Parent = controller
	end
	local isBoss = PrefabContractRules.inferCategory(prefabName) == "Boss"
	local clips = AnimationContractRules.resolvePenCompanionClips(prefabName, isBoss, false)
	for _, clip in clips do
		if AnimationDriver.playClip(model, clip, {
			looped = AnimationContractRules.shouldLoopClip(clip),
		}) then
			break
		end
	end
end

local function heroCFrame(request: CutsceneRequest, revealHeight: number, fov: number): CFrame
	local padPos = request.padCFrame.Position
	local forward = flatUnit(request.cameraForward or request.padCFrame.LookVector, Vector3.new(0, 0, -1))
	local focus = math.max(2.2, revealHeight * 0.52)
	local distance = math.max(11, revealHeight * 0.68 / math.tan(math.rad(fov * 0.5)))
	local eye = padPos + forward * distance + Vector3.new(0, focus + 1.6, 0)
	local look = padPos + Vector3.new(0, focus, 0)
	return CFrame.lookAt(eye, look)
end

local function followCFrame(shot: Shot): CFrame
	local character = player.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if root ~= nil and root:IsA("BasePart") and shot.followOffset ~= nil then
		return root.CFrame * shot.followOffset
	end
	return shot.savedCFrame
end

local function buildLetterbox(shot: Shot, title: string, beastLine: string, destLine: string, gradeColor: Color3)
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui == nil then
		return
	end
	local canvas = ResponsiveCanvas.create(playerGui, "WildHunterCageHatchCutscene", {
		displayOrder = 100,
		resetOnSpawn = false,
		replaceExisting = true,
	})
	shot.canvas = canvas
	local root = canvas.root

	local function bar(name: string): Frame
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.BackgroundColor3 = Color3.new(0, 0, 0)
		frame.BorderSizePixel = 0
		frame.Active = false
		frame.ZIndex = 2
		frame.Parent = root
		return frame
	end

	local top = bar("LetterboxTop")
	top.AnchorPoint = Vector2.new(0, 0)
	top.Size = UDim2.new(1, 0, 0.07, 0)
	shot.topBar = top
	local bottom = bar("LetterboxBottom")
	bottom.AnchorPoint = Vector2.new(0, 1)
	bottom.Size = UDim2.new(1, 0, 0.07, 0)
	shot.bottomBar = bottom

	local banner = Instance.new("CanvasGroup")
	banner.Name = "GradeReveal"
	banner.AnchorPoint = Vector2.new(0.5, 1)
	banner.Position = UDim2.new(0.5, 0, 0.93, -18)
	banner.Size = UDim2.fromOffset(720, 156)
	banner.BackgroundTransparency = 1
	banner.GroupTransparency = 1
	-- Clicks must pass through to the Pen modal, which stays open during camera-less claims.
	banner.Active = false
	banner.ZIndex = 4
	banner.Parent = root
	shot.banner = banner

	local panel = UITheme.createPanel("PanelInset", "RevealPanel", banner)
	panel.Active = false
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundTransparency = 0
	panel.ZIndex = 4
	local stroke = panel:FindFirstChildOfClass("UIStroke")
	if stroke == nil then
		stroke = UITheme.applyStroke(panel, gradeColor, 3.5, 0)
	end
	stroke.Color = gradeColor
	stroke.Thickness = 3.5
	stroke.Transparency = 0

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 12)
	padding.PaddingBottom = UDim.new(0, 12)
	padding.PaddingLeft = UDim.new(0, 24)
	padding.PaddingRight = UDim.new(0, 24)
	padding.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 2)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel

	local function line(name: string, text: string, color: Color3, order: number, maxSize: number): TextLabel
		local label = Instance.new("TextLabel")
		label.Name = name
		label.LayoutOrder = order
		label.BackgroundTransparency = 1
		label.Size = UDim2.new(1, 0, 0, if order == 1 then 48 else 40)
		label.Font = Enum.Font.GothamBold
		label.Text = text
		label.TextColor3 = color
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.ZIndex = 5
		ResponsiveCanvas.fitText(label, maxSize, 20)
		label.Parent = panel
		return label
	end

	local destColor = if shot.request.destination == "Pen"
		then UITheme.color(UIThemeTokens.COLORS.AccentEmerald)
		else UITheme.color(UIThemeTokens.COLORS.TextMuted)
	line("Title", title, UITheme.color(UIThemeTokens.COLORS.AccentGold), 1, 40)
	line("Beast", beastLine, gradeColor, 2, 30)
	line("Destination", destLine, destColor, 3, 24)
end

local function updateLetterbox(shot: Shot, sample: CageHatchCutsceneRules.CutsceneSample)
	local top = shot.topBar
	local bottom = shot.bottomBar
	local hideBars = shot.request.skipCameraMove == true
	local alpha = sample.letterboxAlpha
	if top ~= nil then
		top.Visible = not hideBars
		if not hideBars then
			top.Position = UDim2.new(0, 0, -0.07 * (1 - alpha), 0)
			top.BackgroundTransparency = 1 - alpha
		end
	end
	if bottom ~= nil then
		bottom.Visible = not hideBars
		if not hideBars then
			bottom.Position = UDim2.new(0, 0, 1 + 0.07 * (1 - alpha), 0)
			bottom.BackgroundTransparency = 1 - alpha
		end
	end
	local banner = shot.banner
	if banner ~= nil then
		banner.GroupTransparency = 1 - sample.bannerAlpha
		banner.Visible = sample.bannerAlpha > 0.02
	end
end

local function spawnShockwave(parent: Instance, position: Vector3, color: Color3): BasePart
	local ring = inertPart("GradeShockwave", Vector3.new(0.14, 1.2, 1.2), color, Enum.Material.Neon)
	ring.Shape = Enum.PartType.Cylinder
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Transparency = 0.12
	ring.Parent = parent
	return ring
end

local function updateShockwave(shot: Shot, now: number)
	local ring = shot.shockwave
	if ring == nil then
		return
	end
	local t = math.clamp((now - shot.shockBorn) / 0.42, 0, 1)
	local diameter = 1.2 + t * 16
	ring.Size = Vector3.new(0.12, diameter, diameter)
	ring.Transparency = 0.12 + t * 0.88
	if t >= 1 then
		ring:Destroy()
		shot.shockwave = nil
	end
end

local function spawnSparks(parent: Instance, origin: Vector3, color: Color3): { Spark }
	local sparks: { Spark } = {}
	local born = os.clock()
	for index = 1, 8 do
		local spark = inertPart("CutsceneSpark", Vector3.new(0.2, 0.2, 0.2), color, Enum.Material.Neon)
		spark.Shape = Enum.PartType.Ball
		spark.CFrame = CFrame.new(origin)
		spark.Parent = parent
		table.insert(sparks, {
			part = spark,
			origin = origin,
			angle = (index / 8) * math.pi * 2,
			born = born,
		})
	end
	return sparks
end

local function updateSparks(shot: Shot, now: number)
	local kept: { Spark } = {}
	for _, spark in shot.sparks do
		local age = now - spark.born
		if age >= 0.36 or spark.part.Parent == nil then
			if spark.part.Parent ~= nil then
				spark.part:Destroy()
			end
		else
			local dist = age * 8
			spark.part.CFrame = CFrame.new(
				spark.origin + Vector3.new(math.cos(spark.angle) * dist, age * 3.2, math.sin(spark.angle) * dist)
			)
			spark.part.Transparency = age / 0.36
			table.insert(kept, spark)
		end
	end
	shot.sparks = kept
end

local function updatePillar(shot: Shot, sample: CageHatchCutsceneRules.CutsceneSample, padPos: Vector3)
	local show = shot.gradeId >= 4 and sample.cageGlowAlpha > 0.45 and sample.cageVisible
	local pillar = shot.pillar
	if show and pillar == nil then
		pillar = inertPart("GradeLightPillar", Vector3.new(1.15, 12, 1.15), shot.gradeColor, Enum.Material.Neon)
		pillar.Transparency = 0.45
		pillar.Parent = shot.host
		shot.pillar = pillar
	end
	if pillar == nil then
		return
	end
	local alpha = if show then sample.cageGlowAlpha else math.max(0, sample.cageGlowAlpha - 0.2)
	pillar.Size = Vector3.new(1.15, 8 + sample.cageGlowAlpha * 12, 1.15)
	pillar.CFrame = CFrame.new(padPos + Vector3.new(0, pillar.Size.Y * 0.5, 0))
	pillar.Transparency = 1 - alpha * 0.62
	if not show and sample.popped then
		pillar:Destroy()
		shot.pillar = nil
	end
end

local function destroyCage(shot: Shot)
	local cage = shot.cage
	shot.cage = nil
	if cage ~= nil then
		cage:Destroy()
	end
end

local function adoptBeast(shot: Shot, pose: BeastPose, owned: boolean)
	shot.beast = pose
	shot.beastOwned = owned
	shot.beastSearchDone = true
	if owned then
		pose.model.Parent = shot.host
	end
	pcall(function()
		pose.model:ScaleTo(math.max(0.01, pose.baseScale * 0.05))
	end)
end

local function spawnShowcase(shot: Shot)
	local model = cloneBeast(shot.request.prefabName, shot.request.useTempPrefabs, shot.gradeColor)
	model.Parent = shot.host
	require(ReplicatedStorage.Core.BossVisual).applyPen(model, shot.request.prefabName, shot.gradeId)
	local foot, scale = measureFoot(model)
	adoptBeast(shot, { model = model, footOffset = foot, baseScale = scale }, true)
end

local function ensureBeast(shot: Shot, sample: CageHatchCutsceneRules.CutsceneSample)
	if shot.beast ~= nil or not sample.popped or shot.beastSearchDone then
		return
	end
	if shot.request.destination == "Inventory" then
		spawnShowcase(shot)
		return
	end
	local reveal = shot.request.onReveal
	if reveal ~= nil then
		local ok, pose = pcall(reveal)
		if ok and typeof(pose) == "table" and pose.model ~= nil and pose.model.Parent ~= nil then
			adoptBeast(shot, pose, false)
			return
		end
	end
	if sample.phase == "Settle" or sample.done then
		spawnShowcase(shot)
	end
end

local function poseBeast(shot: Shot, sample: CageHatchCutsceneRules.CutsceneSample, cameraPosition: Vector3)
	local pose = shot.beast
	if pose == nil or pose.model.Parent == nil then
		return
	end
	local padPos = shot.request.padCFrame.Position
	local factor = math.max(0.05, sample.beastScale)
	local pivotY = padPos.Y + pose.footOffset * factor + sample.beastHopStuds
	local pivotPos = Vector3.new(padPos.X, pivotY, padPos.Z)
	local look = Vector3.new(cameraPosition.X, pivotY, cameraPosition.Z)
	if (look - pivotPos).Magnitude < 0.2 then
		local forward = flatUnit(shot.request.cameraForward or shot.request.padCFrame.LookVector, Vector3.new(0, 0, -1))
		look = pivotPos + forward
	end
	poseModel(pose.model, CFrame.lookAt(pivotPos, look), pose.baseScale * factor)
	if not shot.beastIdlePlayed then
		shot.beastIdlePlayed = true
		playBeastIdle(pose.model, shot.request.prefabName)
	end
end

local function playPopFx(shot: Shot)
	local padPos = shot.request.padCFrame.Position
	local burstPos = padPos + Vector3.new(0, 1.6, 0)
	local warm = Color3.fromRGB(255, 244, 220)
	local tint = shot.gradeColor:Lerp(warm, 0.42)
	shot.poof = VfxManager.spawnPoofCloud(burstPos, 4.8, tint)
	VfxManager.playAt("VFX_Cage_Open", CFrame.new(burstPos), { color = shot.gradeColor })
	shot.shockwave = spawnShockwave(shot.host, padPos + Vector3.new(0, 0.4, 0), shot.gradeColor)
	shot.shockBorn = os.clock()
	SoundManager.playCue("CageOpen", { position = burstPos })
	if shot.gradeId >= 4 then
		SoundManager.playCue("CageRevealHigh", { position = burstPos })
	end
	if shot.cameraShake and not shot.reducedVfx then
		shot.jitterUntil = os.clock() + 0.28
		CameraShakeDriver.triggerPreset("Light")
	end
	local cloud = shot.poof
	task.delay(0.32, function()
		if cloud ~= nil then
			cloud.fadeOut(0.48)
		end
	end)
end

local function applyCamera(shot: Shot, sample: CageHatchCutsceneRules.CutsceneSample): Vector3
	local camera = Workspace.CurrentCamera
	if shot.request.skipCameraMove == true then
		if camera ~= nil then
			return camera.CFrame.Position
		end
		return shot.request.padCFrame.Position + Vector3.new(0, 3.8, 11)
	end
	if camera == nil then
		return shot.request.padCFrame.Position + Vector3.new(0, 3.8, 11)
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local pose = shot.beast
	local height = if pose and pose.model:GetAttribute("BossScale")
		then pose.footOffset * 2 * math.min(sample.beastScale, 1.1)
		else 0
	local blended = followCFrame(shot):Lerp(heroCFrame(shot.request, height, sample.cameraFov), sample.cameraBlendIn)
	local now = os.clock()
	if now < shot.jitterUntil then
		local amp = (shot.jitterUntil - now) * 0.45
		blended = blended * CFrame.new(math.sin(now * 47) * amp, math.cos(now * 38) * amp * 0.65, 0)
	end
	camera.CFrame = blended
	camera.FieldOfView = sample.cameraFov
	return blended.Position
end

local function stepShot(shot: Shot, dt: number)
	if shot.finished then
		return
	end
	if dt ~= dt or dt < 0 then
		dt = 0
	end
	local now = os.clock()
	local elapsed = now - shot.startedAt
	if floorActive() or elapsed >= CageHatchCutsceneRules.computeWatchdogSeconds(shot.config) then
		CageHatchCutsceneDriver.finish()
		return
	end
	if shot.request.skipCameraMove ~= true then
		freezeBody()
		hideFreshBillboards(shot)
	end
	local sample = CageHatchCutsceneRules.evaluate(elapsed, shot.config, shot.gradeId)
	updateLetterbox(shot, sample)
	local cameraPos = applyCamera(shot, sample)
	local padCf = shot.request.padCFrame
	local padPos = padCf.Position

	if sample.wobbleBeatIndex ~= shot.lastBeat and sample.wobbleBeatIndex > 0 then
		if sample.wobbleBeatIndex == 1 or sample.wobbleBeatIndex == 2 then
			SoundManager.playCue("CageWobble", { position = padPos })
		end
		if sample.wobbleBeatIndex == 2 and not shot.reducedVfx then
			local sparks = spawnSparks(shot.host, padPos + Vector3.new(0, 1.8, 0), shot.gradeColor)
			for _, spark in sparks do
				table.insert(shot.sparks, spark)
			end
		end
	end
	shot.lastBeat = sample.wobbleBeatIndex

	local cage = shot.cage
	if cage ~= nil and sample.cageVisible then
		local cageCf = padCf
			* CFrame.new(0, 1.35 + sample.cageHopStuds, 0)
			* CFrame.Angles(0, 0, math.rad(sample.cageRollDeg))
		poseModel(cage, cageCf, shot.cageBaseScale * sample.cageScale)
		applyGlow(cage, sample.cageGlowAlpha, shot.gradeColor, shot.gradeId >= 4)
	end
	updatePillar(shot, sample, padPos)
	updateSparks(shot, now)
	updateShockwave(shot, now)

	if sample.popped and not shot.popFxPlayed then
		shot.popFxPlayed = true
		destroyCage(shot)
		if shot.pillar ~= nil then
			shot.pillar:Destroy()
			shot.pillar = nil
		end
		playPopFx(shot)
	end
	ensureBeast(shot, sample)
	if sample.beastVisible then
		poseBeast(shot, sample, cameraPos)
	end
	if sample.done then
		CageHatchCutsceneDriver.finish()
	end
end

local function destroyOwnedBeast(shot: Shot)
	local pose = shot.beast
	if pose == nil then
		return
	end
	if shot.beastOwned then
		local position = pose.model:GetPivot().Position
		AnimationDriver.cleanup(pose.model)
		pose.model:Destroy()
		if shot.request.destination == "Inventory" then
			local cloud = VfxManager.spawnPoofCloud(position, 2.4, shot.gradeColor:Lerp(Color3.new(1, 1, 1), 0.35))
			task.delay(0.2, function()
				cloud.fadeOut(0.35)
			end)
		end
	else
		pcall(function()
			pose.model:ScaleTo(math.max(0.01, pose.baseScale))
		end)
	end
	shot.beast = nil
end

local function finishShot(shot: Shot)
	if shot.finished then
		return
	end
	shot.finished = true
	if activeShot == shot then
		activeShot = nil
	end
	disconnectAll(shot)
	pcall(function()
		RunService:UnbindFromRenderStep(RENDER_NAME)
	end)
	if shot.request.skipCameraMove ~= true then
		pcall(function()
			ContextActionService:UnbindAction(SINK_ACTION)
		end)
		setControlsEnabled(shot.controls, true)
		ProximityPromptService.Enabled = shot.savedPrompts
		restoreBillboards(shot)
		local camera = Workspace.CurrentCamera
		if camera ~= nil then
			camera.FieldOfView = shot.savedFov
			camera.CameraType = shot.savedCameraType
		end
	end
	if shot.canvas ~= nil then
		shot.canvas.destroy()
		shot.canvas = nil
	end
	destroyCage(shot)
	destroyOwnedBeast(shot)
	if shot.pillar ~= nil then
		shot.pillar:Destroy()
		shot.pillar = nil
	end
	if shot.shockwave ~= nil then
		shot.shockwave:Destroy()
		shot.shockwave = nil
	end
	for _, spark in shot.sparks do
		if spark.part.Parent ~= nil then
			spark.part:Destroy()
		end
	end
	table.clear(shot.sparks)
	if shot.poof ~= nil then
		shot.poof.fadeOut(0.2)
		shot.poof = nil
	end
	if shot.host.Parent ~= nil then
		shot.host:Destroy()
	end
	if shot.request.skipCameraMove ~= true then
		player:SetAttribute("InputLockedByCutscene", false)
		if player:GetAttribute("FullSafeModalOwner") == "Cutscene" then
			player:SetAttribute("FullSafeModalOwner", nil)
			player:SetAttribute("FullSafeModalOpen", false)
		end
	end
	local callback = shot.request.onFinish
	if callback ~= nil then
		callback()
	end
end

local function bindShot(shot: Shot)
	if shot.request.skipCameraMove ~= true then
		ContextActionService:BindActionAtPriority(SINK_ACTION, function()
			return sinkInput()
		end, false, Enum.ContextActionPriority.High.Value + 50, table.unpack(SINK_INPUTS))
	end
	table.insert(
		shot.connections,
		player.CharacterRemoving:Connect(function()
			finishShot(shot)
		end)
	)
	table.insert(
		shot.connections,
		player:GetAttributeChangedSignal("ActiveFloor"):Connect(function()
			if floorActive() then
				finishShot(shot)
			end
		end)
	)
	table.insert(
		shot.connections,
		player:GetAttributeChangedSignal("ActiveDungeonFloor"):Connect(function()
			if floorActive() then
				finishShot(shot)
			end
		end)
	)
	RunService:BindToRenderStep(RENDER_NAME, RENDER_PRIORITY, function(dt: number)
		if activeShot == shot then
			stepShot(shot, dt)
		end
	end)
	task.delay(CageHatchCutsceneRules.computeWatchdogSeconds(shot.config), function()
		if activeShot == shot then
			finishShot(shot)
		end
	end)
end

function CageHatchCutsceneDriver.isPlaying(): boolean
	return activeShot ~= nil
end

function CageHatchCutsceneDriver.finish()
	local shot = activeShot
	if shot ~= nil then
		finishShot(shot)
	end
end

function CageHatchCutsceneDriver.play(request: CutsceneRequest)
	if activeShot ~= nil then
		finishShot(activeShot)
	end
	if floorActive() then
		if request.onFinish ~= nil then
			request.onFinish()
		end
		return
	end
	local padPos = request.padCFrame.Position
	if padPos.X ~= padPos.X or padPos.Y ~= padPos.Y or padPos.Z ~= padPos.Z then
		if request.onFinish ~= nil then
			request.onFinish()
		end
		return
	end

	local settings = ClientSettingsStore.get()
	local camera = Workspace.CurrentCamera
	local savedType = Enum.CameraType.Custom
	local savedFov = 70
	local savedCFrame = CFrame.new(padPos + Vector3.new(0, 6, 12), padPos)
	local followOffset: CFrame? = nil
	if camera ~= nil then
		savedType = camera.CameraType
		savedFov = if finiteNumber(camera.FieldOfView) then camera.FieldOfView else 70
		savedCFrame = camera.CFrame
		local character = player.Character
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if root ~= nil and root:IsA("BasePart") then
			followOffset = root.CFrame:ToObjectSpace(camera.CFrame)
		end
	end

	nextToken += 1
	local host = Instance.new("Folder")
	host.Name = "CageHatchCutscene"
	host.Parent = Workspace
	local grade = math.clamp(math.floor(if finiteNumber(request.gradeId) then request.gradeId else 1), 1, 5)
	local cage = cloneCage(grade)
	local gem = cage:FindFirstChild("RuneCore", true)
	if gem ~= nil and gem:IsA("BasePart") then
		gem.Color = request.gradeColor
	end
	for _, descendant in cage:GetDescendants() do
		if descendant:IsA("PointLight") then
			descendant.Color = request.gradeColor
		end
	end
	cage.Parent = host
	local cageScale = cage:GetScale()
	if not finiteNumber(cageScale) or cageScale <= 0 then
		cageScale = 1
	end

	local shot: Shot = {
		token = nextToken,
		request = request,
		config = CageHatchCutsceneRules.defaultConfig(request.durationSec),
		startedAt = os.clock(),
		finished = false,
		reducedVfx = settings.reducedVfx == true,
		cameraShake = settings.cameraShake == true,
		gradeId = grade,
		gradeColor = request.gradeColor,
		savedCameraType = savedType,
		savedFov = savedFov,
		savedCFrame = savedCFrame,
		followOffset = followOffset,
		savedPrompts = ProximityPromptService.Enabled,
		controls = playerControls(),
		billboards = {},
		knownBillboards = {},
		connections = {},
		host = host,
		canvas = nil,
		topBar = nil,
		bottomBar = nil,
		banner = nil,
		cage = cage,
		cageBaseScale = cageScale,
		beast = nil,
		beastOwned = false,
		beastIdlePlayed = false,
		lastBeat = 0,
		popFxPlayed = false,
		beastSearchDone = false,
		poof = nil,
		shockwave = nil,
		shockBorn = 0,
		pillar = nil,
		sparks = {},
		jitterUntil = 0,
	}
	activeShot = shot
	if shot.request.skipCameraMove ~= true then
		player:SetAttribute("FullSafeModalOwner", "Cutscene")
		player:SetAttribute("FullSafeModalOpen", true)
		player:SetAttribute("InputLockedByCutscene", true)
		ProximityPromptService.Enabled = false
		setControlsEnabled(shot.controls, false)
		freezeBody()
		hideFreshBillboards(shot)
	end
	buildLetterbox(shot, request.captionTitle, request.captionBeast, request.captionDest, request.gradeColor)
	bindShot(shot)
	stepShot(shot, 0)
end

script.Destroying:Connect(function()
	CageHatchCutsceneDriver.finish()
end)

return CageHatchCutsceneDriver
