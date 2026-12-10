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
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local CombatActionFSM = require(ReplicatedStorage.Shared.Rules.CombatActionFSM)
local CombatCcRules = require(ReplicatedStorage.Shared.Rules.CombatCcRules)
local CombatFeelRules = require(ReplicatedStorage.Shared.Rules.CombatFeelRules)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local SoftAimRules = require(ReplicatedStorage.Shared.Rules.SoftAimRules)
local CameraShakeDriver = require(script.Parent.Systems.CameraShakeDriver)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local SoundManager = require(script.Parent.Systems.SoundManager)
local UITheme = require(script.Parent.UI.UITheme)
local PopButton = require(script.Parent.UI.Components.PopButton)
local ProgressBar = require(script.Parent.UI.Components.ProgressBar)

local HOLD_SEC = 0.18
local BOSS_BODY_RADIUS = 8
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
	variant: UIThemeTokens.ButtonVariant,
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

local TEXT_COLOR = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
local GOLD_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentGold)
local CYAN_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentCyan)
local AMBER_COLOR = Color3.fromRGB(245, 158, 11)
local CRIMSON_COLOR = Color3.fromRGB(239, 68, 68)
local CHARGE_FLASH_SEC = 0.14
local DARK_COLOR = UITheme.color(UIThemeTokens.COLORS.StrokeDark)
local INSET_COLOR = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)

