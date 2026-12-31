--!strict
-- Gymnimals boss intro (3.20s face close-up) and KO fall-back (2.2s) cutscenes.
-- Locks input and HUD, then restores every lock even if the boss or character disappears.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local BossCutsceneRules = require(ReplicatedStorage.Shared.Rules.BossCutsceneRules)
local CameraShakeDriver = require(script.Parent.CameraShakeDriver)
local ClientSettingsStore = require(script.Parent.ClientSettingsStore)
local SoundManager = require(script.Parent.SoundManager)
local UITheme = require(script.Parent.Parent.UI.UITheme)

local BossCutsceneDriver = {}

export type IntroRequest = {
	elapsedSec: number?,
	bossModel: Model,
	bossName: string,
	durationSec: number?,
	onFinish: (() -> ())?,
}

export type DefeatRequest = {
	bossModel: Model,
	bossName: string,
	durationSec: number?,
	onFinish: (() -> ())?,
}

type ShotKind = "Intro" | "Defeat"

type BillboardState = {
	gui: BillboardGui,
	enabled: boolean,
}

type Shot = {
	kind: ShotKind,
	token: number,
	bossModel: Model,
	bossName: string,
	durationSec: number,
	onFinish: (() -> ())?,
	startedAt: number,
	finished: boolean,
	reducedVfx: boolean,
	cameraShake: boolean,
	savedCameraType: Enum.CameraType,
	savedFov: number,
	savedCFrame: CFrame,
	savedPrompts: boolean,
	savedWalkSpeed: number?,
	controls: any,
	connections: { RBXScriptConnection },
	billboards: { BillboardState },
	host: Folder,
	canvas: ResponsiveCanvas.CanvasHandle?,
	topBar: Frame?,
	bottomBar: Frame?,
	banner: CanvasGroup?,
	forward: Vector3,
	fallForward: Vector3?,
	roared: boolean,
	shaken: boolean,
	crashed: boolean,
	dizzySfx: boolean,
	dust: BasePart?,
	dustBorn: number?,
	dizzyFolder: Folder?,
	dizzyStartedAt: number?,
	procedural: boolean,
	shakeAmp: number,
	shakeDuration: number,
	shakeUntil: number,
}

type LingerVfx = {
	folder: Folder,
	boss: Model,
	startedAt: number,
}

local K = {
	SINK_ACTION = "WildHunterBossCutsceneSink",
	RENDER_NAME = "WildHunterBossCutscene",
	RENDER_PRIORITY = Enum.RenderPriority.Camera.Value + 50,
	LETTERBOX = 0.1,
	STAR_COLOR = Color3.fromRGB(253, 224, 71),
	HALO_COLOR = Color3.fromRGB(186, 230, 253),
	INTRO_SHAKE_AMP = 0.35,
	INTRO_SHAKE_SEC = 0.25,
	CRASH_SHAKE_AMP = 0.65,
	CRASH_SHAKE_SEC = 0.30,
	WATCHDOG_PAD = 1.25,
}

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

local player = Players.LocalPlayer
local activeShot: Shot? = nil
local lingerVfx: LingerVfx? = nil
local nextToken = 0
local renderBound = false

local function finiteNumber(value: number?): boolean
	return type(value) == "number" and value == value and value < math.huge and value > -math.huge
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

local function freezeBody(shot: Shot)
	local character = player.Character
	if character == nil then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid ~= nil then
		if shot.savedWalkSpeed == nil then
			shot.savedWalkSpeed = humanoid.WalkSpeed
		end
		humanoid.WalkSpeed = 0
		humanoid.Jump = false
	end
	if root ~= nil and root:IsA("BasePart") then
		local velocity = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(0, velocity.Y, 0)
	end
end

local function restoreBody(shot: Shot)
	local character = player.Character
	if character == nil then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil and shot.savedWalkSpeed ~= nil then
		humanoid.WalkSpeed = shot.savedWalkSpeed
	end
end

local function disconnectAll(list: { RBXScriptConnection })
	for _, connection in list do
		connection:Disconnect()
	end
	table.clear(list)
end

local function resolvedDuration(kind: ShotKind, requested: number?): number
	local fallback = if kind == "Intro"
		then BossCutsceneRules.INTRO_DURATION_SEC
		else BossCutsceneRules.DEFEAT_DURATION_SEC
	if finiteNumber(requested) and (requested :: number) > 0 then
		return requested :: number
	end
	return fallback
end

local function flatForward(root: BasePart): Vector3
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 0.05 then
		return flat.Unit
	end
	return Vector3.new(0, 0, -1)
end

local function bossRoot(model: Model): BasePart?
	local primary = model.PrimaryPart
	if primary ~= nil then
		return primary
	end
	local found = model:FindFirstChild("HumanoidRootPart", true)
	if found ~= nil and found:IsA("BasePart") then
		return found
	end
	return nil
end

local function bossForward(model: Model): Vector3
	local root = bossRoot(model)
	if root ~= nil then
		return flatForward(root)
	end
	local look = model:GetPivot().LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 0.05 then
		return flat.Unit
	end
	return Vector3.new(0, 0, -1)
end

local function rotateY(forward: Vector3, radians: number): Vector3
	local cosine = math.cos(radians)
	local sine = math.sin(radians)
	return Vector3.new(forward.X * cosine - forward.Z * sine, 0, forward.X * sine + forward.Z * cosine)
end

local function chestPosition(model: Model): Vector3
	local upper = model:FindFirstChild("UpperTorso", true)
	if upper ~= nil and upper:IsA("BasePart") then
		return upper.Position
	end
	local torso = model:FindFirstChild("Torso", true)
	if torso ~= nil and torso:IsA("BasePart") then
		return torso.Position
	end
	local root = bossRoot(model)
	if root ~= nil then
		return root.Position + Vector3.new(0, 1.4, 0)
	end
	return model:GetPivot().Position + Vector3.new(0, 2, 0)
end

local function readRigBone(rigDesc: Instance, propName: string): Bone?
	local ok, value = pcall(function()
		return (rigDesc :: any)[propName]
	end)
	if ok and typeof(value) == "Instance" and value:IsA("Bone") then
		return value :: Bone
	end
	return nil
end

local function measureBossBox(model: Model): (CFrame, Vector3)
	local ok, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if ok and typeof(cf) == "CFrame" and typeof(size) == "Vector3" then
		return cf :: CFrame, size :: Vector3
	end
	return model:GetPivot(), Vector3.new(4, 10, 4)
end

local function findHeadPartOrBone(model: Model): Vector3?
	local headPart: BasePart? = nil
	local primaryBone: Bone? = nil
	local tipBone: Bone? = nil
	for _, descendant in model:GetDescendants() do
		if headPart == nil and descendant:IsA("BasePart") and descendant.Name == "Head" then
			headPart = descendant
		elseif descendant:IsA("Bone") then
			local lower = string.lower(descendant.Name)
			if string.find(lower, "head", 1, true) ~= nil then
				local isTip = string.find(lower, "top", 1, true) ~= nil or string.find(lower, "end", 1, true) ~= nil
				if not isTip and primaryBone == nil then
					primaryBone = descendant
				elseif tipBone == nil then
					tipBone = descendant
				end
			end
		end
	end
	if headPart ~= nil then
		return headPart.Position
	end
	local bone = primaryBone or tipBone
	if bone ~= nil then
		return bone.TransformedWorldCFrame.Position
	end
	return nil
end

local function resolveBossHeadAndHeight(model: Model): (Vector3, number)
	local boxCf, boxSize = measureBossBox(model)
	local bossHeight = math.clamp(model:GetAttribute("GymBodyHeight") or boxSize.Y, 4.0, 36.0)
	local rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")
	if rigDesc ~= nil then
		local bone = readRigBone(rigDesc, "HeadBase") or readRigBone(rigDesc, "Head")
		if bone ~= nil then
			return bone.TransformedWorldCFrame.Position + Vector3.new(0, bossHeight * 0.06, 0), bossHeight
		end
	end
	local scanned = findHeadPartOrBone(model)
	if scanned ~= nil then
		return scanned, bossHeight
	end
	return Vector3.new(boxCf.Position.X, boxCf.Position.Y + boxSize.Y * 0.34, boxCf.Position.Z), bossHeight
end

local function headPosition(model: Model): Vector3
	local headPos, bossHeight = resolveBossHeadAndHeight(model)
	return headPos + Vector3.new(0, math.clamp(bossHeight * 0.2, 1.8, 2.8), 0)
end

local function defeatFocusPosition(model: Model): (Vector3, number)
	local headPos, bossHeight = resolveBossHeadAndHeight(model)
	local rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")
	if rigDesc ~= nil then
		local chestBone = readRigBone(rigDesc, "Chest") or readRigBone(rigDesc, "Root")
		if chestBone ~= nil then
			return chestBone.TransformedWorldCFrame.Position:Lerp(headPos, 0.45), bossHeight
		end
	end
	return chestPosition(model):Lerp(headPos, 0.35), bossHeight
end

local function cameraShot(chest: Vector3, forward: Vector3, distance: number, height: number, angleDeg: number): CFrame
	local dir = rotateY(forward, math.rad(angleDeg))
	if dir.Magnitude < 0.05 then
		dir = Vector3.new(0, 0, -1)
	else
		dir = dir.Unit
	end
	local eye = chest + dir * distance + Vector3.new(0, height, 0)
	return CFrame.lookAt(eye, chest)
end

local function defeatClipPlaying(model: Model): boolean
	if model:GetAttribute("BossAnimClip") ~= "Boss_Gym_Defeat_FallBack" then
		return false
	end
	local animator = model:FindFirstChildWhichIsA("Animator", true)
	if animator == nil or not animator:IsA("Animator") then
		return false
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		local animation = track.Animation
		if track.IsPlaying and animation ~= nil and animation.Name == "Boss_Gym_Defeat_FallBack" then
			return true
		end
	end
	return false
end

