--!strict
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local VfxContractRules = require(ReplicatedStorage.Shared.Rules.VfxContractRules)
local CagePlaceCutsceneRules = require(ReplicatedStorage.Shared.Rules.CagePlaceCutsceneRules)
local PrefabContractRules = require(ReplicatedStorage.Shared.Rules.PrefabContractRules)
local CameraShakeDriver = require(script.Parent.CameraShakeDriver)
local ClientSettingsStore = require(script.Parent.ClientSettingsStore)
local SoundManager = require(script.Parent.SoundManager)
local VfxManager = require(script.Parent.VfxManager)
local UITheme = require(script.Parent.Parent.UI.UITheme)

local SINK_ACTION = "WildHunterCagePlaceCutsceneSink"
local RENDER_NAME = "WildHunterCagePlaceCutscene"
local RENDER_PRIORITY = Enum.RenderPriority.Camera.Value + 50

local CagePlaceCutsceneDriver = {}

export type PlaceCutsceneRequest = {
	padCFrame: CFrame,
	startWorldPos: Vector3?,
	gradeId: number,
	gradeColor: Color3,
	durationSec: number?,
	cameraForward: Vector3?,
	billboardRoot: Instance?,
	captionTitle: string,
	captionCage: string,
	captionDuration: string,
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

type Sample = CagePlaceCutsceneRules.PlaceCutsceneSample
type Shot = {
	request: PlaceCutsceneRequest,
	config: CagePlaceCutsceneRules.PlaceCutsceneConfig,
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

	cage: Model,
	pose: (Sample) -> Vector3,
	launched: boolean,
	landed: boolean,
	ignited: boolean,
	watchdog: thread?,
	poof: VfxManager.PoofCloudHandle?,
	shockwave: BasePart?,
	shockBorn: number,
	pillar: BasePart?,
	sparks: { Spark },
	jitterUntil: number,
}

local player = Players.LocalPlayer
local activeShot: Shot? = nil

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

local function floorActive(): boolean
	for _, key in { "ActiveFloor", "ActiveDungeonFloor" } do
		local floor = player:GetAttribute(key)
		if type(floor) == "number" and floor > 0 then
			return true
		end
	end
	return false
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

local function cloneCage(gradeId: number): Model
	local grade = math.clamp(math.floor(if finiteNumber(gradeId) then gradeId else 1), 1, 5)
	local prefabs = ReplicatedStorage:FindFirstChild("Prefabs")
	local template = if prefabs ~= nil
		then findNamedModel(prefabs, PrefabContractRules.resolveCagePrefabName(grade))
		else nil
	if template ~= nil and template.Archivable and template:FindFirstChildWhichIsA("BasePart", true) then
		local clone = template:Clone()
		prepareModel(clone)
		clone.Name = "CutsceneCage"
		return clone
	end
	return buildFallbackCage(Color3.new(1, 1, 1))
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

local function followCFrame(shot: Shot): CFrame
	local character = player.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if root ~= nil and root:IsA("BasePart") and shot.followOffset ~= nil then
		return root.CFrame * shot.followOffset
	end
	return shot.savedCFrame
end

local function buildLetterbox(shot: Shot, title: string, cageLine: string, durationLine: string, gradeColor: Color3)
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui == nil then
		return
	end
	local canvas = ResponsiveCanvas.create(playerGui, "WildHunterCagePlaceCutscene", {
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
		label.AutoLocalize = false
		label.Text = text
		label.TextColor3 = color
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.ZIndex = 5
		ResponsiveCanvas.fitText(label, maxSize, 9)
		label.Parent = panel
		return label
	end

	line("Title", title, UITheme.color(UIThemeTokens.COLORS.AccentGold), 1, 40)
	line("Cage", cageLine, gradeColor, 2, 30)
	line("Duration", durationLine, UITheme.color(UIThemeTokens.COLORS.AccentEmerald), 3, 24)
end
local function updateLetterbox(shot: Shot, sample: Sample)
	local alpha = sample.letterboxAlpha
	if shot.topBar then
		shot.topBar.Position = UDim2.fromScale(0, -0.07 * (1 - alpha))
		shot.topBar.BackgroundTransparency = 1 - alpha
	end
	if shot.bottomBar then
		shot.bottomBar.Position = UDim2.fromScale(0, 1 + 0.07 * (1 - alpha))
		shot.bottomBar.BackgroundTransparency = 1 - alpha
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

local function launchTrail(root: BasePart, color: Color3): (Trail, ParticleEmitter)
	local left = Instance.new("Attachment")
	left.Position = Vector3.new(-0.7, 0, 0)
	left.Parent = root
	local right = Instance.new("Attachment")
	right.Position = Vector3.new(0.7, 0, 0)
	right.Parent = root
	local trail = Instance.new("Trail")
	trail.Attachment0 = left
	trail.Attachment1 = right
	trail.Lifetime = 0.19
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = root
	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = trail.Color
	sparks.LightEmission = 1
	sparks.Rate = 46
	sparks.Lifetime = NumberRange.new(0.12, 0.3)
	sparks.Speed = NumberRange.new(2, 5)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Size = NumberSequence.new(0.32, 0)
	sparks.Parent = root
	return trail, sparks
end

-- Cache the unscaled geometry relative to the pad so every rebound returns to the live prefab pose.
local function buildPose(
	cage: Model,
	host: Folder,
	request: PlaceCutsceneRequest,
	reduced: boolean
): (Sample) -> Vector3
	local pad = request.padCFrame
	local origin = request.startWorldPos
	local forward = flatUnit(request.cameraForward or pad.LookVector, pad.LookVector)
	local start = if origin and (origin - pad.Position).Magnitude <= 60
		then origin + Vector3.yAxis * 3
		else pad.Position - forward * 6 + forward:Cross(Vector3.yAxis) * 9 + Vector3.yAxis * 14
	cage:PivotTo(pad * CFrame.new(0, 1.5, 0))
	local box, size = cage:GetBoundingBox()
	local lift = pad.Position.Y + size.Y / 2 - box.Position.Y
	local parts: { { part: BasePart, offset: CFrame, size: Vector3 } } = {}
	local lights: { PointLight } = {}
	local emitters: { ParticleEmitter } = {}
	for _, item in cage:GetDescendants() do
		if item:IsA("BasePart") then
			table.insert(
				parts,
				{ part = item, offset = pad:ToObjectSpace(item.CFrame + Vector3.yAxis * lift), size = item.Size }
			)
		elseif item:IsA("PointLight") then
			table.insert(lights, item)
		elseif item:IsA("ParticleEmitter") and item.Enabled then
			item.Enabled = false
			table.insert(emitters, item)
		end
	end
	local root = cage.PrimaryPart
	if root and #lights == 0 then
		local light = Instance.new("PointLight")
		light.Parent = root
		table.insert(lights, light)
	end
	local trail: Trail? = nil
	local sparks: ParticleEmitter? = nil
	if root and not reduced then
		trail, sparks = launchTrail(root, request.gradeColor)
	end
	local runes: { BasePart } = {}
	for i = 1, 24 do
		local rune = inertPart(
			"PadRune",
			Vector3.new(0.56, 0.055, if i % 3 == 0 then 0.32 else 0.09),
			request.gradeColor,
			Enum.Material.Neon
		)
		rune.CFrame = pad * CFrame.Angles(0, i * math.pi / 12, 0) * CFrame.new(0, 0.06, 2.55)
		rune.Parent = host
		table.insert(runes, rune)
	end
	return function(sample: Sample): Vector3
		for _, rune in runes do
			rune.Transparency = 1 - sample.padRingAlpha
		end
		local pos = start:Lerp(pad.Position, sample.flyAlpha)
			+ Vector3.yAxis * (sample.flyArcHeightStuds + sample.cageHopStuds)
		local mid = Vector3.yAxis * (size.Y / 2)
		if not sample.cageVisible then
			return pos + mid
		end
		local spin = math.rad(sample.cageSpinDeg)
		local pivot = CFrame.new(pos + mid)
			* pad.Rotation
			* CFrame.Angles(spin * 0.5, spin, math.rad(sample.cageRollDeg))
			* CFrame.new(-mid)
		local scale = Vector3.new(sample.cageScaleX, sample.cageScaleY, sample.cageScaleX)
		for _, entry in parts do
			if sample.landed then
				entry.part.Size = entry.size * scale
			end
			entry.part.CFrame = pivot * CFrame.new(entry.offset.Position * scale) * entry.offset.Rotation
		end
		for _, light in lights do
			light.Color = request.gradeColor
			light.Brightness = sample.cageGlowAlpha * (if request.gradeId >= 4 then 7.5 else 3.2)
			light.Range = 6 + sample.cageGlowAlpha * 10
		end
		for _, emitter in emitters do
			emitter.Enabled = sample.tamingActive and not reduced
		end
		if sparks then
			sparks.Enabled = not sample.landed
		end
		if trail then
			trail.Enabled = not sample.landed
		end
		if cage.Parent == nil then
			cage.Parent = host
		end
		return pos + mid
	end
end

local function land(shot: Shot, now: number)
	local padPos = shot.request.padCFrame.Position
	local burstPos = padPos + Vector3.yAxis * 1.2
	shot.poof = VfxManager.spawnPoofCloud(burstPos, 4.2, shot.gradeColor:Lerp(Color3.fromRGB(255, 244, 220), 0.45))
	shot.shockwave = spawnShockwave(shot.host, padPos + Vector3.yAxis * 0.12, shot.gradeColor)
	shot.shockBorn = now
	if not shot.reducedVfx then
		shot.sparks = spawnSparks(shot.host, burstPos, shot.gradeColor)
	end
	SoundManager.playCue("CageOpen", { position = padPos })
	if shot.gradeId >= 4 then
		SoundManager.playCue("CageRevealHigh", { position = padPos })
		local pillar = inertPart("GradeLightPillar", Vector3.one, shot.gradeColor, Enum.Material.Neon)
		pillar.Parent = shot.host
		shot.pillar = pillar
	end
	if shot.cameraShake and not shot.reducedVfx then
		shot.jitterUntil = now + 0.2
		CameraShakeDriver.triggerPreset("Light")
	end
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

	if shot.watchdog then
		task.cancel(shot.watchdog)
		shot.watchdog = nil
	end
	ContextActionService:UnbindAction(SINK_ACTION)
	setControlsEnabled(shot.controls, true)
	ProximityPromptService.Enabled = shot.savedPrompts
	restoreBillboards(shot)
	local camera = Workspace.CurrentCamera
	if camera then
		camera.FieldOfView = shot.savedFov
		camera.CFrame = followCFrame(shot)
		camera.CameraType = shot.savedCameraType
	end
	if shot.canvas then
		shot.canvas.destroy()
	end
	shot.cage:Destroy()
	if shot.poof then
		shot.poof.fadeOut(0.2)
	end
	shot.host:Destroy()
	player:SetAttribute("InputLockedByCutscene", false)
	if player:GetAttribute("FullSafeModalOwner") == "Cutscene" then
		player:SetAttribute("FullSafeModalOwner", nil)
		player:SetAttribute("FullSafeModalOpen", false)
	end
	local callback = shot.request.onFinish
	if callback ~= nil then
		callback()
	end
end

local function stepShot(shot: Shot)
	local now = os.clock()
	local sample = CagePlaceCutsceneRules.evaluate(now - shot.startedAt, shot.config, shot.gradeId)
	local camera = Workspace.CurrentCamera
	if sample.done or camera == nil or floorActive() then
		finishShot(shot)
		return
	end
	local pad = shot.request.padCFrame
	local target = shot.pose(sample)
	if sample.cageVisible and not shot.launched then
		shot.launched = true
		SoundManager.playCue("SwingHeavy", { position = pad.Position })
	end
	if sample.landed and not shot.landed then
		shot.landed = true
		land(shot, now)
	end
	if sample.tamingActive and not shot.ignited then
		shot.ignited = true
		VfxManager.playAt(
			VfxContractRules.resolveCageAuraVfx(shot.gradeId),
			CFrame.new(pad.Position + Vector3.yAxis * 1.5),
			{ color = shot.gradeColor }
		)
	end
	local age = now - shot.shockBorn
	if shot.poof and age > 0.28 then
		shot.poof.fadeOut(0.38)
		shot.poof = nil
	end
	if shot.pillar then
		local t = math.min(1, age / 0.55)
		local height = 2 + 18 * (1 - (1 - t) ^ 3)
		shot.pillar.Size = Vector3.new(1.4, height, 1.4)
		shot.pillar.CFrame = CFrame.new(pad.Position + Vector3.yAxis * height / 2)
		shot.pillar.Transparency = 0.34 + 0.66 * t
	end
	updateShockwave(shot, now)
	updateSparks(shot, now)
	updateLetterbox(shot, sample)
	local forward = flatUnit(shot.request.cameraForward or pad.LookVector, pad.LookVector)
	local distance = 11 + (1 - sample.flyAlpha) * 6
	local eye = target + forward * distance + Vector3.yAxis * 4
	local jitter = math.max(0, shot.jitterUntil - now)
	local hero = CFrame.lookAt(eye, target) * CFrame.new(jitter * math.sin(age * 111), jitter * math.cos(age * 87), 0)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = followCFrame(shot):Lerp(hero, sample.cameraBlendIn)
	camera.FieldOfView = sample.cameraFov + (shot.savedFov - 70) * (1 - sample.cameraBlendIn)
end

local function bindShot(shot: Shot)
	ContextActionService:BindActionAtPriority(SINK_ACTION, function()
		return sinkInput()
	end, false, Enum.ContextActionPriority.High.Value + 50, table.unpack(SINK_INPUTS))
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

	RunService:BindToRenderStep(RENDER_NAME, RENDER_PRIORITY, function()
		if activeShot == shot then
			local ok, err = pcall(stepShot, shot)
			if not ok then
				finishShot(shot)
				warn(err)
			end
		end
	end)
	shot.watchdog = task.delay(CagePlaceCutsceneRules.computeWatchdogSeconds(shot.config), function()
		shot.watchdog = nil
		if activeShot == shot then
			finishShot(shot)
		end
	end)
end
function CagePlaceCutsceneDriver.isPlaying(): boolean
	return activeShot ~= nil
end

function CagePlaceCutsceneDriver.finish()
	local shot = activeShot
	if shot ~= nil then
		finishShot(shot)
	end
end

function CagePlaceCutsceneDriver.play(request: PlaceCutsceneRequest)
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

	local host = Instance.new("Folder")
	host.Name = "CagePlaceCutscene"

	local grade = math.clamp(math.floor(if finiteNumber(request.gradeId) then request.gradeId else 1), 1, 5)
	local cage = cloneCage(grade)
	local gem = cage:FindFirstChild("RuneCore", true)
	if gem ~= nil and gem:IsA("BasePart") then
		gem.Color = request.gradeColor
	end

	local prepared, pose = pcall(buildPose, cage, host, request, settings.reducedVfx == true)
	if not prepared then
		host:Destroy()
		cage:Destroy()
		if request.onFinish then
			request.onFinish()
		end
		warn(pose)
		return
	end
	host.Parent = Workspace
	local shot: Shot = {
		request = request,
		config = CagePlaceCutsceneRules.defaultConfig(request.durationSec),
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

		pose = pose,
		launched = false,
		landed = false,
		ignited = false,
		poof = nil,
		shockwave = nil,
		shockBorn = 0,
		pillar = nil,
		sparks = {},
		jitterUntil = 0,
	}
	activeShot = shot

	local ok, err = pcall(function()
		bindShot(shot)
		player:SetAttribute("FullSafeModalOwner", "Cutscene")
		player:SetAttribute("FullSafeModalOpen", true)
		player:SetAttribute("InputLockedByCutscene", true)
		ProximityPromptService.Enabled = false
		setControlsEnabled(shot.controls, false)
		local character = player.Character
		local hrp = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if hrp ~= nil and hrp:IsA("BasePart") then
			hrp.AssemblyLinearVelocity = Vector3.new(0, hrp.AssemblyLinearVelocity.Y, 0)
		end

		local root = request.billboardRoot
		if root then
			table.insert(
				shot.connections,
				root.DescendantAdded:Connect(function(child)
					if child:IsA("BillboardGui") then
						hideFreshBillboards(shot)
					end
				end)
			)
		end
		hideFreshBillboards(shot)
		buildLetterbox(shot, request.captionTitle, request.captionCage, request.captionDuration, request.gradeColor)
		stepShot(shot)
	end)
	if not ok then
		finishShot(shot)
		warn(err)
	end
end

script.Destroying:Connect(function()
	CagePlaceCutsceneDriver.finish()
end)

return CagePlaceCutsceneDriver
