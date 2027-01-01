--!strict
-- Client-only diegetic cues. Server packets own every hit window and hazard.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TelegraphVfxAssets = require(ReplicatedStorage.Core.TelegraphVfxAssets)
local AnimationDriver = require(ReplicatedStorage.Core.AnimationDriver)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local BossCutsceneRules = require(ReplicatedStorage.Shared.Rules.BossCutsceneRules)
local BossGimmickRules = require(ReplicatedStorage.Shared.Rules.BossGimmickRules)
local BossPatternStageRules = require(ReplicatedStorage.Shared.Rules.BossPatternStageRules)
local TelegraphVisualRules = require(ReplicatedStorage.Shared.Rules.TelegraphVisualRules)
local ClientSettingsStore = require(script.Parent.ClientSettingsStore)
local CameraShakeDriver = require(script.Parent.CameraShakeDriver)
local SoundManager = require(script.Parent.SoundManager)
local VfxManager = require(script.Parent.VfxManager)
local BossDebugTelegraphOverlay = require(script.Parent.BossDebugTelegraphOverlay)
local BossGymComedyVfx = require(script.Parent.BossGymComedyVfx)

local BossTelegraphController = {}

local FLASH_LEAD = 0.22
local FOLDER_NAME = "WildHunterBossTelegraphs"
local HEAVY_PATTERNS: { [string]: boolean } = {
	P045 = true,
	P041 = true,
	P010 = true,
	P001_RingDonut = true,
	P001_Cross = true,
	P002 = true,
	P015 = true,
	P036 = true,
	P047 = true,
	P023 = true,
	P030 = true,
	P042 = true,
	P051 = true,
	P056 = true,
	P048 = true,
	P058 = true,
	P055 = true,
	P046 = true,
	P059 = true,
	P044 = true,
	P054 = true,
	P062 = true,
	P038 = true,
	P028 = true,
	P032 = true,
	P034 = true,
	P008 = true,
	P014 = true,
	P022 = true,
	P031 = true,
	P006 = true,
	P025 = true,
	P061 = true,
	P035 = true,
}

type Record = {
	folder: Folder,
	draw: (CFrame, number, number) -> (),
	drawThreat: ((any, CFrame, number, number) -> ())?,
	lockedAt: number?,
	mode: TelegraphVisualRules.TelegraphVisualMode,
	castId: number,
	stageId: number,
	patternCode: string,
	seq: number,
	originX: number,
	originZ: number,
	floorY: number,
	dirX: number,
	dirZ: number,
	targetOriginX: number,
	targetOriginZ: number,
	targetDirX: number,
	targetDirZ: number,
	originRef: string?,
	followBoss: boolean,
	followTargetUserId: number?,
	startServerTime: number,
	hitStartServerTime: number,
	hitEndServerTime: number,
	isHazard: boolean,
	locked: boolean,
	flashed: boolean,
	blastFired: boolean?,
	handedOff: boolean,
	geometry: any,
	defenseTag: string?,
	isSafeArea: boolean,
	ringStartR: number?,
	ringSpeed: number?,
	ringMaxR: number?,
}
local records: { [string]: Record } = {}
local closed: { [string]: boolean } = {}
local connections: { RBXScriptConnection } = {}
local rootFolder: Folder? = nil
local instanceId: string? = nil
local resetSeq = -1
local lastEyeLockCast: string? = nil
local eyeLockSeq = 0
local groggyBreakSeq = 0
local cleanseSeq = 0
local coverWarnSeq = 0
local pillarSmashSeq = 0
local reflectWarnSeq = 0
local prisonTrapSeq = 0
local cloneSnipeSeq = 0
local chainSeparateSeq = 0
local chainStayCloseSeq = 0
local breakSpearSeq = 0
local gazeLookAwaySeq = 0
local gazeLookAtSeq = 0
local enterSafeDomeSeq = 0
local warmthBrazierSeq = 0
local frostPausedSeq = 0
local arcticShrinkSeq = 0
local movingSafeRingSeq = 0
local climaxComboSeq = 0
local frozenSeq = 0
local trackedClones: { [Model]: { animMode: string } } = {}
local trackedMovingRings: { [Model]: boolean } = {}
local trackedBossModels: { [Model]: { lastX: number?, lastZ: number?, lastAt: number? } } = {}
local chillAuras: { [Player]: Folder } = {}
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local blindState = {
	active = false,
	atmosphere = nil :: Atmosphere?,
	colorCorrection = nil :: ColorCorrectionEffect?,
	overlayGui = nil :: ResponsiveCanvas.CanvasHandle?,
	charLight = nil :: PointLight?,
	savedFogEnd = nil :: number?,
	savedFogStart = nil :: number?,
	savedFogColor = nil :: Color3?,
	hiddenAtmospheres = {} :: { { inst: Atmosphere, density: number, haze: number } },
}
local motionTrackers = {
	smoothMovers = {} :: { [Model]: { curX: number, curZ: number, initialized: boolean } },
	frostShrinks = {} :: {
		[Model]: { folder: Folder, ringParts: { BasePart }, outerParts: { BasePart }, segCount: number },
	},
	chainTethers = {} :: { [BasePart]: boolean },
}
local initialized = false
local generation = 0
local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function currentFloor(): number?
	local attr = Players.LocalPlayer:GetAttribute("ActiveDungeonFloor")
	if isFinite(attr) then
		return attr :: number
	end
	return nil
end

local function ensureRoot(): Folder
	local existing = rootFolder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = Workspace
	rootFolder = folder
	return folder
end

local function makePart(
	parent: Instance,
	color: Color3,
	material: Enum.Material,
	transparency: number,
	isWedge: boolean?
): BasePart
	local part: BasePart = if isWedge then Instance.new("WedgePart") else Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Color = color
	part.Material = material
	part.Transparency = transparency
	part.Parent = parent
	return part
end

local function currentReducedVfx(): boolean
	return ClientSettingsStore.get().reducedVfx == true
end

local function normalizeDir2(dx: number, dz: number): (number, number)
	local len = math.sqrt(dx * dx + dz * dz)
	if len <= 1e-6 then
		return 0, 1
	end
	return dx / len, dz / len
end

local function findArenaBossRoot(): BasePart?
	for bossModel in trackedBossModels do
		if bossModel.Parent ~= nil then
			local attr = bossModel:GetAttribute("BossInstanceId")
			if instanceId == nil or attr == nil or attr == instanceId then
				local primary = bossModel.PrimaryPart or bossModel:FindFirstChild("HumanoidRootPart")
				if primary ~= nil and primary:IsA("BasePart") then
					return primary
				end
			end
		end
	end
	return nil
end

local function updateRecordFollow(record: Record, dt: number)
	if record.locked or record.isHazard then
		return
	end
	local goalX = record.targetOriginX
	local goalZ = record.targetOriginZ
	local goalDirX = record.targetDirX
	local goalDirZ = record.targetDirZ
	local hasClientSource = false

	if record.originRef == "TargetPos" and record.followTargetUserId ~= nil then
		local targetPlayer = Players:GetPlayerByUserId(record.followTargetUserId)
		local character = if targetPlayer ~= nil then targetPlayer.Character else nil
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if root ~= nil and root:IsA("BasePart") then
			goalX = root.Position.X
			goalZ = root.Position.Z
			hasClientSource = true
		end
	elseif record.followBoss then
		local bossRoot = findArenaBossRoot()
		if bossRoot ~= nil then
			goalX = bossRoot.Position.X
			goalZ = bossRoot.Position.Z
			hasClientSource = true
			if record.followTargetUserId ~= nil then
				local targetPlayer = Players:GetPlayerByUserId(record.followTargetUserId)
				local character = if targetPlayer ~= nil then targetPlayer.Character else nil
				local targetRoot = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
				if targetRoot ~= nil and targetRoot:IsA("BasePart") then
					local dx = targetRoot.Position.X - goalX
					local dz = targetRoot.Position.Z - goalZ
					if dx * dx + dz * dz > 1e-4 then
						goalDirX, goalDirZ = normalizeDir2(dx, dz)
					end
				end
			else
				local look = bossRoot.CFrame.LookVector
				if look.X * look.X + look.Z * look.Z > 1e-4 then
					goalDirX, goalDirZ = normalizeDir2(look.X, look.Z)
				end
			end
		end
	end

	if not hasClientSource then
		-- Still smoothly interpolate toward latest SnapshotSync target.
		local dx = goalX - record.originX
		local dz = goalZ - record.originZ
		local dDot = goalDirX * record.dirX + goalDirZ * record.dirZ
		if dx * dx + dz * dz < 1e-6 and dDot > 0.99999 then
			return
		end
	end

	local alpha = 1 - math.exp(-22 * math.clamp(dt, 0, 0.1))
	record.originX += (goalX - record.originX) * alpha
	record.originZ += (goalZ - record.originZ) * alpha
	local curAngle = math.atan2(record.dirX, record.dirZ)
	local targetAngle = math.atan2(goalDirX, goalDirZ)
	local diff = ((targetAngle - curAngle + math.pi) % (math.pi * 2)) - math.pi
	local nextAngle = curAngle + diff * alpha
	record.dirX = math.sin(nextAngle)
	record.dirZ = math.cos(nextAngle)
end

local function clearBlindVisual()
	if not blindState.active then
		return
	end
	blindState.active = false
	if blindState.atmosphere ~= nil then
		blindState.atmosphere:Destroy()
		blindState.atmosphere = nil
	end
	if blindState.colorCorrection ~= nil then
		blindState.colorCorrection:Destroy()
		blindState.colorCorrection = nil
	end
	if blindState.overlayGui ~= nil then
		blindState.overlayGui.destroy()
		blindState.overlayGui = nil
	end
	if blindState.charLight ~= nil then
		blindState.charLight:Destroy()
		blindState.charLight = nil
	end
	for _, saved in blindState.hiddenAtmospheres do
		if saved.inst.Parent ~= nil then
			saved.inst.Density = saved.density
			saved.inst.Haze = saved.haze
		end
	end
	table.clear(blindState.hiddenAtmospheres)
	if blindState.savedFogEnd ~= nil then
		Lighting.FogEnd = blindState.savedFogEnd
		blindState.savedFogEnd = nil
	end
	if blindState.savedFogStart ~= nil then
		Lighting.FogStart = blindState.savedFogStart
		blindState.savedFogStart = nil
	end
	if blindState.savedFogColor ~= nil then
		Lighting.FogColor = blindState.savedFogColor
		blindState.savedFogColor = nil
	end
end

local function updateBlindVisual(now: number)
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		clearBlindVisual()
		return
	end
	local untilAttr = localPlayer:GetAttribute("BossBlindUntil")
	local isBlind = isFinite(untilAttr) and now < (untilAttr :: number)
	if not isBlind then
		clearBlindVisual()
		return
	end
	if not blindState.active then
		blindState.active = true
		blindState.savedFogStart = Lighting.FogStart
		blindState.savedFogEnd = Lighting.FogEnd
		blindState.savedFogColor = Lighting.FogColor
		Lighting.FogColor = Color3.fromRGB(16, 14, 24)
		Lighting.FogStart = 10
		Lighting.FogEnd = 48
		table.clear(blindState.hiddenAtmospheres)
		for _, child in Lighting:GetChildren() do
			if child:IsA("Atmosphere") then
				table.insert(blindState.hiddenAtmospheres, {
					inst = child,
					density = child.Density,
					haze = child.Haze,
				})
				child.Density = 0
				child.Haze = 0
			end
		end
		local atm = Instance.new("Atmosphere")
		atm.Name = "BossBlindAtmosphere"
		atm.Density = 0.62
		atm.Offset = 0
		atm.Color = Color3.fromRGB(18, 16, 28)
		atm.Decay = Color3.fromRGB(0, 0, 0)
		atm.Glare = 0
		atm.Haze = 4.5
		atm.Parent = Lighting
		blindState.atmosphere = atm

		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "BossBlindColorCorrection"
		cc.Brightness = -0.18
		cc.Contrast = 0.12
		cc.Saturation = -0.45
		cc.Parent = Lighting
		blindState.colorCorrection = cc

		local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
		if playerGui ~= nil then
			local gui = ResponsiveCanvas.create(playerGui, "BossBlindOverlay", { displayOrder = 18 })
			-- Frame edges darkened to simulate a tight ~3-stud forward vision cone in 3rd person.
			local function addBorder(pos: UDim2, size: UDim2)
				local f = Instance.new("Frame")
				f.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
				f.BackgroundTransparency = 0.48
				f.BorderSizePixel = 0
				f.Position = pos
				f.Size = size
				f.Parent = gui.root
			end
			addBorder(UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.16))
			addBorder(UDim2.fromScale(0, 0.16), UDim2.fromScale(0.18, 0.49))
			addBorder(UDim2.fromScale(0.82, 0.16), UDim2.fromScale(0.18, 0.49))
			blindState.overlayGui = gui
		end
	end
	local char = localPlayer.Character
	local root = if char ~= nil then char:FindFirstChild("HumanoidRootPart") else nil
	if root ~= nil and root:IsA("BasePart") then
		if blindState.charLight == nil or blindState.charLight.Parent ~= root then
			if blindState.charLight ~= nil then
				blindState.charLight:Destroy()
			end
			local light = Instance.new("PointLight")
			light.Name = "BossBlindNearLight"
			light.Color = Color3.fromRGB(220, 230, 255)
			light.Brightness = 2.0
			light.Range = 18
			light.Parent = root
			blindState.charLight = light
		end
	end
end

local Overlay = require(script.Parent.Parent.UI.BossCombatOverlay)
local overlay: typeof(Overlay.create(nil :: any))? = nil
local monsterId: number? = nil
local enraged = false
local function palette()
	return TelegraphVisualRules.resolveBossThemePalette(monsterId or (100 + (currentFloor() or 0)))
end
local function color(rgb: TelegraphVisualRules.ColorRgb): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

type Voice = {
	owner: Model?,
	sound: Sound?,
	cue: string,
	position: Vector3,
	cast: number,
	hazard: string?,
	expires: number?,
	retry: number,
}
local loops: { [string]: Voice } = {}
local playedCues: { [string]: boolean } = {}
local loopKeys: { [string]: boolean } = {
	BossChargeHum = true,
	BossLaserBeam = true,
	BossExhaustedPant = true,
	BossDumbbellSpin = true,
	BossHazardLoop = true,
}
-- playCue returns admission, not a handle. Capture only the newly admitted spatial
-- emitter, leaving voice limits, asset fallback and Stopped cleanup to SoundManager.
local function playLoop(v: Voice)
	-- BossHazardLoop has a one-voice row budget. Keep its current owner until
	-- despawn instead of letting every nearby pool steal the voice each frame.
	if v.hazard then
		for _, other in loops do
			if other ~= v and other.hazard and other.sound and other.sound.Parent then
				return
			end
		end
	end
	local folder = Workspace:FindFirstChild("WildHunterClientSounds")
	local before = {}
	if folder then
		for _, child in folder:GetChildren() do
			before[child] = true
		end
	end
	if not SoundManager.playCue(v.cue, { position = v.position }) then
		return
	end
	folder = Workspace:FindFirstChild("WildHunterClientSounds")
	if folder then
		for _, child in folder:GetChildren() do
			if not before[child] then
				local sound = child:FindFirstChildOfClass("Sound")
				if sound then
					sound.Looped = true
					v.sound = sound
					return
				end
			end
		end
	end
end
local function stopVoice(id: string, immediate: boolean?)
	local v = loops[id]
	if not v then
		return
	end
	loops[id] = nil
	local sound = v.sound
	if sound and sound.Parent then
		if immediate then
			sound:Stop()
		else
			local fade = game:GetService("TweenService"):Create(sound, TweenInfo.new(0.085), { Volume = 0 })
			fade.Completed:Once(function()
				if sound.Parent then
					sound:Stop()
				end
				fade:Destroy()
			end)
			fade:Play()
		end
	end
end
local function stopCast(cast: number?)
	for id, v in loops do
		if v.hazard == nil and (cast == nil or cast == v.cast) then
			stopVoice(id)
		end
	end
end
local function cue(cast: number, stage: number, name: string, pos: Vector3, hazard: string?, expires: number?)
	if not BossGimmickRules.shouldPlayBossCue(playedCues, cast, stage, name) then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if overlay then
		overlay.event(name, now)
	end
	if not loopKeys[name] then
		SoundManager.playCue(name, { position = pos })
		return
	end
	local id = hazard or tostring(cast) .. ":" .. name
	if loops[id] then
		return
	end
	local v: Voice =
		{ sound = nil, cue = name, position = pos, cast = cast, hazard = hazard, expires = expires, retry = now + 0.5 }
	loops[id] = v
	playLoop(v)
end

local function stepLoops(now: number)
	for id, v in loops do
		if (v.owner and not v.owner.Parent) or (v.expires and now >= v.expires) then
			stopVoice(id)
		elseif (not v.sound or not v.sound.Parent) and now >= v.retry then
			-- The catalog caps each admitted voice even when its owner is still alive.
			v.retry = now + 0.5
			playLoop(v)
		end
	end
