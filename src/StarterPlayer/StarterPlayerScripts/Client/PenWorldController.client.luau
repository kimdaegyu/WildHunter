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
local POPUP_COUNT = 24
local GOLD_TICK_INTERVAL = 1.0
local CAGE_TIMER_INTERVAL = 0.5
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
}
type CageWatch = {
	model: Model,
	core: BasePart,
	label: TextLabel?,
}
type Plot = {
	model: Model,
	ground: BasePart?,
	dynamic: Folder?,
	bounds: PenWorldRules.RoamBounds,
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
		plot.bounds = PenWorldRules.computeRoamBounds({ x = lo.X, z = lo.Z }, { x = hi.X, z = hi.Z })
	else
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
	return model:FindFirstChildWhichIsA("AnimationController") ~= nil
		or model:FindFirstChildWhichIsA("Motor6D", true) ~= nil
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
	local path = PrefabContractRules.resolveCombatPrefabPath("FieldMob", prefabName, useTempCombatPrefabs)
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
	local template = findPrefabTemplate(prefabName)
	if template == nil then
		return
	end
	local visual = template:Clone()
	stripUnsafe(visual)
	-- Rigged prefabs keep only the root anchored so Motor6D joints can animate the limbs freely.
	local root = visual.PrimaryPart
	if root == nil then
		local found = visual:FindFirstChild("HumanoidRootPart", true)
		root = if found ~= nil and found:IsA("BasePart") then found else nil
	end
	if root ~= nil and isRigged(visual) then
		ensureAnimController(visual)
	end
	-- Without a root to hold the rig in place every part stays anchored (legacy behavior).
	local rigged = root ~= nil and isRigged(visual)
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
	companion.prefabName = if type(attribute) == "string" then attribute else ""
	visual.Name = "CompanionVisual"
	visual:PivotTo(part.CFrame * CFrame.new(0, -companion.baseHeight, 0))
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
	return if primary ~= nil then primary else nil
end

local function resolveCageLabel(model: Model): TextLabel?
	local plate = model:FindFirstChild("Nameplate", true)
	if plate ~= nil and plate:IsA("BillboardGui") then
		local label = plate:FindFirstChild("Label")
		if label ~= nil and label:IsA("TextLabel") then
			return label
		end
	end
	return nil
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
	if cage.label == nil or cage.label.Parent == nil then
		cage.label = resolveCageLabel(cage.model)
	end
	local label = cage.label
	if label == nil then
		return
	end
	local remaining = readyAt - Workspace:GetServerTimeNow()
	local nameKeyAttr = cage.core:GetAttribute("EggNameKey")
	local nameKey = if type(nameKeyAttr) == "string" then nameKeyAttr else ""
	local nameText = if nameKey ~= "" then Localization.getText(nameKey, nil) else ""
	local timeText = if remaining > 0
		then PenWorldRules.formatRemainingTime(remaining)
		else Localization.getText(LocalizationKeys.Common_Ready, nil)
	if nameText ~= "" then
		label.Text = nameText .. "\n" .. timeText
	else
		label.Text = timeText
	end
end

local function trackCage(plot: Plot, model: Model)
	if model.Name ~= "CaptureCage" or plot.cages[model] ~= nil then
		return
	end
	local core = resolveCageCore(model)
	if core == nil then
		return
	end
	local watch: CageWatch = {
		model = model,
		core = core,
		label = resolveCageLabel(model),
	}
	plot.cages[model] = watch
	writeCageTimer(watch)
end

local function trackCompanion(plot: Plot, dynamic: Folder, child: Instance)
	if child:IsA("Model") and child.Name == "CaptureCage" then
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
			if added:IsA("Model") and added.Name == "CaptureCage" then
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
			if removed:IsA("Model") and removed.Name == "CaptureCage" then
				plot.cages[removed] = nil
				return
			end
			if removed:IsA("BasePart") and removed.Parent ~= dynamic then
				untrackCompanion(plot, removed)
			end
		end)
	)
	for _, added in dynamic:GetChildren() do
		if added:IsA("Model") and added.Name == "CaptureCage" then
			trackCage(plot, added)
		else
			trackCompanion(plot, dynamic, added)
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
		local agent = companion.agent
		if agent == nil then
			local p = pivot:PointToObjectSpace(part.Position)
			local height = part:GetAttribute("BaseHeight")
			companion.baseHeight = if type(height) == "number" and BigNumberRules.isFinite(height) then height else 1.5
			agent = PenWorldRules.createWanderAgent(uid, { x = p.X, z = p.Z }, rng, wanderConfig)
		end
		local nextAgent = PenWorldRules.stepWanderAgent(agent, plot.bounds, dt, rng, wanderConfig)
		companion.agent = nextAgent
		part.CFrame = pivot
			* CFrame.new(nextAgent.x, companion.baseHeight + nextAgent.bobY, nextAgent.z)
			* CFrame.Angles(0, nextAgent.yaw, 0)
		local visual = companion.visual
		if visual ~= nil then
			-- Prefab origins sit on the ground, so drop the cube's hover height.
			visual:PivotTo(part.CFrame * CFrame.new(0, -(companion.baseHeight + nextAgent.bobY), 0))
			local moving = nextAgent.state == "Walk"
			local clips = AnimationContractRules.resolveMobClipCandidates(
				companion.prefabName,
				if moving then "Walk" else "Idle",
				moving,
				nil,
				nil
			)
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
		if plot ~= owner then
			if view == nil then
				continue
			end
			local offset = pivot.Position - view
			if offset:Dot(offset) > CULL_DISTANCE * CULL_DISTANCE then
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