local function hideBossBillboards(shot: Shot)
	local seen: { [BillboardGui]: boolean } = {}
	local function remember(gui: BillboardGui)
		if seen[gui] then
			return
		end
		seen[gui] = true
		table.insert(shot.billboards, { gui = gui, enabled = gui.Enabled })
		gui.Enabled = false
	end
	local function hideIn(root: Instance)
		if root:IsA("BillboardGui") then
			remember(root)
		end
		for _, descendant in root:GetDescendants() do
			if descendant:IsA("BillboardGui") then
				remember(descendant)
			end
		end
	end
	local function isLootPopupName(name: string): boolean
		local lower = string.lower(name)
		return string.find(lower, "loot", 1, true) ~= nil or string.find(lower, "popup", 1, true) ~= nil
	end

	hideIn(shot.bossModel.Parent or shot.bossModel)
	if shot.kind ~= "Defeat" then
		return
	end
	for _, child in Workspace:GetChildren() do
		if isLootPopupName(child.Name) then
			hideIn(child)
		end
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui ~= nil then
		for _, child in playerGui:GetChildren() do
			if isLootPopupName(child.Name) then
				hideIn(child)
			end
		end
	end
end

local function restoreBossBillboards(shot: Shot)
	for _, state in shot.billboards do
		if state.gui.Parent ~= nil then
			state.gui.Enabled = state.enabled
		end
	end
	table.clear(shot.billboards)
end

local function makePart(name: string, parent: Instance, color: Color3, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function spawnDizzyFolder(): Folder
	local folder = Instance.new("Folder")
	folder.Name = "VFX_Boss_DizzyStars"
	for index = 1, 5 do
		local bar = makePart("Star" .. tostring(index) .. "A", folder, K.STAR_COLOR, Vector3.new(1.15, 0.14, 0.14))
		bar.Name = "Star" .. tostring(index) .. "A"
		local cross = makePart("Star" .. tostring(index) .. "B", folder, K.STAR_COLOR, Vector3.new(1.15, 0.14, 0.14))
		cross.Name = "Star" .. tostring(index) .. "B"
	end
	local halo = makePart("Halo", folder, K.HALO_COLOR, Vector3.new(0.12, 4.8, 4.8))
	halo.Shape = Enum.PartType.Cylinder
	halo.Transparency = 0.28
	folder.Parent = Workspace
	return folder
end

local function layoutDizzy(folder: Folder, boss: Model, startedAt: number, now: number): boolean
	if folder.Parent == nil or boss.Parent == nil then
		return false
	end
	local elapsed = math.max(0, now - startedAt)
	local origin = headPosition(boss)
	for index = 1, 5 do
		local point = BossCutsceneRules.computeDizzyStarOffset(elapsed, index, 5, 2.4)
		local position = origin + Vector3.new(point.x, point.y, point.z)
		local spin = CFrame.Angles(0, math.rad(point.spinDeg), math.rad(45))
		local bar = folder:FindFirstChild("Star" .. tostring(index) .. "A")
		local cross = folder:FindFirstChild("Star" .. tostring(index) .. "B")
		if bar ~= nil and bar:IsA("BasePart") then
			bar.CFrame = CFrame.new(position) * spin
		end
		if cross ~= nil and cross:IsA("BasePart") then
			cross.CFrame = CFrame.new(position) * spin * CFrame.Angles(0, 0, math.rad(90))
		end
	end
	local halo = folder:FindFirstChild("Halo")
	if halo ~= nil and halo:IsA("BasePart") then
		halo.CFrame = CFrame.new(origin + Vector3.new(0, 0.2, 0))
			* CFrame.Angles(math.rad(68), math.rad(elapsed * 80), math.rad(16))
	end
	return true
end

local function destroyFolder(folder: Folder?)
	if folder ~= nil and folder.Parent ~= nil then
		folder:Destroy()
	end
end

local function clearLinger()
	local linger = lingerVfx
	lingerVfx = nil
	if linger ~= nil then
		destroyFolder(linger.folder)
	end
end

local function addText(
	parent: Instance,
	name: string,
	text: string,
	color: Color3,
	order: number,
	height: number,
	maxSize: number
)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.LayoutOrder = order
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, height)
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.AutoLocalize = false
	label.ZIndex = 6
	ResponsiveCanvas.fitText(label, maxSize, 20)
	label.Parent = parent
	return label
end

