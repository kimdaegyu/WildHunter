--!strict
-- Predicted combat, responsive HUD, and authoritative training-dummy hit requests.
-- Screen HUD lives on ResponsiveCanvas. Damage numbers use stud-scaled BillboardGuis.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local InputMode = require(ReplicatedStorage.Core.InputMode)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local TableData = require(ReplicatedStorage.Core.TableData)
local CombatTableLoader = require(ReplicatedStorage.Shared.Config.CombatTableLoader)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local CombatActionFSM = require(ReplicatedStorage.Shared.Rules.CombatActionFSM)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local SoftAimRules = require(ReplicatedStorage.Shared.Rules.SoftAimRules)

local HOLD_SEC = 0.18
local POPUP_LIFE = 0.75
local SLASH_LIFE = 0.16
local MARKER_NAMES = { "HitStart", "HitEnd", "IFrameStart", "IFrameEnd", "ComboWindow", "DodgeCancel" }
local WEAPONS: { CombatActionFSM.WeaponType } = { "Greatsword", "Hammer", "DualBlades", "Staff" }
local WEAPON_KEYS: { [CombatActionFSM.WeaponType]: string } = {
	Greatsword = LocalizationKeys.Weapon_IronGreatsword_Name,
	Hammer = LocalizationKeys.Weapon_IronHammer_Name,
	DualBlades = LocalizationKeys.Weapon_TwinIronDaggers_Name,
	Staff = LocalizationKeys.Weapon_OakStaff_Name,
}
local WEAPON_BADGES = { "1", "2", "3", "4" }
local WEAPON_KEYS_CODES = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four }

type SkillBind = {
	input: CombatActionFSM.InputType,
	key: string,
	badge: string,
	code: Enum.KeyCode,
	color: Color3,
}

type Popup = {
	part: Part,
	label: TextLabel,
	born: number,
	base: Vector3,
	active: boolean,
}

type Slash = {
	part: Part,
	born: number,
}

local SKILLS: { SkillBind } = {
	{
		input = "Special",
		key = LocalizationKeys.Combat_Special_Btn,
		badge = "Q",
		code = Enum.KeyCode.Q,
		color = Color3.fromRGB(176, 92, 48),
	},
	{
		input = "Skill1",
		key = LocalizationKeys.Combat_Skill1_Btn,
		badge = "E",
		code = Enum.KeyCode.E,
		color = Color3.fromRGB(58, 96, 168),
	},
	{
		input = "Skill2",
		key = LocalizationKeys.Combat_Skill2_Btn,
		badge = "R",
		code = Enum.KeyCode.R,
		color = Color3.fromRGB(96, 64, 148),
	},
}

local HUD = ResponsiveUiRules.COMBAT_HUD
local player = Players.LocalPlayer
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
local weaponType: CombatActionFSM.WeaponType = "Greatsword"
local config: CombatActionFSM.CombatConfig = greatswordConfig
local fsmState = CombatActionFSM.createInitial(nil, os.clock())
local preferredWalkSpeed: number? = nil
local attackHeld = false
local attackDownAt = 0
local chargeArmed = false
local pressConsumed = false
local heldInput: InputObject? = nil
local hitSerial = 0
local consumedHit = -1
local clipSerial = 0
local markerIFrame = false
local steppedIFrame = false
local shownIFrame = false
local idleLatched = false
local iframeHighlight: Highlight? = nil
local activeTrack: AnimationTrack? = nil
local markerConns: { RBXScriptConnection } = {}
local combatAction: RemoteEvent? = nil
local animationCache: { [string]: Animation } = {}
local textSignature = ""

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

local function findOwnDummy(): BasePart?
	local lobby = Workspace:FindFirstChild("WildHunterLobby")
	if lobby == nil then
		return nil
	end
	for _, child in lobby:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == player.UserId then
			local dummy = child:FindFirstChild("TrainingDummy")
			if dummy ~= nil then
				local rootPart = dummy:FindFirstChild("HumanoidRootPart")
				if rootPart ~= nil and rootPart:IsA("BasePart") then
					return rootPart
				end
			end
		end
	end
	return nil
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