local SKILLS: { SkillBind } = {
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
local superArmorHighlight: Highlight? = nil
local shownSuperArmor = false
local flashHighlight: Highlight? = nil
local flashUntil = 0
local ccState = CombatCcRules.createNone()
local ccGroundY = 0
local activeTrack: AnimationTrack? = nil
local activeAttackClip = false
local hitstopUntil = 0
local hitstopActive = false
local markerConns: { RBXScriptConnection } = {}
local combatAction: RemoteEvent? = nil
local animationCache: { [string]: Animation } = {}
local textSignature = ""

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
		local boss = floorModel:FindFirstChild("Boss_AshWyvern")
		if boss ~= nil and boss:IsA("Model") and boss:GetAttribute("Alive") ~= false then
			local bossRoot = boss.PrimaryPart or boss:FindFirstChild("HumanoidRootPart")
			if bossRoot ~= nil and bossRoot:IsA("BasePart") then
				local dy = math.abs(bossRoot.Position.Y - rootPos.Y)
				if dy <= bestDy then
					bestDy = dy
					bestModel = boss
					bestRoot = bossRoot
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

local function nearestBreakPart(boss: Model, rootPos: Vector3): (BasePart?, string?)
	local best: BasePart? = nil
	local bestId: string? = nil
	local bestDist = math.huge
	for _, descendant in boss:GetDescendants() do
		if descendant:IsA("BasePart") then
			local partId = descendant:GetAttribute("BreakPartId")
			if type(partId) == "string" then
				local dist = flatDistance(rootPos, descendant.Position)
				if dist < bestDist then
					bestDist = dist
					best = descendant
					bestId = partId
				end
			end
		end
	end
	return best, bestId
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
	part.Color = GOLD_COLOR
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
	label.TextColor3 = TEXT_COLOR
	label.TextStrokeTransparency = 1
	label.AutoLocalize = false
	UITheme.applyStroke(label, DARK_COLOR, UIThemeTokens.STROKES.text, 0)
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
	popup.label.TextColor3 = if crit then GOLD_COLOR else TEXT_COLOR
	popup.label.TextTransparency = 0
	popup.part.Parent = fxFolder
end

local function showTextPopup(position: Vector3, text: string, color: Color3)
	local popup = acquirePopup()
	popup.active = true
	popup.born = os.clock()
	popup.base = position
	popup.part.Position = position
	popup.label.Text = text
	popup.label.TextColor3 = color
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
	activeAttackClip = false
	hitstopActive = false
	hitstopUntil = 0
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
	if isCarryingCage() or consumedHit == hitSerial then
		return
	end
	consumedHit = hitSerial
	player:SetAttribute("CombatHitActive", true)
	local _, root = currentBody()
	if root == nil then
		return
	end
	fsmState = CombatActionFSM.applyGaugeOnHit(fsmState, config, slot)
	local facing = fsmState.facing
	spawnSlash(root.Position, Vector3.new(facing.x, 0, facing.z))
	local action = combatAction
	if action == nil then
		return
	end
	local chargeDamageMult = fsmState.lastChargeDamageMult
	local boss, bossRoot = findLiveBoss(root.Position)
	if boss ~= nil and bossRoot ~= nil then
		local reach = CombatTableLoader.reachFor(weaponType) + BOSS_BODY_RADIUS
		local part, partId = nearestBreakPart(boss, root.Position)
		local struckPart = part ~= nil and flatDistance(root.Position, part.Position) <= reach
		if struckPart or flatDistance(root.Position, bossRoot.Position) <= reach then
			local payload: { [string]: any } = { moveSlot = slot, chargeDamageMult = chargeDamageMult }
			if struckPart and partId ~= nil then
				payload.partId = partId
			end
			action:FireServer("HitBoss", payload)
			return
		end
	end
	local cleave = CombatTableLoader.cleaveSpecFor(weaponType, slot)
	local cleaveReach = cleave.range + 4
	for _, mob in collectLiveFieldMobs(root.Position) do
		local mobRoot = mob.PrimaryPart or mob:FindFirstChild("HumanoidRootPart")
		if mobRoot ~= nil and mobRoot:IsA("BasePart") then
			local dx = root.Position.X - mobRoot.Position.X
			local dz = root.Position.Z - mobRoot.Position.Z
			if dx * dx + dz * dz <= cleaveReach * cleaveReach then
				action:FireServer("HitMobs", {
					moveSlot = slot,
					dirX = facing.x,
					dirZ = facing.z,
					chargeDamageMult = chargeDamageMult,
				})
				return
			end
		end
	end
	local pvpReach = CombatTableLoader.reachFor(weaponType) + 4
	local nearest: LobbyPvpCandidate? = nil
	local nearestDist = math.huge
	for _, entry in collectLobbyPvpTargets(root.Position) do
		local dx = root.Position.X - entry.root.Position.X
		local dz = root.Position.Z - entry.root.Position.Z
		local distSq = dx * dx + dz * dz
		if distSq <= pvpReach * pvpReach + 1e-4 and distSq < nearestDist then
			nearest = entry
			nearestDist = distSq
		end
	end
	if nearest ~= nil then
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
		action:FireServer("HitDummy", { moveSlot = slot, chargeDamageMult = chargeDamageMult })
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
	activeAttackClip = slot ~= nil
	for _, name in MARKER_NAMES do
		local connection = track:GetMarkerReachedSignal(name):Connect(function()
			onMarker(name, slot, serial)
		end)
		table.insert(markerConns, connection)
	end
	track:Play(0.05, 1, 1)
	return true
end

local function ensureHighlight(existing: Highlight?, name: string, fill: Color3, fillTransparency: number): Highlight?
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
	created.OutlineColor = DARK_COLOR
	created.FillTransparency = fillTransparency
	created.OutlineTransparency = 0.15
	created.Enabled = false
	created.Parent = character
	return created
end

local function setSuperArmorVisual(active: boolean)
	if not active then
		if superArmorHighlight ~= nil then
			superArmorHighlight.Enabled = false
		end
		return
	end
	superArmorHighlight = ensureHighlight(superArmorHighlight, "CombatSuperArmor", AMBER_COLOR, 0.6)
	if superArmorHighlight ~= nil then
		superArmorHighlight.Enabled = true
	end
end

local function clearFlash()
	flashUntil = 0
	if flashHighlight ~= nil then
		flashHighlight.Enabled = false
	end
end

local function flashCharge(color: Color3)
	if ClientSettingsStore.get().reducedVfx then
		return
	end
	flashHighlight = ensureHighlight(flashHighlight, "CombatChargeFlash", color, 0.35)
	if flashHighlight ~= nil then
		flashHighlight.FillColor = color
		flashHighlight.Enabled = true
		flashUntil = os.clock() + CHARGE_FLASH_SEC
	end
end

local function popupAbovePlayer(text: string, color: Color3)
	if not ClientSettingsStore.get().showDamageText then
		return
	end
	local _, bodyRoot = currentBody()
	if bodyRoot == nil then
		return
	end
	showTextPopup(bodyRoot.Position + Vector3.new(0, 4.2, 0), text, color)
end

processEvents = function(events: { string }, slotAtStart: CombatActionFSM.MoveSlot?)
	local slotNow = slotAtStart
	for _, eventName in events do
		if string.sub(eventName, 1, 12) == "MoveStarted:" and not isCarryingCage() then
			local slotName = string.sub(eventName, 13)
			local move = config.moves[slotName :: CombatActionFSM.MoveSlot]
			if move ~= nil and move.moveSlot == slotName then
				slotNow = move.moveSlot
				hitSerial += 1
				playClip(move.animClipName, move.moveSlot)
				if slotName == "Tackle" then
					local action = combatAction
					if action ~= nil then
						action:FireServer("Tackle", {})
					end
				end
			end
		elseif string.sub(eventName, 1, 12) == "ChargeFlash:" then
			local stage = tonumber(string.sub(eventName, 13)) or 1
			flashCharge(if stage >= 3 then CRIMSON_COLOR elseif stage == 2 then AMBER_COLOR else GOLD_COLOR)
			SoundManager.playCue("UiClick", { volumeMult = 0.5 + 0.25 * math.clamp(stage, 1, 3) })
		elseif eventName == "ChargeOvercharged" then
			flashCharge(CRIMSON_COLOR)
		elseif eventName == "ChargeCancelled" then
			-- Releasing the charge for a Tackle chains back into Charging if LMB is still held.
			chargeArmed = false
		elseif eventName == "SuperArmorStart" then
			popupAbovePlayer(Localization.getText(LocalizationKeys.Combat_SuperArmor_Popup), AMBER_COLOR)
			setSuperArmorVisual(true)
		elseif eventName == "SuperArmorEnd" then
			setSuperArmorVisual(false)
		elseif eventName == "HitStart" then
			if slotNow ~= nil then
				onHitWindow(slotNow)
			end
		elseif eventName == "DodgeStarted" then
			SoundManager.playCue("Dodge")
			playClip("Player_" .. weaponType .. "_Dodge_Forward", nil)
			local action = combatAction
			if action ~= nil then
				action:FireServer("Dodge", {})
			end
		end
	end
end

submit = function(inputType: CombatActionFSM.InputType)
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
		fsmState.movedDistInPhase = 0
		fsmState.hasSuperArmor = false
		fsmState.superArmorDmgMult = 1
		fsmState.chargeStep = 0
		idleLatched = false
	end
	setSuperArmorVisual(false)
	clearFlash()
	if activeAttackClip then
		clipSerial += 1
		stopTrack()
	end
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
		created.FillColor = CYAN_COLOR
		created.OutlineColor = DARK_COLOR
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
-- Optional: whitebox/legacy servers without CC simply never fire it.
local ccRemoteInstance = remotes:WaitForChild(RemoteNames.PlayerCcEvent, 5)
local ccRemote: RemoteEvent? = if ccRemoteInstance ~= nil and ccRemoteInstance:IsA("RemoteEvent")
	then ccRemoteInstance
	else nil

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
local popHandles: { PopButton.PopButtonHandle } = {}
local shownVariant: { [Frame]: UIThemeTokens.ButtonVariant } = {}
local connections: { RBXScriptConnection } = {}

local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local function ownButton(
	handle: PopButton.PopButtonHandle,
	variant: UIThemeTokens.ButtonVariant
): PopButton.PopButtonHandle
	shownVariant[handle.root] = variant
	table.insert(popHandles, handle)
	return handle
end

local function showVariant(handle: PopButton.PopButtonHandle, variant: UIThemeTokens.ButtonVariant)
	if shownVariant[handle.root] == variant then
		return
	end
	shownVariant[handle.root] = variant
	handle:setVariant(variant)
end

local function addBadge(parent: Instance, text: string): TextLabel
	local badge = Instance.new("TextLabel")
	badge.Name = "KeyBadge"
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.Position = UDim2.new(1, -4, 0, 4)
	badge.Size = UDim2.fromOffset(40, 20)
	badge.BackgroundColor3 = INSET_COLOR
	badge.BorderSizePixel = 0
	badge.Font = Enum.Font.GothamBold
	badge.Text = text
	badge.TextColor3 = GOLD_COLOR
	badge.Visible = InputMode.get() == "Keyboard"
	badge.ZIndex = 3
	ResponsiveCanvas.fitText(badge, 20, 20)
	UITheme.applyCorner(badge, UIThemeTokens.CORNERS.badge)
	local badgeStroke = UITheme.applyStroke(badge, DARK_COLOR, UIThemeTokens.STROKES.text, 0)
	badgeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	badge.Parent = parent
	table.insert(keyBadges, badge)
	return badge
end

local hotbar = Instance.new("Frame")
hotbar.Name = "BottomHotbar"
hotbar.AnchorPoint = Vector2.new(0.5, 1)
hotbar.Position = UDim2.new(0.5, 0, 1, -HUD.bottomMargin)
hotbar.Size = UDim2.fromOffset(HUD.hotbarWidth, HUD.hotbarHeight)
hotbar.BorderSizePixel = 0
hotbar.Active = false
hotbar.ZIndex = 2
hotbar.Parent = root
UITheme.applyPanelStyle(hotbar, {
	corner = UIThemeTokens.CORNERS.panel,
	rimColor = UITheme.color(UIThemeTokens.COLORS.StrokeRim),
})

local function styleHudLabel(
	name: string,
	position: UDim2,
	size: UDim2,
	color: Color3,
	alignX: Enum.TextXAlignment
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Position = position
	label.Size = size
	label.Font = Enum.Font.GothamBold
	label.TextXAlignment = alignX
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = color
	label.Text = ""
	label.ZIndex = 3
	ResponsiveCanvas.fitText(label, 20, 20)
	UITheme.applyStroke(label, DARK_COLOR, UIThemeTokens.STROKES.text, 0)
	label.Parent = hotbar
	return label
end

local weaponCaption = styleHudLabel(
	"WeaponCaption",
	UDim2.fromOffset(12, 6),
	UDim2.fromOffset(240, 24),
	TEXT_COLOR,
	Enum.TextXAlignment.Left
)

local gaugeLabel = styleHudLabel(
	"GaugeLabel",
	UDim2.fromOffset(260, 6),
	UDim2.fromOffset(200, 24),
	CYAN_COLOR,
	Enum.TextXAlignment.Left
)
addBadge(gaugeLabel, "LMB")

local chargeLabel = styleHudLabel(
	"ChargeLabel",
	UDim2.fromOffset(470, 6),
	UDim2.fromOffset(198, 24),
	GOLD_COLOR,
	Enum.TextXAlignment.Right
)
chargeLabel.Visible = false
addBadge(chargeLabel, "Space")

local gaugeBar = ProgressBar.create({
	name = "GaugeBar",
	parent = hotbar,
	position = UDim2.fromOffset(12, 34),
	size = UDim2.fromOffset(HUD.hotbarWidth - 24, 16),
	variant = "CombatGauge",
	initialRatio = 0,
})
local chargeBar = ProgressBar.create({
	name = "ChargeBar",
	parent = hotbar,
	position = UDim2.fromOffset(12, 54),
	size = UDim2.fromOffset(HUD.hotbarWidth - 24, 10),
	variant = "Stun",
	initialRatio = 0,
})

-- Stage markers (Charge1/Charge2) on the 3-stage bar. Charge3 is the bar's goal.
local CHARGE_STAGE_SLOTS: { CombatActionFSM.MoveSlot } = { "Charge1", "Charge2" }
local chargeTicks: { Frame } = {}
for index, _ in CHARGE_STAGE_SLOTS do
	local tick = Instance.new("Frame")
	tick.Name = "ChargeTick" .. tostring(index)
	tick.AnchorPoint = Vector2.new(0.5, 0)
	tick.Size = UDim2.new(0, 3, 1, 0)
	tick.BackgroundColor3 = GOLD_COLOR
	tick.BorderSizePixel = 0
	tick.ZIndex = 4
	tick.Visible = false
	tick.Parent = chargeBar.root
	table.insert(chargeTicks, tick)
end

type WeaponChip = {
	weaponType: CombatActionFSM.WeaponType,
	handle: PopButton.PopButtonHandle,
}

local chips: { WeaponChip } = {}
local chipWidth = 88
local chipGap = 6
local chipRowWidth = #WEAPONS * chipWidth + #SKILLS * chipWidth + (#WEAPONS + #SKILLS - 1) * chipGap
local chipStart = math.floor((HUD.hotbarWidth - chipRowWidth) / 2)

for index, weaponName in WEAPONS do
	local captured = weaponName
	local handle = ownButton(
		PopButton.create({
			name = weaponName,
			parent = hotbar,
			position = UDim2.fromOffset(chipStart + (index - 1) * (chipWidth + chipGap), 68),
			size = UDim2.fromOffset(chipWidth, 40),
			variant = "Neutral",
			maxTextSize = 22,
			minTextSize = 20,
			onActivated = function()
				switchWeapon(captured)
				fireAction("SwitchWeapon", { weaponType = captured })
			end,
		}),
		"Neutral"
	)
	local badgeText = WEAPON_BADGES[index]
	if badgeText ~= nil then
		addBadge(handle.root, badgeText)
	end
	table.insert(chips, { weaponType = weaponName, handle = handle })
end

type SkillButton = {
	input: CombatActionFSM.InputType,
	key: string,
	handle: PopButton.PopButtonHandle,
	variant: UIThemeTokens.ButtonVariant,
}

local skillButtons: { SkillButton } = {}
for index, skill in SKILLS do
	local captured = skill.input
	local handle = ownButton(
		PopButton.create({
			name = skill.input,
			parent = hotbar,
			position = UDim2.fromOffset(chipStart + (#WEAPONS + index - 1) * (chipWidth + chipGap), 68),
			size = UDim2.fromOffset(chipWidth, 40),
			variant = skill.variant,
			maxTextSize = 22,
			minTextSize = 20,
			onActivated = function()
				submit(captured)
			end,
		}),
		skill.variant
	)
	addBadge(handle.root, skill.badge)
	table.insert(skillButtons, {
		input = skill.input,
		key = skill.key,
		handle = handle,
		variant = skill.variant,
	})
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

local function makeTouchButton(
	name: string,
	position: UDim2,
	size: Vector2,
	variant: UIThemeTokens.ButtonVariant,
	onActivated: (() -> ())?
): PopButton.PopButtonHandle
	local handle = ownButton(
		PopButton.create({
			name = name,
			parent = touchPad,
			anchorPoint = Vector2.new(1, 1),
			position = position,
			size = UDim2.fromOffset(size.X, size.Y),
			variant = variant,
			maxTextSize = 22,
			minTextSize = 20,
			onActivated = onActivated,
		}),
		variant
	)
	handle.root.ZIndex = 5
	return handle
end

local attackButton = makeTouchButton("Attack", UDim2.new(1, -8, 1, -8), Vector2.new(112, 112), "Danger", nil)
local dodgeButton = makeTouchButton("Dodge", UDim2.new(1, -128, 1, -8), Vector2.new(88, 88), "Action", function()
	submitDodge()
end)
local touchSpecial = makeTouchButton(
	"TouchSpecial",
	UDim2.new(1, -16, 1, -128),
	Vector2.new(76, 76),
	SKILLS[1].variant,
	function()
		submit("Special")
	end
)
local touchSkill1 = makeTouchButton(
	"TouchSkill1",
	UDim2.new(1, -100, 1, -136),
	Vector2.new(76, 76),
	SKILLS[2].variant,
	function()
		submit("Skill1")
	end
)
local touchSkill2 = makeTouchButton(
	"TouchSkill2",
	UDim2.new(1, -184, 1, -96),
	Vector2.new(76, 76),
	SKILLS[3].variant,
	function()
		submit("Skill2")
	end
)
-- 68x68 at the bottom-left of the pad: clear of Attack, Dodge, Special, Skill1, and Skill2.
local touchTackle = makeTouchButton("TouchTackle", UDim2.new(1, -224, 1, -8), Vector2.new(68, 68), "Action", function()
	submit("Tackle")
end)

local function isPointer(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end

track(attackButton.button.InputBegan:Connect(function(input: InputObject)
	if isPointer(input) then
		beginAttack(input)
	end
end))
track(attackButton.button.InputEnded:Connect(function(input: InputObject)
	if heldInput ~= nil and input == heldInput then
		releaseAttack()
	end
end))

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

local cleaned = false

local function updateHud()
	if cleaned then
		return
	end
	local maxGauge = config.gaugeMax
	local gaugeRatio = if maxGauge > 0 then math.clamp(fsmState.combatGauge / maxGauge, 0, 1) else 0
	gaugeBar:setRatio(gaugeRatio, true)
	local chargeMove = config.moves.Charge3 or config.moves.Charge2
	local chargeMult = config.modifiers.chargeTimeMult
	local chargeGoal = if chargeMove ~= nil then math.max(chargeMove.chargeSec * chargeMult, 0.05) else 1
	local chargeRatio = if fsmState.phase == "Charging"
		then math.clamp(fsmState.chargeElapsed / chargeGoal, 0, 1)
		else 0
	chargeBar:setRatio(chargeRatio, true)
	chargeLabel.Visible = fsmState.phase == "Charging"
	for index, tick in chargeTicks do
		local stageMove = config.moves[CHARGE_STAGE_SLOTS[index]]
		if stageMove ~= nil and chargeMove ~= nil and chargeGoal > 0 then
			tick.Visible = true
			tick.Position = UDim2.fromScale(math.clamp(stageMove.chargeSec * chargeMult / chargeGoal, 0, 1), 0)
		else
			tick.Visible = false
		end
	end
	touchTackle.root.Visible = config.moves.Tackle ~= nil

	for _, chip in chips do
		showVariant(chip.handle, if chip.weaponType == weaponType then "Reward" else "Neutral")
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
		showVariant(skill.handle, if ratio > 0 then "Neutral" else skill.variant)
	end
	local dodgeRatio = remainRatio(fsmState.dodgeCooldownEnd, config.baseDodgeCooldownSec)
	showVariant(dodgeButton, if dodgeRatio > 0 then "Neutral" else "Action")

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
		chip.handle:setText(Localization.getText(WEAPON_KEYS[chip.weaponType]))
	end
	for _, skill in skillButtons do
		skill.handle:setText(Localization.getText(skill.key))
	end
	attackButton:setText(Localization.getText(LocalizationKeys.Combat_Attack_Btn))
	dodgeButton:setText(Localization.getText(LocalizationKeys.Combat_Dodge_Btn))
	touchSpecial:setText(Localization.getText(LocalizationKeys.Combat_Special_Btn))
	touchSkill1:setText(Localization.getText(LocalizationKeys.Combat_Skill1_Btn))
	touchSkill2:setText(Localization.getText(LocalizationKeys.Combat_Skill2_Btn))
	touchTackle:setText(Localization.getText(LocalizationKeys.Combat_Tackle_Btn))
end

local function applyInputMode(mode: InputMode.Mode)
	touchPad.Visible = mode == "Touch"
	local showKeys = mode == "Keyboard"
	for _, badge in keyBadges do
		badge.Visible = showKeys
	end
end

local stopInputMode = InputMode.onChanged(applyInputMode)
updateHud()

local stopLocale = Localization.onChanged(function()
	textSignature = ""
	updateHud()
end)

-- Freezes the active clip plus local FSM/movement stepping for the spec's duration.
local function applyHitstop(hitstop: CombatFeelRules.HitstopSpec)
	if hitstop.durationSec <= 0 then
		return
	end
	local trackPlaying = activeTrack ~= nil and activeTrack.IsPlaying
	if not trackPlaying and fsmState.phase == "Idle" and ccState.phase == "None" then
		return
	end
	if activeTrack ~= nil and trackPlaying then
		activeTrack:AdjustSpeed(hitstop.timeScale)
	end
	hitstopUntil = math.max(hitstopUntil, os.clock() + hitstop.durationSec)
	hitstopActive = true
end

local function triggerHitstop(event: CombatFeelRules.FeedbackEvent)
	applyHitstop(CombatFeelRules.getHitstop(event, ClientSettingsStore.get().reducedVfx))
end

local function triggerShake(event: CombatFeelRules.FeedbackEvent)
	CameraShakeDriver.trigger(event)
end

local function resetCameraOffset(extra: Humanoid?)
	hitstopActive = false
	hitstopUntil = 0
	CameraShakeDriver.reset(extra)
end

local function showEvadePopup(position: Vector3)
	showTextPopup(position, Localization.getText(LocalizationKeys.Combat_Evaded_Popup), CYAN_COLOR)
end

local function onHitBroadcast(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local body = payload :: { [string]: any }
	local settings = ClientSettingsStore.get()
	local isLocalAttacker = body.attackerUserId == player.UserId
	local isLocalDefender = body.targetUserId == player.UserId
	if body.evaded == true then
		local x = readFinite(body.x)
		local y = readFinite(body.y)
		local z = readFinite(body.z)
		if x ~= nil and y ~= nil and z ~= nil and settings.showDamageText then
			showEvadePopup(Vector3.new(x, y, z))
		end
		if isLocalAttacker or isLocalDefender then
			SoundManager.playCue("Evade")
			triggerShake("PvpEvade")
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
	if settings.showDamageText then
		showDamage(position, damage, isCrit)
	end
	if body.attackerUserId ~= player.UserId and not settings.reducedVfx then
		spawnSlash(position, Vector3.new(readFinite(body.fx) or 0, 0, readFinite(body.fz) or -1))
	end
	local event: CombatFeelRules.FeedbackEvent = if isCrit then "CritHit" else "NormalHit"
	local moveSlot = body.moveSlot
	local cue: CombatFeelRules.SfxCueId = if isCrit
		then "HitCrit"
		elseif
			moveSlot == "Charge1"
			or moveSlot == "Charge2"
			or moveSlot == "Charge3"
			or moveSlot == "Special"
		then "HitHeavy"
		else "HitLight"
	SoundManager.playCue(cue, {
		volumeMult = if isLocalAttacker then 1.0 else 0.55,
		position = position,
	})
	if isLocalAttacker then
		-- Per-move feel from the server (HitstopSec / CameraShakePreset); legacy payloads fall back to the event table.
		local moveHitstop = readFinite(body.hitstopSec)
		if moveHitstop ~= nil then
			applyHitstop(CombatFeelRules.getHitstopForSeconds(moveHitstop, settings.reducedVfx))
		else
			triggerHitstop(event)
		end
		if type(body.cameraShakePreset) == "string" then
			CameraShakeDriver.triggerPreset(body.cameraShakePreset)
		else
			triggerShake(event)
		end
	end
	if isLocalDefender then
		triggerShake("PlayerDamaged")
		SoundManager.playCue("PlayerDamaged")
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
	if body.evaded == true then
		popupAbovePlayer(Localization.getText(LocalizationKeys.Combat_Evaded_Popup), CYAN_COLOR)
		SoundManager.playCue("Evade")
		return
	end
	local preset = if type(body.cameraShakePreset) == "string" then body.cameraShakePreset else "Medium"
	local hitstop = CombatFeelRules.getHitstopForSeconds(readFinite(body.hitstopSec), settings.reducedVfx)
	if body.resistedBySuperArmor == true then
		popupAbovePlayer(Localization.getText(LocalizationKeys.Combat_SuperArmor_Popup), AMBER_COLOR)
		CameraShakeDriver.triggerPreset(preset)
		SoundManager.playCue("PlayerDamaged")
		applyHitstop(hitstop)
		return
	end
	CameraShakeDriver.triggerPreset(preset)
	SoundManager.playCue("PlayerDamaged")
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
	})
	if not outcome.interruptedAction then
		return
	end
	ccState = outcome.state
	local _, bodyRoot = currentBody()
	ccGroundY = if bodyRoot ~= nil then bodyRoot.Position.Y else 0
	forceIdleCombat()
	ccClipShown = ccState.animClipName
	playClip(ccClipShown, nil)
	applyHitstop(hitstop)
end

track(combatHits.OnClientEvent:Connect(onHitBroadcast))
if ccRemote ~= nil then
	track(ccRemote.OnClientEvent:Connect(onCcEvent))
end
track(player:GetAttributeChangedSignal("CarryingCage"):Connect(interruptAttackForCarry))

track(UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed or UserInputService:GetFocusedTextBox() ~= nil then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		beginAttack(input)
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		submit("Tackle")
		return
	end
	if input.KeyCode == Enum.KeyCode.C then
		submit("Tackle")
	elseif input.KeyCode == Enum.KeyCode.Q then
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
end))

track(UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or (heldInput ~= nil and input == heldInput) then
		releaseAttack()
	end
end))

ContextActionService:BindActionAtPriority(
	"WildHunterCombatDodge",
	function(_actionName: string, state: Enum.UserInputState, _input: InputObject)
		if not isCarryingCage() and player:GetAttribute("DummyAutoTraining") == true then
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
	Enum.KeyCode.Space
)

track(player.CharacterAdded:Connect(function(character: Model)
	preferredWalkSpeed = nil
	stopTrack()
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
	forceIdleCombat()
	resetCameraOffset(character:FindFirstChildOfClass("Humanoid"))
end))

track(RunService.RenderStepped:Connect(function(dt: number)
	if dt ~= dt or dt < 0 then
		dt = 0
	elseif dt > 0.1 then
		dt = 0.1
	end
	if hitstopActive and os.clock() >= hitstopUntil then
		hitstopActive = false
		if activeTrack ~= nil and activeTrack.IsPlaying then
			activeTrack:AdjustSpeed(1)
		end
	end
	if flashHighlight ~= nil and flashHighlight.Enabled and os.clock() >= flashUntil then
		flashHighlight.Enabled = false
	end
	local humanoid, rootPart = currentBody()
	if hitstopActive then
		-- Hitstop: the clip is slowed above; FSM, CC and movement stepping all freeze until it ends.
		if rootPart ~= nil then
			local velocity = rootPart.AssemblyLinearVelocity
			rootPart.AssemblyLinearVelocity = Vector3.new(0, velocity.Y, 0)
		end
		CameraShakeDriver.step(dt, humanoid)
		updateHud()
		updateFx(os.clock())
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
		local chainingFromTackle = fsmState.phase == "Attacking" and fsmState.activeMove == "Tackle"
		if (fsmState.phase == "Idle" or chainingFromTackle) and os.clock() - attackDownAt >= HOLD_SEC then
			-- Hold LMB -> Tackle -> keep holding: the FSM buffers ChargeStart until the Tackle's combo window.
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
	local iframe = markerIFrame or steppedIFrame or ccState.hasIFrame
	if iframe ~= shownIFrame then
		shownIFrame = iframe
		setIFrameVisual(iframe)
	end
	if stepped.hasSuperArmor ~= shownSuperArmor then
		shownSuperArmor = stepped.hasSuperArmor
		setSuperArmorVisual(shownSuperArmor)
	end
	if ccState.phase ~= "None" then
		local cc = CombatCcRules.step(ccState, dt)
		ccState = cc.state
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
	end
	CameraShakeDriver.step(dt, humanoid)
	updateHud()
	updateFx(os.clock())
end))

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	stopInputMode()
	stopLocale()
	resetCameraOffset(currentBody())
	CameraShakeDriver.cleanup()
	SoundManager.cleanup()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	ContextActionService:UnbindAction("WildHunterCombatDodge")
	stopTrack()
	for _, handle in popHandles do
		handle:destroy()
	end
	table.clear(popHandles)
	gaugeBar:destroy()
	chargeBar:destroy()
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
end

script.Destroying:Connect(cleanup)