end
local function mist(part: BasePart, tint: Color3, smoke: boolean, rate: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = if smoke
		then "rbxasset://textures/particles/smoke_main.dds"
		else "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(tint)
	e.LightEmission = if smoke then 0.15 else 0.9
	e.Lifetime = NumberRange.new(0.32, 0.72)
	e.Speed = NumberRange.new(3, 10)
	e.SpreadAngle = Vector2.new(24, 24)
	e.Transparency = NumberSequence.new(0.25, 1)
	e.Size = NumberSequence.new(if smoke then 2.6 else 0.8, 0.1)
	e.Rate = rate
	e.Parent = part
	return e
end

local function connectBeam(parent: Instance, a: BasePart, b: BasePart, tint: Color3, width: number)
	local beam = Instance.new("Beam")
	local start = Instance.new("Attachment")
	start.Parent = a
	local finish = Instance.new("Attachment")
	finish.Parent = b
	beam.Attachment0 = start
	beam.Attachment1 = finish
	beam.FaceCamera = true
	beam.Width0 = width
	beam.Width1 = width * 0.6
	beam.LightEmission = 1
	beam.Color = ColorSequence.new(tint, Color3.new(1, 1, 1))
	beam.Transparency = NumberSequence.new(0.16)
	beam.Parent = parent
	return beam
end

local function debugSyncRecord(key: string, record: Record)
	if not RunService:IsStudio() then
		return
	end
	BossDebugTelegraphOverlay.syncStage(key, {
		originX = record.originX,
		originZ = record.originZ,
		dirX = record.dirX,
		dirZ = record.dirZ,
		floorY = record.floorY,
		geometry = record.geometry,
		startServerTime = record.startServerTime,
		hitStartServerTime = record.hitStartServerTime,
		hitEndServerTime = record.hitEndServerTime,
		locked = record.locked,
		defenseTag = record.defenseTag,
		isSafeArea = record.isSafeArea,
		ringStartR = record.ringStartR,
		ringSpeed = record.ringSpeed,
		ringMaxR = record.ringMaxR,
		patternCode = record.patternCode,
		stageId = record.stageId,
	})
end

local function debugBossModel(): Model?
	local root = findArenaBossRoot()
	local parent = if root ~= nil then root.Parent else nil
	if parent ~= nil and parent:IsA("Model") then
		return parent
	end
	return nil
end

local function destroyRecord(key: string)
	local record = records[key]
	stopVoice(key)
	if record then
		record.folder:Destroy()
		records[key] = nil
	end
	if RunService:IsStudio() then
		BossDebugTelegraphOverlay.removeStage(key)
	end
end

local WHITE = Color3.new(1, 1, 1)
local CHARCOAL = Color3.fromRGB(23, 17, 25)
local function scaledRate(rate: number): number
	return rate * TelegraphVisualRules.vfxBudget(currentReducedVfx()).rate
end

local function emit(e: ParticleEmitter, n: number)
	e:Emit(TelegraphVisualRules.burstCount(n, currentReducedVfx()))
end

local function carrier(parent: Instance): BasePart
	local a = makePart(parent, WHITE, Enum.Material.SmoothPlastic, 1)
	a.Size = Vector3.one * 0.1
	return a
end

local function ground(parent: Instance, key: string, tint: Color3, w: number, d: number)
	local pad = carrier(parent)
	pad.Size = Vector3.new(w, 0.04, d)
	local decal = Instance.new("Decal")
	decal.Face = Enum.NormalId.Top
	decal.Texture = TelegraphVfxAssets.getTextureUrl(key)
	decal.Color3 = tint
	decal.Parent = pad
	return pad, decal
end

local function socket(parent: BasePart, cf: CFrame): Attachment
	local a = Instance.new("Attachment")
	a.CFrame = cf
	a.Parent = parent
	return a
end

-- The two pointed ends meet at the brightest, widest point of the stroke.
local function stroke(parent: BasePart, a: Attachment, b: Attachment, tint: Color3, width: number)
	local line = Instance.new("Beam")
	line.Attachment0 = a
	line.Attachment1 = b
	line.FaceCamera = true
	line.Width0 = width
	line.Width1 = 0
	line.LightEmission = 1
	line.Color = ColorSequence.new(tint)
	line.Segments = 12
	line.Parent = parent
	return line
end

local function bonePosition(joint: Instance?, fallback: Vector3): Vector3
	if joint and joint.Parent then
		if joint:IsA("Bone") then
			return joint.TransformedWorldCFrame.Position
		end
		if joint:IsA("BasePart") then
			return joint.Position
		end
	end
	return fallback
end

local function strike(folder: Folder, p: any, primary: Color3, accent: Color3)
	local limb = TelegraphVisualRules.resolveStrikeLimbName(p.patternCode, p.stageId)
	local root = findArenaBossRoot()
	local model = root and root.Parent
	local joint = model
		and (
			model:FindFirstChild("mixamorig:" .. limb, true)
			or model:FindFirstChild(limb, true)
			or (if p.patternCode == "N05" then model:FindFirstChild("Tail", true) else nil)
		)
	local pivot = carrier(folder)
	local center = socket(pivot, CFrame.identity)
	local rays = {}
	for i = 1, 4 do
		local tip = socket(pivot, CFrame.identity)
		rays[i] = stroke(pivot, center, tip, if i % 2 == 0 then WHITE else accent, 0.16)
	end
	local sparkOrigin = carrier(folder)
	local sparks = mist(sparkOrigin, accent, false, 0)
	sparks.EmissionDirection = Enum.NormalId.Front
	sparks.Lifetime = NumberRange.new(0.08, 0.18)
	sparks.Speed = NumberRange.new(14, 32)
	sparks.Size = NumberSequence.new(0.45, 0)
	local arc = carrier(folder)
	local side = if limb == "RightHand" then 1 else -1
	local layers = {}
	for i, tint in { primary, accent, WHITE } do
		local middle = socket(arc, CFrame.identity)
		local left = stroke(arc, middle, socket(arc, CFrame.identity), tint, 0.1)
		local right = stroke(arc, middle, socket(arc, CFrame.identity), tint, 0.1)
		layers[i] = { left, right }
	end
	local flashed = false
	local hit: CFrame? = nil
	return function(cf: CFrame, _progress: number, elapsed: number)
		local pos = bonePosition(joint, cf:PointToWorldSpace(Vector3.new(side * 2, 4, -3)))
		local lead = math.clamp((elapsed + 0.25) * 4, 0, 1)
		local glare = if elapsed < 0 then math.sin(lead * math.pi * 0.85) else 0
		local camera = Workspace.CurrentCamera
		pivot.CFrame = CFrame.new(pos)
			* (if camera then camera.CFrame.Rotation else cf.Rotation)
			* CFrame.Angles(0, 0, lead * 0.6)
		for i, line in rays do
			line.Enabled = glare > 0
			local angle = i * math.pi / 2
			local length = glare * (if i % 2 == 0 then 2.1 else 1.35)
			local tip = line.Attachment1 :: Attachment
			tip.Position = Vector3.new(math.cos(angle), math.sin(angle), 0) * length
			line.Width0 = 0.22 * glare
		end
		if not flashed and lead >= 0.55 and elapsed < 0 then
			flashed = true
			sparkOrigin.CFrame = CFrame.new(pos) * cf.Rotation
			emit(sparks, 10)
		end
		local t = math.clamp(elapsed / 0.22, 0, 1)
		local active = elapsed >= 0 and t < 1
		if active and not hit then
			hit = CFrame.new(pos)
				* cf.Rotation
				* CFrame.Angles(0, 0, side * (if limb == "LeftFoot" then 0.18 else 0.52))
			sparkOrigin.CFrame = CFrame.new(pos) * cf.Rotation
			emit(sparks, 18)
		end
		if hit and active then
			arc.CFrame = hit * CFrame.Angles(0, side * (t - 0.35) * 1.45, 0) * CFrame.new(0, 0, -1.6 * t)
		end
		for i, pair in layers do
			for j, line in pair do
				line.Enabled = active
				if not active then
					continue
				end
				-- Cubic quarter circles with mirrored tangents form a single semicircle.
				local sign = if j == 1 then -1 else 1
				local radius = 2.8 + 2.6 * (1 - (1 - t) ^ 3)
				local offset = (3 - i) * 0.115
				local a, b = line.Attachment0 :: Attachment, line.Attachment1 :: Attachment
				a.Position = Vector3.new(0, 0, -offset)
				b.CFrame = CFrame.new(sign * radius, 0, radius) * CFrame.Angles(0, -math.pi / 2, 0)
				line.CurveSize0 = sign * radius * 0.5523
				line.CurveSize1 = radius * 0.5523
				line.Width0 = ({ 0.68, 0.39, 0.16 })[i] * (1 - t * t)
				line.Transparency = NumberSequence.new(t * t)
			end
		end
	end
end

local function eruption(
	folder: Folder,
	r: number,
	offset: CFrame,
	primary: Color3,
	accent: Color3,
	duration: number,
	donut: boolean
)
	local scorch, ash = ground(folder, "DecalScorch", CHARCOAL, 2 * r, 2 * r)
	local crack, veins = ground(folder, "DecalCrack", accent, 2 * r, 2 * r)
	local pulse, glow = ground(folder, "DiscRadial", WHITE, r, r)
	local heat = mist(crack, accent, false, scaledRate(if donut then 5 else 28))
	heat.Lifetime = NumberRange.new(0.18, 0.4)
	heat.Size = NumberSequence.new(0.42, 0)
	local smoke = mist(scorch, CHARCOAL, true, 0)
	smoke.Size = NumberSequence.new(1, 4)
	local source = carrier(folder)
	local burst = mist(source, accent, false, 0)
	burst.Texture = TelegraphVfxAssets.getTextureUrl("BurstShockwave4x4")
	burst.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	burst.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	burst.Lifetime = NumberRange.new(0.32)
	burst.Speed = NumberRange.new(0)
	burst.Size = NumberSequence.new(r * 1.8)
	local light = if donut then nil else Instance.new("PointLight")
	if light then
		light.Range = 2 * r
		light.Color = accent
		light.Parent = source
	end
	local ring = makePart(folder, accent, Enum.Material.Neon, 1)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = TelegraphVfxAssets.getMeshUrl("ShockwaveRing")
	mesh.Parent = ring
	local columns = {}
	for i, tint in { primary, accent, WHITE } do
		local column = makePart(folder, tint, Enum.Material.Neon, 1) :: Part
		column.Shape = Enum.PartType.Cylinder
		columns[i] = column
	end
	local stones = {}
	for i = 1, if donut then (if currentReducedVfx() then 2 else 3) else (if currentReducedVfx() then 6 else 8) do
		local rock = makePart(
			folder,
			if i % 3 == 0 then accent else CHARCOAL,
			if i % 3 == 0 then Enum.Material.Neon else Enum.Material.Slate,
			1
		)
		rock.Size = Vector3.new(0.46, 0.86, 0.65) * (0.7 + i * 0.12)
		stones[i] = rock
	end
	-- Short instant stages (including P015) must finish inside the authoritative hit window.
	local collapse = math.min(0.45, duration * 0.8)
	local plumes = {}
	for i = 1, if donut then 3 else 6 do
		local angle = i * 2.4
		local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local base = socket(source, CFrame.new(radial * r * 0.21 - Vector3.yAxis) * CFrame.Angles(0, 0, math.pi / 2))
		local tip = socket(source, CFrame.identity)
		local plume = stroke(source, base, tip, if i % 2 == 0 then primary else accent, r * 0.48)
		plume.Enabled = false
		plume.Texture = "rbxasset://textures/particles/smoke_main.dds"
		plume.TextureSpeed = 3
		plume.CurveSize0 = r * 0.62
		plumes[i] = { line = plume, tip = tip, radial = radial }
	end
	local fired = false
	local settled = false
	return function(base: CFrame, elapsed: number)
		local cf = base * offset
		scorch.CFrame = cf * CFrame.new(0, 0.04, 0)
		local fade = math.clamp((elapsed - collapse) / math.max(duration - collapse, 0.001), 0, 1)
		ash.Transparency = 0.12 + 0.88 * fade
		if settled then
			return
		end
		crack.CFrame = cf * CFrame.new(0, 0.065, 0)
		pulse.CFrame = cf * CFrame.new(0, 0.085, 0)
		source.CFrame = cf * CFrame.new(0, 1, 0)
		local compress = math.clamp(1 + elapsed / 0.25, 0, 1)
		pulse.Size = Vector3.new(1, 0, 1) * r * (1.7 - compress * 1.45) + Vector3.yAxis * 0.04
		glow.Transparency = if elapsed < 0 then 1 - 0.9 * compress else 1
		local t = math.clamp(elapsed / collapse, 0, 1)
		veins.Transparency = 0.1 + 0.9 * t
		if light then
			light.Brightness = if elapsed >= 0 then 6 * math.max(0, 1 - elapsed / 0.18) else 0
		end
		if elapsed < 0 then
			return
		end
		if not fired then
			fired = true
			heat.Enabled = false
			if t < 1 then
				emit(burst, if donut then 1 else 2)
				emit(smoke, if donut then 4 else 20)
			end
		end
		local height = r * 2.4 * math.min(1, t * 5 + 0.12) * (1 - t ^ 3)
		for i, plume in plumes do
			plume.line.Enabled = t < 1
			plume.line.Width0 = r * 0.62 * (1 - t)
			plume.tip.Position = plume.radial * r * (0.36 + 0.27 * math.sin(i + 5 * t))
				+ Vector3.yAxis * height * (0.65 + 0.13 * (i % 4))
		end
		for i, column in columns do
			local h = math.max(0.05, height * (0.55 + i * 0.15))
			local w = math.max(0.05, r * ({ 0.96, 0.61, 0.28 })[i] * (1 - t))
			column.Size = Vector3.new(h, w, w)
			column.CFrame = cf * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
			column.Transparency = 1 - (1 - t * t) * ({ 0.32, 0.52, 0.94 })[i]
		end
		local scale = TelegraphVisualRules.computeShockwaveRingMeshScale(2 * r, 1 - (1 - t) ^ 4)
		mesh.Scale = Vector3.new(scale.sizeX / 2, 0.65, scale.sizeZ / 2)
		ring.CFrame = cf * CFrame.new(0, 0.18, 0)
		ring.Transparency = 0.12 + 0.88 * t
		for i, rock in stones do
			local y = r * (2.8 + i % 4) * t * (1 - t)
			rock.CFrame = cf
				* CFrame.Angles(0, i * 2.4, 0)
				* CFrame.new(0, y, -r * (0.16 + t * (0.46 + i % 3 * 0.16)))
				* CFrame.Angles(i + t * 9, t * 12, i)
			rock.Transparency = t ^ 4
		end
		if t >= 1 then
			settled = true
			burst:Clear()
			heat:Clear()
		end
	end
end

-- Threat-colored ground telegraphs. Everything lives under the record folder, so
-- destroyRecord cleans it up on Cancel, End, expiry, reset and teardown.
local Threat: any = {
	inputMode = require(ReplicatedStorage.Core.InputMode),
	layers = require(ReplicatedStorage.Shared.Rules.EnvironmentRules).DUNGEON_FLOOR_LAYERS,
	rimWidth = 0.4,
	rimHeight = 0.08,
	discTilt = CFrame.Angles(0, 0, math.pi / 2),
	wedgeRight = CFrame.Angles(0, 0, -math.pi / 2),
	wedgeLeft = CFrame.Angles(0, 0, math.pi / 2),
	-- Later stages of these casts reuse the same floor, so they wait for the earlier hit to land.
	sequenced = { P059 = true, P062 = true },
}
Threat.baseY = Threat.layers.telegraphBaseTopOffset - Threat.layers.telegraphBaseThickness / 2
Threat.fillY = Threat.layers.telegraphFillTopOffset - Threat.layers.telegraphFillThickness / 2
Threat.rimY = Threat.layers.telegraphFillTopOffset + 0.04

-- Local frame facing `yaw` radians from forward (-Z). Positive yaw turns toward -X.
function Threat.facing(yaw: number): CFrame
	return CFrame.Angles(0, yaw, 0)
end

function Threat.sector(yaw: number, half: number, inner: number, outer: number, safe: boolean?): any
	return { sector = true, yaw = yaw, half = half, inner = inner, outer = outer, safe = safe == true }
end

function Threat.rect(yaw: number, from: number, to: number, width: number): any
	return { sector = false, yaw = yaw, from = from, to = to, width = width, safe = false }
end

function Threat.pieces(geo: any): { any }
	local pieces = {}
	local shape = geo.shape
	local angle = if isFinite(geo.angleRad) then geo.angleRad else 0
	if shape == "Circle" then
		table.insert(pieces, Threat.sector(0, math.pi, 0, geo.radius))
	elseif shape == "Cone" then
		table.insert(pieces, Threat.sector(0, math.rad(math.clamp(geo.halfAngleDeg, 0, 180)), 0, geo.radius))
	elseif shape == "Donut" then
		table.insert(pieces, Threat.sector(0, math.pi, geo.innerRadius, geo.outerRadius))
	elseif shape == "Line" or shape == "Rect" then
		table.insert(pieces, Threat.rect(0, 0, geo.length, geo.width))
	elseif shape == "Cross" then
		table.insert(pieces, Threat.rect(-angle, -geo.length, geo.length, geo.width))
		table.insert(pieces, Threat.rect(-angle - math.pi / 2, -geo.length, geo.length, geo.width))
	elseif shape == "Star" then
		for i = 0, geo.rayCount - 1 do
			table.insert(pieces, Threat.rect(-(angle + 2 * math.pi * i / geo.rayCount), 0, geo.length, geo.width))
		end
	elseif shape == "Pizza" then
		-- Merge neighbouring slices so each danger or safe run has one clean outline.
		local count = geo.sliceCount
		local span = 2 * math.pi / count
		local mask = geo.activeMask or {}
		local function active(i: number): boolean
			return mask[(i - 1) % count + 1] == true
		end
		local first = 1
		for i = 1, count do
			if active(i) ~= active(i - 1) then
				first = i
				break
			end
		end
		local offset = 0
		while offset < count do
			local on = active(first + offset)
			local run = 1
			while offset + run < count and active(first + offset + run) == on do
				run += 1
			end
			local center = angle + (first - 1 + offset + run / 2) * span
			table.insert(pieces, Threat.sector(center, run * span / 2, 0, geo.radius, not on))
			offset += run
		end
	end
	return pieces
end

function Threat.isFull(piece: any): boolean
	return piece.sector and piece.half >= math.pi - 1e-4
end

function Threat.arcCount(piece: any, mobile: boolean): number
	local perTurn = if mobile then 28 else 40
	if piece.outer > 30 then
		perTurn += 16
	end
	return math.max(3, math.ceil(perTurn * piece.half / math.pi))
end

-- Flat fill for one piece. `layout(cf, y, t)` grows it from the origin (or inner edge) outward.
function Threat.fill(parent: Instance, piece: any, tint: Color3, mobile: boolean): any
	local parts: { BasePart } = {}
	local thickness = Threat.layers.telegraphFillThickness
	local base = Threat.facing(piece.yaw)
	local function add(wedge: boolean?): BasePart
		local part = makePart(parent, tint, Enum.Material.SmoothPlastic, 1, wedge)
		table.insert(parts, part)
		return part
	end
	local layout: (CFrame, number, number) -> ()
	if not piece.sector then
		local part = add()
		layout = function(cf, y, t)
			local from, to = piece.from * t, piece.to * t
			part.Size = Vector3.new(piece.width, thickness, math.max(0.05, to - from))
			part.CFrame = cf * base * CFrame.new(0, y, -(from + to) / 2)
		end
	elseif piece.inner <= 0 and Threat.isFull(piece) then
		local disc = add() :: Part
		disc.Shape = Enum.PartType.Cylinder
		layout = function(cf, y, t)
			local d = math.max(0.05, piece.outer * 2 * t)
			disc.Size = Vector3.new(thickness, d, d)
			disc.CFrame = cf * CFrame.new(0, y, 0) * Threat.discTilt
		end
	else
		local count = math.max(2, math.ceil(math.deg(piece.half) * 2 / (if mobile then 18 else 12)))
		local step = piece.half * 2 / count
		local sinHalf, cosHalf = math.sin(step / 2), math.cos(step / 2)
		local slices = {}
		for i = 1, count do
			-- +Z of each slice points outward, which puts the wedge tips toward the origin.
			slices[i] = base * Threat.facing(-piece.half + (i - 0.5) * step + math.pi)
			add(true)
			add(true)
			if piece.inner > 0 then
				add()
			end
		end
		local stride = if piece.inner > 0 then 3 else 2
		layout = function(cf, y, t)
			local radius = piece.inner + (piece.outer - piece.inner) * t
			local near, far = piece.inner * cosHalf, radius * cosHalf
			local innerHalf = piece.inner * sinHalf
			local side = math.max(0.05, (radius - piece.inner) * sinHalf)
			local depth = math.max(0.05, far - near)
			local mid = (near + far) / 2
			local size = Vector3.new(thickness, side, depth)
			local offset = innerHalf + side / 2
			for i, slice in slices do
				local at = cf * slice * CFrame.new(0, y, mid)
				local k = (i - 1) * stride
				parts[k + 1].Size = size
				parts[k + 1].CFrame = at * CFrame.new(offset, 0, 0) * Threat.wedgeRight
				parts[k + 2].Size = size
				parts[k + 2].CFrame = at * CFrame.new(-offset, 0, 0) * Threat.wedgeLeft
				if stride == 3 then
					parts[k + 3].Size = Vector3.new(innerHalf * 2, thickness, depth)
					parts[k + 3].CFrame = at
				end
			end
		end
	end
	return { parts = parts, layout = layout }
end

-- A set of rim bars. Each edge is stored in local space as { a, b }.
function Threat.bars(parent: Instance, count: number, tint: Color3, material: Enum.Material?): { BasePart }
	local bars = {}
	for i = 1, count do
		bars[i] = makePart(parent, tint, material or Enum.Material.Neon, 1)
	end
	return bars
end

function Threat.placeBar(bar: BasePart, cf: CFrame, a: Vector3, b: Vector3, y: number, width: number, overlap: number)
	local delta = b - a
	local mid = (a + b) / 2 + Vector3.new(0, y, 0)
	bar.Size = Vector3.new(width, Threat.rimHeight, math.max(0.05, delta.Magnitude + overlap))
	bar.CFrame = cf * CFrame.lookAt(mid, mid + delta)
end

function Threat.arcEdges(edges: { any }, piece: any, radius: number, count: number)
	local base = Threat.facing(piece.yaw)
	local step = piece.half * 2 / count
	local prev = (base * Threat.facing(-piece.half)).LookVector * radius
	for i = 1, count do
		local nextPoint = (base * Threat.facing(-piece.half + i * step)).LookVector * radius
		table.insert(edges, { prev, nextPoint })
		prev = nextPoint
	end
end

function Threat.outline(piece: any, count: number): { any }
	local edges = {}
	local base = Threat.facing(piece.yaw)
	if not piece.sector then
		local w = piece.width / 2
		local function at(x: number, z: number): Vector3
			return base * Vector3.new(x, 0, -z)
		end
		local c1, c2 = at(-w, piece.from), at(w, piece.from)
		local c3, c4 = at(w, piece.to), at(-w, piece.to)
		return { { c1, c2 }, { c2, c3 }, { c3, c4 }, { c4, c1 } }
	end
	Threat.arcEdges(edges, piece, piece.outer, count)
	if not Threat.isFull(piece) then
		for _, side in { -piece.half, piece.half } do
			local dir = (base * Threat.facing(side)).LookVector
			table.insert(edges, { dir * piece.inner, dir * piece.outer })
		end
	end
	return edges
end

function Threat.leadingEdges(piece: any, t: number, count: number): { any }
	local edges = {}
	if piece.sector then
		Threat.arcEdges(edges, piece, math.max(0.1, piece.inner + (piece.outer - piece.inner) * t), count)
		return edges
	end
	local base = Threat.facing(piece.yaw)
	local w = piece.width / 2
	for _, z in if piece.from < 0 then { piece.from, piece.to } else { piece.to } do
		table.insert(edges, { base * Vector3.new(-w, 0, -z * t), base * Vector3.new(w, 0, -z * t) })
	end
	return edges
end

function Threat.paint(parts: { BasePart }, tint: Color3, transparency: number)
	for _, part in parts do
		part.Color = tint
		part.Transparency = transparency
	end
end

-- Full ring of overlapping bars around a center.
function Threat.ring(parent: Instance, count: number, tint: Color3, material: Enum.Material?): any
	local bars = Threat.bars(parent, count, tint, material)
	local turns = {}
	for i = 1, count do
		turns[i] = Threat.facing(i * 2 * math.pi / count)
	end
	local chord = 2 * math.tan(math.pi / count)
	local shown = true
	return {
		bars = bars,
		turns = turns,
		chord = chord,
		place = function(cf: CFrame, radius: number, y: number, width: number, height: number, overlap: number)
			local size = Vector3.new(math.max(0.05, radius * chord * overlap), height, width)
			local offset = CFrame.new(0, y, -radius)
			for i, bar in bars do
				bar.Size = size
				bar.CFrame = cf * turns[i] * offset
			end
		end,
		show = function(visible: boolean, transparency: number)
			if not visible and not shown then
				return
			end
			shown = visible
			for _, bar in bars do
				bar.Transparency = if visible then transparency else 1
			end
		end,
	}
end

function Threat.palette(p: any, geo: any, safe: boolean?): (Color3, Color3, Color3)
	local isSafe = safe == true or p.isSafeArea == true or geo.isSafeArea == true or geo.invertHit == true
	local spec = TelegraphVisualRules.resolveThreatPalette(p.patternCode, isSafe, geo.shape)
	return color(spec.fillRgb), color(spec.rimRgb), color(spec.lockFlashRgb)
end

-- Ground fill-in for any stage shape. `leap` swaps in the leap-slam ramp and 0.25s lock flash.
function Threat.buildGround(p: any, folder: Folder, geo: any, leap: boolean): (any, CFrame, number, number) -> ()
	local reduced = currentReducedVfx()
	local mobile = Threat.inputMode.isTouch()
	local backing = TelegraphVisualRules.resolveBiomeBackingSpec(currentFloor())
	local fillColor, rimColor, flashColor = Threat.palette(p, geo)
	local safeFill, safeRim = Threat.palette(p, geo, true)
	local reach = geo.outerRadius or geo.radius or geo.length or 12
	local layers = {}
	for _, piece in Threat.pieces(geo) do
		local count = if piece.sector then Threat.arcCount(piece, mobile) else 1
		local tint = if piece.safe then safeFill else fillColor
		local rimTint = if piece.safe then safeRim else rimColor
		local edges = Threat.outline(piece, count)
		local layer: any = {
			piece = piece,
			count = count,
			tint = tint,
			rimTint = rimTint,
			edges = edges,
			rim = Threat.bars(folder, #edges, rimTint),
			backing = Threat.bars(folder, #edges, CHARCOAL, Enum.Material.SmoothPlastic),
			footprint = Threat.fill(folder, piece, tint, mobile),
		}
		if not piece.safe then
			layer.fill = Threat.fill(folder, piece, tint, mobile)
			layer.lead = Threat.bars(folder, #Threat.leadingEdges(piece, 1, count), rimTint)
		end
		if piece.sector and piece.inner > 0 then
			-- The hole of a donut is the safe spot.
			local innerEdges = {}
			Threat.arcEdges(innerEdges, piece, piece.inner, count)
			layer.innerEdges = innerEdges
			layer.inner = Threat.bars(folder, count, safeRim)
		end
		table.insert(layers, layer)
	end
	local lastCf: CFrame? = nil
	local lastWidth = -1
	local lastFlash = -1
	local lastRimAlpha = -1
	local duration = math.max(0.01, p.hitEndServerTime - p.hitStartServerTime)
	return function(record: any, cf: CFrame, progress: number, elapsed: number)
		local now = record.hitStartServerTime + elapsed
		local sinceLock = if record.lockedAt then now - record.lockedAt else nil
		local vis = TelegraphVisualRules.computeFillVisualState(progress, record.locked, -elapsed, sinceLock, reduced)
		local t, fillAlpha, flash, width = progress, vis.fillTransparency, vis.lockFlashAlpha, Threat.rimWidth
		if leap then
			local spec = TelegraphVisualRules.computeLeapSlamTelegraphSpec(reach, progress, -elapsed)
			t = spec.fillRadiusStuds / spec.outerRadiusStuds
			fillAlpha = spec.fillTransparency
			flash = if spec.isLockFlash then 1 else 0
			width = spec.rimThicknessStuds
		else
			width *= 1 + (vis.lockSnapScale - 1) * 8
		end
		local fade = if elapsed > 0 then math.clamp(elapsed / duration, 0, 1) * 0.6 else 0
		local moved = lastCf ~= cf
		local rimAlpha = (if record.locked then 0.08 else 0.3) * (1 - flash)
		local restyle = flash ~= lastFlash or rimAlpha ~= lastRimAlpha
		local reshape = moved or width ~= lastWidth
		local footAlpha = math.clamp(0.72 - backing.footprintContrastBoost, 0, 1)
		footAlpha += (1 - footAlpha) * fade
		fillAlpha += (1 - fillAlpha) * fade
		local pulse = vis.peakPulseAlpha * 0.35
		for _, layer in layers do
			if moved then
				layer.footprint.layout(cf, Threat.baseY, 1)
				for i, edge in layer.edges do
					Threat.placeBar(
						layer.backing[i],
						cf,
						edge[1],
						edge[2],
						Threat.rimY - 0.06,
						width * 2.2 * backing.backingWidthMult,
						width
					)
				end
				if layer.inner then
					for i, edge in layer.innerEdges do
						Threat.placeBar(layer.inner[i], cf, edge[1], edge[2], Threat.rimY, width * 1.6, width)
					end
					Threat.paint(layer.inner, safeRim, 0.05)
				end
			end
			if reshape then
				for i, edge in layer.edges do
					local y = Threat.rimY + (if layer.piece.safe then 0.03 else 0)
					Threat.placeBar(layer.rim[i], cf, edge[1], edge[2], y, width, width * 0.5)
				end
			end
			if restyle then
				Threat.paint(layer.rim, layer.rimTint:Lerp(flashColor, flash), rimAlpha)
				Threat.paint(layer.backing, CHARCOAL, backing.backingTransparency)
			end
			Threat.paint(layer.footprint.parts, layer.tint, footAlpha)
			if layer.fill then
				if t > 0.01 then
					layer.fill.layout(cf, Threat.fillY, t)
					Threat.paint(layer.fill.parts, layer.tint:Lerp(flashColor, pulse), fillAlpha)
				end
				if t > 0.02 and elapsed < 0 then
					local leadWidth = math.max(0.25, vis.leadingEdgeWidth * 1.6)
					for i, edge in Threat.leadingEdges(layer.piece, t, layer.count) do
						Threat.placeBar(layer.lead[i], cf, edge[1], edge[2], Threat.rimY - 0.02, leadWidth, 0.1)
					end
					Threat.paint(layer.lead, layer.rimTint:Lerp(flashColor, 0.25 + pulse), vis.leadingEdgeTransparency)
				else
					Threat.paint(layer.lead, layer.rimTint, 1)
				end
			end
		end
		lastCf, lastWidth, lastFlash, lastRimAlpha = cf, width, flash, rimAlpha
	end
end

-- Continuous 3D energy wall: beams share vertices around the ring, so there are no seams.
function Threat.waveWall(parent: Instance, count: number, tint: Color3, texture: string, speed: number, alpha: number)
	local anchor = carrier(parent)
	local nodes: { Attachment } = {}
	local dirs: { Vector3 } = {}
	for i = 1, count do
		local turn = Threat.facing(i * 2 * math.pi / count)
		dirs[i] = turn.LookVector
		nodes[i] = socket(anchor, turn)
	end
	local beams: { Beam } = {}
	for i = 1, count do
		local beam = Instance.new("Beam")
		beam.Attachment0 = nodes[i]
		beam.Attachment1 = nodes[i % count + 1]
		beam.FaceCamera = false
		beam.Segments = 1
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new(tint)
		beam.Transparency = NumberSequence.new(alpha)
		if texture ~= "" then
			beam.Texture = texture
			beam.TextureMode = Enum.TextureMode.Stretch
			beam.TextureSpeed = speed
		end
		beam.Enabled = false
		beam.Parent = anchor
		beams[i] = beam
	end
	return function(cf: CFrame, radius: number, bottom: number, height: number)
		anchor.CFrame = cf
		local lift = Vector3.new(0, bottom + height / 2, 0)
		for i, node in nodes do
			node.Position = dirs[i] * radius + lift
		end
		for _, beam in beams do
			beam.Width0 = height
			beam.Width1 = height
			beam.Enabled = true
		end
	end
end

function Threat.buildWave(p: any, folder: Folder): (any, CFrame, number, number) -> ()
	local geo = p.geometry
	local reduced = currentReducedVfx()
	local mobile = Threat.inputMode.isTouch()
	local fillColor, rimColor = Threat.palette(p, geo)
	local startR = if isFinite(p.ringStartR)
		then p.ringStartR
		elseif p.patternCode == "P006" or p.patternCode == "P035" then 5
		else 4
	local speed = if isFinite(p.ringSpeed) then p.ringSpeed else 0
	local maxR = if isFinite(p.ringMaxR) then p.ringMaxR else math.huge
	local layout = TelegraphVisualRules.computeJumpRingPreLaunchSpec(startR, 0, 0, mobile)
	local count, overlap = layout.smoothSegmentCount, layout.gapFillOverlap
	local wall = TelegraphVisualRules.computeJumpWaveWallSpec(geo.waveHeight, reduced, mobile)
	local thickness = geo.ringThickness or 4.5
	local crestColor = rimColor:Lerp(WHITE, 0.45)

	local converge = if p.isHazard then nil else Threat.ring(folder, count, rimColor)
	local anchorRing = if p.isHazard then nil else Threat.ring(folder, count, rimColor)
	local crest, band, core, skin, glow
	return function(_record: any, cf: CFrame, progress: number, elapsed: number)
		if converge and anchorRing then
			local spec = TelegraphVisualRules.computeJumpRingPreLaunchSpec(startR, progress, -elapsed, mobile)
			if elapsed < 0 then
				anchorRing.place(cf, startR, Threat.rimY, 0.35, Threat.rimHeight, overlap)
				anchorRing.show(true, if spec.isWindup then 0.35 - 0.3 * spec.pulseAlpha else 0.5)
				if spec.isWindup then
					local width = 0.6 + 0.4 * spec.pulseAlpha
					converge.place(cf, spec.convergingRadiusStuds, Threat.rimY + 0.04, width, 0.16, overlap)
				end
				converge.show(spec.isWindup, spec.ringTransparency)
				return
			end
			converge.show(false, 1)
			anchorRing.show(false, 1)
		end
		if not crest then
			local height = wall.wallHeightStuds
			crest = Threat.ring(folder, count, crestColor)
			band = Threat.ring(folder, count, fillColor, Enum.Material.SmoothPlastic)
			core = Threat.waveWall(folder, count, fillColor, "", 0, 0.55)
			local texture = TelegraphVfxAssets.getTextureUrl("JumpWaveWall")
			skin = Threat.waveWall(folder, count, crestColor, texture, wall.textureScrollSpeed, 0.15)
			if wall.showWallBeam then
				glow = Threat.waveWall(folder, count, rimColor, texture, -wall.textureScrollSpeed, 0.5)
			end
			crest.show(true, 0.05)
			band.show(true, 0.45)
			crest.height = height
		end
		local r = math.min(maxR, startR + math.max(0, elapsed) * speed)
		local h = crest.height
		crest.place(cf, r, h, wall.crestThicknessStuds, wall.crestThicknessStuds, overlap)
		band.place(cf, r, Threat.rimY, math.min(thickness, r * 1.5), Threat.rimHeight, overlap)
		core(cf, r, 0, h)
		skin(cf, r + 0.05, 0, h * 1.1)
		if glow then
			glow(cf, math.max(0.5, r - thickness * 0.35), 0, h * 0.7)
		end
	end
end

-- Wraps a ground telegraph with live lock state, reshaped geometry and leap audio.
function Threat.attach(p: any, folder: Folder, mode: string): ((any, CFrame, number, number) -> ())?
	if mode == "WaveWall3D" then
		return Threat.buildWave(p, folder)
	end
	local leap = mode == "LandingShadow" or mode == "DonutFissureBurst"
	if not leap and mode ~= "GroundFillTelegraph" and mode ~= "ChargeFissure" then
		return nil
	end
	local geo = p.geometry
	local holder = Instance.new("Folder")
	holder.Name = "GroundTelegraph"
	holder.Parent = folder
	local draw = Threat.buildGround(p, holder, geo, leap)
	local whooshed, peaked = false, false
	local revealAt = p.startServerTime
	return function(record: any, cf: CFrame, progress: number, elapsed: number)
		local now = record.hitStartServerTime + elapsed
		if Threat.sequenced[p.patternCode] then
			for _, other in records do
				if
					other ~= record
					and other.castId == record.castId
					and not other.isHazard
					and other.hitStartServerTime < record.hitStartServerTime
				then
					revealAt = math.max(revealAt, math.min(other.hitEndServerTime, record.hitStartServerTime - 0.5))
				end
			end
			if revealAt > p.startServerTime then
				if now < revealAt then
					return
				end
				progress = math.clamp((now - revealAt) / math.max(0.01, record.hitStartServerTime - revealAt), 0, 1)
			end
		end
		local live = record.geometry
		if live ~= geo then
			local reshaped = live.radius ~= geo.radius or live.length ~= geo.length or live.width ~= geo.width
			geo = live
			if reshaped then
				holder:ClearAllChildren()
				draw = Threat.buildGround(p, holder, geo, leap)
			end
		end
		draw(record, cf, progress, elapsed)
		if leap and elapsed < 0 then
			if not whooshed and (record.locked or p.patternCode == "N07") then
				whooshed = true
				cue(record.castId, record.stageId, "BossLeapWhoosh", cf.Position)
			end
			if not peaked and -elapsed <= TelegraphVisualRules.LEAP_LOCK_FLASH_SEC then
				peaked = true
				cue(record.castId, record.stageId, "BossTelegraphPeak", cf.Position)
			end
		end
	end
end

local N06_BASE_WIDTH = 11.0

local function buildVisual(
	p: any,
	folder: Folder,
	mode: TelegraphVisualRules.TelegraphVisualMode,
	key: string?
): (CFrame, number, number) -> ()
	local theme = palette()
	local primary, accent, dust = color(theme.primary), color(theme.accent), color(theme.particle)
	local geo = p.geometry
	local radius = geo.outerRadius or geo.radius or geo.length or 12
	local decorative = TelegraphVisualRules.isEffectVisible("Decoration", currentReducedVfx())
	local function part(tint: Color3, alpha: number): BasePart
		return makePart(folder, tint, Enum.Material.Neon, alpha)
	end
	local function orb(tint: Color3, alpha: number): BasePart
		local ball = part(tint, alpha) :: Part
		ball.Shape = Enum.PartType.Ball
		return ball
	end
	local function dumbbell()
		local shaft = part(accent, 0.12)
		local left, right = part(primary, 0.1), part(primary, 0.1)
		return function(cf: CFrame, scale: number)
			shaft.Size = Vector3.new(5, 0.65, 0.65) * scale
			shaft.CFrame = cf
			for i, weight in { left, right } do
				weight.Size = Vector3.new(1.4, 3, 3) * scale
				weight.CFrame = cf * CFrame.new((i * 2 - 3) * 2.4 * scale, 0, 0)
			end
		end
	end
	if mode == "LimbFlashOnly" or mode == "GroundFillTelegraph" then
		return strike(folder, p, primary, accent)
	elseif mode == "ChargeFissure" then
		local length = geo.length or radius
		local width = geo.width or 10
		local weight = if p.patternCode == "P032" then dumbbell() else nil
		local pads = {}
		-- Keep scrape spacing along the charge independent of its lateral span.
		local spacing = if p.patternCode == "N06" then N06_BASE_WIDTH else width
		local count = math.clamp(math.ceil(length / spacing), 1, 18)
		for i = 1, count do
			local pad, ash = ground(folder, "DecalScorch", CHARCOAL, width, length / count)
			ash.Transparency = 0.6
			local crack, veins = ground(folder, "DecalCrack", primary, width, length / count)
			veins.Transparency = 0.55
			pads[i] = { pad, crack }
		end
		local rails = {}
		for _, sign in { -1, 1 } do
			local rail = carrier(folder)
			rail.Size = Vector3.new(0.16, 0.1, length)
			mist(rail, dust, true, scaledRate(length * 0.45))
			mist(rail, accent, false, scaledRate(length * 0.65))
			local start = socket(rail, CFrame.new(0, 0, length / 2))
			local finish = socket(rail, CFrame.new(0, 0, -length / 2))
			local edge = stroke(rail, start, finish, accent, 0.24)
			edge.Width1 = 0.24
			edge.Texture = "rbxasset://textures/particles/smoke_main.dds"
			edge.TextureLength = 3
			edge.TextureSpeed = 5
			rails[sign] = rail
		end
		return function(cf: CFrame, _progress: number, elapsed: number)
			local live = if key and p.patternCode == "N06" then records[key] else nil
			if live and live.geometry.width ~= width then
				width = live.geometry.width
				for _, pair in pads do
					for _, pad in pair do
						pad.Size = Vector3.new(width, pad.Size.Y, pad.Size.Z)
					end
				end
			end
			for i, pair in pads do
				for j, pad in pair do
					pad.CFrame = cf
						* CFrame.new(0, Threat.fillY + 0.08 + 0.02 * j, -(i - 0.5) * length / count)
						* CFrame.Angles(0, i % 2 * math.pi, 0)
				end
			end
			for sign, rail in rails do
				rail.CFrame = cf * CFrame.new(sign * width / 2, 0.12, -length / 2)
			end
			if weight then
				local f = math.clamp(elapsed / math.max(0.01, p.hitEndServerTime - p.hitStartServerTime), 0, 1)
				weight(
					cf
						* CFrame.new(0, 3, -length * (if p.stageId > 3 then 1 - f else f))
						* CFrame.Angles(0, 0, elapsed * 10),
					1.4
				)
			end
		end
	elseif mode == "LandingShadow" then
		-- Threat.attach draws the rim and fill; only decorative gravel lives here.
		if not decorative or geo.shape ~= "Circle" then
			return function(_cf: CFrame, _progress: number, _elapsed: number) end
		end
		local gravel = {}
		for i = 1, 16 do
			local stone = makePart(folder, CHARCOAL, Enum.Material.Rock, 0)
			stone.Size = Vector3.new(0.35, 0.46, 0.28)
			if i % 4 == 0 then
				mist(stone, dust, true, scaledRate(5))
			end
			gravel[i] = stone
		end
		return function(cf: CFrame, progress: number, elapsed: number)
			for i, stone in gravel do
				local t = (elapsed * 1.8 + i * 0.618) % 1
				stone.CFrame = cf
					* CFrame.Angles(0, i * 2 * math.pi / #gravel, 0)
					* CFrame.new(0, t * (1 + progress * 2), -radius)
					* CFrame.Angles(i, t * 6, 0)
				stone.Transparency = t * t
			end
		end
	elseif mode == "ResidualPool3D" then
		-- Persistent pools keep full opacity for the whole hazard lifetime; only `folder` owns their parts.
		local toxic = p.patternCode == "P042"
		local fillColor = if toxic then Color3.fromRGB(70, 235, 40) else primary
		local rimColor = if toxic then Color3.fromRGB(190, 255, 50) else accent
		local fumeColor = if toxic then Color3.fromRGB(120, 245, 80) else dust
		local function disc(tint: Color3, material: Enum.Material, alpha: number, thickness: number, d: number)
			local layer = makePart(folder, tint, material, alpha) :: Part
			layer.Shape = Enum.PartType.Cylinder
			layer.Size = Vector3.new(thickness, d, d)
			return layer
		end
		local base = disc(
			fillColor,
			if toxic then Enum.Material.Neon else Enum.Material.CrackedLava,
			if toxic then 0.42 else 0.20,
			0.24,
			radius * 2
		)
		local surface = 0.26
		local sheen: Part? = nil
		local rim: any = nil
		local rimWidth = math.clamp(radius * 0.05, 0.5, 1.2)
		if toxic then
			sheen = disc(rimColor, Enum.Material.ForceField, 0.42, 0.08, radius * 1.9)
			local count = Threat.arcCount(Threat.sector(0, math.pi, 0, radius), Threat.inputMode.isTouch())
			rim = Threat.ring(folder, count, rimColor)
			rim.show(true, 0.22)
		end
		-- An upright emitter spreads fumes and sparks across the pool, inside its rim.
		local fumes = carrier(folder)
		fumes.Size = Vector3.new(radius * 1.4, 0.1, radius * 1.4)
		local vapor = mist(fumes, fumeColor, toxic, scaledRate(radius * (if toxic then 0.6 else 1.6)))
		vapor.Lifetime = NumberRange.new(1.0, 1.8)
		vapor.Speed = NumberRange.new(1.5, 4)
		vapor.SpreadAngle = Vector2.new(12, 12)
		if toxic then
			vapor.LightEmission = 0.6
			vapor.Size = NumberSequence.new(2.5, 5)
			vapor.Transparency = NumberSequence.new(0.6, 1)
		end
		local grit = {}
		local bubbleScale = math.clamp(radius / 12, 0.8, 1.8)
		for i = 1, if decorative then 15 else 7 do
			grit[i] = orb(if i % 2 == 0 then rimColor else fumeColor, 0.3)
		end
		local lastCf: CFrame? = nil
		return function(cf: CFrame, _progress: number, elapsed: number)
			if lastCf ~= cf then
				lastCf = cf
				base.CFrame = cf * CFrame.new(0, 0.14, 0) * CFrame.Angles(0, 0, math.pi / 2)
				fumes.CFrame = cf * CFrame.new(0, surface, 0)
				if sheen then
					sheen.CFrame = cf * CFrame.new(0, surface + 0.05, 0) * Threat.discTilt
				end
				if rim then
					rim.place(cf, radius - rimWidth / 2, surface + 0.06, rimWidth, 0.2, 1.1)
				end
			end
			for i, bubble in grit do
				local f = (elapsed * 0.8 + i * 0.618) % 1
				-- Swell on the surface, then drift up and pop.
				local swell = math.min(1, f * 3)
				bubble.Size = Vector3.one * (0.4 + 1.1 * swell + 0.3 * (i % 3)) * bubbleScale
				bubble.Transparency = 0.2 + 0.8 * f ^ 3
				bubble.CFrame = cf
					* CFrame.Angles(0, i * 2.4, 0)
					* CFrame.new(0, surface + f * f * 3.5, -radius * (0.15 + 0.7 * math.sqrt((i - 0.5) / #grit)))
			end
		end
	elseif mode == "BreathStream3D" then
		local mouth = orb(accent, 0.12)
		mist(mouth, dust, false, 15)
		local rays = {}
		local radial = p.patternCode == "P014" and geo.shape == "Circle"
		local half = if radial then math.pi else math.rad(geo.halfAngleDeg or 0)
		for i = 1, if radial then 16 elseif half == 0 then 1 else 9 do
			local ray = orb(if i % 2 == 1 then primary else accent, 0.6)
			table.insert(rays, ray)
		end
		return function(cf: CFrame, progress: number, elapsed: number)
			local angle = math.max(0, elapsed) * (p.angularSpeedRadPerSec or 0) * (p.sweepDir or 1)
			local aim = cf * CFrame.Angles(0, -angle, 0)
			mouth.CFrame = aim * CFrame.new(0, 5, -1)
			mouth.Size = Vector3.one * (2 + progress * 3)
			local inner = p.innerSafeRadius or (if p.patternCode == "P023" and geo.shape == "Cone" then 10 else 0)
			local length = math.max(0.1, radius - inner)
			for i, ray in rays do
				local width = if radial then 6 else geo.width or radius * half * 0.29
				ray.Size = Vector3.new(
					math.max(0.35, width * (if elapsed < 0 then 0.16 else 1)),
					if elapsed < 0 then 0.65 else 5,
					length
				)
				ray.CFrame = aim
					* CFrame.Angles(0, if radial then i * 2 * math.pi / #rays else (i - 5) * half / 4, 0)
					* CFrame.new(0, 3, -inner - length / 2)
				ray.Transparency = if radial
					then (if elapsed < 0 then 0.92 else 0.58)
					elseif elapsed < 0 then 0.62
					else 0.32
			end
		end
	elseif mode == "FissurePillar" or mode == "DonutFissureBurst" then
		local inner = geo.innerRadius or 0
		local duration = math.max(0.01, p.hitEndServerTime - p.hitStartServerTime)
		if inner <= 0 then
			local draw = eruption(folder, radius, CFrame.identity, primary, accent, duration, false)
			return function(cf: CFrame, _progress: number, elapsed: number)
				draw(cf, elapsed)
			end
		end
		local draws = {}
		local depth = (radius - inner) / 2
		for row = 1, 2 do
			local distance = inner + (row - 0.5) * depth
			local count = math.ceil(math.pi * distance / depth * 2)
			for i = 1, count do
				local offset = CFrame.Angles(0, (i + row * 0.5) * 2 * math.pi / count, 0) * CFrame.new(0, 0, -distance)
				table.insert(draws, eruption(folder, depth / 2, offset, primary, accent, duration, true))
			end
		end
		return function(cf: CFrame, _progress: number, elapsed: number)
			for _, draw in draws do
				draw(cf, elapsed)
			end
		end
	end
	-- Safe objects are replicated independently of cast stages.
	return function(_cf: CFrame, _progress: number, _elapsed: number) end
end
local objects: { [Model]: BasePart } = {}
local guide: Beam? = nil
local guideStart: BasePart? = nil
local guideEnd: BasePart? = nil
local guideCast: number? = nil
local guideSeen = false
local guideExpires = 0
local brazierCast: number? = nil
local coverOrigin: Vector3? = nil
local nextScan = 0
local function clearGuide()
	if guide then
		guide:Destroy()
		guide = nil
	end
	if guideStart then
		guideStart:Destroy()
		guideStart = nil
	end
	if guideEnd then
		guideEnd:Destroy()
		guideEnd = nil
	end
	if guideCast then
		stopVoice(tostring(guideCast) .. ":BossDumbbellSpin")
	end
	guideCast = nil
	guideSeen = false
	if overlay then
		overlay.event("BossBoomerangClash", 0)
	end
end

local function stepObjects(now: number)
	local root = findArenaBossRoot()
	local arena = root and root.Parent and root.Parent.Parent
	if guideCast and now >= guideExpires then
		clearGuide()
	end
	if guideCast then
		local a: BasePart? = nil
		local b: BasePart? = nil
		for model in motionTrackers.smoothMovers do
			if model.Parent == arena and model.Name == "BossCrossBoomerang" and model.PrimaryPart then
				if not a then
					a = model.PrimaryPart
				else
					b = model.PrimaryPart
				end
			end
		end
		b = b or root
		if a and b then
			if not guideSeen then
				cue(guideCast, 0, "BossDumbbellSpin", a.Position, nil, guideExpires)
			end
			guideSeen = true
			if not guide then
				guideStart = makePart(ensureRoot(), Color3.new(), Enum.Material.SmoothPlastic, 1)
				guideEnd = makePart(ensureRoot(), Color3.new(), Enum.Material.SmoothPlastic, 1)
				guide = connectBeam(ensureRoot(), guideStart, guideEnd, color(palette().primary), 0.68)
			end
			if guideStart and guideEnd then
				guideStart.Position = a.Position
				guideEnd.Position = b.Position
			end
			local voice = loops[tostring(guideCast) .. ":BossDumbbellSpin"]
			if voice then
				voice.position = a.Position
				local emitter = voice.sound and voice.sound.Parent
				if emitter and emitter:IsA("BasePart") then
					emitter.Position = a.Position
				end
			end
		elseif guideSeen then
			clearGuide()
		end
	end
	if now < nextScan then
		return
	end
	nextScan = now + 0.15
	for model, part in objects do
		if not model.Parent or (arena and model.Parent ~= arena) then
			for id, v in loops do
				if v.hazard and v.owner == model then
					stopVoice(id)
				end
			end
			part:Destroy()
			objects[model] = nil
		end
	end
	if not arena or not root or not instanceId or arena:GetAttribute("EncounterId") ~= instanceId then
		return
	end
	for _, model in arena:GetChildren() do
		if not model:IsA("Model") or not model.PrimaryPart then
			continue
		end
		local body = model.PrimaryPart
		if string.match(model.Name, "^CoverRock_") and coverOrigin then
			local depth = BossGimmickRules.P056_COVER_SHADOW_DEPTH
			local shadow = objects[model]
				or makePart(ensureRoot(), Color3.fromRGB(10, 18, 34), Enum.Material.Slate, 0.19)
			objects[model] = shadow
			local base = body.Position - Vector3.yAxis * (body.Size.Y / 2 - 0.12)
			local source = Vector3.new(coverOrigin.X, base.Y, coverOrigin.Z)
			shadow.Size = Vector3.new(body.Size.X + 2 * BossGimmickRules.P056_COVER_SHADOW_HALF_PAD, 0.16, depth)
			if (base - source).Magnitude > 0.01 then
				shadow.CFrame = CFrame.lookAt(base, base + (base - source)) * CFrame.new(0, 0, -depth / 2)
			end
		elseif model.Name == "BossWarmthBrazier" and brazierCast and not objects[model] then
			local ember = makePart(ensureRoot(), color(palette().accent), Enum.Material.Neon, 1)
			ember.Size = Vector3.one
			ember.Position = body.Position + Vector3.yAxis * 2
			objects[model] = ember
			mist(ember, ember.Color, false, 10)
			local id = "brazier:" .. tostring(brazierCast) .. ":" .. tostring(body.Position)
			local v: Voice = {
				cast = brazierCast,
				hazard = id,
				owner = model,
				position = body.Position,
				cue = "BossHazardLoop",
				retry = now + 0.5,
			}
			loops[id] = v
			playLoop(v)
		elseif model.Name == "BossSafeDome" and not objects[model] then
			local shell = makePart(ensureRoot(), color(palette().accent), Enum.Material.Neon, 0.83) :: Part
			shell.Shape = Enum.PartType.Ball
			shell.Size = Vector3.one * body.Size.Y
			shell.Position = body.Position
			objects[model] = shell
		end
	end
end
-- Signature gimmick guidance: P056 safe footing, P058 pillar guides, P046 barrier motion.
local Gimmick: any = {
	green = Color3.fromRGB(57, 255, 120),
	yellow = Color3.fromRGB(255, 214, 10),
	dashCount = 24,
	dashPitch = 5,
	guides = {},
	shields = {},
	covered = false,
	bannerSeq = 0,
}

-- Asks the HUD to show `name` in the shared boss callout slot.
function Gimmick.banner(name: string)
	Gimmick.bannerSeq += 1
	Players.LocalPlayer:SetAttribute("BossGimmickBanner", name .. ":" .. tostring(Gimmick.bannerSeq))
end

function Gimmick.clearCover()
	if Gimmick.coverFolder then
		Gimmick.coverFolder:Destroy()
	end
	Gimmick.coverFolder = nil
	Gimmick.coverRing = nil
	Gimmick.coverDisc = nil
	Gimmick.coverShell = nil
	Gimmick.covered = false
end

local comedyVfxDeps: BossGymComedyVfx.ComedyVfxDeps = {
	ensureRoot = ensureRoot,
	findArenaBossRoot = findArenaBossRoot,
	currentReducedVfx = currentReducedVfx,
	banner = Gimmick.banner,
}

function Gimmick.clear()
	Gimmick.clearCover()
	Gimmick.coverCast = nil
	Gimmick.coverUntil = nil
	Gimmick.coverAnnounced = nil
	for _, link in Gimmick.guides do
		link.folder:Destroy()
	end
	table.clear(Gimmick.guides)
	BossGymComedyVfx.clear()
end

function Gimmick.stepCover(now: number, arena: Instance?)
	local origin = coverOrigin
	if Gimmick.coverUntil == nil or origin == nil then
		return
	end
	if now >= Gimmick.coverUntil then
		Gimmick.clearCover()
		Gimmick.coverCast = nil
		Gimmick.coverUntil = nil
		return
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local safe = false
	if arena and root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		local rocks = {}
		for _, model in arena:GetChildren() do
			if model:IsA("Model") and string.match(model.Name, "^CoverRock_") then
				local body = model.PrimaryPart or model:FindFirstChild("RockBody")
				if body and body:IsA("BasePart") then
					table.insert(rocks, {
						rockId = #rocks + 1,
						x = body.Position.X,
						z = body.Position.Z,
						radius = body.Size.X / 2,
					})
				end
			end
		end
		safe = BossGimmickRules.isPlayerCovered(origin.X, origin.Z, root.Position.X, root.Position.Z, rocks)
	end
	if not safe or not root or not root:IsA("BasePart") or not humanoid then
		if Gimmick.covered then
			Gimmick.clearCover()
		end
		return
	end
	if not Gimmick.coverFolder or not Gimmick.coverFolder.Parent then
		local folder = Instance.new("Folder")
		folder.Name = "CoverSafeIndicator"
		folder.Parent = ensureRoot()
		Gimmick.coverFolder = folder
		Gimmick.coverRing = Threat.ring(folder, 20, Gimmick.green)
		Gimmick.coverRing.show(true, 0)
		local disc = makePart(folder, Gimmick.green, Enum.Material.Neon, 0.55) :: Part
		disc.Shape = Enum.PartType.Cylinder
		disc.Size = Vector3.new(0.12, 6.4, 6.4)
		Gimmick.coverDisc = disc
		local shell = makePart(folder, Gimmick.green, Enum.Material.ForceField, 0.1) :: Part
		shell.Shape = Enum.PartType.Ball
		shell.Size = Vector3.one * 7.5
		Gimmick.coverShell = shell
	end
	Gimmick.covered = true
	if Gimmick.coverAnnounced ~= Gimmick.coverCast then
		Gimmick.coverAnnounced = Gimmick.coverCast
		Gimmick.banner("BossCoverSafe")
	end
	local footY = math.max(origin.Y, root.Position.Y - humanoid.HipHeight - root.Size.Y / 2)
	local cf = CFrame.new(root.Position.X, footY, root.Position.Z)
	local pulse = 0.5 + 0.5 * math.sin(now * 8)
	Gimmick.coverRing.place(cf * CFrame.Angles(0, now * 1.5, 0), 3.3 + pulse * 0.3, 0.45, 0.55, 0.3, 1.15)
	Gimmick.coverDisc.CFrame = cf * CFrame.new(0, 0.35, 0) * Threat.discTilt
	Gimmick.coverShell.CFrame = CFrame.new(root.Position)
end

function Gimmick.stepGuides(now: number, arena: Instance?)
	for model, link in Gimmick.guides do
		if not motionTrackers.smoothMovers[model] or model.Parent == nil or model.Parent ~= arena then
			link.folder:Destroy()
			Gimmick.guides[model] = nil
		end
	end
	if not arena then
		return
	end
	local pillars: { any }? = nil
	for model in motionTrackers.smoothMovers do
		local body = model.PrimaryPart
		if model.Parent ~= arena or not body or not string.match(model.Name, "^TrackingDumbbell_") then
			continue
		end
		if pillars == nil then
			local found = {}
			for _, child in arena:GetChildren() do
				if child:IsA("Model") and string.match(child.Name, "^ArenaPillar_") and child.PrimaryPart then
					local col = child.PrimaryPart
					table.insert(found, {
						pillarId = #found + 1,
						x = col.Position.X,
						z = col.Position.Z,
						radius = col.Size.Y / 2,
						y = col.Position.Y - 2,
					})
				end
			end
			pillars = found
		end
		local from = body.Position
		local target: any = BossGimmickRules.findNearestPillar(from.X, from.Z, pillars :: any)
		local link = Gimmick.guides[model]
		if target == nil then
			if link then
				link.folder:Destroy()
				Gimmick.guides[model] = nil
			end
			continue
		end
		if not link then
			local folder = Instance.new("Folder")
			folder.Name = "DumbbellPillarGuide"
			folder.Parent = ensureRoot()
			link = {
				folder = folder,
				dashes = Threat.bars(folder, Gimmick.dashCount, Gimmick.yellow),
				ring = Threat.ring(folder, 16, Gimmick.yellow),
			}
			link.ring.show(true, 0.1)
			Gimmick.guides[model] = link
		end
		local center = Vector3.new(target.x, target.y, target.z)
		local delta = center - from
		local length = math.max(0, delta.Magnitude - target.radius)
		local pitch = math.max(Gimmick.dashPitch, length / Gimmick.dashCount)
		local shift = (now * 12) % pitch
		local frame = if delta.Magnitude > 0.05 then CFrame.lookAt(from, center) else CFrame.new(from)
		for i, dash in link.dashes do
			local start = (i - 1) * pitch + shift
			local stop = math.min(length, start + pitch * 0.55)
			if stop - start > 0.1 then
				dash.Size = Vector3.new(0.55, 0.55, stop - start)
				dash.CFrame = frame * CFrame.new(0, 0, -(start + stop) / 2)
				dash.Transparency = 0.05
			else
				dash.Transparency = 1
			end
		end
		link.ring.place(CFrame.new(center), target.radius + 0.9 + 0.4 * math.sin(now * 6), 0, 0.5, 1.1, 1.15)
	end
end

function Gimmick.stepShields(now: number)
	for shell, state in Gimmick.shields do
		if shell.Parent == nil then
			Gimmick.shields[shell] = nil
			continue
		end
		local endAt = shell:GetAttribute("ReflectEndAt")
		local cracking = shell:GetAttribute("ReflectCracking") == true
			or (isFinite(endAt) and now >= (endAt :: number) - BossGimmickRules.P046_CRACK_WARN_LEAD_SEC)
		local shake = if cracking then 0.35 * math.sin(now * 70) else 0
		local flicker = if cracking then 0.5 + 0.5 * math.sin(now * 40) else 0
		local frame = state.center * CFrame.new(shake, 0, -shake) * CFrame.Angles(0, now * 0.8, 0)
		shell.Transparency = if cracking then 0.1 + 0.6 * flicker else 0.35
		for _, child in shell:GetChildren() do
			if child:IsA("BasePart") then
				local offset = child:GetAttribute("BaseOffset")
				local base = child:GetAttribute("BaseTransparency")
				if typeof(offset) == "CFrame" and isFinite(base) then
					child.CFrame = frame * offset
					if child.Name == "ShieldCrack" then
						child.Transparency = if cracking then 0.25 * flicker else 1
					elseif cracking then
						child.Transparency = math.clamp((base :: number) + 0.6 * flicker, 0, 1)
					end
				end
			end
		end
	end
end

function Gimmick.step(now: number)
	if Gimmick.coverUntil == nil and next(motionTrackers.smoothMovers) == nil and next(Gimmick.guides) == nil then
		Gimmick.stepShields(now)
		return
	end
	local root = findArenaBossRoot()
	local arena = root and root.Parent and root.Parent.Parent
	if arena and arena:GetAttribute("EncounterId") ~= instanceId then
		arena = nil
	end
	Gimmick.stepCover(now, arena)
	Gimmick.stepGuides(now, arena)
	Gimmick.stepShields(now)
end

-- Dumbbells hover overhead while arming, then drop to chase height.
function Gimmick.hoverLift(model: Model, now: number): number
	local armedAt = model:GetAttribute("DumbbellArmedAt")
	if not isFinite(armedAt) then
		return 0
	end
	local left = (armedAt :: number) - now
	if left <= 0 then
		return 0
	end
	return (9 + math.sin(now * 6) * 0.8) * math.clamp(left / 0.4, 0, 1)
end

local function createRecord(key: string, p: any): Record
	local folder = Instance.new("Folder")
	folder.Name = key
	local dx, dz = normalizeDir2(p.dirX, p.dirZ)
	local mode = TelegraphVisualRules.resolveTelegraphVisualMode(p.patternCode, p.geometry.shape)
	-- P014 arrives as an arena Circle. The dome is replicated separately.
	local draw = buildVisual(p, folder, if p.patternCode == "P014" then "BreathStream3D" else mode, key)
	local pos = Vector3.new(p.originX, p.floorY, p.originZ)
	if p.patternCode == "P056" then
		coverOrigin = pos
		Gimmick.coverCast = p.castId
		Gimmick.coverUntil = p.hitEndServerTime
	end
	if p.isHazard then
		-- The server launches a new, independently numbered hazard at impact.
		for _, prior in records do
			if
				not prior.isHazard
				and prior.castId == p.castId
				and prior.patternCode == p.patternCode
				and math.abs(prior.hitStartServerTime - p.hitStartServerTime) < 0.3
				and (Vector3.new(prior.originX, prior.floorY, prior.originZ) - pos).Magnitude < 1
				and prior.mode == mode
			then
				prior.handedOff = true
				prior.folder.Parent = nil
			end
		end
		if mode == "ResidualPool3D" then
			cue(p.castId, p.stageId, "BossHazardLoop", pos, key, p.hitEndServerTime)
		elseif mode == "WaveWall3D" then
			cue(p.castId, p.stageId, "BossJumpWave", pos)
		elseif mode == "BreathStream3D" then
			cue(p.castId, p.stageId, "BossLaserBeam", pos, nil, p.hitEndServerTime)
		end
	elseif p.kind == "Spawn" then
		if p.patternCode == "N05" then
			cue(p.castId, p.stageId, "BossTailWhistle", pos)
		end
		if HEAVY_PATTERNS[p.patternCode] and p.stageId == 1 then
			cue(p.castId, 0, "BossChargeHum", pos, nil, p.hitStartServerTime)
		end
		if p.patternCode == "P032" or p.patternCode == "P058" then
			cue(p.castId, p.stageId, "BossDumbbellSpin", pos, nil, p.hitEndServerTime)
		end
		if p.patternCode == "P058" and p.stageId == 1 then
			Gimmick.banner("BossDumbbellLure")
		end
	end
	return {
		folder = folder,
		draw = draw,
		drawThreat = Threat.attach(p, folder, mode),
		lockedAt = if p.locked == true or p.kind == "Lock"
			then (if isFinite(p.lockAtServerTime) then p.lockAtServerTime else p.startServerTime)
			else nil,
		mode = mode,
		castId = p.castId,
		stageId = p.stageId,
		patternCode = p.patternCode,
		seq = p.seq,
		originX = p.originX,
		originZ = p.originZ,
		floorY = p.floorY,
		dirX = dx,
		dirZ = dz,
		targetOriginX = p.originX,
		targetOriginZ = p.originZ,
		targetDirX = dx,
		targetDirZ = dz,
		originRef = p.originRef,
		followBoss = p.followBoss == true,
		followTargetUserId = p.followTargetUserId,
		startServerTime = p.startServerTime,
		hitStartServerTime = p.hitStartServerTime,
		hitEndServerTime = p.hitEndServerTime,
		isHazard = p.isHazard == true,
		locked = p.locked == true or p.kind == "Lock",
		flashed = false,
		handedOff = false,
		geometry = p.geometry,
		defenseTag = if type(p.defenseTag) == "string" then p.defenseTag else nil,
		isSafeArea = p.isSafeArea == true or (type(p.geometry) == "table" and p.geometry.isSafeArea == true),
		ringStartR = if isFinite(p.ringStartR) then p.ringStartR else nil,
		ringSpeed = if isFinite(p.ringSpeed) then p.ringSpeed else nil,
		ringMaxR = if isFinite(p.ringMaxR) then p.ringMaxR else nil,
	}
end

-- Replicated animation markers lead the stage-clock fallback. Only associate
-- a marker with the closest pending attack on the current encounter model.
local observedMarker: number? = nil
-- Hidden basic stages have no Spawn/End packets. Their replicated clip markers
-- drive the same limb visual without manufacturing a server hit window.
local basicFolder: Folder? = nil
local basicDraw: ((CFrame, number, number) -> ())? = nil
local basicHit: number? = nil
local basicStage = 0
local basicLead = 0
local function clearBasic()
	if basicFolder then
		basicFolder:Destroy()
		basicFolder = nil
	end
	basicDraw = nil
	basicHit = nil
end
local function markerStep(now: number)
	if not instanceId then
		return
	end
	local root = findArenaBossRoot()
	if not root then
		clearBasic()
		return
	end
	local model = root.Parent
	if not model then
		return
	end
	local phase = model:GetAttribute("BossPhase")
	local clip = model:GetAttribute("BossAnimClip")
	local basic = type(clip) == "string"
		and string.find(clip, "Boss_Common_Basic_", 1, true) ~= nil
		and (phase == "Telegraph" or phase == "Active")
	if basicDraw then
		if not basic then
			clearBasic()
		else
			basicDraw(
				root.CFrame,
				1,
				if basicHit then now - basicHit else math.clamp(now - basicLead - 0.25, -0.25, -0.02)
			)
		end
	end
	local seq = model:GetAttribute("BossMarkerSeq")
	if type(seq) ~= "number" or observedMarker == seq then
		return
	end
	local first = observedMarker == nil
	observedMarker = seq
	if first and not basic then
		return
	end
	local marker = model:GetAttribute("BossLastMarker")
	local param = model:GetAttribute("BossMarkerParam")
	local selected: Record? = nil
	for _, r in records do
		if
			not r.isHazard
			and r.startServerTime <= now
			and now <= r.hitEndServerTime
			and (not selected or math.abs(r.hitStartServerTime - now) < math.abs(selected.hitStartServerTime - now))
		then
			selected = r
		end
	end
	if marker == "HitEnd" then
		clearBasic()
	end
	if not selected then
		if basic and (marker == "Telegraph" or marker == "HitStart") then
			if marker == "Telegraph" or basicHit then
				clearBasic()
			end
			if not basicFolder then
				basicStage = if clip == "Boss_Common_Basic_LeftHook"
					then 2
					elseif clip == "Boss_Common_Basic_RightCross" then 1
					else basicStage + 1
				local folder = Instance.new("Folder")
				folder.Name = "BasicMarker"
				basicDraw = buildVisual(
					{ geometry = {}, stageId = basicStage, patternCode = "BasicAttack" },
					folder,
					"LimbFlashOnly"
				)
				basicFolder = folder
				basicLead = now
			end
			basicHit = if marker == "HitStart" then now else nil
			if basicDraw and basicFolder then
				basicFolder.Parent = ensureRoot()
				basicDraw(root.CFrame, 1, if basicHit then 0 else -0.25)
			end
		end
		return
	end
	local record = selected
	if
		(marker == "ChargeFlash" or (marker == "SFX" and param == "BossFlashCue"))
		and TelegraphVisualRules.hasFlashCue(record.patternCode, record.stageId)
		and now < record.hitStartServerTime
	then
		record.flashed = true
		-- Explicit SFX markers already play through CombatController.
		if marker == "SFX" then
			BossGimmickRules.shouldPlayBossCue(playedCues, record.castId, record.stageId, "BossFlashCue")
		else
			cue(record.castId, record.stageId, "BossFlashCue", root.Position)
		end
	elseif marker == "HitStart" and (record.mode == "LimbFlashOnly" or record.mode == "GroundFillTelegraph") then
		record.flashed = true
	end
end
local fireP056ArenaBlast: (Vector3, number, number) -> ()

local function stepRecords(now: number, dt: number)
	markerStep(now)
	for key, record in records do
		if now > record.hitEndServerTime then
			destroyRecord(key)
			continue
		end
		if record.handedOff or now < record.startServerTime then
			debugSyncRecord(key, record)
			continue
		end
		updateRecordFollow(record, dt)
		debugSyncRecord(key, record)
		local elapsed = now - record.hitStartServerTime
		local progress = math.clamp(
			(now - record.startServerTime) / math.max(0.001, record.hitStartServerTime - record.startServerTime),
			0,
			1
		)
		local pos = Vector3.new(record.originX, record.floorY, record.originZ)
		local cf = CFrame.lookAt(pos, pos + Vector3.new(record.dirX, 0, record.dirZ))
		record.draw(cf, progress, if record.flashed and elapsed < -FLASH_LEAD then -FLASH_LEAD else elapsed)
		if record.drawThreat then
			record.drawThreat(record, cf, progress, elapsed)
		end
		debugSyncRecord(key, record)
		if not record.folder.Parent then
			record.folder.Parent = ensureRoot()
		end
		if record.patternCode == "P014" and elapsed >= 0 and not record.isHazard then
			cue(record.castId, record.stageId, "BossLaserBeam", pos, nil, record.hitEndServerTime)
		end
		if record.patternCode == "P056" and elapsed >= 0 and not record.isHazard and record.blastFired ~= true then
			record.blastFired = true
			local blastRadius = if type(record.geometry) == "table" and isFinite(record.geometry.radius)
				then math.max(55, record.geometry.radius :: number)
				else 75
			fireP056ArenaBlast(pos, blastRadius, now)
		end
		if not record.flashed and elapsed >= -FLASH_LEAD then
			record.flashed = true
			local code = record.patternCode
			if elapsed < 0 and TelegraphVisualRules.hasFlashCue(code, record.stageId) then
				cue(record.castId, record.stageId, "BossFlashCue", pos)
			end
		end
	end
end

type ArenaBlast = {
	folder: Folder,
	dome: BasePart,
	ring: BasePart,
	pillar: BasePart,
	origin: Vector3,
	maxRadius: number,
	born: number,
	duration: number,
}
local arenaBlasts: { ArenaBlast } = {}

local function clearArenaBlasts()
	for _, blast in arenaBlasts do
		blast.folder:Destroy()
	end
	table.clear(arenaBlasts)
end

local function stepArenaBlasts(now: number)
	for i = #arenaBlasts, 1, -1 do
		local blast = arenaBlasts[i]
		local t = (now - blast.born) / blast.duration
		if t >= 1 then
			blast.folder:Destroy()
			table.remove(arenaBlasts, i)
		else
			local eased = 1 - (1 - t) * (1 - t)
			local curDiam = math.max(8, blast.maxRadius * 2 * eased)
			blast.dome.Size = Vector3.new(curDiam, curDiam * 0.55, curDiam)
			blast.dome.CFrame = CFrame.new(blast.origin.X, blast.origin.Y, blast.origin.Z)
			blast.dome.Transparency = 0.25 + 0.75 * (t * t)

			blast.ring.Size = Vector3.new(math.max(1.2, 5.5 * (1 - t)), curDiam * 1.06, curDiam * 1.06)
			blast.ring.CFrame = CFrame.new(blast.origin.X, blast.origin.Y + 0.6, blast.origin.Z)
				* CFrame.Angles(0, 0, math.pi / 2)
			blast.ring.Transparency = 0.12 + 0.88 * t

			local pillarHeight = 36 * (0.4 + 0.6 * eased)
			local pillarDiam = math.max(2, 22 * (1 - t * 0.7))
			blast.pillar.Size = Vector3.new(pillarHeight, pillarDiam, pillarDiam)
			blast.pillar.CFrame = CFrame.new(blast.origin.X, blast.origin.Y + pillarHeight * 0.5, blast.origin.Z)
				* CFrame.Angles(0, 0, math.pi / 2)
			blast.pillar.Transparency = 0.18 + 0.82 * (t * t)
		end
	end
end

fireP056ArenaBlast = function(origin: Vector3, maxRadius: number, now: number)
	local reduced = currentReducedVfx()
	local theme = palette()
	local blastColor = color(theme.accent)
	local primaryColor = color(theme.primary)
	local folder = Instance.new("Folder")
	folder.Name = "P056ArenaBlast"
	folder.Parent = ensureRoot()

	local dome = makePart(folder, blastColor, Enum.Material.Neon, 0.25)
	dome.Shape = Enum.PartType.Ball
	dome.Size = Vector3.new(12, 8, 12)
	dome.CFrame = CFrame.new(origin)

	local ring = makePart(folder, primaryColor, Enum.Material.Neon, 0.12)
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(5.5, 12, 12)
	ring.CFrame = CFrame.new(origin.X, origin.Y + 0.6, origin.Z) * CFrame.Angles(0, 0, math.pi / 2)

	local pillar = makePart(folder, WHITE, Enum.Material.Neon, 0.18)
	pillar.Shape = Enum.PartType.Cylinder
	pillar.Size = Vector3.new(28, 18, 18)
	pillar.CFrame = CFrame.new(origin.X, origin.Y + 14, origin.Z) * CFrame.Angles(0, 0, math.pi / 2)

	local burstAnchor = carrier(folder)
	burstAnchor.CFrame = CFrame.new(origin + Vector3.yAxis * 3)
	local sparks = mist(burstAnchor, blastColor, false, 0)
	sparks.Speed = NumberRange.new(38, 82)
	sparks.Lifetime = NumberRange.new(0.45, 0.85)
	sparks.Size = NumberSequence.new(2.2, 0.4)
	sparks.Acceleration = Vector3.new(0, -35, 0)
	emit(sparks, if reduced then 14 else 42)

	local smoke = mist(burstAnchor, primaryColor, true, 0)
	smoke.Speed = NumberRange.new(24, 58)
	smoke.Lifetime = NumberRange.new(0.55, 1.0)
	smoke.Size = NumberSequence.new(3.0, 9.0)
	emit(smoke, if reduced then 10 else 28)

	table.insert(arenaBlasts, {
		folder = folder,
		dome = dome,
		ring = ring,
		pillar = pillar,
		origin = origin,
		maxRadius = maxRadius,
		born = now,
		duration = 0.70,
	})

	if overlay and type(overlay.blast) == "function" then
		overlay.blast(blastColor, now, reduced)
	end
	CameraShakeDriver.triggerPreset(if reduced then "Medium" else "Ultra")
	CameraShakeDriver.triggerFovPunch(if reduced then "Medium" else "Ultra")
	SoundManager.playCue("BossPillarCrash", { position = origin })
end

type Echo = { part: MeshPart, born: number, streak: Beam? }
type Wake = { part: BasePart, born: number, lines: { Beam } }
type Charge = {
	width: number?,
	castId: number?,
	model: Model,
	wind: BasePart?,
	body: MeshPart?,
	last: number,
	echoes: { Echo },
	wakes: { Wake },
	ground: CFrame,
}
local charge: Charge? = nil
local steam: { cast: number, part: BasePart, head: Instance?, born: number, nextPuff: number, puff: ParticleEmitter }? =
	nil
local arenaY: number? = nil

local function clearSteam(cast: number?)
	if steam and (not cast or cast == steam.cast) then
		steam.part:Destroy()
		steam = nil
	end
end

local function startSteam(cast: number)
	clearSteam(nil)
	local root = findArenaBossRoot()
	if not root or not root.Parent then
		return
	end
	local head = root.Parent:FindFirstChild("mixamorig:Head", true) or root.Parent:FindFirstChild("Head", true)
	local part = carrier(ensureRoot())
	part.Name = "ExhaustionSteam"
	local puff = mist(part, WHITE, true, 0)
	puff.LightEmission = 0.65
	puff.Size = NumberSequence.new(0.6, 3.2)
	puff.Speed = NumberRange.new(5, 9)
	puff.Acceleration = Vector3.new(0, 6, 0)
	puff.Lifetime = NumberRange.new(0.42, 0.68)
	steam = { cast = cast, part = part, head = head, born = Workspace:GetServerTimeNow(), nextPuff = 0, puff = puff }
end

local function stepSteam(now: number)
	local s = steam
	if not s then
		return
	end
	local root = findArenaBossRoot()
	if not root or now - s.born >= 4.8 then
		clearSteam(nil)
		return
	end
	if now >= s.nextPuff and now - s.born < 4.2 then
		local head = bonePosition(s.head, root.Position + Vector3.yAxis * 3)
		for _, sign in { -1, 1 } do
			s.part.CFrame = CFrame.new(head + root.CFrame.RightVector * sign * 1.15)
				* root.CFrame.Rotation
				* CFrame.Angles(0, 0, -sign * 0.38)
			emit(s.puff, 8)
		end
		s.nextPuff = now + 0.28
	end
end

local function clearCharge()
	local state = charge
	if not state then
		return
	end
	if state.wind then
		state.wind:Destroy()
	end
	for _, echo in state.echoes do
		echo.part:Destroy()
	end
	for _, wake in state.wakes do
		wake.part:Destroy()
	end
	charge = nil
end

-- Dash attributes can outlive a stop packet. Ignore that dash and residual
-- velocity until a new dash or cast arrives.
local stoppedAt: number? = nil
local function stopCharge(castId: number?)
	local matches = castId == nil or (charge ~= nil and charge.castId == castId)
	for key, record in records do
		if record.patternCode == "N06" and (castId == nil or record.castId == castId) then
			matches = true
			closed[key] = true
			destroyRecord(key)
		end
	end
	if matches then
		stoppedAt = Workspace:GetServerTimeNow()
		clearCharge()
	end
end

local function windStreaks(cf: CFrame, width: number?)
	local wind = carrier(ensureRoot())
	wind.Name = "ChargeWind"
	wind.CFrame = cf
	local theme = palette()
	for i = -1, 1 do
		local pos = Vector3.new(i * (if width then width / 2 else 2.4), if i == 0 then 2.5 else 0, -3.4)
		local trail = Instance.new("Trail")
		trail.Attachment0 = socket(wind, CFrame.new(pos - Vector3.yAxis * 0.175))
		trail.Attachment1 = socket(wind, CFrame.new(pos + Vector3.yAxis * 0.175))
		trail.Texture = "rbxasset://textures/particles/smoke_main.dds"
		trail.Color = ColorSequence.new(color(theme.accent), color(theme.primary))
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.Transparency = NumberSequence.new(0.24, 1)
		trail.LightEmission = 0.9
		trail.Lifetime = 0.15
		trail.FaceCamera = true
		trail.Parent = wind
	end
	return wind
end

local function dashEcho(state: Charge, now: number)
	local body = state.body
	if not body or not body.Parent then
		body = nil
		for _, part in state.model:GetDescendants() do
			if
				part:IsA("MeshPart")
				and part.Archivable
				and part.Transparency < 0.8
				and (not body or part.Size.Magnitude > body.Size.Magnitude)
			then
				body = part
			end
		end
		state.body = body
	end
	if not body then
		return
	end
	local cap = TelegraphVisualRules.vfxBudget(currentReducedVfx()).echoes
	while #state.echoes >= cap do
		table.remove(state.echoes, 1).part:Destroy()
	end
	local ghost = body:Clone()
	-- Keep the posed skeleton, stripping scripts, constraints and surface maps before parenting.
	local bones: { [string]: Bone } = {}
	for _, bone in body:GetDescendants() do
		if bone:IsA("Bone") then
			bones[bone.Name] = bone
		end
	end
	for _, obj in ghost:GetDescendants() do
		if obj:IsA("Bone") then
			local original = bones[obj.Name]
			if original and original:IsA("Bone") then
				obj.Transform = original.Transform
			end
		else
			obj:Destroy()
		end
	end
	ghost.Name = "DashEcho"
	ghost.Anchored = true
	ghost.CanCollide = false
	ghost.CanTouch = false
	ghost.CanQuery = false
	ghost.CastShadow = false
	ghost.TextureID = ""
	ghost.Material = Enum.Material.SmoothPlastic
	ghost.Color = color(palette().primary)
	ghost.Transparency = TelegraphVisualRules.resolveDashEchoSpec(currentReducedVfx()).startTransparency
	-- Span the lane in dash space without stretching the posed mesh or its bones.
	local streak: Beam? = nil
	if state.width then
		local frame = ghost.CFrame:ToObjectSpace(state.ground)
		local half = state.width / 2
		local left = socket(ghost, frame * CFrame.new(-half, 2.5, 0))
		local right = socket(ghost, frame * CFrame.new(half, 2.5, 0))
		streak = stroke(ghost, left, right, color(palette().accent), 0.18)
		streak.Width1 = streak.Width0
		streak.Transparency = NumberSequence.new(ghost.Transparency)
	end
	ghost.Parent = ensureRoot()
	table.insert(state.echoes, { part = ghost, born = now, streak = streak })
end

local function rupture(state: Charge, now: number, braking: boolean)
	local part = carrier(ensureRoot())
	part.CFrame = state.ground
	local theme = palette()
	local lines = {}
	local half = if state.width then state.width / 2 else 4.6
	local scale = if state.width then state.width / N06_BASE_WIDTH else 1
	for _, sign in { -1, 1 } do
		local tip = socket(part, CFrame.new(sign * half, 1.25, 4))
		if not braking then
			local fin =
				stroke(part, socket(part, CFrame.new(sign * 0.45 * scale, 0, 0)), tip, color(theme.primary), 0.86)
			fin.Color = ColorSequence.new(color(theme.accent), color(theme.primary))
			fin.Texture = "rbxasset://textures/particles/smoke_main.dds"
			table.insert(lines, fin)
		end
		local origin = socket(part, CFrame.new(sign * 1.1 * scale, 0, 0) * CFrame.Angles(0, 0, -sign * 0.95))
		for _, dust in { true, false } do
			local e = mist(part, if dust then color(theme.particle) else color(theme.accent), dust, 0)
			e.Parent = origin
			e.Speed = NumberRange.new(10, if braking then 28 else 18)
			e.Lifetime = NumberRange.new(0.18, 0.35)
			e.Acceleration = Vector3.new(0, if dust then -12 else -64, 0)
			if dust then
				e.Size = NumberSequence.new(0.7, if braking then 4 else 2.2)
			end
			emit(e, if braking then 14 else 4)
		end
	end
	table.insert(state.wakes, { part = part, born = now, lines = lines })
end

local function stepCharge(now: number)
	stepSteam(now)
	stepArenaBlasts(now)
	local state = charge
	if state then
		if not state.model.Parent or state.model:GetAttribute("BossInstanceId") ~= instanceId then
			clearCharge()
			return
		end
		local echoSpec = TelegraphVisualRules.resolveDashEchoSpec(currentReducedVfx())
		for i = #state.echoes, 1, -1 do
			local echo = state.echoes[i]
			local t = (now - echo.born) / echoSpec.durationSec
			if t >= 1 then
				echo.part:Destroy()
				table.remove(state.echoes, i)
			else
				echo.part.Transparency = echoSpec.startTransparency + (1 - echoSpec.startTransparency) * t
				if echo.streak then
					echo.streak.Transparency = NumberSequence.new(echo.part.Transparency)
				end
			end
		end
		for i = #state.wakes, 1, -1 do
			local wake = state.wakes[i]
			local t = (now - wake.born) / 0.35
			if t >= 1 then
				wake.part:Destroy()
				table.remove(state.wakes, i)
			else
				for _, line in wake.lines do
					line.Width0 = 0.86 * (1 - t)
					line.Transparency = NumberSequence.new(t)
				end
			end
		end
	end
	if not instanceId then
		return
	end
	for model, track in trackedBossModels do
		local root = model.PrimaryPart
		if not model.Parent or not root or model:GetAttribute("BossInstanceId") ~= instanceId then
			continue
		end
		local pos = root.Position
		local start, finish = model:GetAttribute("BossDashStartAt"), model:GetAttribute("BossDashEndAt")
		local dashing = isFinite(start) and isFinite(finish) and now >= start and now <= finish
		local delta = Vector3.new(pos.X - (track.lastX or pos.X), 0, pos.Z - (track.lastZ or pos.Z))
		local dt = now - (track.lastAt or now)
		track.lastX, track.lastZ, track.lastAt = pos.X, pos.Z, now
		local speeding = dt > 0.0001 and delta.Magnitude / dt > 45 and delta.Magnitude < 35
		if stoppedAt then
			if not dashing or start <= stoppedAt then
				return
			end
			stoppedAt = nil
		end
		if dashing or speeding then
			local width, castId = nil, nil
			for _, record in records do
				if
					record.patternCode == "N06"
					and now >= record.hitStartServerTime
					and now <= record.hitEndServerTime
				then
					width, castId = record.geometry.width, record.castId
					break
				end
			end
			if
				state
				and (
					state.model ~= model
					or (castId and (castId ~= state.castId or width ~= state.width))
					or (not state.wind and state.castId ~= castId)
				)
			then
				clearCharge()
				state = nil
			end
			local facing = if delta.Magnitude > 0.05 then delta.Unit else root.CFrame.LookVector
			local cf = CFrame.lookAt(pos, pos + facing)
			if not state then
				state = {
					model = model,
					castId = castId,
					width = width,
					wind = nil,
					body = nil,
					last = -math.huge,
					echoes = {},
					wakes = {},
					ground = cf,
				}
				charge = state
			end
			local wind = state.wind or windStreaks(cf, state.width)
			state.wind = wind
			wind.CFrame = cf
			state.ground = CFrame.new(pos.X, arenaY or pos.Y - root.Size.Y / 2, pos.Z) * cf.Rotation
			if now - state.last >= 0.045 then
				state.last = now
				dashEcho(state, now)
				rupture(state, now, false)
			end
		elseif state and state.wind then
			state.wind:Destroy()
			state.wind = nil
			rupture(state, now, true)
		elseif state and #state.wakes == 0 and #state.echoes == 0 then
			clearCharge()
		end
		return
	end
	clearCharge()
end

type StunDizzy = {
	folder: Folder,
	bars: { BasePart },
	crosses: { BasePart },
	halo: BasePart,
	head: Instance?,
	lift: number,
	fallbackOffset: Vector3,
	startedAt: number,
	nextSfxAt: number,
	connections: { RBXScriptConnection },
}
local stunDizzyByBoss: { [Model]: StunDizzy } = {}
-- Bosses whose reset arrived before BossPhase replicated; held off until the phase leaves Stunned.
local stunDizzyResetHold: { [Model]: number } = {}
local STUN_DIZZY = {
	STAR_COUNT = 5,
	RADIUS = 2.4,
	STAR_COLOR = Color3.fromRGB(253, 224, 71),
	HALO_COLOR = Color3.fromRGB(186, 230, 253),
	SFX_INTERVAL = 1.35,
	MAX_DY = 80,
	MAX_DIST = 400,
	RESET_HOLD_SEC = 1.0,
}

local function clearStunDizzy(model: Model)
	local entry = stunDizzyByBoss[model]
	if entry == nil then
		return
	end
	stunDizzyByBoss[model] = nil
	for _, connection in entry.connections do
		connection:Disconnect()
	end
	table.clear(entry.connections)
	entry.folder:Destroy()
end

local function clearAllStunDizzy(holdUntilPhaseChange: boolean?)
	for model in stunDizzyByBoss do
		if holdUntilPhaseChange == true then
			stunDizzyResetHold[model] = os.clock() + STUN_DIZZY.RESET_HOLD_SEC
		end
		clearStunDizzy(model)
	end
end

local function findStunDizzyHead(model: Model): (Instance?, boolean)
	local rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")
	if rigDesc ~= nil then
		for _, propName in { "HeadBase", "Head" } do
			local ok, bone = pcall(function()
				return (rigDesc :: any)[propName]
			end)
			if ok and typeof(bone) == "Instance" and bone:IsA("Bone") then
				return bone, true
			end
		end
	end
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
	return headPart or primaryBone or tipBone, false
end

local function layoutStunDizzy(entry: StunDizzy, root: BasePart, now: number)
	local elapsed = math.max(0, now - entry.startedAt)
	local origin = bonePosition(entry.head, root.Position + entry.fallbackOffset) + Vector3.new(0, entry.lift, 0)
	for index = 1, STUN_DIZZY.STAR_COUNT do
		local point = BossCutsceneRules.computeDizzyStarOffset(elapsed, index, STUN_DIZZY.STAR_COUNT, STUN_DIZZY.RADIUS)
		local cf = CFrame.new(origin + Vector3.new(point.x, point.y, point.z))
			* CFrame.Angles(0, math.rad(point.spinDeg), math.rad(45))
		entry.bars[index].CFrame = cf
		entry.crosses[index].CFrame = cf * CFrame.Angles(0, 0, math.rad(90))
	end
	entry.halo.CFrame = CFrame.new(origin + Vector3.new(0, 0.2, 0))
		* CFrame.Angles(math.rad(68), math.rad(elapsed * 80), math.rad(16))
end

local function spawnStunDizzy(model: Model, root: BasePart, now: number): StunDizzy
	clearStunDizzy(model)
	local folder = Instance.new("Folder")
	folder.Name = "VFX_Boss_DizzyStars"
	local bars: { BasePart } = {}
	local crosses: { BasePart } = {}
	for index = 1, STUN_DIZZY.STAR_COUNT do
		local bar = makePart(folder, STUN_DIZZY.STAR_COLOR, Enum.Material.Neon, 0)
		bar.Name = "Star" .. tostring(index) .. "A"
		bar.Size = Vector3.new(1.15, 0.14, 0.14)
		local cross = makePart(folder, STUN_DIZZY.STAR_COLOR, Enum.Material.Neon, 0)
		cross.Name = "Star" .. tostring(index) .. "B"
		cross.Size = Vector3.new(1.15, 0.14, 0.14)
		bars[index] = bar
		crosses[index] = cross
	end
	local halo = makePart(folder, STUN_DIZZY.HALO_COLOR, Enum.Material.Neon, 0.28) :: Part
	halo.Name = "Halo"
	halo.Size = Vector3.new(0.12, 4.8, 4.8)
	halo.Shape = Enum.PartType.Cylinder

	local boxCf, boxSize = model:GetBoundingBox()
	local heightAttr = model:GetAttribute("GymBodyHeight")
	local bossHeight = math.clamp(if isFinite(heightAttr) then heightAttr :: number else boxSize.Y, 4.0, 36.0)
	local head, isRigBone = findStunDizzyHead(model)
	local entry: StunDizzy = {
		folder = folder,
		bars = bars,
		crosses = crosses,
		halo = halo,
		head = head,
		lift = math.clamp(bossHeight * 0.2, 1.8, 2.8) + (if isRigBone then bossHeight * 0.06 else 0),
		fallbackOffset = boxCf.Position + Vector3.new(0, boxSize.Y * 0.34, 0) - root.Position,
		startedAt = now,
		nextSfxAt = now,
		connections = {},
	}
	stunDizzyByBoss[model] = entry
	local function onStateChanged()
		if model:GetAttribute("BossPhase") ~= "Stunned" or model:GetAttribute("Alive") == false then
			clearStunDizzy(model)
		end
	end
	table.insert(entry.connections, model:GetAttributeChangedSignal("BossPhase"):Connect(onStateChanged))
	table.insert(entry.connections, model:GetAttributeChangedSignal("Alive"):Connect(onStateChanged))
	table.insert(
		entry.connections,
		model.Destroying:Connect(function()
			clearStunDizzy(model)
		end)
	)
	layoutStunDizzy(entry, root, now)
	folder.Parent = ensureRoot()
	return entry
end

-- Returns the boss root only for a living, stunned boss in the local player's encounter.
-- BossDizzySpin is a 2D cue, so bosses in other instances must stay silent.
local function stunnedBossRoot(model: Model, viewerPos: Vector3?): BasePart?
	if
		viewerPos == nil
		or model.Parent == nil
		or model:GetAttribute("BossPhase") ~= "Stunned"
		or model:GetAttribute("Alive") == false
	then
		return nil
	end
	local attr = model:GetAttribute("BossInstanceId")
	if instanceId ~= nil and attr ~= nil and attr ~= instanceId then
		return nil
	end
	local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return nil
	end
	local delta = root.Position - viewerPos
	if math.abs(delta.Y) > STUN_DIZZY.MAX_DY or delta.Magnitude > STUN_DIZZY.MAX_DIST then
		return nil
	end
	return root
end

local function stepStunDizzy(now: number)
	local viewerPos: Vector3? = nil
	if (currentFloor() or 0) > 0 then
		local character = Players.LocalPlayer.Character
		local viewerRoot = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if viewerRoot ~= nil and viewerRoot:IsA("BasePart") then
			viewerPos = viewerRoot.Position
		end
	end
	for model in stunDizzyByBoss do
		if trackedBossModels[model] == nil then
			clearStunDizzy(model)
		end
	end
	for model in trackedBossModels do
		local holdUntil = stunDizzyResetHold[model]
		if holdUntil ~= nil then
			if model:GetAttribute("BossPhase") == "Stunned" and os.clock() < holdUntil then
				continue
			end
			stunDizzyResetHold[model] = nil
		end
		local root = stunnedBossRoot(model, viewerPos)
		if root == nil then
			clearStunDizzy(model)
			continue
		end
		local entry = stunDizzyByBoss[model]
		if entry == nil or entry.folder.Parent == nil then
			entry = spawnStunDizzy(model, root, now)
		else
			layoutStunDizzy(entry, root, now)
		end
		if now >= entry.nextSfxAt then
			entry.nextSfxAt = now + STUN_DIZZY.SFX_INTERVAL
			SoundManager.playCue("BossDizzySpin")
		end
	end
end

local function clearAll()
	stopCharge()
	clearSteam(nil)
	clearArenaBlasts()
	arenaY = nil
	for model in trackedBossModels do
		trackedBossModels[model] = {}
	end
	observedMarker = nil
	basicStage = 0
	clearBasic()
	clearBlindVisual()
	clearGuide()
	Gimmick.clear()
	for key in records do
		destroyRecord(key)
	end
	for id in loops do
		stopVoice(id, true)
	end
	for model, part in objects do
		part:Destroy()
		objects[model] = nil
	end
	brazierCast = nil
	coverOrigin = nil
	table.clear(playedCues)
	if overlay then
		overlay.reset()
	end
	enraged = false
	if RunService:IsStudio() then
		BossDebugTelegraphOverlay.clearAll()
	end
end
local function resetState()
	clearAll()
	clearAllStunDizzy()
	table.clear(closed)
	instanceId = nil
	resetSeq = -1
	monsterId = nil
end
local function clearChillAura(player: Player)
	local folder = chillAuras[player]
	if folder ~= nil then
		folder:Destroy()
		chillAuras[player] = nil
	end
end

local function clearAllChillAuras()
	for player in chillAuras do
		clearChillAura(player)
	end
	table.clear(chillAuras)
end

local function ensureChillAura(player: Player, root: BasePart): Folder
	local folder = chillAuras[player]
	if folder ~= nil and folder.Parent ~= nil then
		return folder
	end
	folder = Instance.new("Folder")
	folder.Name = "BossChillAura"
	local anchor = Instance.new("Part")
	anchor.Name = "BossChillAnchor"
	anchor.Size = Vector3.new(0.4, 0.4, 0.4)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.CFrame = root.CFrame
	anchor.Parent = folder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "BossChillFrost"
	emitter.Color = ColorSequence.new(Color3.fromRGB(186, 230, 253), Color3.fromRGB(125, 211, 252))
	emitter.LightEmission = 0.45
	emitter.Size = NumberSequence.new(0.35, 0.08)
	emitter.Lifetime = NumberRange.new(0.35, 0.55)
	emitter.Rate = 18
	emitter.Speed = NumberRange.new(0.4, 1.2)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Parent = anchor
	local light = Instance.new("PointLight")
	light.Name = "BossChillLight"
	light.Color = Color3.fromRGB(125, 211, 252)
	light.Brightness = 1.15
	light.Range = 8
	light.Parent = anchor
	folder.Parent = Workspace
	chillAuras[player] = folder
	return folder
end

local function updateChillAuras()
	local seen: { [Player]: boolean } = {}
	for _, player in Players:GetPlayers() do
		seen[player] = true
		local character = player.Character
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if player:GetAttribute("BossChillDebuff") == true and root ~= nil and root:IsA("BasePart") then
			local folder = ensureChillAura(player, root)
			local anchor = folder:FindFirstChild("BossChillAnchor")
			if anchor ~= nil and anchor:IsA("BasePart") then
				anchor.CFrame = root.CFrame
			end
		else
			clearChillAura(player)
		end
	end
	for player in chillAuras do
		if seen[player] ~= true then
			clearChillAura(player)
		end
	end
end

local function onRender(dt: number)
	local now = Workspace:GetServerTimeNow()
	updateBlindVisual(now)
	updateChillAuras()
	stepStunDizzy(now)
	stepCharge(now)

	stepRecords(now, dt)
	if RunService:IsStudio() then
		BossDebugTelegraphOverlay.step(now, debugBossModel())
	end
	stepLoops(now)
	if overlay then
		local chill = Players.LocalPlayer:GetAttribute("BossFrostChill")
		overlay.step(now, dt, if isFinite(chill) then math.clamp((chill :: number) / 100, 0, 1) else 0)
	end
	-- 60 FPS client-side clone dash interpolation + ready-pose sway + dash Trail (zero server PivotTo traffic).
	for cloneModel, state in trackedClones do
		if cloneModel.Parent == nil or cloneModel.PrimaryPart == nil then
			AnimationDriver.cleanup(cloneModel)
			trackedClones[cloneModel] = nil
			continue
		end
		local sx = cloneModel:GetAttribute("CloneStartX")
		local sz = cloneModel:GetAttribute("CloneStartZ")
		local dx = cloneModel:GetAttribute("CloneDirX")
		local dz = cloneModel:GetAttribute("CloneDirZ")
		local pivotY = cloneModel:GetAttribute("ClonePivotY")
		local length = cloneModel:GetAttribute("CloneDashLength")
		if not isFinite(sx) or not isFinite(sz) or not isFinite(dx) or not isFinite(dz) or not isFinite(pivotY) then
			continue
		end
		local dirLen = math.sqrt((dx :: number) * (dx :: number) + (dz :: number) * (dz :: number))
		local ndx = if dirLen > 1e-4 then (dx :: number) / dirLen else 0
		local ndz = if dirLen > 1e-4 then (dz :: number) / dirLen else 1
		local trailInst = cloneModel.PrimaryPart:FindFirstChild("CloneDashTrail")
		local dashStart = cloneModel:GetAttribute("CloneDashStartAt")
		local dashEnd = cloneModel:GetAttribute("CloneDashEndAt")
		if isFinite(dashStart) and now >= (dashStart :: number) then
			local endAt = if isFinite(dashEnd) then dashEnd :: number else (dashStart :: number) + 0.55
			local duration = math.max(0.22, endAt - (dashStart :: number))
			local rawAlpha = math.clamp((now - (dashStart :: number)) / duration, 0, 1)
			if trailInst ~= nil and trailInst:IsA("Trail") then
				trailInst.Enabled = rawAlpha < 1
			end
			-- EaseOutQuad for snappy launch and smooth deceleration into the slash finish.
			local eased = 1 - (1 - rawAlpha) * (1 - rawAlpha)
			local dashDist = if isFinite(length) then length :: number else 44
			local curX = (sx :: number) + ndx * (dashDist * eased)
			local curZ = (sz :: number) + ndz * (dashDist * eased)
			-- Hold aggressive forward lunge stance even after reaching dash finish (no stiff upright snap).
			local tilt = math.rad(-16)
			cloneModel:PivotTo(
				CFrame.lookAt(
					Vector3.new(curX, pivotY :: number, curZ),
					Vector3.new(curX + ndx, pivotY :: number, curZ + ndz)
				) * CFrame.Angles(tilt, 0, 0)
			)
			if state.animMode ~= "Dash" then
				if AnimationDriver.ensureAnimator(cloneModel) ~= nil then
					local played = AnimationDriver.playClip(cloneModel, "Boss_AshWyvern_LungingBite_01", {
						looped = true,
						speed = 2.0,
						priority = Enum.AnimationPriority.Action,
						fadeTime = 0.05,
					})
					if not played then
						played = AnimationDriver.playClip(cloneModel, "Boss_AshWyvern_Walk", {
							looped = true,
							speed = 2.6,
							priority = Enum.AnimationPriority.Action,
							fadeTime = 0.05,
						})
					end
					if not played then
						played = AnimationDriver.playClip(cloneModel, "Boss_Pen_Walk", {
							looped = true,
							speed = 2.6,
							priority = Enum.AnimationPriority.Action,
							fadeTime = 0.05,
						})
					end
					if played then
						state.animMode = "Dash"
					end
				end
			end
		else
			if trailInst ~= nil and trailInst:IsA("Trail") then
				trailInst.Enabled = false
			end
			local spawnAt = cloneModel:GetAttribute("CloneSpawnAt")
			local readyElapsed = if isFinite(spawnAt) then math.max(0, now - (spawnAt :: number)) else 0
			local pose = BossGimmickRules.computeCloneReadyPose(readyElapsed)
			local readyY = (pivotY :: number) - pose.bobY
			cloneModel:PivotTo(
				CFrame.lookAt(
					Vector3.new(sx :: number, readyY, sz :: number),
					Vector3.new((sx :: number) + ndx, readyY, (sz :: number) + ndz)
				) * CFrame.Angles(pose.pitchRad, 0, pose.rollRad)
			)
			if state.animMode == "None" then
				if AnimationDriver.ensureAnimator(cloneModel) ~= nil then
					local played = AnimationDriver.playClip(cloneModel, "Boss_AshWyvern_Idle", {
						looped = true,
						speed = 1.0,
						priority = Enum.AnimationPriority.Idle,
						fadeTime = 0.05,
					})
					if not played then
						played = AnimationDriver.playClip(cloneModel, "Boss_Pen_Idle", {
							looped = true,
							speed = 1.0,
							priority = Enum.AnimationPriority.Idle,
							fadeTime = 0.05,
						})
					end
					if played then
						state.animMode = "Idle"
					end
				end
			end
		end
	end

	-- 60 FPS client-side Moving Safe Ring smooth orbit (server still owns hit protection).
	for ringModel in trackedMovingRings do
		if ringModel.Parent == nil or ringModel.PrimaryPart == nil then
			trackedMovingRings[ringModel] = nil
			continue
		end
		local cx = ringModel:GetAttribute("RingCenterX")
		local cz = ringModel:GetAttribute("RingCenterZ")
		local orbitR = ringModel:GetAttribute("RingOrbitR")
		local startAngle = ringModel:GetAttribute("RingStartAngle")
		local angularSpeed = ringModel:GetAttribute("RingAngularSpeed")
		local startTime = ringModel:GetAttribute("RingStartTime")
		local floorY = ringModel:GetAttribute("RingFloorY")
		if
			isFinite(cx)
			and isFinite(cz)
			and isFinite(orbitR)
			and isFinite(startAngle)
			and isFinite(angularSpeed)
			and isFinite(startTime)
			and isFinite(floorY)
		then
			local elapsed = math.max(0, now - (startTime :: number))
			local angle = (startAngle :: number) + (angularSpeed :: number) * elapsed
			local rx = (cx :: number) + math.cos(angle) * (orbitR :: number)
			local rz = (cz :: number) + math.sin(angle) * (orbitR :: number)
			ringModel:PivotTo(CFrame.new(rx, (floorY :: number) + 0.30, rz) * CFrame.Angles(0, 0, math.rad(90)))
		end
	end

	-- 60 FPS client-side Tracking Dumbbells (P058) & Cross Boomerangs (P031) smooth motion + spin.
	local smoothAlpha = 1 - math.exp(-18 * math.clamp(dt, 0, 0.1))
	for moverModel, state in motionTrackers.smoothMovers do
		if moverModel.Parent == nil or moverModel.PrimaryPart == nil then
			motionTrackers.smoothMovers[moverModel] = nil
			continue
		end
		local mx = moverModel:GetAttribute("MotionX")
		local my = moverModel:GetAttribute("MotionY")
		local mz = moverModel:GetAttribute("MotionZ")
		if not isFinite(mx) or not isFinite(my) or not isFinite(mz) then
			continue
		end
		local vxAttr = moverModel:GetAttribute("MotionVelX")
		local vzAttr = moverModel:GetAttribute("MotionVelZ")
		local updatedAt = moverModel:GetAttribute("MotionUpdatedAt")
		local spinAttr = moverModel:GetAttribute("MotionSpinSpeed")
		local vx = if isFinite(vxAttr) then vxAttr :: number else 0
		local vz = if isFinite(vzAttr) then vzAttr :: number else 0
		local extrap = if isFinite(updatedAt) then math.clamp(now - (updatedAt :: number), 0, 0.15) else 0
		local goalX = (mx :: number) + vx * extrap
		local goalZ = (mz :: number) + vz * extrap
		if not state.initialized then
			state.curX = goalX
			state.curZ = goalZ
			state.initialized = true
		else
			local dx = goalX - state.curX
			local dz = goalZ - state.curZ
			if dx * dx + dz * dz > 25 * 25 then
				state.curX = goalX
				state.curZ = goalZ
			else
				state.curX += dx * smoothAlpha
				state.curZ += dz * smoothAlpha
			end
		end
		local spinSpeed = if isFinite(spinAttr) then spinAttr :: number else 6.0
		local spinAngle = (now * spinSpeed) % (math.pi * 2)
		moverModel:PivotTo(
			CFrame.new(state.curX, (my :: number) + Gimmick.hoverLift(moverModel, now), state.curZ)
				* CFrame.Angles(0, spinAngle, 0)
		)
	end

	stepObjects(now)
	Gimmick.step(now)
	BossGymComedyVfx.step(now, comedyVfxDeps)
	-- 60 FPS client-side Frost Shrink Ring (P025) matching BossGimmickRules.computeShrinkSafeRadius.
	for anchor, visual in motionTrackers.frostShrinks do
		if anchor.Parent == nil then
			visual.folder:Destroy()
			motionTrackers.frostShrinks[anchor] = nil
			continue
		end
		local cx = anchor:GetAttribute("FrostCenterX")
		local cz = anchor:GetAttribute("FrostCenterZ")
		local arenaR = anchor:GetAttribute("FrostArenaRadius")
		local startAt = anchor:GetAttribute("FrostStartAt")
		local floorY = anchor:GetAttribute("FrostFloorY")
		if
			not isFinite(cx)
			or not isFinite(cz)
			or not isFinite(arenaR)
			or not isFinite(startAt)
			or not isFinite(floorY)
		then
			continue
		end
		if now < (startAt :: number) then
			for _, seg in visual.ringParts do
				seg.Transparency = 1
			end
			for _, outer in visual.outerParts do
				outer.Transparency = 1
			end
			continue
		end
		local safeRadius = BossGimmickRules.computeShrinkSafeRadius(arenaR :: number, startAt :: number, now)
		local segCount = visual.segCount
		local segWidth = (2 * math.pi * safeRadius / segCount) + 1.4
		local centerX, centerZ, yVal = cx :: number, cz :: number, floorY :: number
		for i, seg in visual.ringParts do
			local angle = (i - 1) * (2 * math.pi / segCount)
			local px = centerX + math.cos(angle) * safeRadius
			local pz = centerZ + math.sin(angle) * safeRadius
			local height = 5 + math.sin(i * 7) * 1.8
			local facing = CFrame.lookAt(Vector3.new(px, yVal, pz), Vector3.new(centerX, yVal, centerZ))
			seg.Size = Vector3.new(segWidth, 6, 0.7)
			seg.CFrame = facing * CFrame.new(0, 3, 0.35)
			seg.Transparency = 0.62
			local ice = visual.outerParts[i]
			ice.Size = Vector3.new(segWidth * 0.85, height, 3)
			ice.CFrame = facing * CFrame.new(0, height / 2, 1.5) * CFrame.Angles(0, 0, math.sin(i) * 0.22)
			ice.Transparency = 0.2
		end
	end
	-- 60 FPS client-side Chain Tether (P028) endpoint tracking.
	for beam in motionTrackers.chainTethers do
		if beam.Parent == nil then
			motionTrackers.chainTethers[beam] = nil
			continue
		end
		local userA = beam:GetAttribute("ChainUserA")
		local floorY = beam:GetAttribute("ChainFloorY")
		if not isFinite(userA) or not isFinite(floorY) then
			continue
		end
		local playerA = Players:GetPlayerByUserId(math.floor(userA :: number))
		local charA = if playerA ~= nil then playerA.Character else nil
		local rootA = if charA ~= nil then charA:FindFirstChild("HumanoidRootPart") else nil
		if rootA == nil or not rootA:IsA("BasePart") then
			continue
		end
		local aVec = Vector3.new(rootA.Position.X, floorY :: number, rootA.Position.Z)
		local bVec: Vector3? = nil
		local mode = beam:GetAttribute("ChainMode")
		if mode == "PlayerLink" then
			local userB = beam:GetAttribute("ChainUserB")
			if isFinite(userB) and (userB :: number) > 0 then
				local playerB = Players:GetPlayerByUserId(math.floor(userB :: number))
				local charB = if playerB ~= nil then playerB.Character else nil
				local rootB = if charB ~= nil then charB:FindFirstChild("HumanoidRootPart") else nil
				if rootB ~= nil and rootB:IsA("BasePart") then
					bVec = Vector3.new(rootB.Position.X, floorY :: number, rootB.Position.Z)
				end
			end
		else
			local bx = beam:GetAttribute("ChainBossX")
			local bz = beam:GetAttribute("ChainBossZ")
			if isFinite(bx) and isFinite(bz) then
				bVec = Vector3.new(bx :: number, floorY :: number, bz :: number)
			end
		end
		if bVec ~= nil then
			local delta = bVec - aVec
			local distVal = math.max(0.5, delta.Magnitude)
			beam.Size = Vector3.new(0.85, 0.85, distVal)
			beam.CFrame = CFrame.lookAt(aVec:Lerp(bVec, 0.5), bVec)
		end
	end
end

local function isValidStage(packet: any): boolean
	for _, field in { "originX", "originZ", "dirX", "dirZ", "floorY" } do
		if not isFinite(packet[field]) then
			return false
		end
	end
	for _, field in { "startServerTime", "hitStartServerTime", "hitEndServerTime" } do
		if not isFinite(packet[field]) then
			return false
		end
	end
	return type(packet.geometry) == "table" and (BossPatternStageRules.validateGeometry(packet.geometry))
end

local function onPacket(packet: any)
	if
		type(packet) ~= "table"
		or type(packet.kind) ~= "string"
		or type(packet.instanceId) ~= "string"
		or not isFinite(packet.resetSeq)
		or not isFinite(packet.castId)
		or not isFinite(packet.stageId)
		or not isFinite(packet.seq)
	then
		return
	end
	if packet.instanceId ~= instanceId then
		for cloneModel in trackedClones do
			AnimationDriver.cleanup(cloneModel)
		end
		table.clear(trackedClones)
		table.clear(trackedMovingRings)
		clearAll()
		table.clear(closed)
		instanceId = packet.instanceId
		resetSeq = packet.resetSeq
	elseif packet.resetSeq > resetSeq then
		clearAll()
		clearAllStunDizzy(true)
		table.clear(closed)
		resetSeq = packet.resetSeq
	elseif packet.resetSeq < resetSeq then
		return
	end

	local key = tostring(packet.castId) .. ":" .. tostring(packet.stageId)
	local kind = packet.kind
	if kind == "Reset" then
		clearAll()
		clearAllStunDizzy(true)
		table.clear(closed)
		resetSeq = math.max(resetSeq, packet.resetSeq)
		return
	end
	if isFinite(packet.floorY) then
		arenaY = packet.floorY
	end
	if kind == "Interrupt" then
		clearSteam(nil)
		stopCharge()
	end
	if kind == "BossSfx" then
		if
			type(packet.cueKey) ~= "string"
			or not isFinite(packet.originX)
			or not isFinite(packet.originZ)
			or not isFinite(packet.floorY)
		then
			return
		end
		local name = packet.cueKey
		if name == "BossReflectBreak" then
			-- Early crack warning: the overlay switches to Exhausted only when the barrier actually breaks.
			if BossGimmickRules.shouldPlayBossCue(playedCues, packet.castId, packet.stageId, name) then
				SoundManager.playCue(name, { position = Vector3.new(packet.originX, packet.floorY, packet.originZ) })
			end
			return
		end
		if name == "BossExhaustedPant" then
			startSteam(packet.castId)
		end
		if closed[key] and loopKeys[name] then
			return
		end
		local hazard = if name == "BossHazardLoop"
			then tostring(packet.castId) .. ":" .. tostring(
				if isFinite(packet.hazardId) then 1000 + packet.hazardId else packet.stageId
			)
			else nil
		cue(
			packet.castId,
			packet.stageId,
			name,
			Vector3.new(packet.originX, packet.floorY, packet.originZ),
			hazard,
			if name == "BossExhaustedPant"
				then Workspace:GetServerTimeNow() + BossGimmickRules.P046_EXHAUSTED_DURATION_SEC
				else nil
		)
		if name == "BossBoomerangClash" then
			clearGuide()
		end
		return
	end
	if kind == "ChargeWallCrash" then
		clearSteam(nil)
		stopCharge()
		stopCast(nil)
		CameraShakeDriver.triggerPreset("Heavy")
		CameraShakeDriver.triggerFovPunch("Heavy")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			local pos = Vector3.new(packet.originX, packet.floorY, packet.originZ)
			SoundManager.playCue("BossDefeatCrash", { position = pos })
			SoundManager.playCue("BossGroggyBreak")
			VfxManager.playAt("VFX_Boss_StateGroggy", CFrame.new(pos + Vector3.new(0, 3.0, 0)))
			VfxManager.playAt("VFX_Boss_ApproachDust", CFrame.new(pos + Vector3.new(0, 0.5, 0)))
		else
			SoundManager.playCue("BossDefeatCrash")
			SoundManager.playCue("BossGroggyBreak")
		end
		if overlay then
			overlay.event("ChargeWallCrash", Workspace:GetServerTimeNow())
		end
		groggyBreakSeq += 1
		Players.LocalPlayer:SetAttribute("BossGroggyBreakSeq", groggyBreakSeq)
		return
	end
	if kind == "Stun" or kind == "Knockdown" or kind == "PartBreak" or kind == "GroggyBreak" then
		clearSteam(nil)
		stopCharge()
		stopCast(nil)
		if overlay then
			overlay.event("Interrupt", 0)
		end
	end
	if kind == "ReflectWindow" and overlay then
		overlay.event("BossReflectActivate", Workspace:GetServerTimeNow())
	end
	if kind == "BrazierSpawn" then
		brazierCast = packet.castId
	end
	if kind == "BoomerangSpawn" then
		guideCast = packet.castId
		guideExpires = Workspace:GetServerTimeNow() + BossGimmickRules.P031_DURATION_SEC
	end
	if overlay then
		overlay.event(kind, Workspace:GetServerTimeNow())
	end
	if kind == "ApproachStep" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			local pos = Vector3.new(packet.originX, packet.floorY, packet.originZ)
			SoundManager.playCue("BossStepHeavy", { position = pos })
			VfxManager.playAt("VFX_Boss_ApproachDust", CFrame.new(pos + Vector3.new(0, 0.3, 0)))
		end
		return
	end
	if kind == "GroggyBreak" then
		SoundManager.playCue("BossGroggyBreak")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_StateGroggy", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		groggyBreakSeq += 1
		Players.LocalPlayer:SetAttribute("BossGroggyBreakSeq", groggyBreakSeq)
		return
	end
	if kind == "CoverWarning" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_CoverRock", CFrame.new(packet.originX, packet.floorY + 1.0, packet.originZ))
		end
		coverWarnSeq += 1
		Players.LocalPlayer:SetAttribute("BossCoverWarnSeq", coverWarnSeq)
		return
	end
	if kind == "PillarSmash" then
		SoundManager.playCue("BossPartBreak")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt(
				"VFX_Boss_TrackingDumbbell",
				CFrame.new(packet.originX, packet.floorY + 2.5, packet.originZ)
			)
		end
		if packet.knockedDown == true then
			clearSteam(nil)
			stopCharge()
			stopCast(nil)
			CameraShakeDriver.triggerPreset("Heavy")
			if isFinite(packet.bossX) and isFinite(packet.bossZ) and isFinite(packet.floorY) then
				VfxManager.playAt("VFX_Boss_StateGroggy", CFrame.new(packet.bossX, packet.floorY + 3.0, packet.bossZ))
			end
		end
		pillarSmashSeq += 1
		Players.LocalPlayer:SetAttribute("BossPillarSmashSeq", pillarSmashSeq)
		return
	end
	if kind == "ReflectBroken" then
		if overlay then
			overlay.event("BossReflectBreak", Workspace:GetServerTimeNow())
		end
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_StateGroggy", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		Gimmick.banner("BossReflectCounter")
		return
	end
	if kind == "ReflectWindow" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_StateReflect", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		reflectWarnSeq += 1
		Players.LocalPlayer:SetAttribute("BossReflectWarnSeq", reflectWarnSeq)
		return
	end
	if kind == "InvulnWindow" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_StateInvuln", CFrame.new(packet.originX, packet.floorY + 3.5, packet.originZ))
		end
		return
	end
	if kind == "PrisonSpawn" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_PrisonWall", CFrame.new(packet.originX, packet.floorY + 2.0, packet.originZ))
		end
		prisonTrapSeq += 1
		Players.LocalPlayer:SetAttribute("BossPrisonTrapSeq", prisonTrapSeq)
		return
	end
	if kind == "CloneStrike" then
		SoundManager.playCue("BossEyeLock")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_CloneStrike", CFrame.new(packet.originX, packet.floorY + 2.0, packet.originZ))
		end
		cloneSnipeSeq += 1
		Players.LocalPlayer:SetAttribute("BossCloneSnipeSeq", cloneSnipeSeq)
		return
	end
	if kind == "ReflectHit" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_StateReflect", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		return
	end
	if kind == "ChainSpawn" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_ChainTether", CFrame.new(packet.originX, packet.floorY + 2.5, packet.originZ))
		end
		if packet.mode == "BossTether" then
			chainStayCloseSeq += 1
			Players.LocalPlayer:SetAttribute("BossChainStayCloseSeq", chainStayCloseSeq)
		else
			chainSeparateSeq += 1
			Players.LocalPlayer:SetAttribute("BossChainSeparateSeq", chainSeparateSeq)
		end
		return
	end
	if kind == "SpearSpawn" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_SpearBarrier", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		breakSpearSeq += 1
		Players.LocalPlayer:SetAttribute("BossBreakSpearSeq", breakSpearSeq)
		return
	end
	if kind == "GazeWarn" then
		SoundManager.playCue("BossEyeLock")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_GazeFlash", CFrame.new(packet.originX, packet.floorY + 4.0, packet.originZ))
		end
		if packet.mode == "LookAt" then
			gazeLookAtSeq += 1
			Players.LocalPlayer:SetAttribute("BossGazeLookAtSeq", gazeLookAtSeq)
		else
			gazeLookAwaySeq += 1
			Players.LocalPlayer:SetAttribute("BossGazeLookAwaySeq", gazeLookAwaySeq)
		end
		return
	end
	if kind == "SafeDomeSpawn" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_SafeDome", CFrame.new(packet.originX, packet.floorY + 2.0, packet.originZ))
		end
		enterSafeDomeSeq += 1
		Players.LocalPlayer:SetAttribute("BossEnterSafeDomeSeq", enterSafeDomeSeq)
		return
	end
	if kind == "ReflectWindow" and overlay then
		overlay.event("BossReflectActivate", Workspace:GetServerTimeNow())
	end
	if kind == "BrazierSpawn" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_BrazierWarmth", CFrame.new(packet.originX, packet.floorY + 2.0, packet.originZ))
		end
		warmthBrazierSeq += 1
		Players.LocalPlayer:SetAttribute("BossWarmthBrazierSeq", warmthBrazierSeq)
		return
	end
	if kind == "BoomerangSpawn" then
		SoundManager.playCue("BossEyeLock")
		return
	end
	if kind == "FrostPaused" then
		SoundManager.playCue("BossPartBreak")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_BrazierWarmth", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		frostPausedSeq += 1
		Players.LocalPlayer:SetAttribute("BossFrostPausedSeq", frostPausedSeq)
		return
	end
	if kind == "FrostShrinkStart" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_FrostShrink", CFrame.new(packet.originX, packet.floorY + 2.5, packet.originZ))
		end
		arcticShrinkSeq += 1
		Players.LocalPlayer:SetAttribute("BossArcticShrinkSeq", arcticShrinkSeq)
		return
	end
	if kind == "MovingSafeRingSpawn" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt(
				"VFX_Boss_MovingSafeRing",
				CFrame.new(packet.originX, packet.floorY + 2.0, packet.originZ)
			)
		end
		movingSafeRingSeq += 1
		Players.LocalPlayer:SetAttribute("BossMovingSafeRingSeq", movingSafeRingSeq)
		return
	end
	if kind == "ClimaxStart" then
		SoundManager.playCue("BossEyeLock")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_ClimaxBeam", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		climaxComboSeq += 1
		Players.LocalPlayer:SetAttribute("BossClimaxComboSeq", climaxComboSeq)
		return
	end
	if kind == "PlayerFrozen" then
		SoundManager.playCue("BossPartBreak")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_FrostShrink", CFrame.new(packet.originX, packet.floorY + 2.5, packet.originZ))
		end
		frozenSeq += 1
		Players.LocalPlayer:SetAttribute("BossFrozenSeq", frozenSeq)
		return
	end
	if kind == "FrostShrinkTick" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_FrostShrink", CFrame.new(packet.originX, packet.floorY + 1.5, packet.originZ))
		end
		return
	end
	if kind == "CloneSlashFx" then
		SoundManager.playCue("BossSwing")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_CloneStrike", CFrame.new(packet.originX, packet.floorY + 2.5, packet.originZ))
		end
		return
	end
	if kind == "GimmickHitFx" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			local pos = Vector3.new(packet.originX, packet.floorY + 2.5, packet.originZ)
			SoundManager.playCue("BossPartBreak", { position = pos, volumeMult = 0.65, playbackSpeed = 1.25 })
			VfxManager.playAt("VFX_Boss_GimmickHit", CFrame.new(pos))
		end
		return
	end
	if BossGymComedyVfx.handlePacket(packet, comedyVfxDeps) then
		return
	end
	if kind == "Cancel" or kind == "End" then
		closed[key] = true
		if kind == "Cancel" and packet.stageId < 1000 then
			stopCharge(packet.castId)
			clearBasic()
		end
		if packet.stageId < 1000 then
			clearSteam(packet.castId)
			stopCast(packet.castId)
			if kind == "Cancel" then
				if guideCast == packet.castId then
					clearGuide()
				end
				if Gimmick.coverCast == packet.castId then
					Gimmick.clearCover()
					Gimmick.coverCast = nil
					Gimmick.coverUntil = nil
				end
				if overlay then
					overlay.event("Interrupt", 0)
				end
			end
		end
		destroyRecord(key)
		return
	end
	if kind ~= "Spawn" and kind ~= "Lock" and kind ~= "SnapshotSync" then
		return
	end
	local previous = records[key]
	local geo = packet.geometry
	if
		(packet.patternCode == "N06" or (previous and previous.patternCode == "N06"))
		and type(geo) == "table"
		and (geo.shape == "Line" or geo.shape == "Rect")
		and not isFinite(geo.width)
	then
		packet = table.clone(packet)
		packet.geometry = table.clone(geo)
		packet.geometry.width = if isFinite(packet.width) then packet.width else N06_BASE_WIDTH
	end
	if
		closed[key]
		or not isValidStage(packet)
		or BossPatternStageRules.isPacketStale(
			packet.resetSeq,
			resetSeq,
			packet.seq,
			if previous ~= nil then previous.seq else nil,
			packet.hitEndServerTime,
			Workspace:GetServerTimeNow()
		)
	then
		return
	end
	-- Lock and snapshot packets update the same instances.
	if not packet.isHazard and packet.stageId < 1000 then
		stoppedAt = nil
	end
	if previous then
		previous.seq = packet.seq
		local ndx, ndz = normalizeDir2(packet.dirX, packet.dirZ)
		previous.targetOriginX = packet.originX
		previous.targetOriginZ = packet.originZ
		previous.targetDirX = ndx
		previous.targetDirZ = ndz
		if kind == "Lock" or packet.locked == true then
			if not previous.locked then
				previous.lockedAt = Workspace:GetServerTimeNow()
			end
			previous.locked = true
			previous.originX = packet.originX
			previous.originZ = packet.originZ
			previous.dirX = ndx
			previous.dirZ = ndz
		end
		if type(packet.geometry) == "table" then
			previous.geometry = packet.geometry
			previous.isSafeArea = packet.isSafeArea == true or packet.geometry.isSafeArea == true
		end
		if type(packet.defenseTag) == "string" then
			previous.defenseTag = packet.defenseTag
		end
		if isFinite(packet.ringStartR) then
			previous.ringStartR = packet.ringStartR
		end
		if isFinite(packet.ringSpeed) then
			previous.ringSpeed = packet.ringSpeed
		end
		if isFinite(packet.ringMaxR) then
			previous.ringMaxR = packet.ringMaxR
		end
		debugSyncRecord(key, previous)
		return
	end
	destroyRecord(key)
	records[key] = createRecord(key, packet)
	debugSyncRecord(key, records[key])
	if kind == "Spawn" and packet.isCleanseSafe == true then
		VfxManager.playAt("VFX_Telegraph_SafeArea", CFrame.new(packet.originX, packet.floorY + 0.5, packet.originZ))
		cleanseSeq += 1
		Players.LocalPlayer:SetAttribute("BossCleanseSeq", cleanseSeq)
	end
	if
		kind == "Spawn"
		and isFinite(packet.eyeLockTargetUserId)
		and math.floor(packet.eyeLockTargetUserId) == Players.LocalPlayer.UserId
	then
		local eyeCast = tostring(instanceId) .. ":" .. tostring(resetSeq) .. ":" .. tostring(packet.castId)
		if eyeCast ~= lastEyeLockCast then
			lastEyeLockCast = eyeCast
			SoundManager.playCue("BossEyeLock")
			eyeLockSeq += 1
			Players.LocalPlayer:SetAttribute("BossEyeLockSeq", eyeLockSeq)
			local character = Players.LocalPlayer.Character
			local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
			if root ~= nil and root:IsA("BasePart") then
				VfxManager.playAt("VFX_Boss_EyeLockTether", root.CFrame * CFrame.new(0, 2.2, 0))
			end
		end
	end
end

function BossTelegraphController.destroy()
	initialized = false
	generation += 1
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for cloneModel in trackedClones do
		AnimationDriver.cleanup(cloneModel)
	end
	table.clear(trackedClones)
	table.clear(trackedMovingRings)
	table.clear(trackedBossModels)
	table.clear(stunDizzyResetHold)
	clearAllChillAuras()
	table.clear(motionTrackers.smoothMovers)
	table.clear(Gimmick.shields)
	for anchor, visual in motionTrackers.frostShrinks do
		visual.folder:Destroy()
		motionTrackers.frostShrinks[anchor] = nil
	end
	table.clear(motionTrackers.chainTethers)
	resetState()
	if overlay then
		overlay.destroy()
		overlay = nil
	end
	if rootFolder ~= nil then
		rootFolder:Destroy()
		rootFolder = nil
	end
	if RunService:IsStudio() then
		BossDebugTelegraphOverlay.destroy()
	end
end

function BossTelegraphController.init()
	if initialized then
		return
	end
	initialized = true
	if RunService:IsStudio() then
		BossDebugTelegraphOverlay.init()
	end
	generation += 1
	local token = generation
	local player = Players.LocalPlayer
	overlay = Overlay.create(player:WaitForChild("PlayerGui") :: PlayerGui)
	table.insert(connections, player:GetAttributeChangedSignal("ActiveDungeonFloor"):Connect(resetState))
	-- The server re-sends a live stage after respawn.
	table.insert(connections, player.CharacterRemoving:Connect(resetState))
	table.insert(connections, RunService.RenderStepped:Connect(onRender))
	local function registerClone(inst: Instance)
		if inst:IsA("Model") and trackedClones[inst] == nil then
			trackedClones[inst] = { animMode = "None" }
		end
	end
	local function unregisterClone(inst: Instance)
		if inst:IsA("Model") then
			AnimationDriver.cleanup(inst)
			trackedClones[inst] = nil
		end
	end
	for _, inst in CollectionService:GetTagged("BossAnimatedClone") do
		registerClone(inst)
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal("BossAnimatedClone"):Connect(registerClone))
	table.insert(connections, CollectionService:GetInstanceRemovedSignal("BossAnimatedClone"):Connect(unregisterClone))

	local function registerRing(inst: Instance)
		if inst:IsA("Model") then
			trackedMovingRings[inst] = true
		end
	end
	local function unregisterRing(inst: Instance)
		if inst:IsA("Model") then
			trackedMovingRings[inst] = nil
		end
	end
	for _, inst in CollectionService:GetTagged("BossMovingRing") do
		registerRing(inst)
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal("BossMovingRing"):Connect(registerRing))
	table.insert(connections, CollectionService:GetInstanceRemovedSignal("BossMovingRing"):Connect(unregisterRing))

	local function registerSmoothMover(inst: Instance)
		if inst:IsA("Model") and motionTrackers.smoothMovers[inst] == nil then
			motionTrackers.smoothMovers[inst] = { curX = 0, curZ = 0, initialized = false }
		end
	end
	local function unregisterSmoothMover(inst: Instance)
		if inst:IsA("Model") then
			motionTrackers.smoothMovers[inst] = nil
		end
	end
	for _, inst in CollectionService:GetTagged("BossSmoothMover") do
		registerSmoothMover(inst)
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal("BossSmoothMover"):Connect(registerSmoothMover))
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal("BossSmoothMover"):Connect(unregisterSmoothMover)
	)

	local function registerFrostShrink(inst: Instance)
		if not inst:IsA("Model") or motionTrackers.frostShrinks[inst] ~= nil then
			return
		end
		local segAttr = inst:GetAttribute("FrostSegCount")
		local segCount = if isFinite(segAttr) then math.clamp(math.floor(segAttr :: number), 8, 48) else 24
		local folder = Instance.new("Folder")
		folder.Name = "ClientFrostShrinkRing"
		folder.Parent = ensureRoot()
		local ringParts: { BasePart } = {}
		local outerParts: { BasePart } = {}
		for _ = 1, segCount do
			table.insert(ringParts, makePart(folder, Color3.fromRGB(125, 211, 252), Enum.Material.Neon, 1))
			local spike = makePart(folder, Color3.fromRGB(65, 175, 234), Enum.Material.Ice, 1, true)
			table.insert(outerParts, spike)
			if not currentReducedVfx() then
				mist(spike, Color3.new(1, 1, 1), true, 5)
			end
		end
		motionTrackers.frostShrinks[inst] = {
			folder = folder,
			ringParts = ringParts,
			outerParts = outerParts,
			segCount = segCount,
		}
	end
	local function unregisterFrostShrink(inst: Instance)
		if inst:IsA("Model") then
			local visual = motionTrackers.frostShrinks[inst]
			if visual ~= nil then
				visual.folder:Destroy()
				motionTrackers.frostShrinks[inst] = nil
			end
		end
	end
	for _, inst in CollectionService:GetTagged("BossFrostShrinkRing") do
		registerFrostShrink(inst)
	end
	table.insert(
		connections,
		CollectionService:GetInstanceAddedSignal("BossFrostShrinkRing"):Connect(registerFrostShrink)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal("BossFrostShrinkRing"):Connect(unregisterFrostShrink)
	)

	local function registerBossModel(inst: Instance)
		if inst:IsA("Model") then
			trackedBossModels[inst] = {}
		end
	end
	local function unregisterBossModel(inst: Instance)
		if inst:IsA("Model") then
			if charge and charge.model == inst then
				clearCharge()
			end
			if inst:GetAttribute("BossInstanceId") == instanceId then
				clearSteam(nil)
			end
			trackedBossModels[inst] = nil
			stunDizzyResetHold[inst] = nil
			clearStunDizzy(inst)
		end
	end
	for _, inst in CollectionService:GetTagged("BossArenaModel") do
		registerBossModel(inst)
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal("BossArenaModel"):Connect(registerBossModel))
	table.insert(connections, CollectionService:GetInstanceRemovedSignal("BossArenaModel"):Connect(unregisterBossModel))

	local function registerShield(inst: Instance)
		if inst:IsA("BasePart") then
			Gimmick.shields[inst] = { center = inst.CFrame }
		end
	end
	for _, inst in CollectionService:GetTagged("BossReflectShield") do
		registerShield(inst)
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal("BossReflectShield"):Connect(registerShield))
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal("BossReflectShield"):Connect(function(inst: Instance)
			Gimmick.shields[inst] = nil
		end)
	)

	local function registerChainTether(inst: Instance)
		if inst:IsA("BasePart") then
			motionTrackers.chainTethers[inst] = true
		end
	end
	local function unregisterChainTether(inst: Instance)
		if inst:IsA("BasePart") then
			motionTrackers.chainTethers[inst] = nil
		end
	end
	for _, inst in CollectionService:GetTagged("BossChainTether") do
		registerChainTether(inst)
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal("BossChainTether"):Connect(registerChainTether))
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal("BossChainTether"):Connect(unregisterChainTether)
	)

	task.spawn(function()
		local folder = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
		if folder and token == generation then
			local sync = folder:FindFirstChild(RemoteNames.DungeonStateSync)
			if sync and sync:IsA("RemoteEvent") then
				table.insert(
					connections,
					sync.OnClientEvent:Connect(function(data: any)
						if type(data) ~= "table" or type(data.boss) ~= "table" then
							return
						end
						local boss = data.boss
						if isFinite(boss.monsterId) then
							monsterId = boss.monsterId
						end
						if boss.isEnraged and not enraged and overlay and data.inBossZone then
							overlay.enrage(Workspace:GetServerTimeNow())
						end
						enraged = boss.isEnraged == true
						if
							boss.phase == "Stunned"
							or boss.phase == "KnockedDown"
							or boss.phase == "PartBreak"
							or boss.phase == "Dead"
						then
							clearSteam(nil)
							stopCharge()
							stopCast(nil)
							if overlay then
								overlay.event("Interrupt", 0)
							end
							if boss.phase == "Dead" then
								clearAll()
								clearAllStunDizzy(true)
							end
						end
					end)
				)
			end
			local cc = folder:FindFirstChild(RemoteNames.PlayerCcEvent)
			if cc and cc:IsA("RemoteEvent") then
				table.insert(
					connections,
					cc.OnClientEvent:Connect(function(body: any)
						if not overlay or type(body) ~= "table" or not player:GetAttribute("InBossZone") then
							return
						end
						local now = Workspace:GetServerTimeNow()
						if body.justDodged == true then
							overlay.dodge(now, body.triggerBlockableVuln == true)
						elseif isFinite(body.appliedDamage) and body.appliedDamage > 0 then
							local id = monsterId or 100 + (currentFloor() or 0)
							if id == 105 or (id >= 110 and id <= 114) then
								overlay.flash(color(palette().primary), now)
							end
						end
					end)
				)
			end
		end
		local remote = if folder ~= nil then folder:WaitForChild(RemoteNames.BossTelegraphEvent, 30) else nil
		if token == generation and remote ~= nil and remote:IsA("RemoteEvent") then
			table.insert(connections, remote.OnClientEvent:Connect(onPacket))
		end
	end)
end

return BossTelegraphController