local function aimContext(root: BasePart?): ({ SoftAimRules.AimTarget }, CombatActionFSM.AimConfig)
	local targets: { SoftAimRules.AimTarget } = {}
	local origin = { x = 0, z = 0 }
	if root ~= nil then
		origin = { x = root.Position.X, z = root.Position.Z }
	end
	local dummy = findOwnDummy()
	if dummy ~= nil then
		table.insert(targets, {
			id = "TrainingDummy",
			pos = { x = dummy.Position.X, z = dummy.Position.Z },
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

local slashes: { Slash } = {}
local popups: { Popup } = {}

local function spawnSlash(origin: Vector3, direction: Vector3)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-4 then
		flat = Vector3.new(0, 0, -1)
	else
		flat = flat.Unit
	end
	while #slashes >= 8 do
		local old = table.remove(slashes, 1)
		if old ~= nil then
			old.part:Destroy()
		end
	end
	local part = Instance.new("Part")
	part.Name = "SlashVfx"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(255, 228, 170)
	part.Transparency = 0.2
	part.Size = Vector3.new(4.8, 0.22, 1.4)
	part.CFrame = CFrame.lookAt(origin + Vector3.new(0, 1.5, 0) + flat * 3, origin + Vector3.new(0, 1.5, 0) + flat * 8)
	part.Parent = fxFolder
	table.insert(slashes, { part = part, born = os.clock() })
end

local function makePopup(): Popup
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
	gui.AlwaysOnTop = false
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
	label.TextColor3 = Color3.fromRGB(255, 248, 236)
	label.TextStrokeTransparency = 0.35
	label.AutoLocalize = false
	label.Parent = gui

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 36
	constraint.MinTextSize = 20
	constraint.Parent = label

	return {
		part = part,
		label = label,
		born = 0,
		base = Vector3.zero,
		active = false,
	}
end

for _ = 1, 12 do
	table.insert(popups, makePopup())
end

local function acquirePopup(): Popup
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

local function showDamage(position: Vector3, amount: number, crit: boolean)
	local popup = acquirePopup()
	popup.active = true
	popup.born = os.clock()
	popup.base = position
	popup.part.Position = position
	popup.label.Text = tostring(math.floor(amount + 0.5))
	popup.label.TextColor3 = if crit then Color3.fromRGB(255, 210, 90) else Color3.fromRGB(255, 248, 236)
	popup.label.TextTransparency = 0
	popup.part.Parent = fxFolder
end

local function updateFx(now: number)
	for index = #slashes, 1, -1 do
		local slash = slashes[index]
		local age = now - slash.born
		if age >= SLASH_LIFE or slash.part.Parent == nil then
			slash.part:Destroy()
			table.remove(slashes, index)
		else
			slash.part.Transparency = 0.2 + (age / SLASH_LIFE) * 0.8
		end
	end
	for _, popup in popups do
		if popup.active then
			local alpha = (now - popup.born) / POPUP_LIFE
			if alpha >= 1 then
				popup.active = false
				popup.part.Parent = nil
			else
				popup.part.Position = popup.base + Vector3.new(0, alpha * 2.2, 0)
				popup.label.TextTransparency = math.clamp((alpha - 0.55) / 0.45, 0, 1)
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

local function stopTrack()
	for _, connection in markerConns do
		connection:Disconnect()
	end
	table.clear(markerConns)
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

local function resolveAnimation(clipName: string): Animation?
	if clipName == "" then
		return nil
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
local submit: (inputType: CombatActionFSM.InputType) -> ()
local onHitWindow: (slot: CombatActionFSM.MoveSlot) -> ()
local playClip: (clipName: string, slot: CombatActionFSM.MoveSlot?) -> boolean

onHitWindow = function(slot: CombatActionFSM.MoveSlot)
	if consumedHit == hitSerial then
		return
	end
	consumedHit = hitSerial
	player:SetAttribute("CombatHitActive", true)
	local _, root = currentBody()
	local dummy = findOwnDummy()
	if root == nil or dummy == nil or not withinReach(root.Position, dummy.Position) then
		return
	end
	fsmState = CombatActionFSM.applyGaugeOnHit(fsmState, config, slot)
	local facing = fsmState.facing
	spawnSlash(root.Position, Vector3.new(facing.x, 0, facing.z))
	local action = combatAction
	if action ~= nil then
		action:FireServer("HitDummy", { moveSlot = slot })
	end
end

local function onMarker(name: string, slot: CombatActionFSM.MoveSlot?, serial: number)
	if serial ~= clipSerial then
		return
	end
	if name == "HitStart" and slot ~= nil then
		onHitWindow(slot)
	elseif name == "HitEnd" then
		player:SetAttribute("CombatHitActive", false)
	elseif name == "IFrameStart" then
		markerIFrame = true
	elseif name == "IFrameEnd" then
		markerIFrame = false
	elseif name == "ComboWindow" then
		player:SetAttribute("CombatComboReady", true)
	elseif name == "DodgeCancel" then
		player:SetAttribute("CombatDodgeReady", true)
	end
end

playClip = function(clipName: string, slot: CombatActionFSM.MoveSlot?): boolean
	stopTrack()
	clipSerial += 1
	local serial = clipSerial
	local animation = resolveAnimation(clipName)
	local animator = currentAnimator()
	if animation == nil or animator == nil then
		return false
	end
	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok or track == nil then
		return false
	end
	activeTrack = track
	for _, name in MARKER_NAMES do
		local connection = track:GetMarkerReachedSignal(name):Connect(function()
			onMarker(name, slot, serial)
		end)
		table.insert(markerConns, connection)
	end
	track:Play(0.05, 1, 1)
	return true
end

processEvents = function(events: { string }, slotAtStart: CombatActionFSM.MoveSlot?)
	local slotNow = slotAtStart
	for _, eventName in events do
		if string.sub(eventName, 1, 12) == "MoveStarted:" then
			local slotName = string.sub(eventName, 13)
			local move = config.moves[slotName :: CombatActionFSM.MoveSlot]
			if move ~= nil and move.moveSlot == slotName then
				slotNow = move.moveSlot
				hitSerial += 1
				playClip(move.animClipName, move.moveSlot)
			end
		elseif eventName == "HitStart" then
			if slotNow ~= nil then
				onHitWindow(slotNow)
			end
		elseif eventName == "DodgeStarted" then
			playClip("Player_" .. weaponType .. "_Dodge_Forward", nil)
		end
	end
end

submit = function(inputType: CombatActionFSM.InputType)
	local _, root = currentBody()
	local targets, aimConfig = aimContext(root)
	local slotAtStart = fsmState.activeMove
	local nextState, events =
		CombatActionFSM.submitInput(fsmState, config, inputType, desiredDirection(root), targets, aimConfig)
	fsmState = nextState
	processEvents(events, slotAtStart)
end

local function submitDodge()
	attackHeld = false
	chargeArmed = false
	pressConsumed = false
	heldInput = nil
	if fsmState.phase == "Charging" then
		submit("ChargeCancel")
	end
	submit("Dodge")
end

local function beginAttack()
	if attackHeld or fsmState.phase == "Charging" then
		return
	end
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
	if not attackHeld then
		pressConsumed = false
		return
	end
	attackHeld = false
	heldInput = nil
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
	local facing = fsmState.facing
	fsmState = CombatActionFSM.createInitial(facing, os.clock())
	attackHeld = false
	chargeArmed = false
	pressConsumed = false
	heldInput = nil
	stopTrack()
	textSignature = ""
end

local function setIFrameVisual(active: boolean)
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
		created.FillColor = Color3.fromRGB(120, 210, 255)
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
	if preferredWalkSpeed == nil and humanoid.WalkSpeed > 1 then
		preferredWalkSpeed = humanoid.WalkSpeed
	end
	if stepped.canFreeMove then
		humanoid.WalkSpeed = preferredWalkSpeed or 16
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
		root.AssemblyLinearVelocity =
			Vector3.new(stepped.displacement.x / dt, root.AssemblyLinearVelocity.Y, stepped.displacement.z / dt)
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

local function fireAction(action: string, payload: { [string]: any })
	combatAction:FireServer(action, payload)
end

local canvas = ResponsiveCanvas.create(playerGui, "WildHunterCombatHud", {
	displayOrder = 21,
	resetOnSpawn = false,
	replaceExisting = true,
})
local root = canvas.root
local keyBadges: { TextLabel } = {}

local function addCorner(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: Instance, color: Color3)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 1.5
	stroke.Transparency = 0.35
	stroke.Parent = parent
end

local function addBadge(parent: Instance, text: string): TextLabel
	local badge = Instance.new("TextLabel")
	badge.Name = "KeyBadge"
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.Position = UDim2.new(1, -4, 0, 4)
	badge.Size = UDim2.fromOffset(40, 20)
	badge.BackgroundColor3 = Color3.fromRGB(16, 14, 12)
	badge.BackgroundTransparency = 0.2
	badge.Font = Enum.Font.GothamBold
	badge.Text = text
	badge.TextColor3 = Color3.fromRGB(255, 236, 196)
	badge.Visible = InputMode.get() == "Keyboard"
	badge.ZIndex = 3
	ResponsiveCanvas.fitText(badge, 20, 20)
	badge.Parent = parent
	addCorner(badge, 6)
	table.insert(keyBadges, badge)
	return badge
end

local hotbar = Instance.new("Frame")
hotbar.Name = "BottomHotbar"
hotbar.AnchorPoint = Vector2.new(0.5, 1)
hotbar.Position = UDim2.new(0.5, 0, 1, -HUD.bottomMargin)
hotbar.Size = UDim2.fromOffset(HUD.hotbarWidth, HUD.hotbarHeight)
hotbar.BackgroundColor3 = Color3.fromRGB(24, 20, 17)
hotbar.BackgroundTransparency = 0.12
hotbar.BorderSizePixel = 0
hotbar.Active = false
hotbar.ZIndex = 2
hotbar.Parent = root
addCorner(hotbar, 16)
addStroke(hotbar, Color3.fromRGB(214, 176, 96))

local weaponCaption = Instance.new("TextLabel")
weaponCaption.Name = "WeaponCaption"
weaponCaption.BackgroundTransparency = 1
weaponCaption.Position = UDim2.fromOffset(12, 6)
weaponCaption.Size = UDim2.fromOffset(240, 24)
weaponCaption.Font = Enum.Font.GothamBold
weaponCaption.TextXAlignment = Enum.TextXAlignment.Left
weaponCaption.TextColor3 = Color3.fromRGB(255, 236, 196)
weaponCaption.Text = ""
ResponsiveCanvas.fitText(weaponCaption, 20, 20)
weaponCaption.Parent = hotbar

local gaugeLabel = Instance.new("TextLabel")
gaugeLabel.Name = "GaugeLabel"
gaugeLabel.BackgroundTransparency = 1
gaugeLabel.Position = UDim2.fromOffset(260, 6)
gaugeLabel.Size = UDim2.fromOffset(200, 24)
gaugeLabel.Font = Enum.Font.GothamBold
gaugeLabel.TextXAlignment = Enum.TextXAlignment.Left
gaugeLabel.TextColor3 = Color3.fromRGB(255, 214, 140)
gaugeLabel.Text = ""
ResponsiveCanvas.fitText(gaugeLabel, 20, 20)
gaugeLabel.Parent = hotbar
addBadge(gaugeLabel, "LMB")

local chargeLabel = Instance.new("TextLabel")
chargeLabel.Name = "ChargeLabel"
chargeLabel.BackgroundTransparency = 1
chargeLabel.Position = UDim2.fromOffset(470, 6)
chargeLabel.Size = UDim2.fromOffset(198, 24)
chargeLabel.Font = Enum.Font.GothamBold
chargeLabel.TextXAlignment = Enum.TextXAlignment.Right
chargeLabel.TextColor3 = Color3.fromRGB(186, 220, 255)
chargeLabel.Text = ""
chargeLabel.Visible = false
ResponsiveCanvas.fitText(chargeLabel, 20, 20)
chargeLabel.Parent = hotbar
addBadge(chargeLabel, "Space")

local function makeBar(name: string, y: number, height: number, color: Color3): Frame
	local background = Instance.new("Frame")
	background.Name = name
	background.Position = UDim2.fromOffset(12, y)
	background.Size = UDim2.fromOffset(HUD.hotbarWidth - 24, height)
	background.BackgroundColor3 = Color3.fromRGB(12, 10, 9)
	background.BackgroundTransparency = 0.15
	background.BorderSizePixel = 0
	background.Active = false
	background.Parent = hotbar
	addCorner(background, 6)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Active = false
	fill.Parent = background
	addCorner(fill, 6)
	return fill
end

local gaugeFill = makeBar("GaugeBar", 34, 16, Color3.fromRGB(255, 186, 72))
local chargeFill = makeBar("ChargeBar", 54, 10, Color3.fromRGB(120, 198, 255))

type WeaponChip = {
	weaponType: CombatActionFSM.WeaponType,
	button: TextButton,
}

local chips: { WeaponChip } = {}
local chipWidth = 88
local chipGap = 6
local chipRowWidth = #WEAPONS * chipWidth + #SKILLS * chipWidth + (#WEAPONS + #SKILLS - 1) * chipGap
local chipStart = math.floor((HUD.hotbarWidth - chipRowWidth) / 2)

local function styleButton(button: TextButton, color: Color3)
	button.BackgroundColor3 = color
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = Color3.fromRGB(255, 246, 224)
	button.AutoButtonColor = true
	button.Text = ""
	ResponsiveCanvas.fitText(button, 22, 20)
	addCorner(button, 10)
	addStroke(button, Color3.fromRGB(255, 236, 196))
end

for index, weaponName in WEAPONS do
	local button = Instance.new("TextButton")
	button.Name = weaponName
	button.Position = UDim2.fromOffset(chipStart + (index - 1) * (chipWidth + chipGap), 68)
	button.Size = UDim2.fromOffset(chipWidth, 40)
	styleButton(button, Color3.fromRGB(48, 36, 28))
	button.Parent = hotbar
	addBadge(button, WEAPON_BADGES[index])
	local captured = weaponName
	button.Activated:Connect(function()
		switchWeapon(captured)
		fireAction("SwitchWeapon", { weaponType = captured })
	end)
	table.insert(chips, { weaponType = weaponName, button = button })
end

type SkillButton = {
	input: CombatActionFSM.InputType,
	key: string,
	button: TextButton,
	base: Color3,
}

local skillButtons: { SkillButton } = {}
for index, skill in SKILLS do
	local button = Instance.new("TextButton")
	button.Name = skill.input
	button.Position = UDim2.fromOffset(chipStart + (#WEAPONS + index - 1) * (chipWidth + chipGap), 68)
	button.Size = UDim2.fromOffset(chipWidth, 40)
	styleButton(button, skill.color)
	button.Parent = hotbar
	addBadge(button, skill.badge)
	local captured = skill.input
	button.Activated:Connect(function()
		submit(captured)
	end)
	table.insert(skillButtons, { input = skill.input, key = skill.key, button = button, base = skill.color })
end

local touchPad = Instance.new("Frame")
touchPad.Name = "TouchCombatPad"
touchPad.AnchorPoint = Vector2.new(1, 1)
touchPad.Position = UDim2.new(1, -HUD.touchPadMarginX, 1, -HUD.touchPadMarginY)
touchPad.Size = UDim2.fromOffset(HUD.touchPadWidth, HUD.touchPadHeight)
touchPad.BackgroundTransparency = 1
touchPad.BorderSizePixel = 0
touchPad.Active = false
touchPad.Visible = InputMode.get() == "Touch"
touchPad.ZIndex = 4
touchPad.Parent = root

local function makeTouchButton(name: string, position: UDim2, size: Vector2, color: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = position
	button.Size = UDim2.fromOffset(size.X, size.Y)
	button.ZIndex = 5
	styleButton(button, color)
	button.Parent = touchPad
	return button
end

local attackButton =
	makeTouchButton("Attack", UDim2.new(1, -8, 1, -8), Vector2.new(112, 112), Color3.fromRGB(176, 64, 48))
local dodgeButton =
	makeTouchButton("Dodge", UDim2.new(1, -128, 1, -8), Vector2.new(88, 88), Color3.fromRGB(48, 112, 168))
local touchSpecial = makeTouchButton("TouchSpecial", UDim2.new(1, -16, 1, -128), Vector2.new(76, 76), SKILLS[1].color)
local touchSkill1 = makeTouchButton("TouchSkill1", UDim2.new(1, -100, 1, -136), Vector2.new(76, 76), SKILLS[2].color)
local touchSkill2 = makeTouchButton("TouchSkill2", UDim2.new(1, -184, 1, -96), Vector2.new(76, 76), SKILLS[3].color)

local function isPointer(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end

attackButton.InputBegan:Connect(function(input: InputObject)
	if isPointer(input) then
		heldInput = input
		beginAttack()
	end
end)
attackButton.InputEnded:Connect(function(input: InputObject)
	if heldInput ~= nil and input == heldInput then
		releaseAttack()
	end
end)
dodgeButton.Activated:Connect(function()
	submitDodge()
	if fsmState.phase == "Dodging" then
		fireAction("Dodge", {})
	end
end)
touchSpecial.Activated:Connect(function()
	submit("Special")
end)
touchSkill1.Activated:Connect(function()
	submit("Skill1")
end)
touchSkill2.Activated:Connect(function()
	submit("Skill2")
end)

local function paintCooldown(button: TextButton, ratio: number, base: Color3)
	if ratio > 0 then
		button.BackgroundColor3 = base:Lerp(Color3.fromRGB(18, 14, 12), math.clamp(ratio, 0, 1))
	else
		button.BackgroundColor3 = base
	end
end

local function remainRatio(readyAt: number, duration: number): number
	if duration <= 0 then
		return 0
	end
	local remain = readyAt - fsmState.now
	if remain <= 0 then
		return 0
	end
	return math.clamp(remain / duration, 0, 1)
end

local function updateHud()
	local maxGauge = config.gaugeMax
	local gaugeRatio = if maxGauge > 0 then math.clamp(fsmState.combatGauge / maxGauge, 0, 1) else 0
	gaugeFill.Size = UDim2.fromScale(gaugeRatio, 1)
	local chargeMove = config.moves.Charge2
	local chargeGoal = if chargeMove ~= nil
		then math.max(chargeMove.chargeSec * config.modifiers.chargeTimeMult, 0.05)
		else 1
	local chargeRatio = if fsmState.phase == "Charging"
		then math.clamp(fsmState.chargeElapsed / chargeGoal, 0, 1)
		else 0
	chargeFill.Size = UDim2.fromScale(chargeRatio, 1)
	chargeLabel.Visible = fsmState.phase == "Charging"

	for _, chip in chips do
		local selected = chip.weaponType == weaponType
		chip.button.BackgroundColor3 = if selected then Color3.fromRGB(92, 68, 36) else Color3.fromRGB(48, 36, 28)
	end
	local skill1 = config.moves.Skill1
	local skill2 = config.moves.Skill2
	for _, skill in skillButtons do
		local ratio = 0
		if skill.input == "Skill1" and skill1 ~= nil then
			ratio = remainRatio(fsmState.skill1CooldownEnd, skill1.cooldownSec)
		elseif skill.input == "Skill2" and skill2 ~= nil then
			ratio = remainRatio(fsmState.skill2CooldownEnd, skill2.cooldownSec)
		end
		paintCooldown(skill.button, ratio, skill.base)
	end
	paintCooldown(
		dodgeButton,
		remainRatio(fsmState.dodgeCooldownEnd, config.baseDodgeCooldownSec),
		Color3.fromRGB(48, 112, 168)
	)

	local signature = weaponType .. "|" .. tostring(math.floor(fsmState.combatGauge + 0.5)) .. "|" .. fsmState.phase
	if signature == textSignature then
		return
	end
	textSignature = signature
	weaponCaption.Text = Localization.getText(LocalizationKeys.Combat_WeaponSwitch_Btn)
		.. "  "
		.. Localization.getText(WEAPON_KEYS[weaponType])
	gaugeLabel.Text = Localization.getText(LocalizationKeys.Combat_Gauge_Label, nil, {
		current = math.floor(fsmState.combatGauge + 0.5),
		max = math.floor(maxGauge + 0.5),
	})
	chargeLabel.Text = Localization.getText(LocalizationKeys.Combat_Charge_Label)
	for _, chip in chips do
		chip.button.Text = Localization.getText(WEAPON_KEYS[chip.weaponType])
	end
	for _, skill in skillButtons do
		skill.button.Text = Localization.getText(skill.key)
	end
	attackButton.Text = Localization.getText(LocalizationKeys.Combat_Attack_Btn)
	dodgeButton.Text = Localization.getText(LocalizationKeys.Combat_Dodge_Btn)
	touchSpecial.Text = Localization.getText(LocalizationKeys.Combat_Special_Btn)
	touchSkill1.Text = Localization.getText(LocalizationKeys.Combat_Skill1_Btn)
	touchSkill2.Text = Localization.getText(LocalizationKeys.Combat_Skill2_Btn)
end

local function applyInputMode(mode: InputMode.Mode)
	touchPad.Visible = mode == "Touch"
	local showKeys = mode == "Keyboard"
	for _, badge in keyBadges do
		badge.Visible = showKeys
	end
end

InputMode.onChanged(applyInputMode)
updateHud()

local function onHitBroadcast(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local body = payload :: { [string]: any }
	if body.evaded == true then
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
	showDamage(position, damage, body.isCritical == true)
	if body.attackerUserId ~= player.UserId then
		spawnSlash(position, Vector3.new(readFinite(body.fx) or 0, 0, readFinite(body.fz) or -1))
	end
end

combatHits.OnClientEvent:Connect(onHitBroadcast)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed or UserInputService:GetFocusedTextBox() ~= nil then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		heldInput = input
		beginAttack()
		return
	end
	if input.KeyCode == Enum.KeyCode.Q then
		submit("Special")
	elseif input.KeyCode == Enum.KeyCode.E then
		submit("Skill1")
	elseif input.KeyCode == Enum.KeyCode.R then
		submit("Skill2")
	else
		for index, code in WEAPON_KEYS_CODES do
			if input.KeyCode == code then
				local nextWeapon = WEAPONS[index]
				switchWeapon(nextWeapon)
				fireAction("SwitchWeapon", { weaponType = nextWeapon })
				return
			end
		end
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or (heldInput ~= nil and input == heldInput) then
		releaseAttack()
	end
end)

ContextActionService:BindActionAtPriority(
	"WildHunterCombatDodge",
	function(_actionName: string, state: Enum.UserInputState, _input: InputObject)
		if UserInputService:GetFocusedTextBox() ~= nil then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			submitDodge()
			if fsmState.phase == "Dodging" then
				fireAction("Dodge", {})
			end
		end
		return Enum.ContextActionResult.Sink
	end,
	false,
	Enum.ContextActionPriority.High.Value,
	Enum.KeyCode.Space
)

player.CharacterAdded:Connect(function()
	preferredWalkSpeed = nil
	stopTrack()
	markerIFrame = false
	shownIFrame = false
	if iframeHighlight ~= nil then
		iframeHighlight:Destroy()
		iframeHighlight = nil
	end
end)

RunService.RenderStepped:Connect(function(dt: number)
	if dt ~= dt or dt < 0 then
		dt = 0
	elseif dt > 0.1 then
		dt = 0.1
	end
	local humanoid, rootPart = currentBody()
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
	if attackHeld and not chargeArmed and not pressConsumed and fsmState.phase == "Idle" then
		if os.clock() - attackDownAt >= HOLD_SEC then
			submit("ChargeStart")
			chargeArmed = fsmState.phase == "Charging"
		end
	end
	local slotAtStart = fsmState.activeMove
	local targets, aimConfig = aimContext(rootPart)
	local stepped = CombatActionFSM.step(fsmState, config, dt, targets, aimConfig)
	fsmState = stepped.state
	processEvents(stepped.events, slotAtStart)
	steppedIFrame = stepped.hasIFrame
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
	local iframe = markerIFrame or steppedIFrame
	if iframe ~= shownIFrame then
		shownIFrame = iframe
		setIFrameVisual(iframe)
	end
	applyMovement(humanoid, rootPart, stepped, dt)
	updateHud()
	updateFx(os.clock())
end)