local function buildOverlay(shot: Shot)
	local playerGui = player:FindFirstChild("PlayerGui")
	if playerGui == nil then
		playerGui = player:WaitForChild("PlayerGui")
	end
	local canvas = ResponsiveCanvas.create(playerGui, "WildHunterBossCutscene", {
		displayOrder = 80,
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
	top.Size = UDim2.fromScale(1, K.LETTERBOX)
	shot.topBar = top
	local bottom = bar("LetterboxBottom")
	bottom.AnchorPoint = Vector2.new(0, 1)
	bottom.Size = UDim2.fromScale(1, K.LETTERBOX)
	shot.bottomBar = bottom

	local banner = Instance.new("CanvasGroup")
	banner.Name = if shot.kind == "Intro" then "IntroBanner" else "DefeatBanner"
	banner.AnchorPoint = Vector2.new(0.5, 1)
	banner.Position = UDim2.new(0.5, 0, 0.88, 0)
	banner.Size = UDim2.fromOffset(860, 176)
	banner.BackgroundTransparency = 1
	banner.GroupTransparency = 1
	banner.ZIndex = 5
	banner.Parent = root
	shot.banner = banner

	local panel = UITheme.createPanel("Modal", "BannerPanel", banner)
	panel.Size = UDim2.fromScale(1, 1)
	panel.ZIndex = 5
	local gold = UITheme.color(UIThemeTokens.COLORS.AccentGold)
	local stroke = panel:FindFirstChildOfClass("UIStroke") or UITheme.applyStroke(panel, gold, 3, 0)
	stroke.Color = gold
	stroke.Thickness = 3
	stroke.Transparency = 0

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 16)
	padding.PaddingBottom = UDim.new(0, 16)
	padding.PaddingLeft = UDim.new(0, 28)
	padding.PaddingRight = UDim.new(0, 28)
	padding.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel

	local muted = UITheme.color(UIThemeTokens.COLORS.TextMuted)
	local primary = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
	local crimson = UITheme.color(UIThemeTokens.COLORS.AccentCrimson)
	if shot.kind == "Intro" then
		local pill = Instance.new("Frame")
		pill.Name = "IntroTag"
		pill.LayoutOrder = 1
		pill.BackgroundColor3 = gold
		pill.Size = UDim2.fromOffset(420, 36)
		pill.ZIndex = 6
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = pill
		pill.Parent = panel
		local tag = addText(
			pill,
			"Tag",
			Localization.getText(LocalizationKeys.Cutscene_Boss_IntroTag, player),
			Color3.fromRGB(28, 20, 6),
			1,
			36,
			22
		)
		tag.Size = UDim2.fromScale(1, 1)
		addText(panel, "BossName", shot.bossName, primary, 2, 52, 40)
		addText(
			panel,
			"Subtitle",
			Localization.getText(LocalizationKeys.Cutscene_Boss_IntroSub, player),
			muted,
			3,
			36,
			22
		)
	else
		addText(
			panel,
			"Title",
			Localization.getText(LocalizationKeys.Cutscene_Boss_DefeatTitle, player),
			crimson,
			1,
			56,
			42
		)
		addText(
			panel,
			"Subtitle",
			Localization.getText(LocalizationKeys.Cutscene_Boss_DefeatSub, player),
			gold,
			2,
			36,
			22
		)
	end
end

local function updateLetterbox(shot: Shot, letterboxAlpha: number, bannerAlpha: number)
	local alpha = math.clamp(letterboxAlpha, 0, 1)
	local top = shot.topBar
	local bottom = shot.bottomBar
	if top ~= nil then
		top.Position = UDim2.fromScale(0, -K.LETTERBOX * (1 - alpha))
		top.BackgroundTransparency = 1 - alpha
	end
	if bottom ~= nil then
		bottom.Position = UDim2.fromScale(0, 1 + K.LETTERBOX * (1 - alpha))
		bottom.BackgroundTransparency = 1 - alpha
	end
	local banner = shot.banner
	if banner ~= nil then
		banner.GroupTransparency = 1 - math.clamp(bannerAlpha, 0, 1)
	end
end

local function shakeOffset(shot: Shot, now: number): Vector3
	if shot.cameraShake ~= true or now >= shot.shakeUntil or shot.shakeDuration <= 0 then
		return Vector3.zero
	end
	local remain = (shot.shakeUntil - now) / shot.shakeDuration
	local wave = math.sin(now * 46)
	return Vector3.new(wave * shot.shakeAmp * remain, math.cos(now * 33) * shot.shakeAmp * 0.4 * remain, 0)
end

local function applyCamera(shot: Shot, bossCf: CFrame, fov: number, blend: number, now: number)
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local blended = bossCf:Lerp(shot.savedCFrame, math.clamp(blend, 0, 1))
	local blendedFov = fov + (shot.savedFov - fov) * math.clamp(blend, 0, 1)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.new(shakeOffset(shot, now)) * blended
	camera.FieldOfView = blendedFov
end

local function triggerShake(
	shot: Shot,
	now: number,
	amplitude: number,
	duration: number,
	event: "BossStun" | "BossKnockdown"
)
	if shot.cameraShake ~= true then
		CameraShakeDriver.trigger(event)
		return
	end
	local amp = if shot.reducedVfx then amplitude * 0.45 else amplitude
	shot.shakeAmp = amp
	shot.shakeDuration = duration
	shot.shakeUntil = now + duration
	CameraShakeDriver.trigger(event)
end

local function impactPoint(model: Model): Vector3
	local origin = chestPosition(model)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	local hit = Workspace:Raycast(origin, Vector3.new(0, -40, 0), params)
	if hit ~= nil then
		return hit.Position
	end
	local root = bossRoot(model)
	if root ~= nil then
		return Vector3.new(root.Position.X, root.Position.Y - 3, root.Position.Z)
	end
	return origin
end

local function spawnDust(shot: Shot, now: number)
	if shot.reducedVfx or shot.dust ~= nil then
		return
	end
	local dust = makePart("VFX_Boss_DefeatDust", shot.host, Color3.new(1, 1, 1), Vector3.new(0.12, 2, 2))
	dust.Shape = Enum.PartType.Cylinder
	dust.Transparency = 0.15
	dust.CFrame = CFrame.new(impactPoint(shot.bossModel)) * CFrame.Angles(0, 0, math.rad(90))
	shot.dust = dust
	shot.dustBorn = now
end

local function stepDust(shot: Shot, now: number)
	local dust = shot.dust
	local born = shot.dustBorn
	if dust == nil or born == nil then
		return
	end
	local alpha = math.clamp((now - born) / 0.35, 0, 1)
	local diameter = 2 + alpha * 18
	dust.Size = Vector3.new(0.12, diameter, diameter)
	dust.Transparency = 0.15 + alpha * 0.85
	if alpha >= 1 and dust.Parent ~= nil then
		dust:Destroy()
		shot.dust = nil
	end
end

local function restoreProceduralFall(shot: Shot)
	if not shot.procedural or shot.fallForward == nil then
		return
	end
	local root = bossRoot(shot.bossModel)
	if root == nil or shot.bossModel.Parent == nil then
		return
	end
	local position = root.Position
	local forward = shot.fallForward :: Vector3
	root.CFrame = CFrame.lookAt(position, position + forward)
end

local function applyProceduralFall(shot: Shot, pitchDeg: number, bounceY: number)
	if defeatClipPlaying(shot.bossModel) then
		if shot.procedural then
			restoreProceduralFall(shot)
			shot.procedural = false
		end
		return
	end
	local root = bossRoot(shot.bossModel)
	if root == nil then
		return
	end
	if shot.fallForward == nil then
		shot.fallForward = flatForward(root)
	end
	local forward = shot.fallForward :: Vector3
	local position = root.Position + Vector3.new(0, bounceY, 0)
	root.CFrame = CFrame.lookAt(position, position + forward) * CFrame.Angles(math.rad(pitchDeg), 0, 0)
	shot.procedural = true
end

local function releaseLocks(shot: Shot)
	disconnectAll(shot.connections)
	pcall(function()
		ContextActionService:UnbindAction(K.SINK_ACTION)
	end)
	setControlsEnabled(shot.controls, true)
	ProximityPromptService.Enabled = shot.savedPrompts
	restoreBody(shot)
	restoreBossBillboards(shot)
	restoreProceduralFall(shot)
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		camera.FieldOfView = shot.savedFov
		camera.CFrame = shot.savedCFrame
		camera.CameraType = shot.savedCameraType
	end
	if shot.canvas ~= nil then
		shot.canvas.destroy()
		shot.canvas = nil
	end
	if shot.host.Parent ~= nil then
		shot.host:Destroy()
	end
	player:SetAttribute("BossCutsceneActive", false)
	player:SetAttribute("InputLockedByCutscene", false)
	if player:GetAttribute("FullSafeModalOwner") == "Cutscene" then
		player:SetAttribute("FullSafeModalOwner", nil)
		player:SetAttribute("FullSafeModalOpen", false)
	end
end

local function finishShot(shot: Shot, keepDizzy: boolean)
	if shot.finished then
		return
	end
	shot.finished = true
	if activeShot == shot then
		activeShot = nil
	end
	if keepDizzy and shot.dizzyFolder ~= nil and shot.dizzyStartedAt ~= nil and shot.bossModel.Parent ~= nil then
		lingerVfx = {
			folder = shot.dizzyFolder,
			boss = shot.bossModel,
			startedAt = shot.dizzyStartedAt,
		}
		shot.dizzyFolder = nil
	else
		destroyFolder(shot.dizzyFolder)
		shot.dizzyFolder = nil
	end
	releaseLocks(shot)
	local callback = shot.onFinish
	if callback ~= nil then
		callback()
	end
end

local function stepLinger(now: number)
	local linger = lingerVfx
	if linger == nil then
		return
	end
	local alive = layoutDizzy(linger.folder, linger.boss, linger.startedAt, now)
	local expired = now - linger.startedAt >= BossCutsceneRules.DIZZY_VFX_LIFETIME_SEC
	if not alive or expired then
		clearLinger()
	end
end

local function ensureDizzy(shot: Shot, now: number)
	if shot.dizzyFolder == nil then
		shot.dizzyFolder = spawnDizzyFolder()
		shot.dizzyStartedAt = now
	end
	local folder = shot.dizzyFolder
	local started = shot.dizzyStartedAt
	if folder ~= nil and started ~= nil then
		layoutDizzy(folder, shot.bossModel, started, now)
	end
end

local function returnGameplayCFrame(model: Model, lookTarget: Vector3): CFrame?
	local character = player.Character
	if character == nil then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return nil
	end
	local rootPos = root.Position
	local away = Vector3.new(rootPos.X - lookTarget.X, 0, rootPos.Z - lookTarget.Z)
	if away.Magnitude < 0.05 then
		local forward = bossForward(model)
		away = Vector3.new(-forward.X, 0, -forward.Z)
	end
	if away.Magnitude < 0.05 then
		away = Vector3.new(0, 0, 1)
	else
		away = away.Unit
	end
	local eye = rootPos + away * 11 + Vector3.new(0, 5.5, 0)
	if (eye - lookTarget).Magnitude < 0.05 then
		return nil
	end
	return CFrame.lookAt(eye, lookTarget)
end

local function stepIntro(shot: Shot, elapsed: number, now: number)
	BossCutsceneDriver.syncBossGymProps(shot.bossModel)
	local sample = BossCutsceneRules.evaluateIntroShot(elapsed, shot.durationSec)
	updateLetterbox(shot, sample.letterboxAlpha, sample.bannerAlpha)
	local facePos, bossHeight = resolveBossHeadAndHeight(shot.bossModel)
	local framingModeAttr = shot.bossModel:GetAttribute("BossIntroFraming")
	local framingMode: BossCutsceneRules.CameraFramingMode = if framingModeAttr == "FullBody"
		then "FullBody"
		else "UpperBody"
	local framing = BossCutsceneRules.computeFraming(bossHeight, framingMode)
	local lookTarget = if framingMode == "FullBody"
		then chestPosition(shot.bossModel)
		else (facePos + Vector3.new(0, framing.lookOffsetY, 0))
	local scale = sample.cameraDistance / 11.5
	local minDist = if framingMode == "FullBody" then bossHeight * 1.55 else bossHeight * 0.83
	local dist = math.max(framing.baseDistance, minDist) * scale
	local eyeOffsetY = framing.eyeHeightOffset + (sample.cameraHeightOffset + 0.25)
	local bossCf = cameraShot(lookTarget, shot.forward, dist, eyeOffsetY, sample.arcAngleDeg)
	if sample.returnBlend > 0 then
		local returnCf = returnGameplayCFrame(shot.bossModel, lookTarget)
		if returnCf ~= nil then
			shot.savedCFrame = returnCf
		end
	end
	local shotFov = if framingMode == "FullBody" then math.max(sample.fov, 52) else sample.fov
	applyCamera(shot, bossCf, shotFov, sample.returnBlend, now)
	if sample.shouldTriggerRoar and not shot.roared then
		shot.roared = true
		SoundManager.playCue(
			shot.bossModel:GetAttribute("BossEnterSfx") or "BossRoar",
			{ position = shot.bossModel:GetPivot().Position }
		)
	end
	if sample.shouldTriggerShake and not shot.shaken then
		shot.shaken = true
		triggerShake(shot, now, K.INTRO_SHAKE_AMP, K.INTRO_SHAKE_SEC, "BossStun")
	end
	if sample.finished or elapsed >= shot.durationSec then
		finishShot(shot, false)
	end
end

local function stepShot(shot: Shot, now: number)
	if shot.finished then
		return
	end
	if shot.bossModel.Parent == nil then
		finishShot(shot, false)
		return
	end
	freezeBody(shot)
	local elapsed = now - shot.startedAt
	if shot.kind == "Intro" then
		stepIntro(shot, elapsed, now)
		return
	end
	local focusPos, bossHeight = defeatFocusPosition(shot.bossModel)
	local sample = BossCutsceneRules.evaluateDefeatShot(elapsed, shot.durationSec)
	updateLetterbox(shot, sample.letterboxAlpha, sample.bannerAlpha)
	local distScale = math.clamp(bossHeight / 11.0, 0.7, 2.5)
	local dist = sample.cameraDistance * distScale
	local eyeHeight = sample.cameraHeightOffset * math.clamp(bossHeight / 10.5, 0.85, 1.4)
	local bossCf = cameraShot(focusPos, shot.forward, dist, eyeHeight, -sample.orbitAngleDeg)
	applyCamera(shot, bossCf, sample.fov, sample.returnBlend, now)
	-- Server drives skinned/animated bosses backward to -88 deg via BossPoseRules.resolveSkinnedDeadFallBackPose.
	-- Only run local procedural tilt as a fallback for unrigged whitebox bosses.
	if shot.bossModel:FindFirstChildOfClass("HumanoidRigDescription") == nil then
		applyProceduralFall(shot, sample.fallPitchDeg, sample.bounceOffsetY)
	end
	if sample.shouldTriggerCrash and not shot.crashed then
		shot.crashed = true
		SoundManager.playCue(shot.bossModel:GetAttribute("BossDefeatSfx") or "BossDefeatCrash")
		triggerShake(shot, now, K.CRASH_SHAKE_AMP, K.CRASH_SHAKE_SEC, "BossKnockdown")
		spawnDust(shot, now)
	end
	stepDust(shot, now)
	if sample.dizzyActive then
		ensureDizzy(shot, now)
	end
	if sample.shouldTriggerDizzySfx and not shot.dizzySfx then
		shot.dizzySfx = true
		SoundManager.playCue("BossDizzySpin")
	end
	if sample.finished or elapsed >= shot.durationSec then
		finishShot(shot, true)
	end
end

local function releaseRender()
	if activeShot == nil and lingerVfx == nil and renderBound then
		renderBound = false
		pcall(function()
			RunService:UnbindFromRenderStep(K.RENDER_NAME)
		end)
	end
end

local function onRender()
	local now = os.clock()
	local shot = activeShot
	if shot ~= nil then
		stepShot(shot, now)
	end
	stepLinger(now)
	releaseRender()
end

local function ensureRender()
	if renderBound then
		return
	end
	renderBound = true
	RunService:BindToRenderStep(K.RENDER_NAME, K.RENDER_PRIORITY, onRender)
end

local function bindShot(shot: Shot)
	ContextActionService:BindActionAtPriority(K.SINK_ACTION, function()
		return sinkInput()
	end, false, Enum.ContextActionPriority.High.Value + 50, table.unpack(SINK_INPUTS))
	table.insert(
		shot.connections,
		player.CharacterRemoving:Connect(function()
			finishShot(shot, false)
			clearLinger()
		end)
	)
	table.insert(
		shot.connections,
		shot.bossModel.AncestryChanged:Connect(function()
			if shot.bossModel.Parent == nil then
				finishShot(shot, false)
			end
		end)
	)
	ensureRender()
	task.delay(shot.durationSec + K.WATCHDOG_PAD, function()
		if activeShot == shot then
			finishShot(shot, shot.kind == "Defeat")
		end
	end)
end

local function beginShot(
	kind: ShotKind,
	model: Model,
	bossName: string,
	durationSec: number?,
	onFinish: (() -> ())?,
	elapsedSec: number?
): boolean
	if model.Parent == nil then
		return false
	end
	if activeShot ~= nil then
		finishShot(activeShot, false)
	end
	clearLinger()
	local settings = ClientSettingsStore.get()
	local camera = Workspace.CurrentCamera
	local savedType = Enum.CameraType.Custom
	local savedFov = 70
	local savedCFrame = CFrame.new(chestPosition(model) + Vector3.new(0, 6, 18), chestPosition(model))
	if camera ~= nil then
		savedType = camera.CameraType
		savedFov = if finiteNumber(camera.FieldOfView) then camera.FieldOfView else 70
		savedCFrame = camera.CFrame
	end
	nextToken += 1
	local host = Instance.new("Folder")
	host.Name = "BossCutscene"
	host.Parent = Workspace
	local shot: Shot = {
		kind = kind,
		token = nextToken,
		bossModel = model,
		bossName = bossName,
		durationSec = resolvedDuration(kind, durationSec),
		onFinish = onFinish,
		startedAt = os.clock() - (elapsedSec or 0),
		finished = false,
		reducedVfx = settings.reducedVfx == true,
		cameraShake = settings.cameraShake ~= false,
		savedCameraType = savedType,
		savedFov = savedFov,
		savedCFrame = savedCFrame,
		savedPrompts = ProximityPromptService.Enabled,
		savedWalkSpeed = nil,
		controls = playerControls(),
		connections = {},
		billboards = {},
		host = host,
		canvas = nil,
		topBar = nil,
		bottomBar = nil,
		banner = nil,
		forward = bossForward(model),
		fallForward = nil,
		roared = false,
		shaken = false,
		crashed = false,
		dizzySfx = false,
		dust = nil,
		dustBorn = nil,
		dizzyFolder = nil,
		dizzyStartedAt = nil,
		procedural = false,
		shakeAmp = 0,
		shakeDuration = 0,
		shakeUntil = 0,
	}
	activeShot = shot
	player:SetAttribute("FullSafeModalOwner", "Cutscene")
	player:SetAttribute("FullSafeModalOpen", true)
	player:SetAttribute("BossCutsceneActive", true)
	player:SetAttribute("InputLockedByCutscene", true)
	setControlsEnabled(shot.controls, false)
	ProximityPromptService.Enabled = false
	freezeBody(shot)
	hideBossBillboards(shot)
	buildOverlay(shot)
	if kind == "Intro" then
		SoundManager.playCue("BossIntroWhoosh")
	end
	bindShot(shot)
	stepShot(shot, os.clock())
	return true
end

type FingerCurlJointKind = "mcp" | "pip" | "dip" | "thumb1" | "thumb2" | "thumb3"

type FingerCurlEntry = {
	bone: Bone,
	axis: Vector3,
	kind: FingerCurlJointKind,
}

type HandGripRig = {
	side: BossCutsceneRules.HandSide,
	anchor: Instance,
	middle: Bone?,
	middle2: Bone?,
	middle3: Bone?,
	ring: Bone?,
	ring2: Bone?,
	ring3: Bone?,
	index: Bone?,
	index2: Bone?,
	index3: Bone?,
	pinky: Bone?,
	pinky2: Bone?,
	pinky3: Bone?,
	thumb: Bone?,
	thumb1: Bone?,
	thumb2: Bone?,
	thumb3: Bone?,
	gripLocalPos: Vector3?,
	openPalmLocalPos: Vector3?,
	barAxisLocal: Vector3?,
	fingerDirLocal: Vector3?,
	palmInwardLocal: Vector3?,
	wristCurlAxisLocal: Vector3?,
	handLocalBasisInv: CFrame?,
	fingerCurlAxes: { FingerCurlEntry },
	fistApplied: boolean,
	wristApplied: boolean,
	lastWristTransform: CFrame?,
	wristDeltaApplied: CFrame?,
	wristWorldRotOverride: CFrame?,
	barbellProfile: BossCutsceneRules.BarbellGripProfile,
}

local activeHandRigs: { [Model]: { left: HandGripRig?, right: HandGripRig? } } = setmetatable({}, { __mode = "k" }) :: any

type ShoulderRig = {
	model: Model,
	leftShoulder: Instance?,
	rightShoulder: Instance?,
	chest: Instance?,
}

local gymSync: {
	boss: Model?,
	conn: RBXScriptConnection?,
	right: HandGripRig?,
	left: HandGripRig?,
	shoulders: ShoulderRig?,
	handsFor: Model?,
	floorY: number?,
} =
	{
		boss = nil,
		conn = nil,
		right = nil,
		left = nil,
		shoulders = nil,
		handsFor = nil,
		floorY = nil,
	}

local function findFingerBone(hand: Instance, token: string): Bone?
	local first: Bone? = nil
	for _, child in hand:GetChildren() do
		if child:IsA("Bone") then
			local lower = string.lower(child.Name)
			if string.find(lower, token, 1, true) ~= nil then
				return child
			end
			if first == nil and string.find(lower, "thumb", 1, true) == nil then
				first = child
			end
		end
	end
	return if token == "middle" then first else nil
end

local function findFingerChain(hand: Instance, token: string): (Bone?, Bone?, Bone?)
	local b1 = findFingerBone(hand, token)
	if b1 == nil then
		return nil, nil, nil
	end
	local b2 = b1:FindFirstChildWhichIsA("Bone")
	local b3 = if b2 ~= nil then b2:FindFirstChildWhichIsA("Bone") else nil
	return b1, b2, b3
end

local function boneRestPos(bone: Bone?): Vector3?
	if bone ~= nil and bone.Parent ~= nil then
		return bone.WorldPosition
	end
	return nil
end

local function averageRestPos(a: Bone?, b: Bone?): Vector3?
	local posA = boneRestPos(a)
	local posB = boneRestPos(b)
	if posA ~= nil and posB ~= nil then
		return (posA + posB) * 0.5
	end
	return posA or posB
end

local function toRuleVec3(v: Vector3): BossCutsceneRules.Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

local function fromRuleVec3(v: BossCutsceneRules.Vec3): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

local function calibrateHandGripRig(rig: HandGripRig)
	local anchor = rig.anchor
	if not anchor:IsA("Bone") then
		return
	end
	local wristPos = anchor.WorldPosition
	local knucklePos = averageRestPos(rig.middle, rig.ring) or averageRestPos(rig.index, rig.pinky)
	if knucklePos == nil then
		return
	end
	local fingerVec = knucklePos - wristPos
	if fingerVec.Magnitude <= 0.02 then
		return
	end

	local indexRest = boneRestPos(rig.index) or boneRestPos(rig.middle)
	local pinkyRest = boneRestPos(rig.pinky) or boneRestPos(rig.ring)
	local acrossVec = if indexRest ~= nil and pinkyRest ~= nil then indexRest - pinkyRest else Vector3.zero
	if acrossVec.Magnitude <= 0.02 then
		return
	end

	local frame = BossCutsceneRules.computeHandPalmFrame(rig.side, toRuleVec3(fingerVec), toRuleVec3(acrossVec))
	if frame == nil then
		return
	end
	local fingerDirWorld = fromRuleVec3(frame.fingerDir)
	local acrossWorld = fromRuleVec3(frame.acrossDir)
	local palmInwardWorld = fromRuleVec3(frame.palmInward)
	local curlAxisWorld = fromRuleVec3(frame.curlAxis)

	local function addCurlBone(bone: Bone?, worldAxis: Vector3, kind: FingerCurlJointKind)
		if bone == nil or bone.Parent == nil then
			return
		end
		local localAxis = bone.WorldCFrame:VectorToObjectSpace(worldAxis)
		if localAxis.Magnitude > 1e-5 then
			table.insert(rig.fingerCurlAxes, {
				bone = bone,
				axis = localAxis.Unit,
				kind = kind,
			})
		end
	end

	addCurlBone(rig.index, curlAxisWorld, "mcp")
	addCurlBone(rig.index2, curlAxisWorld, "pip")
	addCurlBone(rig.index3, curlAxisWorld, "dip")
	addCurlBone(rig.middle, curlAxisWorld, "mcp")
	addCurlBone(rig.middle2, curlAxisWorld, "pip")
	addCurlBone(rig.middle3, curlAxisWorld, "dip")
	addCurlBone(rig.ring, curlAxisWorld, "mcp")
	addCurlBone(rig.ring2, curlAxisWorld, "pip")
	addCurlBone(rig.ring3, curlAxisWorld, "dip")
	addCurlBone(rig.pinky, curlAxisWorld, "mcp")
	addCurlBone(rig.pinky2, curlAxisWorld, "pip")
	addCurlBone(rig.pinky3, curlAxisWorld, "dip")

	local thumbAxisWorld = curlAxisWorld
	local thumb1Pos = boneRestPos(rig.thumb1)
	local thumbTipPos = boneRestPos(rig.thumb2) or boneRestPos(rig.thumb3)
	if thumb1Pos ~= nil and thumbTipPos ~= nil then
		local thumbDir = thumbTipPos - thumb1Pos
		if thumbDir.Magnitude > 0.02 then
			local thumbTarget = palmInwardWorld * 0.72 - acrossWorld * 0.68
			if thumbTarget.Magnitude > 0.02 then
				local thumbCross = thumbDir.Unit:Cross(thumbTarget.Unit)
				if thumbCross.Magnitude > 0.05 then
					thumbAxisWorld = thumbCross.Unit
				end
			end
		end
	end
	addCurlBone(rig.thumb1, thumbAxisWorld, "thumb1")
	addCurlBone(rig.thumb2, thumbAxisWorld, "thumb2")
	addCurlBone(rig.thumb3, thumbAxisWorld, "thumb3")

	local pipPos = averageRestPos(rig.middle2, rig.ring2) or averageRestPos(rig.index2, rig.pinky2)
	local segLen = if pipPos ~= nil then (pipPos - knucklePos).Magnitude else fingerVec.Magnitude * 0.45
	local gripOffsetWorld =
		BossCutsceneRules.computeFistGripOffset(toRuleVec3(fingerVec), frame.fingerDir, frame.palmInward, segLen)
	local openPalmOffsetWorld =
		BossCutsceneRules.computeOpenPalmBarOffset(toRuleVec3(fingerVec), frame.palmInward, segLen, rig.barbellProfile)
	local restAnchorCf = anchor.WorldCFrame
	rig.gripLocalPos = restAnchorCf:PointToObjectSpace(wristPos + fromRuleVec3(gripOffsetWorld))
	local seatAttachment = anchor:FindFirstChild("BarbellPalmSeat")
	if seatAttachment ~= nil and seatAttachment:IsA("Attachment") then
		rig.openPalmLocalPos = seatAttachment.CFrame.Position
	else
		rig.openPalmLocalPos = restAnchorCf:PointToObjectSpace(wristPos + fromRuleVec3(openPalmOffsetWorld))
	end
	local barLocal = restAnchorCf:VectorToObjectSpace(acrossWorld)
	local fingerLocal = restAnchorCf:VectorToObjectSpace(fingerDirWorld)
	local palmLocal = restAnchorCf:VectorToObjectSpace(palmInwardWorld)
	local wristCurlLocal = restAnchorCf:VectorToObjectSpace(curlAxisWorld)
	if barLocal.Magnitude > 1e-5 then
		rig.barAxisLocal = barLocal.Unit
	end
	if fingerLocal.Magnitude > 1e-5 then
		rig.fingerDirLocal = fingerLocal.Unit
	end
	if palmLocal.Magnitude > 1e-5 then
		rig.palmInwardLocal = palmLocal.Unit
	end
	if wristCurlLocal.Magnitude > 1e-5 then
		rig.wristCurlAxisLocal = wristCurlLocal.Unit
	end
	if rig.fingerDirLocal ~= nil and rig.palmInwardLocal ~= nil and rig.wristCurlAxisLocal ~= nil then
		rig.handLocalBasisInv =
			CFrame.fromMatrix(Vector3.zero, rig.fingerDirLocal, rig.palmInwardLocal, rig.wristCurlAxisLocal):Inverse()
	end
end

local function cframesNearlyEqual(a: CFrame, b: CFrame): boolean
	if (a.Position - b.Position).Magnitude > 1e-4 then
		return false
	end
	return a.RightVector:Dot(b.RightVector) > 0.9999
		and a.UpVector:Dot(b.UpVector) > 0.9999
		and a.LookVector:Dot(b.LookVector) > 0.9999
end

local function applyFistGrip(
	rig: HandGripRig?,
	propType: BossCutsceneRules.BossPropType,
	overheadTargets: BossCutsceneRules.OverheadPalmTargets?
)
	if rig == nil then
		return
	end
	local spec = BossCutsceneRules.computeFistCurlAngles(propType)
	for _, entry in rig.fingerCurlAxes do
		if entry.bone.Parent ~= nil then
			local angle = 0
			if entry.kind == "mcp" then
				angle = spec.mcpRad
			elseif entry.kind == "pip" then
				angle = spec.pipRad
			elseif entry.kind == "dip" then
				angle = spec.dipRad
			elseif entry.kind == "thumb1" then
				angle = spec.thumb1Rad
			elseif entry.kind == "thumb2" then
				angle = spec.thumb2Rad
			elseif entry.kind == "thumb3" then
				angle = spec.thumb3Rad
			end
			entry.bone.Transform = CFrame.fromAxisAngle(entry.axis, angle)
		end
	end
	rig.fistApplied = #rig.fingerCurlAxes > 0

	if propType == "Barbell" and overheadTargets ~= nil and rig.anchor:IsA("Bone") and rig.handLocalBasisInv ~= nil then
		local wristBone = rig.anchor :: Bone
		local targetBasis = CFrame.fromMatrix(
			Vector3.zero,
			fromRuleVec3(overheadTargets.fingerDir),
			fromRuleVec3(overheadTargets.palmInward),
			fromRuleVec3(overheadTargets.curlAxis)
		)
		local targetWorldRot = targetBasis * rig.handLocalBasisInv
		local curTransform = wristBone.Transform
		if rig.lastWristTransform == nil or not cframesNearlyEqual(curTransform, rig.lastWristTransform) then
			local liveRot = wristBone.TransformedWorldCFrame.Rotation
			local deltaLocal = liveRot:Inverse() * targetWorldRot
			local nextTransform = curTransform * deltaLocal
			wristBone.Transform = nextTransform
			rig.lastWristTransform = nextTransform
		end
		rig.wristWorldRotOverride = targetWorldRot
		rig.wristDeltaApplied = nil
		rig.wristApplied = true
	elseif math.abs(spec.wristPitchRad) > 1e-4 and rig.anchor:IsA("Bone") and rig.wristCurlAxisLocal ~= nil then
		local wristBone = rig.anchor :: Bone
		local wristDelta = CFrame.fromAxisAngle(rig.wristCurlAxisLocal, spec.wristPitchRad)
		local curTransform = wristBone.Transform
		if rig.lastWristTransform == nil or not cframesNearlyEqual(curTransform, rig.lastWristTransform) then
			local nextTransform = curTransform * wristDelta
			wristBone.Transform = nextTransform
			rig.lastWristTransform = nextTransform
		end
		rig.wristDeltaApplied = wristDelta
		rig.wristWorldRotOverride = nil
		rig.wristApplied = true
	else
		rig.wristDeltaApplied = nil
		rig.wristWorldRotOverride = nil
		rig.lastWristTransform = nil
	end
end

local function releaseFistGrip(rig: HandGripRig?)
	if rig == nil or (not rig.fistApplied and not rig.wristApplied) then
		return
	end
	for _, entry in rig.fingerCurlAxes do
		if entry.bone.Parent ~= nil then
			entry.bone.Transform = CFrame.identity
		end
	end
	if rig.wristApplied and rig.anchor:IsA("Bone") and rig.anchor.Parent ~= nil then
		(rig.anchor :: Bone).Transform = CFrame.identity
	end
	rig.fistApplied = false
	rig.wristApplied = false
	rig.lastWristTransform = nil
	rig.wristDeltaApplied = nil
	rig.wristWorldRotOverride = nil
end

local function resolveModelBarbellProfile(model: Model): BossCutsceneRules.BarbellGripProfile
	local prefabAttr = model:GetAttribute("PrefabName")
	local rawKey = if type(prefabAttr) == "string" and prefabAttr ~= "" then prefabAttr else model.Name
	local profile = BossCutsceneRules.resolveBarbellGripProfile(rawKey)
	local knuckleAttr = model:GetAttribute("BarbellKnuckleRatio")
	if type(knuckleAttr) == "number" and knuckleAttr == knuckleAttr and math.abs(knuckleAttr) ~= math.huge then
		profile.knuckleRatio = math.clamp(knuckleAttr, 0.1, 1.2)
	end
	local liftAttr = model:GetAttribute("BarbellLiftMult")
	if type(liftAttr) == "number" and liftAttr == liftAttr and math.abs(liftAttr) ~= math.huge then
		profile.liftMult = math.clamp(liftAttr, 0.2, 4.0)
	end
	local tiltAttr = model:GetAttribute("BarbellWristTiltDeg")
	if type(tiltAttr) == "number" and tiltAttr == tiltAttr and math.abs(tiltAttr) ~= math.huge then
		profile.wristTiltDeg = math.clamp(tiltAttr, -25, 45)
	end
	return profile
end

local function resolveGymHand(model: Model, side: BossCutsceneRules.HandSide): HandGripRig?
	local anchor: Instance? = nil
	local rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")
	if rigDesc ~= nil then
		local wristName = if side == "Left" then "LeftWrist" else "RightWrist"
		local ok, wrist = pcall(function()
			return (rigDesc :: any)[wristName]
		end)
		if ok and typeof(wrist) == "Instance" and (wrist:IsA("Bone") or wrist:IsA("BasePart")) then
			anchor = wrist
		end
	end
	if anchor == nil then
		local token = if side == "Left" then "lefthand" else "righthand"
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("Bone") and string.find(string.lower(descendant.Name), token, 1, true) ~= nil then
				anchor = descendant
				break
			end
		end
	end
	if anchor == nil then
		local partName = if side == "Left" then "LeftHand" else "RightHand"
		local part = model:FindFirstChild(partName, true)
		if part ~= nil and part:IsA("BasePart") then
			anchor = part
		end
	end
	if anchor == nil then
		return nil
	end
	local middle, middle2, middle3 = findFingerChain(anchor, "middle")
	local ring, ring2, ring3 = findFingerChain(anchor, "ring")
	local index, index2, index3 = findFingerChain(anchor, "index")
	local pinky, pinky2, pinky3 = findFingerChain(anchor, "pinky")
	local thumb1, thumb2, thumb3 = findFingerChain(anchor, "thumb")
	local rig: HandGripRig = {
		side = side,
		anchor = anchor,
		middle = middle,
		middle2 = middle2,
		middle3 = middle3,
		ring = ring,
		ring2 = ring2,
		ring3 = ring3,
		index = index,
		index2 = index2,
		index3 = index3,
		pinky = pinky,
		pinky2 = pinky2,
		pinky3 = pinky3,
		thumb = thumb3 or thumb2 or thumb1,
		thumb1 = thumb1,
		thumb2 = thumb2,
		thumb3 = thumb3,
		gripLocalPos = nil,
		openPalmLocalPos = nil,
		barAxisLocal = nil,
		fingerDirLocal = nil,
		palmInwardLocal = nil,
		wristCurlAxisLocal = nil,
		handLocalBasisInv = nil,
		fingerCurlAxes = {},
		fistApplied = false,
		wristApplied = false,
		lastWristTransform = nil,
		wristDeltaApplied = nil,
		wristWorldRotOverride = nil,
		barbellProfile = resolveModelBarbellProfile(model),
	}
	calibrateHandGripRig(rig)
	local cached = activeHandRigs[model]
	if cached == nil then
		cached = { left = nil, right = nil }
		activeHandRigs[model] = cached
	end
	if side == "Left" then
		cached.left = rig
	else
		cached.right = rig
	end
	return rig
end

local function boneLivePos(bone: Bone?): Vector3?
	if bone ~= nil and bone.Parent ~= nil then
		return bone.TransformedWorldCFrame.Position
	end
	return nil
end

local function averageLivePos(a: Bone?, b: Bone?): Vector3?
	local posA = boneLivePos(a)
	local posB = boneLivePos(b)
	if posA ~= nil and posB ~= nil then
		return (posA + posB) * 0.5
	end
	return posA or posB
end

local function handWorldCFrame(rig: HandGripRig, useOpenPalm: boolean?): CFrame?
	local anchor = rig.anchor
	if anchor:IsA("Bone") then
		local baseCf = anchor.TransformedWorldCFrame
		-- Only Barbell open-palm support uses the calibrated wrist-override seat;
		-- Dumbbell / Kettlebell keep the original live finger-cradle calculation.
		if useOpenPalm == true and rig.openPalmLocalPos ~= nil then
			local effectiveCf = if rig.wristWorldRotOverride ~= nil
				then CFrame.new(baseCf.Position) * rig.wristWorldRotOverride
				elseif rig.wristDeltaApplied ~= nil then baseCf * rig.wristDeltaApplied
				else baseCf
			local palmCenter = effectiveCf:PointToWorldSpace(rig.openPalmLocalPos)
			if rig.barAxisLocal ~= nil and rig.fingerDirLocal ~= nil then
				local barAxis = effectiveCf:VectorToWorldSpace(rig.barAxisLocal)
				local fwd = effectiveCf:VectorToWorldSpace(rig.fingerDirLocal)
				if barAxis.Magnitude > 1e-5 and fwd.Magnitude > 1e-5 then
					local barUnit = barAxis.Unit
					local fwdUnit = fwd.Unit
					local upRaw = barUnit:Cross(fwdUnit)
					if upRaw.Magnitude > 0.05 then
						local up = upRaw.Unit
						local orthoFwd = up:Cross(barUnit).Unit
						return CFrame.fromMatrix(palmCenter, barUnit, up, -orthoFwd)
					end
				end
			end
			return CFrame.new(palmCenter) * effectiveCf.Rotation
		end
		local knucklePos = averageLivePos(rig.middle, rig.ring)
		if knucklePos ~= nil then
			local wristPos = baseCf.Position
			local fingerVec = knucklePos - wristPos
			if fingerVec.Magnitude > 0.05 then
				-- Seat the dumbbell bar inside the curled finger cradle (between MCP/PIP/DIP and thumb)
				-- so it rests squarely inside the gripped fingers on both Left and Right hands.
				local pipPos = averageLivePos(rig.middle2, rig.ring2)
				local dipPos = averageLivePos(rig.middle3, rig.ring3)
				local thumbPos = boneLivePos(rig.thumb)
				local palmCenter: Vector3
				if pipPos ~= nil and dipPos ~= nil then
					local chordMid = (knucklePos + dipPos) * 0.5
					local archVec = chordMid - pipPos
					local segLen = (pipPos - knucklePos).Magnitude
					local palmInward: Vector3? = nil
					if archVec.Magnitude > 0.03 then
						palmInward = archVec.Unit
					elseif thumbPos ~= nil then
						local fingerDir = (pipPos - knucklePos).Unit
						local toThumb = thumbPos - knucklePos
						local perp = toThumb - fingerDir * toThumb:Dot(fingerDir)
						if perp.Magnitude > 0.01 then
							palmInward = perp.Unit
						end
					end
					if palmInward ~= nil and thumbPos ~= nil and (thumbPos - pipPos):Dot(palmInward) < 0 then
						palmInward = -palmInward
					end
					local gripBase = knucklePos:Lerp(dipPos, 0.35)
					if palmInward ~= nil then
						palmCenter = gripBase + palmInward * (segLen * 0.45)
					else
						palmCenter = gripBase
					end
				elseif pipPos ~= nil then
					palmCenter = knucklePos:Lerp(pipPos, 0.55)
				else
					palmCenter = wristPos + fingerVec * 0.85
				end

				-- Align dumbbell Handle (+X) along the curled finger line (Index2 <-> Pinky2, fallback Index1 <-> Pinky1).
				local indexPos = boneLivePos(rig.index2) or boneLivePos(rig.index)
				local pinkyPos = boneLivePos(rig.pinky2) or boneLivePos(rig.pinky)
				if indexPos ~= nil and pinkyPos ~= nil then
					local across = indexPos - pinkyPos
					if across.Magnitude > 0.05 then
						local barAxis = across.Unit
						local fwd = fingerVec.Unit
						local upRaw = barAxis:Cross(fwd)
						if upRaw.Magnitude > 0.05 then
							local up = upRaw.Unit
							local orthoFwd = up:Cross(barAxis).Unit
							return CFrame.fromMatrix(palmCenter, barAxis, up, -orthoFwd)
						end
					end
				end
				return CFrame.new(palmCenter) * baseCf.Rotation
			end
		end
		return baseCf * CFrame.new(0, 0.25, 0)
	end
	if anchor:IsA("BasePart") then
		return anchor.CFrame * CFrame.new(0, -0.2, 0)
	end
	if anchor:IsA("Attachment") then
		return anchor.WorldCFrame
	end
	return nil
end

local function pivotDumbbellToHand(prop: Model, rig: HandGripRig)
	if prop.Parent == nil or prop:GetAttribute("GymPropVisible") == false then
		releaseFistGrip(rig)
		return
	end
	releaseFistGrip(rig)
	local palmCf = handWorldCFrame(rig)
	if palmCf == nil then
		return
	end
	local handle = prop.PrimaryPart
	if handle == nil or not handle:IsA("BasePart") then
		local named = prop:FindFirstChild("Handle", true)
		if named ~= nil and named:IsA("BasePart") then
			prop.PrimaryPart = named
			handle = named
		end
	end
	local gripOffset = CFrame.identity
	if handle ~= nil and handle:IsA("BasePart") then
		local grip = handle:FindFirstChild("GymPropGrip")
		if grip ~= nil and grip:IsA("Attachment") then
			gripOffset = grip.CFrame
		end
	end
	prop:PivotTo(palmCf * gripOffset:Inverse())
end

local function resolvePropGripOffset(prop: Model, preferredAttachment: string): CFrame
	local primary = prop.PrimaryPart
	if primary == nil or not primary:IsA("BasePart") then
		local named = prop:FindFirstChild("Handle", true) or prop:FindFirstChildWhichIsA("BasePart", true)
		if named ~= nil and named:IsA("BasePart") then
			prop.PrimaryPart = named
			primary = named
		end
	end
	if primary ~= nil and primary:IsA("BasePart") then
		local grip = primary:FindFirstChild(preferredAttachment)
			or primary:FindFirstChild("GymPropGrip")
			or prop:FindFirstChild(preferredAttachment, true)
		if grip ~= nil and grip:IsA("Attachment") then
			return grip.CFrame
		end
	end
	return CFrame.identity
end

local BARBELL_FLOOR_MARGIN_STUDS = 0.02

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function computeModelLowestWorldY(prop: Model): number?
	local lowestY: number? = nil
	for _, descendant in prop:GetDescendants() do
		if descendant:IsA("BasePart") then
			local cf = descendant.CFrame
			local half = descendant.Size * 0.5
			local extentY = math.abs(cf.RightVector.Y) * half.X
				+ math.abs(cf.UpVector.Y) * half.Y
				+ math.abs(cf.LookVector.Y) * half.Z
			local partMinY = cf.Position.Y - extentY
			if lowestY == nil or partMinY < lowestY then
				lowestY = partMinY
			end
		end
	end
	return lowestY
end

local function resolveModelFloorY(model: Model): number?
	local floorAttr = model:GetAttribute("FloorY")
	if isFiniteNumber(floorAttr) then
		return floorAttr :: number
	end
	local groundAttr = model:GetAttribute("GroundY")
	if isFiniteNumber(groundAttr) then
		return groundAttr :: number
	end
	local pivotPos = model:GetPivot().Position
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { model }
	rayParams.IgnoreWater = true
	local hit = Workspace:Raycast(pivotPos + Vector3.new(0, 4, 0), Vector3.new(0, -32, 0), rayParams)
	if hit ~= nil then
		return hit.Position.Y
	end
	local ok, bboxCf, bboxSize = pcall(function()
		return model:GetBoundingBox()
	end)
	if ok and typeof(bboxCf) == "CFrame" and typeof(bboxSize) == "Vector3" then
		return bboxCf.Position.Y - bboxSize.Y * 0.5
	end
	return nil
end

function BossCutsceneDriver.seatPropOnFloor(prop: Model, floorY: number?, marginStuds: number?)
	if prop.Parent == nil or not isFiniteNumber(floorY) then
		return
	end
	local lowestY = computeModelLowestWorldY(prop)
	if lowestY == nil then
		return
	end
	local currentPivot = prop:GetPivot()
	local targetY = BossCutsceneRules.computePropGroundRestY(
		currentPivot.Position.Y,
		lowestY,
		floorY :: number,
		marginStuds or BARBELL_FLOOR_MARGIN_STUDS
	)
	local deltaY = targetY - currentPivot.Position.Y
	if math.abs(deltaY) > 1e-4 then
		prop:PivotTo(currentPivot + Vector3.new(0, deltaY, 0))
	end
end

local BARBELL_INNER_SPAN_RATIO = 0.72
local BARBELL_SCALE_EPSILON = 0.03

local function measureBarbellTotalLength(prop: Model): number?
	local currentScale = prop:GetScale()
	if not isFiniteNumber(currentScale) or currentScale <= 1e-4 then
		return nil
	end
	local cachedBaseLen = prop:GetAttribute("GymBarbellBaseLen")
	if isFiniteNumber(cachedBaseLen) and (cachedBaseLen :: number) > 0.1 then
		return (cachedBaseLen :: number) * currentScale
	end
	local ok, _, bboxSize = pcall(function()
		return prop:GetBoundingBox()
	end)
	if not ok or typeof(bboxSize) ~= "Vector3" then
		return nil
	end
	local longestAxis = math.max(bboxSize.X, bboxSize.Y, bboxSize.Z)
	if not isFiniteNumber(longestAxis) or longestAxis <= 0.1 then
		return nil
	end
	prop:SetAttribute("GymBarbellBaseLen", longestAxis / currentScale)
	return longestAxis
end

local function ensureBarbellFitsHandSpan(prop: Model, handSpan: number)
	if not isFiniteNumber(handSpan) or handSpan <= 0.25 then
		return
	end
	local totalLen = measureBarbellTotalLength(prop)
	if totalLen == nil then
		return
	end
	local innerSpan = totalLen * BARBELL_INNER_SPAN_RATIO
	local currentScale = prop:GetScale()
	local maxLenAttr = prop:GetAttribute("GymBarbellMaxLength")
	local maxTotalLength = if isFiniteNumber(maxLenAttr) and (maxLenAttr :: number) > 1
		then maxLenAttr :: number
		else nil
	local targetScale = BossCutsceneRules.computeBarbellFitScale(
		currentScale,
		innerSpan,
		handSpan,
		currentScale,
		2.8,
		totalLen,
		maxTotalLength
	)
	if math.abs(targetScale - currentScale) > BARBELL_SCALE_EPSILON then
		pcall(function()
			prop:ScaleTo(targetScale)
		end)
	end
end

local function anchorWorldPos(rig: HandGripRig?): Vector3?
	if rig == nil or rig.anchor.Parent == nil then
		return nil
	end
	local anchor = rig.anchor
	if anchor:IsA("Bone") then
		return anchor.TransformedWorldCFrame.Position
	elseif anchor:IsA("BasePart") then
		return anchor.Position
	elseif anchor:IsA("Attachment") then
		return anchor.WorldPosition
	end
	return nil
end

local function pivotBarbellToHands(prop: Model, leftRig: HandGripRig?, rightRig: HandGripRig?, floorY: number?)
	if prop.Parent == nil or prop:GetAttribute("GymPropVisible") == false then
		releaseFistGrip(leftRig)
		releaseFistGrip(rightRig)
		return
	end
	local leftWristPos = anchorWorldPos(leftRig)
	local rightWristPos = anchorWorldPos(rightRig)
	local overheadTargets: BossCutsceneRules.OverheadPalmTargets? = nil
	if leftWristPos ~= nil and rightWristPos ~= nil then
		local wristAxis =
			BossCutsceneRules.computeLevelBarbellAxis(toRuleVec3(leftWristPos), toRuleVec3(rightWristPos), nil)
		local tiltDeg = if leftRig ~= nil
			then leftRig.barbellProfile.wristTiltDeg
			elseif rightRig ~= nil then rightRig.barbellProfile.wristTiltDeg
			else 8
		overheadTargets = BossCutsceneRules.computeOverheadPalmTargets(wristAxis, tiltDeg)
	end
	applyFistGrip(leftRig, "Barbell", overheadTargets)
	applyFistGrip(rightRig, "Barbell", overheadTargets)
	local lCf = if leftRig ~= nil then handWorldCFrame(leftRig, true) else nil
	local rCf = if rightRig ~= nil then handWorldCFrame(rightRig, true) else nil
	if lCf ~= nil and rCf ~= nil then
		local horizSpan = Vector3.new(rCf.Position.X - lCf.Position.X, 0, rCf.Position.Z - lCf.Position.Z).Magnitude
		ensureBarbellFitsHandSpan(prop, horizSpan)
	end
	local gripOffset = resolvePropGripOffset(prop, "BarbellGripCenter")
	local placed = false
	if lCf ~= nil and rCf ~= nil then
		local mid = (lCf.Position + rCf.Position) * 0.5
		local axis = fromRuleVec3(
			BossCutsceneRules.computeLevelBarbellAxis(
				toRuleVec3(lCf.Position),
				toRuleVec3(rCf.Position),
				toRuleVec3(rCf.RightVector)
			)
		)
		local upRef = Vector3.yAxis
		local fwd = axis:Cross(upRef)
		if fwd.Magnitude < 0.05 then
			fwd = Vector3.zAxis
		else
			fwd = fwd.Unit
		end
		local targetCf = CFrame.fromMatrix(mid, axis, upRef, -fwd)
		prop:PivotTo(targetCf * gripOffset:Inverse())
		placed = true
	elseif rCf ~= nil then
		prop:PivotTo(rCf * gripOffset:Inverse())
		placed = true
	elseif lCf ~= nil then
		prop:PivotTo(lCf * gripOffset:Inverse())
		placed = true
	end
	if placed and isFiniteNumber(floorY) then
		local lowestY = computeModelLowestWorldY(prop)
		if lowestY ~= nil then
			local lift = BossCutsceneRules.computeFloorClampLift(lowestY, floorY :: number, BARBELL_FLOOR_MARGIN_STUDS)
			if lift > 0 then
				prop:PivotTo(prop:GetPivot() + Vector3.new(0, lift, 0))
			end
		end
	end
end

local function instanceLiveWorldPos(inst: Instance?): Vector3?
	if inst == nil or inst.Parent == nil then
		return nil
	end
	if inst:IsA("Bone") then
		return inst.TransformedWorldCFrame.Position
	elseif inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Attachment") then
		return inst.WorldPosition
	end
	return nil
end

local function resolveKettlebellShoulders(model: Model): ShoulderRig
	local leftShoulder: Instance? = nil
	local rightShoulder: Instance? = nil
	local chest: Instance? = nil
	local rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")
	if rigDesc ~= nil then
		local function pick(field: string): Instance?
			local ok, inst = pcall(function()
				return (rigDesc :: any)[field]
			end)
			if ok and typeof(inst) == "Instance" and (inst:IsA("Bone") or inst:IsA("BasePart")) then
				return inst
			end
			return nil
		end
		leftShoulder = pick("LeftShoulder")
		rightShoulder = pick("RightShoulder")
		chest = pick("Chest")
	end
	if leftShoulder == nil or rightShoulder == nil then
		for _, d in model:GetDescendants() do
			if d:IsA("Bone") then
				local lower = string.lower(d.Name)
				if leftShoulder == nil and string.find(lower, "leftarm", 1, true) ~= nil then
					leftShoulder = d
				elseif rightShoulder == nil and string.find(lower, "rightarm", 1, true) ~= nil then
					rightShoulder = d
				elseif chest == nil and string.find(lower, "spine2", 1, true) ~= nil then
					chest = d
				end
			end
		end
	end
	return {
		model = model,
		leftShoulder = leftShoulder,
		rightShoulder = rightShoulder,
		chest = chest,
	}
end

local function pivotKettlebellToHands(
	prop: Model,
	leftRig: HandGripRig?,
	rightRig: HandGripRig?,
	floorY: number?,
	shoulders: ShoulderRig?
)
	if prop.Parent == nil or prop:GetAttribute("GymPropVisible") == false then
		releaseFistGrip(leftRig)
		releaseFistGrip(rightRig)
		return
	end
	releaseFistGrip(leftRig)
	releaseFistGrip(rightRig)
	local lCf = if leftRig ~= nil then handWorldCFrame(leftRig) else nil
	local rCf = if rightRig ~= nil then handWorldCFrame(rightRig) else nil
	local gripOffset = resolvePropGripOffset(prop, "KettlebellGrip")
	local handMid: Vector3? = nil
	if lCf ~= nil and rCf ~= nil then
		handMid = (lCf.Position + rCf.Position) * 0.5
	elseif rCf ~= nil then
		handMid = rCf.Position
	elseif lCf ~= nil then
		handMid = lCf.Position
	end
	if handMid == nil then
		return
	end

	local shoulderMid: Vector3? = nil
	local fallbackRight: Vector3? = nil
	if shoulders ~= nil then
		local lSh = instanceLiveWorldPos(shoulders.leftShoulder)
		local rSh = instanceLiveWorldPos(shoulders.rightShoulder)
		if lSh ~= nil and rSh ~= nil then
			shoulderMid = (lSh + rSh) * 0.5
			fallbackRight = rSh - lSh
		else
			shoulderMid = instanceLiveWorldPos(shoulders.chest)
		end
		if shoulders.model.Parent ~= nil then
			local piv = shoulders.model:GetPivot()
			if fallbackRight == nil or fallbackRight.Magnitude < 0.05 then
				fallbackRight = piv.RightVector
			end
			if shoulderMid == nil then
				shoulderMid = piv.Position + Vector3.new(0, 4, 0)
			end
		end
	end

	local frame = BossCutsceneRules.computeKettlebellSwingFrame(
		if lCf ~= nil then toRuleVec3(lCf.Position) else nil,
		if rCf ~= nil then toRuleVec3(rCf.Position) else nil,
		toRuleVec3(handMid),
		if shoulderMid ~= nil then toRuleVec3(shoulderMid) else nil,
		if fallbackRight ~= nil then toRuleVec3(fallbackRight) else nil
	)
	local targetCf = CFrame.fromMatrix(
		handMid,
		fromRuleVec3(frame.rightAxis),
		fromRuleVec3(frame.upAxis),
		fromRuleVec3(frame.backAxis)
	)
	prop:PivotTo(targetCf * gripOffset:Inverse())

	if isFiniteNumber(floorY) then
		local lowestY = computeModelLowestWorldY(prop)
		if lowestY ~= nil then
			local lift = BossCutsceneRules.computeFloorClampLift(lowestY, floorY :: number, BARBELL_FLOOR_MARGIN_STUDS)
			if lift > 0 then
				prop:PivotTo(prop:GetPivot() + Vector3.new(0, lift, 0))
			end
		end
	end
end

function BossCutsceneDriver.bindPenWeights(model: Model, left: Model, right: Model): (() -> ())?
	local l = resolveGymHand(model, "Left")
	local r = resolveGymHand(model, "Right")
	if not l or not r then
		return nil
	end
	return function()
		pivotDumbbellToHand(left, l)
		pivotDumbbellToHand(right, r)
	end
end

-- The rack stays fixed. Move the body by the common error, then seat each fist
-- independently so asymmetric retargeting cannot pull one hand off the bar.
function BossCutsceneDriver.bindPullUp(model: Model): ((BasePart, number) -> ())?
	local left = resolveGymHand(model, "Left")
	local right = resolveGymHand(model, "Right")
	if not left or not right or not left.anchor:IsA("Bone") or not right.anchor:IsA("Bone") then
		return nil
	end
	local hands = { left, right }
	local halfSpan: number? = nil
	return function(bar: BasePart, weight: number)
		if weight <= 0 then
			for _, hand in hands do
				releaseFistGrip(hand)
			end
			halfSpan = nil
			return
		end
		local axis = bar.CFrame.RightVector
		local up = Vector3.yAxis
		local forward = up:Cross(axis)
		if forward:Dot(model:GetPivot().LookVector) < 0 then
			forward = -forward
		end
		local basis = CFrame.fromMatrix(Vector3.zero, up, forward, up:Cross(forward))
		local centers = {}
		local bases = {}
		local rotations = {}
		for i, hand in hands do
			local wrist = hand.anchor :: Bone
			local parent = wrist.Parent
			if not parent or not parent:IsA("Bone") then
				return
			end
			-- Exclude last frame's wrist adjustment even when the hang track is paused.
			local base = parent.TransformedWorldCFrame * wrist.CFrame
			local rot = if hand.handLocalBasisInv then basis * hand.handLocalBasisInv else base.Rotation
			bases[i] = base
			rotations[i] = rot
			-- The hanging bar sits below the knuckles, inside the curled fingers.
			-- Scale the lift with the wrist-to-grip distance on each skinned rig.
			local grip = hand.gripLocalPos or Vector3.zero
			centers[i] = base.Position + rot:VectorToWorldSpace(grip) - up * (grip.Magnitude * 0.39)
		end
		local span = (centers[2] - centers[1]):Dot(axis) * 0.5
		local limit = math.max(0, bar.Size.X * 0.5 - bar.Size.Y * 2)
		if not halfSpan or weight < 1 then
			halfSpan = math.clamp(span, -limit, limit)
		end
		local shift = bar.Position - (centers[1] + centers[2]) * 0.5
		model:PivotTo(model:GetPivot() + shift * weight)
		for i, hand in hands do
			local wrist = hand.anchor :: Bone
			local target = bar.Position + axis * (if i == 1 then -1 else 1) * (halfSpan :: number)
			local correction = target - centers[i] - shift
			local desired = bases[i]:ToObjectSpace(rotations[i] + bases[i].Position + correction)
			local source = wrist.Transform
			if hand.lastWristTransform and cframesNearlyEqual(source, hand.lastWristTransform) then
				source = CFrame.identity
			end
			applyFistGrip(hand, "DualDumbbell", nil)
			for _, joint in hand.fingerCurlAxes do
				-- Leave room for the shaft between the palm and the middle phalanges.
				local curl = if joint.kind == "pip" then weight * 0.74 else weight
				joint.bone.Transform = joint.bone.Transform:Lerp(CFrame.identity, 1 - curl)
			end
			wrist.Transform = source:Lerp(desired, weight)
			hand.lastWristTransform = wrist.Transform
			hand.wristApplied = true
		end
	end
end

function BossCutsceneDriver.bindBarbell(model: Model, barbell: Model, floorY: number?): (() -> ())?
	local l = resolveGymHand(model, "Left")
	local r = resolveGymHand(model, "Right")
	if not l and not r then
		return nil
	end
	local resolvedFloorY = if isFiniteNumber(floorY) then floorY else resolveModelFloorY(model)
	return function()
		pivotBarbellToHands(barbell, l, r, resolvedFloorY)
	end
end

function BossCutsceneDriver.bindKettlebell(model: Model, kettlebell: Model, floorY: number?): (() -> ())?
	local l = resolveGymHand(model, "Left")
	local r = resolveGymHand(model, "Right")
	if not l and not r then
		return nil
	end
	local resolvedFloorY = if isFiniteNumber(floorY) then floorY else resolveModelFloorY(model)
	local shoulders = resolveKettlebellShoulders(model)
	return function()
		pivotKettlebellToHands(kettlebell, l, r, resolvedFloorY, shoulders)
	end
end

function BossCutsceneDriver.releaseHandGrip(model: Model?)
	if model == nil then
		return
	end
	local cached = activeHandRigs[model]
	if cached ~= nil then
		releaseFistGrip(cached.left)
		releaseFistGrip(cached.right)
		activeHandRigs[model] = nil
	end
end

function BossCutsceneDriver.syncBossGymProps(bossModel: Model?)
	if bossModel == nil or bossModel.Parent == nil then
		return
	end
	local rightProp: Model? = nil
	local leftProp: Model? = nil
	local barbellProp: Model? = nil
	local kettlebellProp: Model? = nil
	for _, child in bossModel:GetChildren() do
		if child:IsA("Model") then
			local side = child:GetAttribute("GymHandSide")
			if side == "Right" then
				rightProp = child
			elseif side == "Left" then
				leftProp = child
			elseif side == "BothBarbell" then
				barbellProp = child
			elseif side == "BothKettlebell" then
				kettlebellProp = child
			end
		end
	end
	if rightProp == nil and leftProp == nil and barbellProp == nil and kettlebellProp == nil then
		if gymSync.handsFor == bossModel then
			releaseFistGrip(gymSync.left)
			releaseFistGrip(gymSync.right)
		end
		return
	end
	local rightCached = gymSync.right
	local leftCached = gymSync.left
	if gymSync.handsFor ~= bossModel or rightCached == nil or rightCached.anchor.Parent == nil then
		gymSync.handsFor = bossModel
		gymSync.right = resolveGymHand(bossModel, "Right")
		gymSync.left = resolveGymHand(bossModel, "Left")
		gymSync.shoulders = resolveKettlebellShoulders(bossModel)
		gymSync.floorY = resolveModelFloorY(bossModel)
	elseif leftCached == nil or leftCached.anchor.Parent == nil then
		gymSync.left = resolveGymHand(bossModel, "Left")
	end
	local rightRig = gymSync.right
	local leftRig = gymSync.left
	if rightProp ~= nil and rightRig ~= nil then
		pivotDumbbellToHand(rightProp, rightRig)
	end
	if leftProp ~= nil and leftRig ~= nil then
		pivotDumbbellToHand(leftProp, leftRig)
	end
	if barbellProp ~= nil then
		pivotBarbellToHands(barbellProp, leftRig, rightRig, gymSync.floorY)
	end
	if kettlebellProp ~= nil then
		pivotKettlebellToHands(kettlebellProp, leftRig, rightRig, gymSync.floorY, gymSync.shoulders)
	end
end

local function stopGymSync()
	local conn = gymSync.conn
	gymSync.conn = nil
	if conn ~= nil then
		conn:Disconnect()
	end
end

function BossCutsceneDriver.setTrackedBoss(bossModel: Model?)
	local nextBoss: Model? = nil
	if bossModel ~= nil and typeof(bossModel) == "Instance" and bossModel:IsA("Model") then
		nextBoss = bossModel
	end
	if gymSync.boss == nextBoss then
		if nextBoss ~= nil and gymSync.conn == nil then
			gymSync.conn = RunService.RenderStepped:Connect(function()
				BossCutsceneDriver.syncBossGymProps(gymSync.boss)
			end)
		end
		return
	end
	if gymSync.boss ~= nil and gymSync.boss ~= nextBoss then
		releaseFistGrip(gymSync.left)
		releaseFistGrip(gymSync.right)
		BossCutsceneDriver.releaseHandGrip(gymSync.boss)
	end
	gymSync.boss = nextBoss
	gymSync.handsFor = nil
	gymSync.right = nil
	gymSync.left = nil
	gymSync.shoulders = nil
	gymSync.floorY = nil
	if nextBoss == nil then
		stopGymSync()
		return
	end
	if gymSync.conn == nil then
		gymSync.conn = RunService.RenderStepped:Connect(function()
			BossCutsceneDriver.syncBossGymProps(gymSync.boss)
		end)
	end
end

function BossCutsceneDriver.isActive(): boolean
	return activeShot ~= nil
end

function BossCutsceneDriver.playIntro(request: IntroRequest): boolean
	local model = request.bossModel
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return false
	end
	return beginShot("Intro", model, request.bossName, request.durationSec, request.onFinish, request.elapsedSec)
end

function BossCutsceneDriver.playDefeat(request: DefeatRequest): boolean
	local model = request.bossModel
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return false
	end
	return beginShot("Defeat", model, request.bossName, request.durationSec, request.onFinish)
end

function BossCutsceneDriver.cancel()
	local shot = activeShot
	if shot ~= nil then
		finishShot(shot, false)
	end
	clearLinger()
	releaseRender()
end

return BossCutsceneDriver
