--!strict
-- Client-only companion motion and income feedback; the server owns all Pen state and earnings.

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
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local AnimationContractRules = require(ReplicatedStorage.Shared.Rules.AnimationContractRules)
local BigNumberRules = require(ReplicatedStorage.Shared.Rules.BigNumberRules)
local PenWorldRules = require(ReplicatedStorage.Shared.Rules.PenWorldRules)
local PrefabContractRules = require(ReplicatedStorage.Shared.Rules.PrefabContractRules)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local MobR15AnimFallback = require(script.Parent.Systems.MobR15AnimFallback)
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
local RAW_FALLBACK_MIN = { x = -22, z = -22 }
local RAW_FALLBACK_MAX = { x = 22, z = 22 }
local POPUP_COUNT = 24
local GOLD_TICK_INTERVAL = 1.0
local CAGE_TIMER_INTERVAL = 0.25
local POPUP_LIFE = 0.95
local FADE_START = 0.45
local GOLD_OFFSET = Vector3.new(0, 2.2, 0)
local FALLBACK_BOUNDS = PenWorldRules.computeRoamBounds({ x = -22, z = -22 }, { x = 22, z = 22 })

type Connections = { RBXScriptConnection }
type Companion = {
	uid: string?,
	agent: PenWorldRules.WanderAgent?,
	baseHeight: number,
	uidConnection: RBXScriptConnection?,
	prefabConnection: RBXScriptConnection?,
	-- Local-only monster prefab clone; the whitebox cube stays server-side and is just hidden locally.
	visual: Model?,
	prefabName: string,
	footOffset: number,
	bodyRadius: number,
	isBoss: boolean,
	rigged: boolean,
}
type CageWatch = {
	model: Model,
	core: BasePart,
	label: TextLabel?,
	nameLabel: TextLabel?,
	timerLabel: TextLabel?,
	progressFill: Frame?,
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
	label.Font = Enum.Font.GothamBold
	label.Text = ""
	label.TextColor3 = gold
	ResponsiveCanvas.fitText(label, 32, 14)
	label.Parent = gui
	local stroke = UITheme.applyStroke(label, dark, UIThemeTokens.STROKES.text, 0)

	anchor.Parent = fx
	table.insert(
		popups,
		{ anchor = anchor, gui = gui, label = label, stroke = stroke, origin = Vector3.zero, amount = "" }
	)
end
fx.Parent = Workspace

local activePopups = 0
local popupAge = 0
local goldTickAccum = 0
local cageTimerAccum = 0
local earners: { PenWorldRules.GoldEarner } = {}
local plots: { [Model]: Plot } = {}
local connections: Connections = {}
local lobbyConnections: Connections = {}
local lobby: Folder? = nil
local ownedPlot: Plot? = nil
local previousTier: number? = nil
local cleaned = false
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

local function setOwnedPlot(plot: Plot?)
	if ownedPlot ~= plot then
		ownedPlot = plot
		previousTier = nil
		goldTickAccum = 0
		clearPopups()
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
		plot.rawBoundsMin = RAW_FALLBACK_MIN
		plot.rawBoundsMax = RAW_FALLBACK_MAX
		plot.bounds = FALLBACK_BOUNDS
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

local function clearCompanionVisual(part: BasePart, companion: Companion)
	local visual = companion.visual
	companion.visual = nil
	if visual ~= nil then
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

-- Replaces the whitebox cube with the mirrored monster prefab when one exists; otherwise nothing changes.
local function refreshCompanionVisual(part: BasePart, companion: Companion)
	clearCompanionVisual(part, companion)
	local attribute = part:GetAttribute("PrefabName")
	local prefabName = if type(attribute) == "string" then attribute else ""
	companion.prefabName = prefabName
	companion.footOffset = 0
	companion.bodyRadius = 1.5
	companion.isBoss = PrefabContractRules.inferCategory(prefabName) == "Boss"
	companion.rigged = false
	local template = findPrefabTemplate(prefabName)
	if template == nil then
		return
	end
	local visual = template:Clone()
	stripUnsafe(visual)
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
	if rigged then
		ensureAnimController(visual)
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
	visual:PivotTo(part.CFrame * CFrame.new(0, lift, 0))
	visual.Parent = fx
	companion.visual = visual
	part.LocalTransparencyModifier = 1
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

local function isCageModel(model: Instance): boolean
	return model:IsA("Model") and (model.Name == "CaptureCage" or resolveCageCore(model) ~= nil)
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
	local hasTimer = cage.timerLabel ~= nil and cage.timerLabel.Parent ~= nil
	local hasLegacy = cage.label ~= nil and cage.label.Parent ~= nil
	if hasTimer or (hasLegacy and cage.nameLabel == nil) then
		return
	end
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

local function writeCageTimer(cage: CageWatch)
	if cage.model.Parent == nil then
		return
	end
	if type(cage.core:GetAttribute("HatchReadyAt")) ~= "number" then
		local resolved = resolveCageCore(cage.model)
		if resolved ~= nil then
			cage.core = resolved
		end
	end
	local readyAt = cage.core:GetAttribute("HatchReadyAt")
	if type(readyAt) ~= "number" or readyAt ~= readyAt or readyAt >= math.huge then
		return
	end
	bindCageWidgets(cage)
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

	local remaining = readyAt - Workspace:GetServerTimeNow()
	local nameKeyAttr = cage.core:GetAttribute("EggNameKey")
	local nameKey = if type(nameKeyAttr) == "string" then nameKeyAttr else ""
	local nameText = if nameKey ~= "" then Localization.getText(nameKey, nil) else ""
	if hasName and nameLabel ~= nil then
		nameLabel.Text = nameText
	end

	local placedAt = cage.core:GetAttribute("HatchPlacedAt")
	local now = Workspace:GetServerTimeNow()
	local progress = 0
	if type(placedAt) == "number" and placedAt == placedAt and placedAt < math.huge then
		progress = math.clamp((now - placedAt) / math.max(1, readyAt - placedAt), 0, 1)
	end

	if remaining > 0 then
		if hasTimer and timerLabel ~= nil then
			timerLabel.Text = PenWorldRules.formatRemainingTime(remaining)
			timerLabel.TextColor3 = Color3.fromRGB(251, 191, 36)
		elseif hasLegacy and legacy ~= nil then
			local timeText = PenWorldRules.formatRemainingTime(remaining)
			if nameText ~= "" then
				legacy.Text = nameText .. "\n" .. timeText
			else
				legacy.Text = timeText
			end
		end
		if hasFill and fill ~= nil then
			fill.Size = UDim2.fromScale(progress, 1)
		end
	else
		local readyText = Localization.getText(LocalizationKeys.Common_Ready, nil)
		if hasTimer and timerLabel ~= nil then
			timerLabel.Text = readyText
			timerLabel.TextColor3 = Color3.fromRGB(52, 211, 153)
		elseif hasLegacy and legacy ~= nil then
			if nameText ~= "" then
				legacy.Text = nameText .. "\n" .. readyText
			else
				legacy.Text = readyText
			end
		end
		if hasFill and fill ~= nil then
			fill.Size = UDim2.fromScale(1, 1)
		end
	end
end

local function trackCage(plot: Plot, model: Model)
	if plot.cages[model] ~= nil or not isCageModel(model) then
		return
	end
	local core = resolveCageCore(model)
	if core == nil then
		return
	end
	local legacy, nameLabel, timerLabel, fill = resolveCageWidgets(model)
	local watch: CageWatch = {
		model = model,
		core = core,
		label = legacy,
		nameLabel = nameLabel,
		timerLabel = timerLabel,
		progressFill = fill,
	}
	plot.cages[model] = watch
	writeCageTimer(watch)
end

local function trackCompanion(plot: Plot, dynamic: Folder, child: Instance)
	if isCageModel(child) then
		return
	end
	if not child:IsA("BasePart") or child.Parent ~= dynamic or plot.companions[child] ~= nil then
		return
	end
	local companion: Companion = {
		uid = nil,
		agent = nil,
		baseHeight = 1.5,
		uidConnection = nil,
		prefabConnection = nil,
		visual = nil,
		prefabName = "",
		footOffset = 0,
		bodyRadius = 1.5,
		isBoss = false,
		rigged = false,
	}
	plot.companions[child] = companion
	local function readUid()
		if plot.companions[child] ~= companion then
			return
		end
		local attribute = child:GetAttribute("CompanionUid")
		local uid = if type(attribute) == "string" then attribute else nil
		if companion.uid ~= uid then
			companion.uid = uid
			companion.agent = nil
		end
	end
	companion.uidConnection = child:GetAttributeChangedSignal("CompanionUid"):Connect(readUid)
	companion.prefabConnection = child:GetAttributeChangedSignal("PrefabName"):Connect(function()
		if plot.companions[child] == companion then
			refreshCompanionVisual(child, companion)
		end
	end)
	readUid()
	refreshCompanionVisual(child, companion)
end

local function clearDynamic(plot: Plot)
	disconnectAll(plot.dynamicConnections)
	for part in plot.companions do
		untrackCompanion(plot, part)
	end
	table.clear(plot.cages)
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
				plot.cages[removed] = nil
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

local function untrackPlot(plot: Plot)
	plots[plot.model] = nil
	disconnectAll(plot.connections)
	disconnectAll(plot.groundConnections)
	clearDynamic(plot)
	plot.ground = nil
end

local function trackPlot(currentLobby: Folder, child: Instance)
	if not child:IsA("Model") or child.Parent ~= currentLobby or string.match(child.Name, "^Plot_") == nil then
		return
	end
	if plots[child] ~= nil then
		return
	end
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
	}
	plots[child] = plot
	local function onPlotChildChanged(changed: Instance)
		if plots[child] == plot then
			if changed.Name == DYNAMIC_NAME or changed == plot.dynamic then
				refreshDynamic(plot)
			elseif changed.Name == GROUND_NAME or changed == plot.ground then
				refreshGround(plot)
			end
		end
	end
	table.insert(plot.connections, child.ChildAdded:Connect(onPlotChildChanged))
	table.insert(plot.connections, child.ChildRemoved:Connect(onPlotChildChanged))
	table.insert(plot.connections, child:GetAttributeChangedSignal("OwnerUserId"):Connect(refreshOwnedPlot))
	table.insert(
		plot.connections,
		child:GetAttributeChangedSignal("PenVisualTier"):Connect(function()
			local prevTier = previousTier
			if ownedPlot ~= plot or not isOwned(plot) or prevTier == nil then
				return
			end
			local nextTier = child:GetAttribute("PenVisualTier")
			if type(nextTier) == "number" then
				previousTier = nextTier
				if nextTier > prevTier then
					SoundManager.playCue("Upgrade")
					VfxManager.playAt("VFX_Facility_Upgrade", plot.model:GetPivot())
				end
			end
		end)
	)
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
	for part, companion in plot.companions do
		if part.Name == "CaptureCage" then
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
		local agentBounds = PenWorldRules.computeAgentRoamBounds(
			plot.rawBoundsMin,
			plot.rawBoundsMax,
			companion.bodyRadius,
			WALL_CLEARANCE
		)
		local nextAgent = PenWorldRules.stepWanderAgent(agent, agentBounds, dt, rng, cfg)
		companion.agent = nextAgent
		part.CFrame = pivot
			* CFrame.new(nextAgent.x, companion.baseHeight + nextAgent.bobY, nextAgent.z)
			* CFrame.Angles(0, nextAgent.yaw, 0)
		local visual = companion.visual
		if visual ~= nil then
			local groundY = if companion.rigged then companion.footOffset else companion.footOffset + nextAgent.bobY
			if companion.footOffset > 0 or companion.rigged or companion.isBoss then
				visual:PivotTo(
					pivot * CFrame.new(nextAgent.x, groundY, nextAgent.z) * CFrame.Angles(0, nextAgent.yaw, 0)
				)
			else
				visual:PivotTo(part.CFrame * CFrame.new(0, -(companion.baseHeight + nextAgent.bobY), 0))
			end
			local moving = nextAgent.state == "Walk"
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
		end
		if plot ~= owner then
			if not nearby then
				continue
			end
		elseif previousTier == nil then
			-- The server assigns the owner before restoring their saved tier and first IdleDynamic.
			local tier = model:GetAttribute("PenVisualTier")
			if type(tier) == "number" then
				previousTier = tier
			end
		end
		if refreshCages then
			for _, cage in plot.cages do
				writeCageTimer(cage)
			end
		end
		stepCompanions(plot, dynamic, pivot, dt)
	end

	-- A stall can cross several ticks; older popups would already have expired.
	goldTickAccum += dt
	if goldTickAccum >= GOLD_TICK_INTERVAL * 2 then
		goldTickAccum = GOLD_TICK_INTERVAL + goldTickAccum % GOLD_TICK_INTERVAL
	end
	while goldTickAccum >= GOLD_TICK_INTERVAL do
		goldTickAccum -= GOLD_TICK_INTERVAL
		if goldTickAccum < POPUP_LIFE and owner ~= nil then
			local dynamic = owner.dynamic
			local ground = owner.ground
			if dynamic ~= nil and dynamic.Parent == owner.model and ground ~= nil and ground.Parent == owner.model then
				emitGoldTick(owner, dynamic, goldTickAccum)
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
refreshLobby()
Localization.preloadAsync()
