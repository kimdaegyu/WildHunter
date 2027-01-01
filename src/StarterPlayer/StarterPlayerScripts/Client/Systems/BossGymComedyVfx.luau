--!strict
-- Client-only VFX & SFX presentation for boss gym-comedy patterns (G02 Ego Mirror, G03 Overhead Squat, G01 Protein Rush, G04 Kettlebell Disaster, G06 Treadmill Overdrive, G05 Push-Up Madness, G07 Cheat Day, G08 Flex Battle).
-- Extracted from BossTelegraphController to keep both modules well below Luau's 200-local register limit.
-- G04/G06/G05/G07/G08 runtime state lives in single module-level tables (`g04State`, `g06State`, `g05State`, `g07State`, `g08State`) for the same register budget.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local BossGymComedyRules = require(ReplicatedStorage.Shared.Rules.BossGymComedyRules)
local BossEmoteUtil = require(ReplicatedStorage.Core.BossEmoteUtil)
local SoundManager = require(script.Parent.SoundManager)

local BossGymComedyVfx = {}

export type ComedyVfxDeps = {
	ensureRoot: () -> Folder,
	findArenaBossRoot: () -> BasePart?,
	currentReducedVfx: () -> boolean,
	banner: (name: string) -> (),
}

type G02Sparkle = {
	host: BasePart,
	label: TextLabel,
	bornAt: number,
	origin: Vector3,
	angle: number,
	radius: number,
	rise: number,
}

type G02Shard = {
	inst: Instance,
	bornAt: number,
	origin: Vector3,
	velocity: Vector3,
	spin: Vector3,
	baseTransparency: { [BasePart]: number },
}

type G03Sweat = {
	host: BasePart,
	label: TextLabel,
	bornAt: number,
	origin: Vector3,
	angle: number,
	radius: number,
	rise: number,
}

type G03Plate = {
	inst: Instance,
	bornAt: number,
	origin: Vector3,
	velocity: Vector3,
	spin: Vector3,
	floorY: number,
	baseTransparency: { [BasePart]: number },
}

type G03RepBadge = {
	host: BasePart,
	label: TextLabel,
	bornAt: number,
	originX: number,
	originZ: number,
	floorY: number,
	scale: number,
}

type G01Floater = {
	host: BasePart,
	label: TextLabel?,
	bornAt: number,
	origin: Vector3,
	angle: number,
	radius: number,
	rise: number,
	lifeSec: number,
}

type G01Debris = {
	inst: Instance,
	bornAt: number,
	origin: Vector3,
	velocity: Vector3,
	spin: Vector3,
	floorY: number,
	lifeSec: number,
	baseTransparency: { [BasePart]: number },
}

type G01Badge = {
	host: BasePart,
	label: TextLabel,
	gui: BillboardGui,
	bornAt: number,
	originX: number,
	originZ: number,
	floorY: number,
	scale: number,
	kind: string,
}

local G02_SPARKLE_SEC = 0.95
local G02_SHARD_SEC = 1.0
local G02_FLASH_SEC = 0.35
local G02_GRAVITY = 28
local G02_SKY = Color3.fromRGB(56, 189, 248)
local G02_HEART = Color3.fromRGB(251, 113, 133)

local G03_BADGE_SEC = 2.2
local G03_SWEAT_SEC = 0.85
local G03_PLATE_SEC = 1.15
local G03_FLASH_SEC = 0.45
local G03_GRAVITY = 32
local G03_AMBER = Color3.fromRGB(251, 146, 60)
local G03_CYAN = Color3.fromRGB(56, 189, 248)
local G03_IRON = Color3.fromRGB(55, 65, 81)
local G03_WHITE = Color3.fromRGB(248, 250, 252)
local G03_RED = Color3.fromRGB(248, 113, 113)

local G01_BEACON_SEC = 1.1
local G01_DUST_SEC = 0.65
local G01_SPLASH_SEC = 0.55
local G01_SPIT_SEC = 0.95
local G01_FLY_SPIT_SEC = 1.05
local G01_FLY_TOSS_SEC = 0.95
local G01_SWEAT_SEC = 0.85
local G01_GRAVITY = 30
local G01_PINK = Color3.fromRGB(244, 114, 182)
local G01_CRIMSON = Color3.fromRGB(239, 68, 68)
local G01_CYAN = Color3.fromRGB(56, 189, 248)
local G01_DUST = Color3.fromRGB(226, 214, 220)

local state = {
	deps = nil :: ComedyVfxDeps?,
	g02Folder = nil :: Folder?,
	g02Sparkles = {} :: { G02Sparkle },
	g02Shards = {} :: { G02Shard },
	g02Flash = nil :: BasePart?,
	g02FlashBornAt = 0,
	g02BannerSeq = nil :: number?,
	g02MirrorScale = 1.4,
	g03Folder = nil :: Folder?,
	g03Sweat = {} :: { G03Sweat },
	g03Plates = {} :: { G03Plate },
	g03Flash = nil :: BasePart?,
	g03FlashBornAt = 0,
	g03Badge = nil :: G03RepBadge?,
	g03BannerSeq = nil :: number?,
	g03BarbellScale = 1,
	g03PlatePairs = 1,
	g01Folder = nil :: Folder?,
	g01Beacon = nil :: BasePart?,
	g01BeaconBornAt = 0,
	g01Drink = nil :: G01Badge?,
	g01Dust = {} :: { G01Floater },
	g01Splashes = {} :: { G01Floater },
	g01Spit = {} :: { G01Debris },
	g01Shakers = {} :: { G01Debris },
	g01Sweat = {} :: { G01Floater },
	g01Aura = nil :: BasePart?,
	g01AuraBornAt = 0,
	g01AuraDuration = 8,
	g01AuraFloorY = 0,
	g01AuraX = 0,
	g01AuraZ = 0,
	g01BannerSeq = nil :: number?,
	g01ShakerScale = 1,
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function scaledBillboardSize(w: number, h: number): UDim2
	local scaledW, scaledH = BossGymComedyRules.scalePresentationSize(w, h)
	return UDim2.fromScale(scaledW, scaledH)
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

local bossEmoteState: any = {
	folder = nil,
	host = nil,
	gui = nil,
	image = nil,
	label = nil,
	sparks = {},
	deps = nil,
	bornAt = 0,
	noticeDelaySec = 0.20,
	durationSec = 1.00,
	flipAtSec = 0.35,
	originX = 0,
	originZ = 0,
	floorY = 0,
	bossX = 0,
	bossZ = 0,
	profile = nil,
	noticed = false,
	flipped = false,
	popBornAt = 0,
	GLYPHS = {
		Surprised = "!",
		Joy = "★",
		Love = "❤",
		FiredUp = "🔥",
		Drool = "🤤",
		Smug = "👑",
	},
	SURPRISED_COLOR = Color3.fromRGB(250, 204, 21),
}

local propAppearState: any = {
	folder = nil,
	bursts = {},
	RING_SEC = 0.50,
	PILLAR_SEC = 0.38,
	SPARK_SEC = 0.55,
}

function bossEmoteState.ensureFolder(deps: ComedyVfxDeps): Folder
	local existing = bossEmoteState.folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "BossEmoteVfx"
	folder.Parent = deps.ensureRoot()
	bossEmoteState.folder = folder
	return folder
end

function bossEmoteState.anchor(): Vector3
	local deps = bossEmoteState.deps
	local root = if deps ~= nil then deps.findArenaBossRoot() else nil
	if root ~= nil then
		return root.Position + Vector3.new(0, 7.6, 0)
	end
	return Vector3.new(bossEmoteState.bossX, bossEmoteState.floorY + 11.2, bossEmoteState.bossZ)
end

function bossEmoteState.destroySparks()
	for _, spark in bossEmoteState.sparks do
		spark.host:Destroy()
	end
	table.clear(bossEmoteState.sparks)
end

function bossEmoteState.destroyGui()
	if bossEmoteState.host ~= nil then
		bossEmoteState.host:Destroy()
	end
	bossEmoteState.host = nil
	bossEmoteState.gui = nil
	bossEmoteState.image = nil
	bossEmoteState.label = nil
end

function bossEmoteState.clear()
	bossEmoteState.destroySparks()
	bossEmoteState.destroyGui()
	bossEmoteState.profile = nil
	bossEmoteState.noticed = false
	bossEmoteState.flipped = false
	bossEmoteState.deps = nil
	if bossEmoteState.folder ~= nil then
		bossEmoteState.folder:Destroy()
		bossEmoteState.folder = nil
	end
end

function bossEmoteState.spawnSparks(count: number, color: Color3)
	local deps = bossEmoteState.deps
	if deps == nil then
		return
	end
	bossEmoteState.destroySparks()
	local origin = bossEmoteState.anchor()
	local now = Workspace:GetServerTimeNow()
	local folder = bossEmoteState.ensureFolder(deps)
	local safeCount = math.max(1, count)
	for i = 1, safeCount do
		local host = makePart(folder, color, Enum.Material.Neon, 0.08) :: Part
		host.Name = "BossEmoteSpark"
		host.Shape = Enum.PartType.Ball
		host.Size = Vector3.new(0.28, 0.28, 0.28)
		host.Position = origin
		table.insert(bossEmoteState.sparks, {
			host = host,
			bornAt = now,
			origin = origin,
			angle = ((i - 1) / safeCount) * math.pi * 2,
			radius = 0.55 + (i % 3) * 0.18,
			rise = 0.85 + (i % 2) * 0.35,
		})
	end
end

function bossEmoteState.applyEmote(kind: string, color: Color3)
	local deps = bossEmoteState.deps
	if deps == nil then
		return
	end
	local folder = bossEmoteState.ensureFolder(deps)
	if bossEmoteState.host == nil or bossEmoteState.host.Parent == nil then
		local host = makePart(folder, color, Enum.Material.Neon, 1)
		host.Name = "BossEmoteHost"
		host.Size = Vector3.new(0.2, 0.2, 0.2)
		host.Position = bossEmoteState.anchor()
		local gui = Instance.new("BillboardGui")
		gui.Name = "BossEmoteGui"
		gui.Size = scaledBillboardSize(3.6, 3.6)
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.MaxDistance = 180
		gui.ResetOnSpawn = false
		gui.Parent = host
		bossEmoteState.host = host
		bossEmoteState.gui = gui
	end
	local gui = bossEmoteState.gui
	if gui == nil then
		return
	end
	if bossEmoteState.image ~= nil then
		bossEmoteState.image:Destroy()
		bossEmoteState.image = nil
	end
	if bossEmoteState.label ~= nil then
		bossEmoteState.label:Destroy()
		bossEmoteState.label = nil
	end
	local emoteId = (BossEmoteUtil.Ids :: any)[kind]
	if type(emoteId) == "number" and BossEmoteUtil.hasAsset(emoteId) then
		local image = Instance.new("ImageLabel")
		image.Name = "EmoteImage"
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.ScaleType = Enum.ScaleType.Fit
		image.Parent = gui
		BossEmoteUtil.apply(image, emoteId)
		bossEmoteState.image = image
	else
		local label = Instance.new("TextLabel")
		label.Name = "Glyph"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.Text = bossEmoteState.GLYPHS[kind] or "!"
		label.TextColor3 = color
		label.Parent = gui
		bossEmoteState.label = label
	end
	if bossEmoteState.host ~= nil then
		bossEmoteState.host.Position = bossEmoteState.anchor()
	end
end

function bossEmoteState.popSize(now: number): UDim2
	local restW, restH = BossGymComedyRules.scalePresentationSize(3.6, 3.6)
	local peak = restW * (6.075 / 5.4)
	local startSize = if bossEmoteState.flipped then restW else 3.2 * BossGymComedyRules.PRESENTATION_SCALE_MULT
	local elapsed = now - bossEmoteState.popBornAt
	local size = restW
	if elapsed < 0.07 then
		size = startSize + (peak - startSize) * math.clamp(elapsed / 0.07, 0, 1)
	elseif elapsed < 0.14 then
		size = peak + (restW - peak) * math.clamp((elapsed - 0.07) / 0.07, 0, 1)
	end
	return UDim2.fromScale(size, size * (restH / math.max(restW, 1e-6)))
end

function bossEmoteState.trigger(deps: ComedyVfxDeps, patternId: string, packet: any)
	bossEmoteState.destroySparks()
	bossEmoteState.destroyGui()
	local resolvedId = patternId
	if
		packet.patternId == "G01"
		or packet.patternId == "G02"
		or packet.patternId == "G03"
		or packet.patternId == "G04"
		or packet.patternId == "G05"
		or packet.patternId == "G06"
		or packet.patternId == "G07"
		or packet.patternId == "G08"
	then
		resolvedId = packet.patternId
	end
	local profile = BossGymComedyRules.getPatternEmoteProfile(resolvedId :: any)
	bossEmoteState.deps = deps
	bossEmoteState.profile = profile
	bossEmoteState.bornAt = Workspace:GetServerTimeNow()
	bossEmoteState.noticeDelaySec = if isFinite(packet.emoteNoticeDelaySec)
		then packet.emoteNoticeDelaySec
		else profile.noticeDelaySec
	bossEmoteState.durationSec = if isFinite(packet.emoteDurationSec)
		then packet.emoteDurationSec
		else profile.durationSec
	bossEmoteState.flipAtSec = profile.flipAtSec
	bossEmoteState.originX = if isFinite(packet.originX) then packet.originX else 0
	bossEmoteState.originZ = if isFinite(packet.originZ) then packet.originZ else 0
	bossEmoteState.floorY = if isFinite(packet.floorY) then packet.floorY else 0
	bossEmoteState.bossX = if isFinite(packet.bossX) then packet.bossX else bossEmoteState.originX
	bossEmoteState.bossZ = if isFinite(packet.bossZ) then packet.bossZ else bossEmoteState.originZ
	bossEmoteState.noticed = false
	bossEmoteState.flipped = false
	bossEmoteState.popBornAt = 0
	bossEmoteState.ensureFolder(deps)
end

function bossEmoteState.step(now: number, deps: ComedyVfxDeps?)
	if bossEmoteState.profile == nil then
		return
	end
	if deps ~= nil then
		bossEmoteState.deps = deps
	end
	local elapsed = now - bossEmoteState.bornAt
	local noticeDelay = bossEmoteState.noticeDelaySec
	local duration = bossEmoteState.durationSec
	if elapsed >= noticeDelay + duration then
		bossEmoteState.destroySparks()
		bossEmoteState.destroyGui()
		bossEmoteState.profile = nil
		bossEmoteState.noticed = false
		bossEmoteState.flipped = false
		return
	end
	if elapsed < noticeDelay then
		return
	end
	local profile = bossEmoteState.profile
	if not bossEmoteState.noticed then
		bossEmoteState.noticed = true
		bossEmoteState.popBornAt = now
		SoundManager.playCue("BossEmoteSurprised")
		bossEmoteState.applyEmote(profile.initialEmote, bossEmoteState.SURPRISED_COLOR)
		local reduced = if bossEmoteState.deps ~= nil then bossEmoteState.deps.currentReducedVfx() else false
		bossEmoteState.spawnSparks(if reduced then 2 else 4, bossEmoteState.SURPRISED_COLOR)
	elseif not bossEmoteState.flipped and elapsed >= noticeDelay + bossEmoteState.flipAtSec then
		bossEmoteState.flipped = true
		bossEmoteState.popBornAt = now
		SoundManager.playCue(profile.sfxCue)
		local accent = Color3.fromRGB(profile.accentR, profile.accentG, profile.accentB)
		bossEmoteState.applyEmote(profile.followUpEmote, accent)
		local reduced = if bossEmoteState.deps ~= nil then bossEmoteState.deps.currentReducedVfx() else false
		bossEmoteState.spawnSparks(if reduced then 3 else 6, accent)
	end
	if bossEmoteState.host ~= nil then
		bossEmoteState.host.Position = bossEmoteState.anchor()
	end
	if bossEmoteState.gui ~= nil then
		bossEmoteState.gui.Size = bossEmoteState.popSize(now)
	end
	for index = #bossEmoteState.sparks, 1, -1 do
		local spark = bossEmoteState.sparks[index]
		local sparkAlpha = math.clamp((now - spark.bornAt) / 0.42, 0, 1)
		if sparkAlpha >= 1 or spark.host.Parent == nil then
			spark.host:Destroy()
			table.remove(bossEmoteState.sparks, index)
		else
			local fan = spark.radius + sparkAlpha * 1.6
			spark.host.Position = spark.origin
				+ Vector3.new(math.cos(spark.angle) * fan, spark.rise * sparkAlpha, math.sin(spark.angle) * fan)
			spark.host.Transparency = 0.08 + 0.92 * sparkAlpha
		end
	end
end

function propAppearState.ensureFolder(deps: ComedyVfxDeps): Folder
	local existing = propAppearState.folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "ComedyPropAppearVfx"
	folder.Parent = deps.ensureRoot()
	propAppearState.folder = folder
	return folder
end

function propAppearState.clear()
	for _, burst in propAppearState.bursts do
		if burst.ring ~= nil then
			burst.ring:Destroy()
		end
		if burst.pillar ~= nil then
			burst.pillar:Destroy()
		end
		for _, spark in burst.sparks do
			spark.host:Destroy()
		end
	end
	table.clear(propAppearState.bursts)
	if propAppearState.folder ~= nil then
		propAppearState.folder:Destroy()
		propAppearState.folder = nil
	end
end

function propAppearState.burst(
	deps: ComedyVfxDeps,
	x: number,
	z: number,
	floorY: number,
	propScale: number,
	accentColor: Color3,
	playSound: boolean?
)
	if not isFinite(x) or not isFinite(z) or not isFinite(floorY) then
		return
	end
	local scale = if isFinite(propScale) and propScale > 0 then propScale else 1
	if playSound ~= false then
		SoundManager.playCue("BossPropSpawnPop", {
			position = Vector3.new(x, floorY + 2.0, z),
		})
	end
	local folder = propAppearState.ensureFolder(deps)
	local now = Workspace:GetServerTimeNow()
	local ring = makePart(folder, accentColor, Enum.Material.Neon, 0.25) :: Part
	ring.Name = "PropAppearRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.16, 2.0 * scale, 2.0 * scale)
	ring.CFrame = CFrame.new(x, floorY + 0.18, z) * CFrame.Angles(0, 0, math.rad(90))
	local pillarHeight = 9.0 * scale
	local pillar = makePart(folder, accentColor, Enum.Material.Neon, 0.35) :: Part
	pillar.Name = "PropAppearPillar"
	pillar.Shape = Enum.PartType.Cylinder
	pillar.Size = Vector3.new(pillarHeight, 0.85 * scale, 0.85 * scale)
	pillar.CFrame = CFrame.new(x, floorY + pillarHeight * 0.5, z) * CFrame.Angles(0, 0, math.rad(90))
	local sparkCount = if deps.currentReducedVfx() then 3 else 6
	local sparks = {}
	local origin = Vector3.new(x, floorY + 1.0, z)
	for i = 1, sparkCount do
		local host = makePart(folder, accentColor, Enum.Material.Neon, 0.08)
		host.Name = "PropAppearSpark"
		host.Size = Vector3.new(0.28, 0.28, 0.28)
		host.Position = origin
		table.insert(sparks, {
			host = host,
			bornAt = now,
			origin = origin,
			angle = ((i - 1) / sparkCount) * math.pi * 2,
			radius = 0.7 + (i % 3) * 0.22,
			rise = 2.4 + (i % 2) * 0.7,
		})
	end
	table.insert(propAppearState.bursts, {
		ring = ring,
		pillar = pillar,
		sparks = sparks,
		bornAt = now,
		scale = scale,
		x = x,
		z = z,
		floorY = floorY,
	})
end

function propAppearState.step(now: number)
	for burstIndex = #propAppearState.bursts, 1, -1 do
		local burst = propAppearState.bursts[burstIndex]
		local elapsed = now - burst.bornAt
		local ringAlive = burst.ring ~= nil and burst.ring.Parent ~= nil and elapsed < propAppearState.RING_SEC
		local pillarAlive = burst.pillar ~= nil and burst.pillar.Parent ~= nil and elapsed < propAppearState.PILLAR_SEC
		if ringAlive then
			local alpha = math.clamp(elapsed / propAppearState.RING_SEC, 0, 1)
			local diameter = (2.0 + (7.5 - 2.0) * alpha) * burst.scale
			burst.ring.Size = Vector3.new(0.16, diameter, diameter)
			burst.ring.Transparency = 0.25 + 0.75 * alpha
			burst.ring.CFrame = CFrame.new(burst.x, burst.floorY + 0.18, burst.z) * CFrame.Angles(0, 0, math.rad(90))
		elseif burst.ring ~= nil then
			burst.ring:Destroy()
			burst.ring = nil
		end
		if pillarAlive then
			local alpha = math.clamp(elapsed / propAppearState.PILLAR_SEC, 0, 1)
			burst.pillar.Transparency = 0.35 + 0.65 * alpha
		elseif burst.pillar ~= nil then
			burst.pillar:Destroy()
			burst.pillar = nil
		end
		local sparksAlive = false
		for sparkIndex = #burst.sparks, 1, -1 do
			local spark = burst.sparks[sparkIndex]
			local alpha = math.clamp((now - spark.bornAt) / propAppearState.SPARK_SEC, 0, 1)
			if alpha >= 1 or spark.host.Parent == nil then
				spark.host:Destroy()
				table.remove(burst.sparks, sparkIndex)
			else
				sparksAlive = true
				local fan = spark.radius + alpha * 1.8
				spark.host.Position = spark.origin
					+ Vector3.new(math.cos(spark.angle) * fan, spark.rise * alpha, math.sin(spark.angle) * fan)
				spark.host.Transparency = 0.08 + 0.92 * alpha
			end
		end
		if not ringAlive and not pillarAlive and not sparksAlive then
			table.remove(propAppearState.bursts, burstIndex)
		end
	end
end

local function hardenVisual(inst: Instance)
	if inst:IsA("BasePart") then
		inst.Anchored = true
		inst.CanCollide = false
		inst.CanTouch = false
		inst.CanQuery = false
		inst.CastShadow = false
	end
	for _, descendant in inst:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.CastShadow = false
		end
	end
end

local function collectParts(inst: Instance): { [BasePart]: number }
	local parts: { [BasePart]: number } = {}
	if inst:IsA("BasePart") then
		parts[inst] = inst.Transparency
	end
	for _, descendant in inst:GetDescendants() do
		if descendant:IsA("BasePart") then
			parts[descendant] = descendant.Transparency
		end
	end
	return parts
end

local function pivotInst(inst: Instance, cf: CFrame)
	if inst:IsA("Model") then
		if inst.PrimaryPart == nil then
			local first = inst:FindFirstChildWhichIsA("BasePart", true)
			if first ~= nil then
				inst.PrimaryPart = first
			end
		end
		inst:PivotTo(cf)
	elseif inst:IsA("BasePart") then
		inst.CFrame = cf
	end
end

local function findGymPropPrefab(name: string): Instance?
	local prefabs = ReplicatedStorage:FindFirstChild("Prefabs")
	if prefabs == nil then
		return nil
	end
	local gymProps = prefabs:FindFirstChild("GymProps")
	if gymProps == nil then
		return nil
	end
	return gymProps:FindFirstChild(name)
end

local function ensureG02Folder(deps: ComedyVfxDeps): Folder
	local existing = state.g02Folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "G02MirrorVfx"
	folder.Parent = deps.ensureRoot()
	state.g02Folder = folder
	return folder
end

local function destroyG02Sparkles()
	for _, sparkle in state.g02Sparkles do
		sparkle.host:Destroy()
	end
	table.clear(state.g02Sparkles)
	if state.g02Flash ~= nil then
		state.g02Flash:Destroy()
		state.g02Flash = nil
	end
end

local function destroyG02Shards()
	for _, shard in state.g02Shards do
		shard.inst:Destroy()
	end
	table.clear(state.g02Shards)
end

local function clearG02MirrorVfx(includeShards: boolean)
	destroyG02Sparkles()
	if includeShards then
		destroyG02Shards()
		state.g02BannerSeq = nil
		state.g02MirrorScale = 1.4
		if state.g02Folder ~= nil then
			state.g02Folder:Destroy()
			state.g02Folder = nil
		end
	end
end

local function resolveG02Scale(packet: any): number
	if isFinite(packet.mirrorScale) and (packet.mirrorScale :: number) > 0 then
		state.g02MirrorScale = packet.mirrorScale
	end
	return state.g02MirrorScale
end

local function g02BannerName(packet: any): string
	return if packet.showTailHint == true then "BossG02Mirror" else "BossG02MirrorNoTail"
end

local function spawnG02Flash(deps: ComedyVfxDeps, originX: number, originZ: number, floorY: number, scale: number)
	if state.g02Flash ~= nil then
		state.g02Flash:Destroy()
	end
	local flash = makePart(ensureG02Folder(deps), G02_SKY, Enum.Material.Neon, 0.18) :: Part
	flash.Name = "G02MirrorFlash"
	flash.Shape = Enum.PartType.Ball
	flash.Size = Vector3.one * (1.6 * scale)
	flash.Position = Vector3.new(originX, floorY + 7.2 * scale, originZ)
	state.g02Flash = flash
	state.g02FlashBornAt = Workspace:GetServerTimeNow()
end

local function spawnG02Sparkles(deps: ComedyVfxDeps, originX: number, originZ: number, floorY: number, scale: number)
	local counts = BossGymComedyRules.resolveMirrorVfxCounts(deps.currentReducedVfx())
	local origin = Vector3.new(originX, floorY + 7.2 * scale, originZ)
	local now = Workspace:GetServerTimeNow()
	local folder = ensureG02Folder(deps)
	for i = 1, counts.sparkleHearts do
		local host = makePart(folder, Color3.new(1, 1, 1), Enum.Material.Neon, 1)
		host.Name = "G02Sparkle"
		host.Size = Vector3.new(0.2, 0.2, 0.2)
		local gui = Instance.new("BillboardGui")
		gui.Name = "G02SparkleGui"
		gui.Size = scaledBillboardSize(1.35, 1.35)
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.MaxDistance = 180
		gui.ResetOnSpawn = false
		gui.Parent = host
		local label = Instance.new("TextLabel")
		label.Name = "Glyph"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.Text = if i % 2 == 0 then "♥" else "✦"
		label.TextColor3 = if i % 2 == 0 then G02_HEART else Color3.fromRGB(224, 242, 254)
		label.Parent = gui
		local angle = ((i - 1) / counts.sparkleHearts) * math.pi * 2
		table.insert(state.g02Sparkles, {
			host = host,
			label = label,
			bornAt = now,
			origin = origin,
			angle = angle,
			radius = 1.4 + (i % 3) * 0.35,
			rise = 2.2 + (i % 2) * 0.6,
		})
	end
end

local function makeG02ShardFallback(parent: Instance): BasePart
	local shard = makePart(parent, G02_SKY, Enum.Material.SmoothPlastic, 0.08, true)
	shard.Name = "EgoMirrorShard"
	shard.Size = Vector3.new(1.4, 1.8, 0.201)
	return shard
end

local function spawnG02Shards(deps: ComedyVfxDeps, originX: number, originZ: number, floorY: number, scale: number)
	local counts = BossGymComedyRules.resolveMirrorVfxCounts(deps.currentReducedVfx())
	local origin = Vector3.new(originX, floorY + 4.2 * scale, originZ)
	local now = Workspace:GetServerTimeNow()
	local folder = ensureG02Folder(deps)
	local prefab = findGymPropPrefab("EgoMirrorShard")
	for i = 1, counts.shatterShards do
		local inst: Instance
		if prefab ~= nil then
			inst = prefab:Clone()
			inst.Name = "EgoMirrorShard"
			hardenVisual(inst)
			inst.Parent = folder
		else
			inst = makeG02ShardFallback(folder)
		end
		local angle = ((i - 1) / counts.shatterShards) * math.pi * 2
		local speed = 9 + (i % 4) * 1.4
		local velocity = Vector3.new(math.cos(angle) * speed, 7.5 + (i % 3) * 1.1, math.sin(angle) * speed)
		pivotInst(inst, CFrame.new(origin) * CFrame.Angles(0, angle, 0))
		table.insert(state.g02Shards, {
			inst = inst,
			bornAt = now,
			origin = origin,
			velocity = velocity,
			spin = Vector3.new(2.4 + (i % 3), 3.1 + (i % 2), 1.7 + (i % 4) * 0.4),
			baseTransparency = collectParts(inst),
		})
	end
end

local function ensureG03Folder(deps: ComedyVfxDeps): Folder
	local existing = state.g03Folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "G03SquatVfx"
	folder.Parent = deps.ensureRoot()
	state.g03Folder = folder
	return folder
end

local function resolveG03Scale(packet: any): number
	if isFinite(packet.barbellScale) and (packet.barbellScale :: number) > 0 then
		state.g03BarbellScale = packet.barbellScale
	end
	return state.g03BarbellScale
end

local function resolveG03PlatePairs(packet: any): number
	if isFinite(packet.platePairs) then
		state.g03PlatePairs = packet.platePairs
	end
	return state.g03PlatePairs
end

local function g03BossAnchor(
	deps: ComedyVfxDeps?,
	originX: number,
	originZ: number,
	floorY: number,
	scale: number
): Vector3
	local root = if deps ~= nil then deps.findArenaBossRoot() else nil
	if root ~= nil then
		return root.Position + Vector3.new(0, 6.4 * scale, 0)
	end
	return Vector3.new(originX, floorY + 10.2 * scale, originZ)
end

local function destroyG03Sweat()
	for _, drop in state.g03Sweat do
		drop.host:Destroy()
	end
	table.clear(state.g03Sweat)
end

local function destroyG03Badge()
	if state.g03Badge ~= nil then
		state.g03Badge.host:Destroy()
		state.g03Badge = nil
	end
end

local function destroyG03Flash()
	if state.g03Flash ~= nil then
		state.g03Flash:Destroy()
		state.g03Flash = nil
	end
end

local function destroyG03Plates()
	for _, plate in state.g03Plates do
		plate.inst:Destroy()
	end
	table.clear(state.g03Plates)
end

local function clearG03AmbientVfx()
	destroyG03Sweat()
	destroyG03Badge()
	destroyG03Flash()
end

local function clearG03SquatVfx(includePlates: boolean)
	clearG03AmbientVfx()
	if includePlates then
		destroyG03Plates()
		state.g03BannerSeq = nil
		state.g03BarbellScale = 1
		state.g03PlatePairs = 1
		if state.g03Folder ~= nil then
			state.g03Folder:Destroy()
			state.g03Folder = nil
		end
	end
end

local function spawnG03Flash(deps: ComedyVfxDeps, originX: number, originZ: number, floorY: number, scale: number)
	destroyG03Flash()
	local flash = makePart(ensureG03Folder(deps), G03_AMBER, Enum.Material.Neon, 0.22) :: Part
	flash.Name = "G03SquatFlash"
	flash.Shape = Enum.PartType.Cylinder
	flash.Size = Vector3.new(0.18, 3.4 * scale, 3.4 * scale)
	flash.CFrame = CFrame.new(originX, floorY + 0.35, originZ) * CFrame.Angles(0, 0, math.rad(90))
	state.g03Flash = flash
	state.g03FlashBornAt = Workspace:GetServerTimeNow()
end

local function repBadgeColor(repIndex: number, totalReps: number): Color3
	if totalReps <= 1 or repIndex >= totalReps then
		return G03_RED
	end
	local t = math.clamp((repIndex - 1) / math.max(1, totalReps - 1), 0, 1)
	if t < 0.5 then
		return G03_WHITE:Lerp(G03_AMBER, t * 2)
	end
	return G03_AMBER:Lerp(G03_RED, (t - 0.5) * 2)
end

local function showG03RepBadge(
	deps: ComedyVfxDeps,
	originX: number,
	originZ: number,
	floorY: number,
	scale: number,
	repIndex: number,
	totalReps: number
)
	destroyG03Badge()
	local host = makePart(ensureG03Folder(deps), G03_WHITE, Enum.Material.Neon, 1)
	host.Name = "G03RepBadge"
	host.Size = Vector3.new(0.2, 0.2, 0.2)
	host.Position = g03BossAnchor(deps, originX, originZ, floorY, scale)
	local gui = Instance.new("BillboardGui")
	gui.Name = "G03RepBadgeGui"
	gui.Size = scaledBillboardSize(4.6, 1.8)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 180
	gui.ResetOnSpawn = false
	gui.Parent = host
	local label = Instance.new("TextLabel")
	label.Name = "RepText"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = string.format("%d / %d", repIndex, totalReps)
	label.TextColor3 = repBadgeColor(repIndex, totalReps)
	label.Parent = gui
	state.g03Badge = {
		host = host,
		label = label,
		bornAt = Workspace:GetServerTimeNow(),
		originX = originX,
		originZ = originZ,
		floorY = floorY,
		scale = scale,
	}
end

local function spawnG03Sweat(deps: ComedyVfxDeps, originX: number, originZ: number, floorY: number, scale: number)
	local counts = BossGymComedyRules.resolveSquatVfxCounts(deps.currentReducedVfx(), state.g03PlatePairs)
	local origin = g03BossAnchor(deps, originX, originZ, floorY, scale)
	local now = Workspace:GetServerTimeNow()
	local folder = ensureG03Folder(deps)
	destroyG03Sweat()
	for i = 1, counts.sweatDrops do
		local host = makePart(folder, G03_CYAN, Enum.Material.Neon, 1)
		host.Name = "G03Sweat"
		host.Size = Vector3.new(0.18, 0.18, 0.18)
		local gui = Instance.new("BillboardGui")
		gui.Name = "G03SweatGui"
		gui.Size = scaledBillboardSize(0.95, 0.95)
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.MaxDistance = 180
		gui.ResetOnSpawn = false
		gui.Parent = host
		local label = Instance.new("TextLabel")
		label.Name = "Glyph"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.Text = "💧"
		label.TextColor3 = G03_CYAN
		label.Parent = gui
		local angle = ((i - 1) / counts.sweatDrops) * math.pi * 2
		table.insert(state.g03Sweat, {
			host = host,
			label = label,
			bornAt = now,
			origin = origin,
			angle = angle,
			radius = 1.1 + (i % 3) * 0.28,
			rise = 1.8 + (i % 2) * 0.5,
		})
	end
end

local function makeG03PlateFallback(parent: Instance, scale: number): BasePart
	local plate = makePart(parent, G03_IRON, Enum.Material.SmoothPlastic, 0.05, false) :: Part
	plate.Name = "G03WeightPlate"
	plate.Shape = Enum.PartType.Cylinder
	plate.Size = Vector3.new(0.45 * scale, 2.4 * scale, 2.4 * scale)
	return plate
end

local function spawnG03Plates(
	deps: ComedyVfxDeps,
	originX: number,
	originZ: number,
	floorY: number,
	scale: number,
	platePairs: number
)
	local counts = BossGymComedyRules.resolveSquatVfxCounts(deps.currentReducedVfx(), platePairs)
	local origin = Vector3.new(originX, floorY + 5.4 * scale, originZ)
	local now = Workspace:GetServerTimeNow()
	local folder = ensureG03Folder(deps)
	local prefab = findGymPropPrefab("G03WeightPlate")
	destroyG03Plates()
	for i = 1, counts.scatterPlates do
		local inst: Instance
		if prefab ~= nil then
			inst = prefab:Clone()
			inst.Name = "G03WeightPlate"
			hardenVisual(inst)
			if inst:IsA("Model") and scale ~= 1 then
				inst:ScaleTo(scale)
			elseif inst:IsA("BasePart") then
				inst.Size = inst.Size * scale
			end
			inst.Parent = folder
		else
			inst = makeG03PlateFallback(folder, scale)
		end
		local angle = ((i - 1) / counts.scatterPlates) * math.pi * 2
		local speed = 8.5 + (i % 4) * 1.3
		local velocity = Vector3.new(math.cos(angle) * speed, 8.2 + (i % 3) * 1.2, math.sin(angle) * speed)
		pivotInst(inst, CFrame.new(origin) * CFrame.Angles(0, angle, math.rad(90)))
		table.insert(state.g03Plates, {
			inst = inst,
			bornAt = now,
			origin = origin,
			velocity = velocity,
			spin = Vector3.new(3.2 + (i % 3), 4.1 + (i % 2), 2.4 + (i % 4) * 0.35),
			floorY = floorY,
			baseTransparency = collectParts(inst),
		})
	end
end

local function ensureG01Folder(deps: ComedyVfxDeps): Folder
	local existing = state.g01Folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "G01ProteinVfx"
	folder.Parent = deps.ensureRoot()
	state.g01Folder = folder
	return folder
end

local function resolveG01Scale(packet: any): number
	if isFinite(packet.shakerScale) and (packet.shakerScale :: number) > 0 then
		state.g01ShakerScale = packet.shakerScale
	end
	return state.g01ShakerScale
end

local function g01BossAnchor(
	deps: ComedyVfxDeps?,
	originX: number,
	originZ: number,
	floorY: number,
	scale: number
): Vector3
	local root = if deps ~= nil then deps.findArenaBossRoot() else nil
	if root ~= nil then
		return root.Position + Vector3.new(0, 6.2 * scale, 0)
	end
	return Vector3.new(originX, floorY + 9.6 * scale, originZ)
end

local function destroyG01Floaters(list: { G01Floater })
	for _, item in list do
		item.host:Destroy()
	end
	table.clear(list)
end

local function destroyG01Debris(list: { G01Debris })
	for _, item in list do
		item.inst:Destroy()
	end
	table.clear(list)
end

local function destroyG01Beacon()
	if state.g01Beacon ~= nil then
		state.g01Beacon:Destroy()
		state.g01Beacon = nil
	end
end

local function destroyG01Badge()
	local badge = state.g01Drink
	if badge ~= nil then
		badge.host:Destroy()
		state.g01Drink = nil
	end
end

local function destroyG01Aura()
	if state.g01Aura ~= nil then
		state.g01Aura:Destroy()
		state.g01Aura = nil
	end
end

local function clearG01AmbientVfx()
	destroyG01Beacon()
	destroyG01Badge()
	destroyG01Floaters(state.g01Dust)
	destroyG01Aura()
end

local function clearG01ProteinVfx(includeDebris: boolean)
	clearG01AmbientVfx()
	destroyG01Floaters(state.g01Splashes)
	destroyG01Floaters(state.g01Sweat)
	if includeDebris then
		destroyG01Debris(state.g01Spit)
		destroyG01Debris(state.g01Shakers)
		state.g01BannerSeq = nil
		state.g01ShakerScale = 1
		if state.g01Folder ~= nil then
			state.g01Folder:Destroy()
			state.g01Folder = nil
		end
	end
end

local function drinkPipText(liquidStage: number): string
	local filled = math.clamp(math.floor(liquidStage), 0, 4)
	local pips = ""
	for i = 1, 4 do
		pips ..= if i <= filled then "●" else "○"
	end
	return "🥤 " .. pips
end

local function makeG01Badge(
	deps: ComedyVfxDeps,
	name: string,
	size: UDim2,
	text: string,
	color: Color3,
	originX: number,
	originZ: number,
	floorY: number,
	scale: number,
	kind: string
): G01Badge
	local host = makePart(ensureG01Folder(deps), color, Enum.Material.Neon, 1)
	host.Name = name
	host.Size = Vector3.new(0.2, 0.2, 0.2)
	host.Position = g01BossAnchor(deps, originX, originZ, floorY, scale)
	local gui = Instance.new("BillboardGui")
	gui.Name = name .. "Gui"
	gui.Size = size
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 180
	gui.ResetOnSpawn = false
	gui.Parent = host
	local label = Instance.new("TextLabel")
	label.Name = "Glyph"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.Parent = gui
	return {
		host = host,
		label = label,
		gui = gui,
		bornAt = Workspace:GetServerTimeNow(),
		originX = originX,
		originZ = originZ,
		floorY = floorY,
		scale = scale,
		kind = kind,
	}
end

local function spawnG01Beacon(deps: ComedyVfxDeps, originX: number, originZ: number, floorY: number, scale: number)
	destroyG01Beacon()
	local beacon = makePart(ensureG01Folder(deps), G01_PINK, Enum.Material.Neon, 0.18) :: Part
	beacon.Name = "G01ProteinBeacon"
	beacon.Shape = Enum.PartType.Cylinder
	beacon.Size = Vector3.new(0.18, 3.8 * scale, 3.8 * scale)
	beacon.CFrame = CFrame.new(originX, floorY + 0.35, originZ) * CFrame.Angles(0, 0, math.rad(90))
	state.g01Beacon = beacon
	state.g01BeaconBornAt = Workspace:GetServerTimeNow()
end

local function spawnG01Floaters(
	deps: ComedyVfxDeps,
	list: { G01Floater },
	count: number,
	origin: Vector3,
	color: Color3,
	lifeSec: number,
	name: string,
	glyph: string?
)
	local now = Workspace:GetServerTimeNow()
	local folder = ensureG01Folder(deps)
	destroyG01Floaters(list)
	for i = 1, count do
		local host = makePart(folder, color, Enum.Material.Neon, if glyph ~= nil then 1 else 0.15) :: Part
		host.Name = name
		host.Size = Vector3.new(0.22, 0.22, 0.22)
		if glyph == nil then
			host.Shape = Enum.PartType.Ball
			host.Size = Vector3.new(0.55, 0.55, 0.55)
		end
		local label: TextLabel? = nil
		if glyph ~= nil then
			local gui = Instance.new("BillboardGui")
			gui.Name = name .. "Gui"
			gui.Size = scaledBillboardSize(0.95, 0.95)
			gui.AlwaysOnTop = true
			gui.LightInfluence = 0
			gui.MaxDistance = 180
			gui.ResetOnSpawn = false
			gui.Parent = host
			local text = Instance.new("TextLabel")
			text.Name = "Glyph"
			text.BackgroundTransparency = 1
			text.Size = UDim2.fromScale(1, 1)
			text.Font = Enum.Font.GothamBold
			text.TextScaled = true
			text.Text = glyph
			text.TextColor3 = color
			text.Parent = gui
			label = text
		end
		table.insert(list, {
			host = host,
			label = label,
			bornAt = now,
			origin = origin,
			angle = ((i - 1) / count) * math.pi * 2,
			radius = 0.9 + (i % 3) * 0.28,
			rise = 1.5 + (i % 2) * 0.45,
			lifeSec = lifeSec,
		})
	end
end

local function hideShakerLiquid(inst: Instance)
	local function hidePart(part: BasePart)
		local role = part:GetAttribute("ShakerRole")
		if role == "Liquid" or part:GetAttribute("LiquidStage") ~= nil then
			part.Transparency = 1
		end
	end
	if inst:IsA("BasePart") then
		hidePart(inst)
	end
	for _, descendant in inst:GetDescendants() do
		if descendant:IsA("BasePart") then
			hidePart(descendant)
		end
	end
end

local function makeG01ShakerFallback(parent: Instance, scale: number): BasePart
	local shaker = makePart(parent, G01_PINK, Enum.Material.SmoothPlastic, 0.12) :: Part
	shaker.Name = "G01ProteinShaker"
	shaker.Shape = Enum.PartType.Cylinder
	shaker.Size = Vector3.new(2.4 * scale, 1.15 * scale, 1.15 * scale)
	return shaker
end

local function spawnG01FlyingShaker(
	deps: ComedyVfxDeps,
	originX: number,
	originZ: number,
	floorY: number,
	scale: number,
	lifeSec: number,
	hideLiquid: boolean
)
	local folder = ensureG01Folder(deps)
	local prefab = findGymPropPrefab("G01ProteinShaker")
	local inst: Instance
	if prefab ~= nil then
		inst = prefab:Clone()
		inst.Name = "G01ProteinShakerFly"
		hardenVisual(inst)
		if inst:IsA("Model") and scale ~= 1 then
			inst:ScaleTo(scale)
		elseif inst:IsA("BasePart") then
			inst.Size = inst.Size * scale
		end
		inst.Parent = folder
	else
		inst = makeG01ShakerFallback(folder, scale)
	end
	if hideLiquid then
		hideShakerLiquid(inst)
	end
	local origin = Vector3.new(originX, floorY + 5.2 * scale, originZ)
	local angle = 0.85
	pivotInst(inst, CFrame.new(origin))
	table.insert(state.g01Shakers, {
		inst = inst,
		bornAt = Workspace:GetServerTimeNow(),
		origin = origin,
		velocity = Vector3.new(math.cos(angle) * 11, 12.5, math.sin(angle) * 11),
		spin = Vector3.new(4.2, 5.4, 3.1),
		floorY = floorY,
		lifeSec = lifeSec,
		baseTransparency = collectParts(inst),
	})
end

local function spawnG01Spit(deps: ComedyVfxDeps, originX: number, originZ: number, floorY: number, scale: number)
	local counts = BossGymComedyRules.resolveProteinVfxCounts(deps.currentReducedVfx())
	local origin = Vector3.new(originX, floorY + 6.4 * scale, originZ)
	local now = Workspace:GetServerTimeNow()
	local folder = ensureG01Folder(deps)
	destroyG01Debris(state.g01Spit)
	for i = 1, counts.spitDroplets do
		local drop = makePart(folder, G01_PINK, Enum.Material.Neon, 0.08) :: Part
		drop.Name = "G01SpitDrop"
		drop.Shape = Enum.PartType.Ball
		drop.Size = Vector3.new(0.38, 0.38, 0.38)
		local angle = ((i - 1) / counts.spitDroplets) * math.pi * 2
		local speed = 7.5 + (i % 4) * 1.1
		table.insert(state.g01Spit, {
			inst = drop,
			bornAt = now,
			origin = origin,
			velocity = Vector3.new(math.cos(angle) * speed, 8.4 + (i % 3) * 0.9, math.sin(angle) * speed),
			spin = Vector3.new(1.2, 1.6, 0.8),
			floorY = floorY,
			lifeSec = G01_SPIT_SEC,
			baseTransparency = collectParts(drop),
		})
	end
end

local function spawnG01Aura(deps: ComedyVfxDeps, originX: number, originZ: number, floorY: number, durationSec: number)
	destroyG01Aura()
	local aura = makePart(ensureG01Folder(deps), G01_CRIMSON, Enum.Material.Neon, 0.28) :: Part
	aura.Name = "G01ProteinAura"
	aura.Shape = Enum.PartType.Cylinder
	aura.Size = Vector3.new(0.16, 6.4, 6.4)
	aura.CFrame = CFrame.new(originX, floorY + 0.30, originZ) * CFrame.Angles(0, 0, math.rad(90))
	state.g01Aura = aura
	state.g01AuraBornAt = Workspace:GetServerTimeNow()
	state.g01AuraDuration = durationSec
	state.g01AuraFloorY = floorY
	state.g01AuraX = originX
	state.g01AuraZ = originZ
end

local function stepG01Floaters(list: { G01Floater }, now: number)
	for index = #list, 1, -1 do
		local item = list[index]
		local alpha = math.clamp((now - item.bornAt) / item.lifeSec, 0, 1)
		if alpha >= 1 or item.host.Parent == nil then
			item.host:Destroy()
			table.remove(list, index)
		else
			local fan = item.radius + alpha * 1.7
			item.host.Position = item.origin
				+ Vector3.new(math.cos(item.angle) * fan, item.rise * alpha, math.sin(item.angle) * fan)
			if item.label ~= nil then
				item.label.TextTransparency = alpha
			else
				item.host.Transparency = 0.15 + 0.85 * alpha
			end
		end
	end
end

local function stepG01Debris(list: { G01Debris }, now: number)
	for index = #list, 1, -1 do
		local item = list[index]
		local elapsed = now - item.bornAt
		local alpha = math.clamp(elapsed / item.lifeSec, 0, 1)
		if alpha >= 1 or item.inst.Parent == nil then
			item.inst:Destroy()
			table.remove(list, index)
		else
			local pos = item.origin
				+ item.velocity * elapsed
				+ Vector3.new(0, -0.5 * G01_GRAVITY * elapsed * elapsed, 0)
			local minY = item.floorY + 0.35
			if pos.Y < minY then
				pos = Vector3.new(pos.X, minY, pos.Z)
			end
			pivotInst(
				item.inst,
				CFrame.new(pos) * CFrame.Angles(item.spin.X * elapsed, item.spin.Y * elapsed, item.spin.Z * elapsed)
			)
			for part, base in item.baseTransparency do
				if part.Parent ~= nil then
					part.Transparency = math.clamp(base + (1 - base) * alpha, 0, 1)
				end
			end
		end
	end
end

local function stepG01(now: number)
	if state.g01Beacon ~= nil then
		local alpha = math.clamp((now - state.g01BeaconBornAt) / G01_BEACON_SEC, 0, 1)
		if alpha >= 1 or state.g01Beacon.Parent == nil then
			destroyG01Beacon()
		else
			state.g01Beacon.Transparency = 0.18 + 0.72 * alpha
			local diameter = 3.8 * state.g01ShakerScale * (1 + alpha * 1.15)
			state.g01Beacon.Size = Vector3.new(0.18, diameter, diameter)
		end
	end
	local drink = state.g01Drink
	if drink ~= nil then
		if drink.host.Parent == nil then
			destroyG01Badge()
		else
			drink.host.Position = g01BossAnchor(state.deps, drink.originX, drink.originZ, drink.floorY, drink.scale)
		end
	end
	stepG01Floaters(state.g01Dust, now)
	stepG01Floaters(state.g01Splashes, now)
	stepG01Floaters(state.g01Sweat, now)
	stepG01Debris(state.g01Spit, now)
	stepG01Debris(state.g01Shakers, now)
	if state.g01Aura ~= nil then
		local alpha = math.clamp((now - state.g01AuraBornAt) / math.max(state.g01AuraDuration, 0.05), 0, 1)
		if alpha >= 1 or state.g01Aura.Parent == nil then
			destroyG01Aura()
		else
			local root = if state.deps ~= nil then state.deps.findArenaBossRoot() else nil
			local x = if root ~= nil then root.Position.X else state.g01AuraX
			local z = if root ~= nil then root.Position.Z else state.g01AuraZ
			local pulse = 6.4 + 0.7 * math.sin(now * 8)
			state.g01Aura.Size = Vector3.new(0.16, pulse, pulse)
			state.g01Aura.CFrame = CFrame.new(x, state.g01AuraFloorY + 0.30, z) * CFrame.Angles(0, 0, math.rad(90))
			state.g01Aura.Transparency = 0.22 + 0.18 * (0.5 + 0.5 * math.sin(now * 7))
			state.g01Aura.Color = G01_PINK:Lerp(G01_CRIMSON, 0.5 + 0.5 * math.sin(now * 5))
		end
	end
end

local function handleG01Packet(packet: any, deps: ComedyVfxDeps): boolean
	if not isFinite(packet.originX) or not isFinite(packet.originZ) or not isFinite(packet.floorY) then
		return true
	end
	local originX = packet.originX :: number
	local originZ = packet.originZ :: number
	local floorY = packet.floorY :: number
	local scale = resolveG01Scale(packet)
	local kind = packet.kind
	if kind == "G01ProteinSpawn" then
		clearG01ProteinVfx(true)
		SoundManager.playCue("BossProteinSpot", {
			position = Vector3.new(originX, floorY + 2.5, originZ),
		})
		deps.banner("BossG01Protein")
		state.g01BannerSeq = packet.seq
		spawnG01Beacon(deps, originX, originZ, floorY, scale)
		bossEmoteState.trigger(deps, "G01", packet)
		propAppearState.burst(deps, originX, originZ, floorY, scale, G01_PINK, true)
		return true
	end
	if kind == "G01ProteinRun" then
		local counts = BossGymComedyRules.resolveProteinVfxCounts(deps.currentReducedVfx())
		spawnG01Floaters(
			deps,
			state.g01Dust,
			counts.chaseDustPuffs,
			Vector3.new(originX, floorY + 1.0, originZ),
			G01_DUST,
			G01_DUST_SEC,
			"G01ChaseDust",
			nil
		)
		return true
	end
	if kind == "G01ProteinDrink" then
		destroyG01Beacon()
		deps.banner("BossG01Drink")
		destroyG01Badge()
		local liquidStage = if isFinite(packet.liquidStage) then packet.liquidStage else 4
		state.g01Drink = makeG01Badge(
			deps,
			"G01ProteinDrink",
			scaledBillboardSize(4.8, 1.8),
			drinkPipText(liquidStage),
			G01_PINK,
			originX,
			originZ,
			floorY,
			scale,
			"drink"
		)
		return true
	end
	if kind == "G01ProteinGulp" then
		SoundManager.playCue("BossProteinGulp", {
			position = Vector3.new(originX, floorY + 6, originZ),
		})
		if state.g01Drink ~= nil and isFinite(packet.liquidStage) then
			state.g01Drink.label.Text = drinkPipText(packet.liquidStage)
		end
		local counts = BossGymComedyRules.resolveProteinVfxCounts(deps.currentReducedVfx())
		spawnG01Floaters(
			deps,
			state.g01Splashes,
			counts.gulpSplashes,
			g01BossAnchor(deps, originX, originZ, floorY, scale),
			G01_PINK,
			G01_SPLASH_SEC,
			"G01GulpSplash",
			nil
		)
		return true
	end
	if kind == "G01ProteinSpitTake" then
		destroyG01Badge()
		SoundManager.playCue("BossProteinSpit")
		deps.banner("BossG01Interrupt")
		spawnG01Spit(deps, originX, originZ, floorY, scale)
		spawnG01FlyingShaker(deps, originX, originZ, floorY, scale, G01_FLY_SPIT_SEC, false)
		return true
	end
	if kind == "G01ProteinBottleToss" then
		destroyG01Badge()
		SoundManager.playCue("BossProteinToss", {
			position = Vector3.new(originX, floorY + 5, originZ),
		})
		spawnG01FlyingShaker(deps, originX, originZ, floorY, scale, G01_FLY_TOSS_SEC, true)
		return true
	end
	if kind == "G01ProteinRage" then
		SoundManager.playCue("BossProteinRage")
		deps.banner("BossG01Rage")
		local duration = if isFinite(packet.rageDurationSec) and (packet.rageDurationSec :: number) > 0
			then packet.rageDurationSec
			else 8
		spawnG01Aura(deps, originX, originZ, floorY, duration)
		return true
	end
	if kind == "G01ProteinExhausted" then
		destroyG01Aura()
		deps.banner("BossG01Exhausted")
		spawnG01Floaters(
			deps,
			state.g01Sweat,
			4,
			g01BossAnchor(deps, originX, originZ, floorY, scale),
			G01_CYAN,
			G01_SWEAT_SEC,
			"G01CoolSweat",
			"💧"
		)
		return true
	end
	if kind == "G01ProteinBuffEnd" then
		destroyG01Aura()
		return true
	end
	if kind == "G01ProteinEnd" then
		destroyG01Beacon()
		destroyG01Badge()
		return true
	end
	return false
end

local g04State: any = {
	folder = nil,
	landingRing = nil,
	landingBornAt = 0,
	corridor = nil,
	impactMarker = nil,
	bounceBeam = nil,
	bounceDisc = nil,
	slamRing = nil,
	slamBornAt = 0,
	slamRadius = 8.5,
	wallFlash = nil,
	wallFlashBornAt = 0,
	toppleBurst = nil,
	toppleBornAt = 0,
	swingBadge = nil,
	dizzy = nil,
	dizzyBornAt = 0,
	dizzyDuration = 3.8,
	dust = {},
	sweat = {},
	sparks = {},
	debris = {},
	projectile = nil,
	scale = 1,
	floorY = 0,
	originX = 0,
	originZ = 0,
	flightBright = false,
	RING_SEC = 1.0,
	DUST_SEC = 0.6,
	SWEAT_SEC = 0.75,
	SPARK_SEC = 0.65,
	WALL_SEC = 0.55,
	SLAM_SEC = 0.45,
	DEBRIS_SEC = 0.85,
	TOPPLE_SEC = 0.55,
	GRAVITY = 30,
	AMBER = Color3.fromRGB(251, 146, 60),
	ORANGE = Color3.fromRGB(249, 115, 22),
	GOLD = Color3.fromRGB(250, 204, 21),
	RED = Color3.fromRGB(239, 68, 68),
	IRON = Color3.fromRGB(55, 65, 81),
	ICE = Color3.fromRGB(186, 230, 253),
	DUST_COLOR = Color3.fromRGB(226, 214, 196),
}

function g04State.ensureFolder(deps: ComedyVfxDeps): Folder
	local existing = g04State.folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "G04KettlebellVfx"
	folder.Parent = deps.ensureRoot()
	g04State.folder = folder
	return folder
end

function g04State.bossAnchor(
	deps: ComedyVfxDeps?,
	originX: number,
	originZ: number,
	floorY: number,
	scale: number
): Vector3
	local root = if deps ~= nil then deps.findArenaBossRoot() else nil
	if root ~= nil then
		return root.Position + Vector3.new(0, 6.2 * scale, 0)
	end
	return Vector3.new(originX, floorY + 9.6 * scale, originZ)
end

function g04State.destroyPart(slot: string)
	local part = g04State[slot]
	if part ~= nil then
		part:Destroy()
		g04State[slot] = nil
	end
end

function g04State.destroyBadge(slot: string)
	local badge = g04State[slot]
	if badge ~= nil then
		badge.host:Destroy()
		g04State[slot] = nil
	end
end

function g04State.destroyList(slot: string)
	local list = g04State[slot]
	for _, item in list do
		if item.host ~= nil then
			item.host:Destroy()
		elseif item.inst ~= nil then
			item.inst:Destroy()
		end
	end
	table.clear(list)
end

function g04State.clearTelegraphs()
	g04State.destroyPart("corridor")
	g04State.destroyPart("impactMarker")
	g04State.destroyPart("bounceBeam")
	g04State.destroyPart("bounceDisc")
	g04State.destroyPart("slamRing")
	g04State.destroyPart("wallFlash")
	g04State.flightBright = false
end

function g04State.destroyProjectile()
	local proj = g04State.projectile
	if proj ~= nil then
		if proj.inst ~= nil then
			proj.inst:Destroy()
		end
		g04State.projectile = nil
	end
end

function g04State.spawnProjectile(deps: ComedyVfxDeps, packet: any, floorY: number)
	g04State.destroyProjectile()
	if
		not isFinite(packet.originX)
		or not isFinite(packet.originZ)
		or not isFinite(packet.impactX)
		or not isFinite(packet.impactZ)
		or not isFinite(packet.bounceX)
		or not isFinite(packet.bounceZ)
	then
		return
	end
	local scale = g04State.scale
	local folder = g04State.ensureFolder(deps)
	local prefabs = ReplicatedStorage:FindFirstChild("Prefabs")
	local gymProps = if prefabs ~= nil then prefabs:FindFirstChild("GymProps") else nil
	local template = if gymProps ~= nil then gymProps:FindFirstChild("G04DisasterKettlebell") else nil
	local inst: Instance
	if template ~= nil and template:IsA("Model") then
		local cloned = template:Clone()
		cloned.Name = "G04FlyingKettlebell"
		pcall(function()
			cloned:ScaleTo(scale)
		end)
		for _, desc in cloned:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
				desc.CanTouch = false
				desc.CanQuery = false
				desc.CastShadow = false
			end
		end
		cloned.Parent = folder
		inst = cloned
	else
		local body = makePart(folder, g04State.IRON, Enum.Material.Metal, 0)
		body.Name = "G04FlyingKettlebell"
		body.Shape = Enum.PartType.Ball
		body.Size = Vector3.one * (2.8 * scale)
		inst = body
	end

	local startX = packet.originX :: number
	local startZ = packet.originZ :: number
	local impactX = packet.impactX :: number
	local impactZ = packet.impactZ :: number
	local bounceX = packet.bounceX :: number
	local bounceZ = packet.bounceZ :: number
	local dx = impactX - startX
	local dz = impactZ - startZ
	local dirX = if isFinite(packet.dirX) then packet.dirX :: number else dx
	local dirZ = if isFinite(packet.dirZ) then packet.dirZ :: number else dz
	local yaw = if dirX * dirX + dirZ * dirZ > 1e-6 then math.atan2(-dirX, -dirZ) else 0
	local restOffsetY = BossGymComedyRules.KETTLEBELL_REST_OFFSET_Y * scale
	local startHeight = if isFinite(packet.startHeight) and (packet.startHeight :: number) > 0
		then packet.startHeight :: number
		else math.max(1.2, 4.18 * scale)
	local flightDuration = if isFinite(packet.flightDurationSec)
			and (packet.flightDurationSec :: number) > 0.05
		then packet.flightDurationSec :: number
		else 0.85
	local bounceDuration = if isFinite(packet.bounceDurationSec)
			and (packet.bounceDurationSec :: number) > 0.05
		then packet.bounceDurationSec :: number
		else 0.60
	local bounceApexHeight = if isFinite(packet.bounceApexHeight) and (packet.bounceApexHeight :: number) > 0
		then packet.bounceApexHeight :: number
		else math.max(7.0, 8.5 * scale)
	local now = Workspace:GetServerTimeNow()
	local proj = {
		inst = inst,
		phase = "Flying",
		phaseStartedAt = now,
		floorY = floorY,
		restOffsetY = restOffsetY,
		startX = startX,
		startZ = startZ,
		startHeight = startHeight,
		impactX = impactX,
		impactZ = impactZ,
		bounceX = bounceX,
		bounceZ = bounceZ,
		flightDurationSec = flightDuration,
		bounceDurationSec = bounceDuration,
		bounceApexHeight = bounceApexHeight,
		yaw = yaw,
		spin = 0,
		bounceStartSpin = 0,
	}
	g04State.projectile = proj
	pivotInst(inst, CFrame.new(startX, floorY + startHeight, startZ) * CFrame.Angles(0, yaw, 0))
end

function g04State.stepProjectile(now: number)
	local proj = g04State.projectile
	if proj == nil then
		return
	end
	if proj.inst == nil or proj.inst.Parent == nil then
		g04State.projectile = nil
		return
	end
	if proj.phase == "Flying" then
		local elapsed = math.max(0, now - proj.phaseStartedAt)
		local t = math.clamp(elapsed / proj.flightDurationSec, 0, 1)
		local x = proj.startX + (proj.impactX - proj.startX) * t
		local z = proj.startZ + (proj.impactZ - proj.startZ) * t
		local baseY = proj.startHeight + ((proj.restOffsetY + 1.2) - proj.startHeight) * t
		local y = proj.floorY + baseY + 2.0 * math.sin(math.pi * t)
		proj.spin = elapsed * 14
		pivotInst(proj.inst, CFrame.new(x, y, z) * CFrame.Angles(0, proj.yaw, 0) * CFrame.Angles(proj.spin, 0, 0))
		if t >= 1 then
			proj.phase = "Bouncing"
			proj.phaseStartedAt = now
			proj.bounceStartSpin = proj.spin
		end
	elseif proj.phase == "Bouncing" then
		local elapsed = math.max(0, now - proj.phaseStartedAt)
		local t = math.clamp(elapsed / proj.bounceDurationSec, 0, 1)
		local x = proj.impactX + (proj.bounceX - proj.impactX) * t
		local z = proj.impactZ + (proj.bounceZ - proj.impactZ) * t
		local arcY = proj.restOffsetY + (proj.bounceApexHeight - proj.restOffsetY) * 4 * t * (1 - t)
		proj.spin = proj.bounceStartSpin + elapsed * 9
		pivotInst(
			proj.inst,
			CFrame.new(x, proj.floorY + arcY, z) * CFrame.Angles(0, proj.yaw, 0) * CFrame.Angles(proj.spin, 0, 0)
		)
		if t >= 1 then
			proj.phase = "Landed"
			proj.phaseStartedAt = now
		end
	elseif proj.phase == "Landed" then
		local elapsed = math.max(0, now - proj.phaseStartedAt)
		local settle = math.exp(-elapsed * 10) * math.sin(elapsed * 22) * 0.18
		pivotInst(
			proj.inst,
			CFrame.new(proj.bounceX, proj.floorY + proj.restOffsetY, proj.bounceZ)
				* CFrame.Angles(0, proj.yaw, 0)
				* CFrame.Angles(settle, 0, 0)
		)
	end
end

function g04State.clearAll(includeFolder: boolean)
	g04State.destroyPart("landingRing")
	g04State.clearTelegraphs()
	g04State.destroyProjectile()
	g04State.destroyPart("toppleBurst")
	g04State.destroyBadge("swingBadge")
	g04State.destroyBadge("dizzy")
	g04State.destroyList("dust")
	g04State.destroyList("sweat")
	g04State.destroyList("sparks")
	g04State.destroyList("debris")
	g04State.scale = 1
	if includeFolder and g04State.folder ~= nil then
		g04State.folder:Destroy()
		g04State.folder = nil
	end
end

function g04State.makeRing(
	deps: ComedyVfxDeps,
	name: string,
	originX: number,
	originZ: number,
	floorY: number,
	yOff: number,
	diameter: number,
	color: Color3
): BasePart
	local ring = makePart(g04State.ensureFolder(deps), color, Enum.Material.Neon, 0.18) :: Part
	ring.Name = name
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.16, diameter, diameter)
	ring.CFrame = CFrame.new(originX, floorY + yOff, originZ) * CFrame.Angles(0, 0, math.rad(90))
	return ring
end

function g04State.makeBeam(
	deps: ComedyVfxDeps,
	name: string,
	fromX: number,
	fromZ: number,
	toX: number,
	toZ: number,
	floorY: number,
	yOff: number,
	width: number,
	height: number,
	color: Color3,
	transparency: number
): BasePart
	local dx = toX - fromX
	local dz = toZ - fromZ
	local length = math.max(math.sqrt(dx * dx + dz * dz), 0.2)
	local midX = (fromX + toX) * 0.5
	local midZ = (fromZ + toZ) * 0.5
	local beam = makePart(g04State.ensureFolder(deps), color, Enum.Material.Neon, transparency)
	beam.Name = name
	beam.Size = Vector3.new(width, height, length)
	beam.CFrame = CFrame.lookAt(Vector3.new(midX, floorY + yOff, midZ), Vector3.new(toX, floorY + yOff, toZ))
	return beam
end

function g04State.makeBadge(
	deps: ComedyVfxDeps,
	name: string,
	size: UDim2,
	text: string,
	color: Color3,
	originX: number,
	originZ: number,
	floorY: number,
	scale: number
): any
	local host = makePart(g04State.ensureFolder(deps), color, Enum.Material.Neon, 1)
	host.Name = name
	host.Size = Vector3.new(0.2, 0.2, 0.2)
	host.Position = g04State.bossAnchor(deps, originX, originZ, floorY, scale)
	local gui = Instance.new("BillboardGui")
	gui.Name = name .. "Gui"
	gui.Size = size
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 180
	gui.ResetOnSpawn = false
	gui.Parent = host
	local label = Instance.new("TextLabel")
	label.Name = "Glyph"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.Parent = gui
	return {
		host = host,
		label = label,
		originX = originX,
		originZ = originZ,
		floorY = floorY,
		scale = scale,
	}
end

function g04State.spawnFloaters(
	deps: ComedyVfxDeps,
	slot: string,
	count: number,
	origin: Vector3,
	color: Color3,
	lifeSec: number,
	name: string
)
	g04State.destroyList(slot)
	local now = Workspace:GetServerTimeNow()
	local folder = g04State.ensureFolder(deps)
	local list = g04State[slot]
	for i = 1, count do
		local host = makePart(folder, color, Enum.Material.Neon, 0.12) :: Part
		host.Name = name
		host.Shape = Enum.PartType.Ball
		host.Size = Vector3.new(0.42, 0.42, 0.42)
		table.insert(list, {
			host = host,
			bornAt = now,
			origin = origin,
			angle = ((i - 1) / math.max(count, 1)) * math.pi * 2,
			radius = 0.85 + (i % 3) * 0.26,
			rise = 1.4 + (i % 2) * 0.4,
			lifeSec = lifeSec,
		})
	end
end

function g04State.spawnDebris(deps: ComedyVfxDeps, count: number, origin: Vector3, floorY: number)
	g04State.destroyList("debris")
	local now = Workspace:GetServerTimeNow()
	local folder = g04State.ensureFolder(deps)
	for i = 1, count do
		local color = if i % 2 == 0 then g04State.IRON else g04State.ICE
		local chunk = makePart(folder, color, Enum.Material.SmoothPlastic, 0.08)
		chunk.Name = "G04BounceDebris"
		chunk.Size = Vector3.new(0.38, 0.28, 0.34)
		local angle = ((i - 1) / math.max(count, 1)) * math.pi * 2
		table.insert(g04State.debris, {
			inst = chunk,
			bornAt = now,
			origin = origin,
			velocity = Vector3.new(math.cos(angle) * (7 + (i % 3)), 8 + (i % 2) * 1.4, math.sin(angle) * (7 + (i % 3))),
			spin = Vector3.new(4 + i * 0.2, 6, 3),
			floorY = floorY,
			lifeSec = g04State.DEBRIS_SEC,
		})
	end
end

function g04State.swingColor(swingIndex: number, totalSwings: number): Color3
	if totalSwings <= 1 or swingIndex >= totalSwings then
		return g04State.RED
	end
	local t = math.clamp((swingIndex - 1) / math.max(1, totalSwings - 1), 0, 1)
	if t < 0.5 then
		return g04State.AMBER:Lerp(g04State.ORANGE, t * 2)
	end
	return g04State.ORANGE:Lerp(g04State.RED, (t - 0.5) * 2)
end

function g04State.drawAimTelegraph(deps: ComedyVfxDeps, packet: any, floorY: number)
	if
		not isFinite(packet.originX)
		or not isFinite(packet.originZ)
		or not isFinite(packet.impactX)
		or not isFinite(packet.impactZ)
		or not isFinite(packet.bounceX)
		or not isFinite(packet.bounceZ)
	then
		return
	end
	local originX = packet.originX :: number
	local originZ = packet.originZ :: number
	local impactX = packet.impactX :: number
	local impactZ = packet.impactZ :: number
	local bounceX = packet.bounceX :: number
	local bounceZ = packet.bounceZ :: number
	local halfWidth = if isFinite(packet.lineHalfWidth) and (packet.lineHalfWidth :: number) > 0
		then packet.lineHalfWidth
		else 3.5
	local bounceRadius = if isFinite(packet.bounceRadius) and (packet.bounceRadius :: number) > 0
		then packet.bounceRadius
		else 8.5
	g04State.clearTelegraphs()
	g04State.corridor = g04State.makeBeam(
		deps,
		"G04FlightCorridor",
		originX,
		originZ,
		impactX,
		impactZ,
		floorY,
		0.22,
		halfWidth * 2,
		0.16,
		g04State.ORANGE,
		0.28
	)
	g04State.impactMarker = g04State.makeRing(deps, "G04WallImpact", impactX, impactZ, floorY, 0.28, 3.4, g04State.GOLD)
	g04State.bounceBeam = g04State.makeBeam(
		deps,
		"G04BounceBeam",
		impactX,
		impactZ,
		bounceX,
		bounceZ,
		floorY,
		0.20,
		math.max(1.2, halfWidth * 0.55),
		0.10,
		g04State.AMBER,
		0.38
	)
	g04State.bounceDisc =
		g04State.makeRing(deps, "G04BounceLanding", bounceX, bounceZ, floorY, 0.20, bounceRadius * 2, g04State.ORANGE)
	g04State.slamRadius = bounceRadius
end

function g04State.stepFloaters(slot: string, now: number)
	local list = g04State[slot]
	for index = #list, 1, -1 do
		local item = list[index]
		local alpha = math.clamp((now - item.bornAt) / math.max(item.lifeSec, 0.05), 0, 1)
		if alpha >= 1 or item.host.Parent == nil then
			item.host:Destroy()
			table.remove(list, index)
		else
			local fan = item.radius + alpha * 1.9
			item.host.Position = item.origin
				+ Vector3.new(math.cos(item.angle) * fan, item.rise * alpha, math.sin(item.angle) * fan)
			item.host.Transparency = 0.12 + 0.88 * alpha
		end
	end
end

function g04State.step(now: number, deps: ComedyVfxDeps?)
	if g04State.landingRing ~= nil then
		local alpha = math.clamp((now - g04State.landingBornAt) / g04State.RING_SEC, 0, 1)
		if alpha >= 1 or g04State.landingRing.Parent == nil then
			g04State.destroyPart("landingRing")
		else
			g04State.landingRing.Transparency = 0.18 + 0.72 * alpha
			local diameter = 3.6 * g04State.scale * (1 + alpha * 1.2)
			g04State.landingRing.Size = Vector3.new(0.16, diameter, diameter)
		end
	end
	if g04State.corridor ~= nil and g04State.flightBright then
		g04State.corridor.Transparency = 0.12 + 0.10 * (0.5 + 0.5 * math.sin(now * 10))
	end
	if g04State.bounceDisc ~= nil then
		g04State.bounceDisc.Transparency = 0.16 + 0.18 * (0.5 + 0.5 * math.sin(now * 8))
	end
	if g04State.wallFlash ~= nil then
		local alpha = math.clamp((now - g04State.wallFlashBornAt) / g04State.WALL_SEC, 0, 1)
		if alpha >= 1 or g04State.wallFlash.Parent == nil then
			g04State.destroyPart("wallFlash")
		else
			g04State.wallFlash.Transparency = 0.12 + 0.88 * alpha
			local diameter = 3.2 + alpha * 4.5
			g04State.wallFlash.Size = Vector3.new(0.16, diameter, diameter)
		end
	end
	if g04State.slamRing ~= nil then
		local alpha = math.clamp((now - g04State.slamBornAt) / g04State.SLAM_SEC, 0, 1)
		if alpha >= 1 or g04State.slamRing.Parent == nil then
			g04State.destroyPart("slamRing")
		else
			g04State.slamRing.Transparency = 0.14 + 0.86 * alpha
			local diameter = g04State.slamRadius * 2 * (1 + alpha * 0.35)
			g04State.slamRing.Size = Vector3.new(0.18, diameter, diameter)
		end
	end
	if g04State.toppleBurst ~= nil then
		local alpha = math.clamp((now - g04State.toppleBornAt) / g04State.TOPPLE_SEC, 0, 1)
		if alpha >= 1 or g04State.toppleBurst.Parent == nil then
			g04State.destroyPart("toppleBurst")
		else
			g04State.toppleBurst.Transparency = 0.10 + 0.90 * alpha
			g04State.toppleBurst.Size = Vector3.one * (1.4 * g04State.scale * (1 + alpha * 1.4))
		end
	end
	local badge = g04State.swingBadge
	if badge ~= nil then
		if badge.host.Parent == nil then
			g04State.destroyBadge("swingBadge")
		else
			badge.host.Position = g04State.bossAnchor(deps, badge.originX, badge.originZ, badge.floorY, badge.scale)
		end
	end
	local dizzy = g04State.dizzy
	if dizzy ~= nil then
		local alpha = math.clamp((now - g04State.dizzyBornAt) / math.max(g04State.dizzyDuration, 0.05), 0, 1)
		if alpha >= 1 or dizzy.host.Parent == nil then
			g04State.destroyBadge("dizzy")
		else
			dizzy.host.Position = g04State.bossAnchor(deps, dizzy.originX, dizzy.originZ, dizzy.floorY, dizzy.scale)
			local phase = math.floor((now - g04State.dizzyBornAt) * 4) % 3
			dizzy.label.Text = if phase == 0 then "💫 ???" elseif phase == 1 then "★ 💫 ★" else "💫 ★ 💫"
		end
	end
	g04State.stepProjectile(now)
	g04State.stepFloaters("dust", now)
	g04State.stepFloaters("sweat", now)
	g04State.stepFloaters("sparks", now)
	for index = #g04State.debris, 1, -1 do
		local item = g04State.debris[index]
		local elapsed = now - item.bornAt
		local alpha = math.clamp(elapsed / item.lifeSec, 0, 1)
		if alpha >= 1 or item.inst.Parent == nil then
			item.inst:Destroy()
			table.remove(g04State.debris, index)
		else
			local pos = item.origin
				+ item.velocity * elapsed
				+ Vector3.new(0, -0.5 * g04State.GRAVITY * elapsed * elapsed, 0)
			local minY = item.floorY + 0.28
			if pos.Y < minY then
				pos = Vector3.new(pos.X, minY, pos.Z)
			end
			item.inst.CFrame = CFrame.new(pos)
				* CFrame.Angles(item.spin.X * elapsed, item.spin.Y * elapsed, item.spin.Z * elapsed)
			item.inst.Transparency = 0.08 + 0.92 * alpha
		end
	end
end

function g04State.handlePacket(packet: any, deps: ComedyVfxDeps): boolean
	if not isFinite(packet.originX) or not isFinite(packet.originZ) or not isFinite(packet.floorY) then
		return true
	end
	local originX = packet.originX :: number
	local originZ = packet.originZ :: number
	local floorY = packet.floorY :: number
	if isFinite(packet.kettlebellScale) and (packet.kettlebellScale :: number) > 0 then
		g04State.scale = packet.kettlebellScale
	end
	g04State.originX = originX
	g04State.originZ = originZ
	g04State.floorY = floorY
	local kind = packet.kind
	local counts = BossGymComedyRules.resolveKettlebellVfxCounts(deps.currentReducedVfx())
	if kind == "G04KettlebellSpawn" then
		g04State.clearAll(true)
		SoundManager.playCue("BossKettlebellDrop", {
			position = Vector3.new(originX, floorY + 2.0, originZ),
		})
		deps.banner("BossG04Spawn")
		g04State.landingRing = g04State.makeRing(
			deps,
			"G04LandingRing",
			originX,
			originZ,
			floorY,
			0.35,
			3.6 * g04State.scale,
			g04State.AMBER
		)
		g04State.landingBornAt = Workspace:GetServerTimeNow()
		bossEmoteState.trigger(deps, "G04", packet)
		propAppearState.burst(deps, originX, originZ, floorY, g04State.scale, g04State.AMBER, true)
		return true
	end
	if kind == "G04KettlebellRun" then
		g04State.spawnFloaters(
			deps,
			"dust",
			if deps.currentReducedVfx() then 2 else 4,
			Vector3.new(originX, floorY + 1.0, originZ),
			g04State.DUST_COLOR,
			g04State.DUST_SEC,
			"G04ChaseDust"
		)
		return true
	end
	if kind == "G04KettlebellSwing" then
		g04State.destroyPart("landingRing")
		SoundManager.playCue("BossKettlebellSwing", {
			position = Vector3.new(originX, floorY + 4.5, originZ),
		})
		local swingIndex = if isFinite(packet.swingIndex) then math.max(1, math.floor(packet.swingIndex)) else 1
		local totalSwings = if isFinite(packet.totalSwings) then math.max(1, math.floor(packet.totalSwings)) else 3
		g04State.destroyBadge("swingBadge")
		g04State.swingBadge = g04State.makeBadge(
			deps,
			"G04SwingBadge",
			scaledBillboardSize(4.6, 1.8),
			"SWING " .. tostring(swingIndex) .. "/" .. tostring(totalSwings),
			g04State.swingColor(swingIndex, totalSwings),
			originX,
			originZ,
			floorY,
			g04State.scale
		)
		if swingIndex >= 2 then
			g04State.spawnFloaters(
				deps,
				"sweat",
				counts.swingSweat,
				g04State.bossAnchor(deps, originX, originZ, floorY, g04State.scale),
				g04State.GOLD,
				g04State.SWEAT_SEC,
				"G04SwingSweat"
			)
		end
		return true
	end
	if kind == "G04KettlebellAimLock" then
		g04State.drawAimTelegraph(deps, packet, floorY)
		return true
	end
	if kind == "G04KettlebellLaunch" then
		g04State.destroyBadge("swingBadge")
		if g04State.corridor == nil then
			g04State.drawAimTelegraph(deps, packet, floorY)
		end
		g04State.spawnProjectile(deps, packet, floorY)
		g04State.flightBright = true
		SoundManager.playCue("BossKettlebellSlip")
		deps.banner("BossG04Slip")
		g04State.spawnFloaters(
			deps,
			"sparks",
			counts.slipSparks,
			Vector3.new(originX, floorY + 4.0, originZ),
			g04State.GOLD,
			g04State.SPARK_SEC,
			"G04SlipSparks"
		)
		return true
	end
	if kind == "G04KettlebellWallBounce" then
		g04State.destroyPart("corridor")
		g04State.flightBright = false
		local proj = g04State.projectile
		if proj ~= nil and proj.phase == "Flying" then
			proj.phase = "Bouncing"
			proj.phaseStartedAt = Workspace:GetServerTimeNow()
			proj.bounceStartSpin = proj.spin
		end
		SoundManager.playCue("BossKettlebellBounce", {
			position = Vector3.new(originX, floorY + 3.0, originZ),
		})
		g04State.destroyPart("wallFlash")
		g04State.wallFlash = g04State.makeRing(deps, "G04WallFlash", originX, originZ, floorY, 1.5, 3.2, g04State.GOLD)
		g04State.wallFlashBornAt = Workspace:GetServerTimeNow()
		g04State.spawnFloaters(
			deps,
			"sparks",
			counts.slipSparks,
			Vector3.new(originX, floorY + 1.5, originZ),
			g04State.ORANGE,
			g04State.WALL_SEC,
			"G04WallSparks"
		)
		return true
	end
	if kind == "G04KettlebellBounceLand" then
		g04State.destroyPart("bounceDisc")
		g04State.destroyPart("bounceBeam")
		g04State.destroyPart("impactMarker")
		local proj = g04State.projectile
		if proj ~= nil and proj.phase ~= "Landed" then
			proj.phase = "Landed"
			proj.phaseStartedAt = Workspace:GetServerTimeNow()
		end
		SoundManager.playCue("BossKettlebellBounce", {
			position = Vector3.new(originX, floorY + 1.5, originZ),
		})
		local bounceRadius = if isFinite(packet.bounceRadius) and (packet.bounceRadius :: number) > 0
			then packet.bounceRadius
			else g04State.slamRadius
		g04State.slamRadius = bounceRadius
		g04State.destroyPart("slamRing")
		g04State.slamRing =
			g04State.makeRing(deps, "G04SlamRing", originX, originZ, floorY, 0.35, bounceRadius * 2, g04State.AMBER)
		g04State.slamBornAt = Workspace:GetServerTimeNow()
		g04State.spawnDebris(deps, counts.bounceDebris, Vector3.new(originX, floorY + 0.35, originZ), floorY)
		return true
	end
	if kind == "G04KettlebellOffBalance" then
		deps.banner("BossG04OffBalance")
		local duration = if isFinite(packet.offBalanceSec) and (packet.offBalanceSec :: number) > 0
			then packet.offBalanceSec
			else 3.8
		g04State.destroyBadge("dizzy")
		g04State.dizzy = g04State.makeBadge(
			deps,
			"G04Dizzy",
			scaledBillboardSize(4.8, 2.0),
			"💫 ???",
			g04State.GOLD,
			originX,
			originZ,
			floorY,
			g04State.scale
		)
		g04State.dizzyBornAt = Workspace:GetServerTimeNow()
		g04State.dizzyDuration = duration
		return true
	end
	if kind == "G04KettlebellTopple" then
		g04State.clearTelegraphs()
		g04State.destroyProjectile()
		g04State.destroyPart("landingRing")
		g04State.destroyBadge("swingBadge")
		g04State.destroyBadge("dizzy")
		SoundManager.playCue("BossKettlebellTopple")
		deps.banner("BossG04Topple")
		g04State.destroyPart("toppleBurst")
		local burst = makePart(g04State.ensureFolder(deps), g04State.GOLD, Enum.Material.Neon, 0.10)
		burst.Name = "G04ToppleBurst"
		burst.Shape = Enum.PartType.Ball
		burst.Size = Vector3.one * (1.4 * g04State.scale)
		burst.Position = Vector3.new(originX, floorY + 1.2, originZ)
		g04State.toppleBurst = burst
		g04State.toppleBornAt = Workspace:GetServerTimeNow()
		return true
	end
	if kind == "G04KettlebellEnd" then
		g04State.clearTelegraphs()
		g04State.destroyProjectile()
		g04State.destroyPart("landingRing")
		g04State.destroyBadge("swingBadge")
		g04State.destroyBadge("dizzy")
		if packet.reason == "Recovered" then
			deps.banner("BossG04Recovered")
		end
		return true
	end
	return false
end

local g06State: any = {
	folder = nil,
	landingRing = nil,
	landingBornAt = 0,
	speedBadge = nil,
	trail = nil,
	trailBornAt = 0,
	crashRing = nil,
	crashBornAt = 0,
	knockdownBurst = nil,
	knockdownBornAt = 0,
	dust = {},
	sparks = {},
	debris = {},
	scale = 2,
	floorY = 0,
	originX = 0,
	originZ = 0,
	consoleX = 0,
	consoleZ = 0,
	speedTier = 1,
	speedValue = 10,
	pulseActive = false,
	buttonPart = nil,
	buttonColor = nil,
	buttonMaterial = nil,
	slats = {},
	RING_SEC = 1.0,
	DUST_SEC = 0.6,
	SPARK_SEC = 0.55,
	LAUNCH_SEC = 0.70,
	CRASH_SEC = 0.85,
	KNOCKDOWN_SEC = 0.55,
	GRAVITY = 30,
	LIME = Color3.fromRGB(74, 222, 128),
	YELLOW = Color3.fromRGB(250, 204, 21),
	ORANGE = Color3.fromRGB(249, 115, 22),
	HOT = Color3.fromRGB(239, 68, 68),
	CRIMSON = Color3.fromRGB(220, 38, 38),
	GOLD = Color3.fromRGB(250, 204, 21),
	ICE = Color3.fromRGB(186, 230, 253),
	STONE = Color3.fromRGB(120, 113, 108),
	DUST_COLOR = Color3.fromRGB(226, 214, 196),
}

function g06State.ensureFolder(deps: ComedyVfxDeps): Folder
	local existing = g06State.folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "G06TreadmillVfx"
	folder.Parent = deps.ensureRoot()
	g06State.folder = folder
	return folder
end

function g06State.destroyPart(slot: string)
	local part = g06State[slot]
	if part ~= nil then
		part:Destroy()
		g06State[slot] = nil
	end
end

function g06State.destroyBadge()
	local badge = g06State.speedBadge
	if badge ~= nil then
		badge.host:Destroy()
		g06State.speedBadge = nil
	end
end

function g06State.destroyList(slot: string)
	local list = g06State[slot]
	for _, item in list do
		if item.host ~= nil then
			item.host:Destroy()
		elseif item.inst ~= nil then
			item.inst:Destroy()
		end
	end
	table.clear(list)
end

function g06State.findTreadmill(): Model?
	local found = Workspace:FindFirstChild("G06OverdriveTreadmill", true)
	if found ~= nil and found:IsA("Model") then
		return found
	end
	return nil
end

function g06State.tierColor(tier: number): Color3
	if tier >= 5 then
		return g06State.CRIMSON
	end
	if tier >= 4 then
		return g06State.HOT
	end
	if tier >= 3 then
		return g06State.ORANGE
	end
	if tier >= 2 then
		return g06State.YELLOW
	end
	return g06State.LIME
end

function g06State.badgeText(speedValue: number, speedTier: number): string
	if speedTier >= 5 or speedValue >= 999 then
		return "SPEED 999!!"
	end
	return "SPEED " .. tostring(speedValue) .. "  ·  HIT +"
end

function g06State.restoreTreadmillVisuals()
	local button = g06State.buttonPart
	if button ~= nil and button.Parent ~= nil then
		if g06State.buttonColor ~= nil then
			button.Color = g06State.buttonColor
		end
		if g06State.buttonMaterial ~= nil then
			button.Material = g06State.buttonMaterial
		end
	end
	for _, slat in g06State.slats do
		if slat.part ~= nil and slat.part.Parent ~= nil then
			slat.part.Color = slat.color
			slat.part.Material = slat.material
			slat.part.Transparency = slat.transparency
		end
	end
	g06State.buttonPart = nil
	g06State.buttonColor = nil
	g06State.buttonMaterial = nil
	table.clear(g06State.slats)
	g06State.pulseActive = false
end

function g06State.bindTreadmillVisuals()
	g06State.restoreTreadmillVisuals()
	local model = g06State.findTreadmill()
	if model == nil then
		return
	end
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local role = desc:GetAttribute("TreadmillRole")
			if role == "SpeedButton" then
				g06State.buttonPart = desc
				g06State.buttonColor = desc.Color
				g06State.buttonMaterial = desc.Material
			elseif role == "BeltSlat" then
				table.insert(g06State.slats, {
					part = desc,
					color = desc.Color,
					material = desc.Material,
					transparency = desc.Transparency,
					index = if type(desc:GetAttribute("BeltSlatIndex")) == "number"
						then desc:GetAttribute("BeltSlatIndex")
						else #g06State.slats + 1,
				})
			end
		end
	end
	g06State.tintSpeedButton()
	g06State.pulseActive = true
end

function g06State.tintSpeedButton()
	local button = g06State.buttonPart
	if button ~= nil and button.Parent ~= nil then
		button.Color = g06State.tierColor(g06State.speedTier)
		button.Material = Enum.Material.Neon
	end
end

function g06State.badgeAnchor(): Vector3
	local model = g06State.findTreadmill()
	if model ~= nil then
		local hitbox = model.PrimaryPart or model:FindFirstChild("Hitbox")
		if hitbox ~= nil then
			local overhead = hitbox:FindFirstChild("UI_Overhead")
			if overhead ~= nil and overhead:IsA("Attachment") then
				return overhead.WorldPosition
			end
		end
	end
	return Vector3.new(g06State.consoleX, g06State.floorY + 8.4 * g06State.scale, g06State.consoleZ)
end

function g06State.makeRing(
	deps: ComedyVfxDeps,
	name: string,
	originX: number,
	originZ: number,
	floorY: number,
	yOff: number,
	diameter: number,
	color: Color3
): BasePart
	local ring = makePart(g06State.ensureFolder(deps), color, Enum.Material.Neon, 0.18) :: Part
	ring.Name = name
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.16, diameter, diameter)
	ring.CFrame = CFrame.new(originX, floorY + yOff, originZ) * CFrame.Angles(0, 0, math.rad(90))
	return ring
end

function g06State.makeBadge(deps: ComedyVfxDeps, text: string, color: Color3): any
	g06State.destroyBadge()
	local host = makePart(g06State.ensureFolder(deps), color, Enum.Material.Neon, 1)
	host.Name = "G06SpeedBadge"
	host.Size = Vector3.new(0.2, 0.2, 0.2)
	host.Position = g06State.badgeAnchor()
	local gui = Instance.new("BillboardGui")
	gui.Name = "G06SpeedBadgeGui"
	gui.Size = scaledBillboardSize(6.2, 2.4)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 180
	gui.ResetOnSpawn = false
	gui.Parent = host
	local label = Instance.new("TextLabel")
	label.Name = "Glyph"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.Parent = gui
	return {
		host = host,
		label = label,
	}
end

function g06State.spawnFloaters(
	deps: ComedyVfxDeps,
	slot: string,
	count: number,
	origin: Vector3,
	color: Color3,
	lifeSec: number,
	name: string
)
	g06State.destroyList(slot)
	local now = Workspace:GetServerTimeNow()
	local folder = g06State.ensureFolder(deps)
	local list = g06State[slot]
	for i = 1, count do
		local host = makePart(folder, color, Enum.Material.Neon, 0.12) :: Part
		host.Name = name
		host.Shape = Enum.PartType.Ball
		host.Size = Vector3.new(0.42, 0.42, 0.42)
		table.insert(list, {
			host = host,
			bornAt = now,
			origin = origin,
			angle = ((i - 1) / math.max(count, 1)) * math.pi * 2,
			radius = 0.85 + (i % 3) * 0.26,
			rise = 1.4 + (i % 2) * 0.4,
			lifeSec = lifeSec,
		})
	end
end

function g06State.spawnDebris(deps: ComedyVfxDeps, count: number, origin: Vector3, floorY: number)
	g06State.destroyList("debris")
	local now = Workspace:GetServerTimeNow()
	local folder = g06State.ensureFolder(deps)
	for i = 1, count do
		local color = if i % 2 == 0 then g06State.STONE else g06State.ICE
		local chunk = makePart(folder, color, Enum.Material.SmoothPlastic, 0.08)
		chunk.Name = "G06WallDebris"
		chunk.Size = Vector3.new(0.38, 0.28, 0.34)
		local angle = ((i - 1) / math.max(count, 1)) * math.pi * 2
		table.insert(g06State.debris, {
			inst = chunk,
			bornAt = now,
			origin = origin,
			velocity = Vector3.new(math.cos(angle) * (7 + (i % 3)), 8 + (i % 2) * 1.4, math.sin(angle) * (7 + (i % 3))),
			spin = Vector3.new(4 + i * 0.2, 6, 3),
			floorY = floorY,
			lifeSec = g06State.CRASH_SEC,
		})
	end
end

function g06State.clearAll(includeFolder: boolean)
	g06State.restoreTreadmillVisuals()
	g06State.destroyPart("landingRing")
	g06State.destroyPart("trail")
	g06State.destroyPart("crashRing")
	g06State.destroyPart("knockdownBurst")
	g06State.destroyBadge()
	g06State.destroyList("dust")
	g06State.destroyList("sparks")
	g06State.destroyList("debris")
	g06State.scale = 2
	g06State.speedTier = 1
	g06State.speedValue = 10
	if includeFolder and g06State.folder ~= nil then
		g06State.folder:Destroy()
		g06State.folder = nil
	end
end

function g06State.stepFloaters(slot: string, now: number)
	local list = g06State[slot]
	for index = #list, 1, -1 do
		local item = list[index]
		local alpha = math.clamp((now - item.bornAt) / math.max(item.lifeSec, 0.05), 0, 1)
		if alpha >= 1 or item.host.Parent == nil then
			item.host:Destroy()
			table.remove(list, index)
		else
			local fan = item.radius + alpha * 1.9
			item.host.Position = item.origin
				+ Vector3.new(math.cos(item.angle) * fan, item.rise * alpha, math.sin(item.angle) * fan)
			item.host.Transparency = 0.12 + 0.88 * alpha
		end
	end
end

function g06State.stepBeltPulse(now: number)
	if g06State.pulseActive ~= true then
		return
	end
	if g06State.buttonPart == nil or g06State.buttonPart.Parent == nil then
		g06State.bindTreadmillVisuals()
	end
	g06State.tintSpeedButton()
	local slatCount = math.max(#g06State.slats, 1)
	local chaseHz = 1.1 + g06State.speedTier * 1.15
	local wave = (now * chaseHz) % slatCount
	local glowColor = g06State.tierColor(g06State.speedTier)
	for _, slat in g06State.slats do
		if slat.part ~= nil and slat.part.Parent ~= nil then
			local idx = math.max(1, math.floor(slat.index)) - 1
			local dist = math.abs(idx - wave)
			dist = math.min(dist, slatCount - dist)
			local glow = math.clamp(1 - dist / 1.35, 0, 1)
			slat.part.Color = slat.color:Lerp(glowColor, 0.25 + 0.75 * glow)
			slat.part.Material = if glow > 0.35 then Enum.Material.Neon else slat.material
			slat.part.Transparency = slat.transparency * (1 - 0.35 * glow)
		end
	end
end

function g06State.step(now: number, _deps: ComedyVfxDeps?)
	if g06State.landingRing ~= nil then
		local alpha = math.clamp((now - g06State.landingBornAt) / g06State.RING_SEC, 0, 1)
		if alpha >= 1 or g06State.landingRing.Parent == nil then
			g06State.destroyPart("landingRing")
		else
			g06State.landingRing.Transparency = 0.18 + 0.72 * alpha
			local diameter = 3.8 * g06State.scale * (1 + alpha * 1.2)
			g06State.landingRing.Size = Vector3.new(0.16, diameter, diameter)
		end
	end
	local badge = g06State.speedBadge
	if badge ~= nil then
		if badge.host.Parent == nil then
			g06State.destroyBadge()
		else
			badge.host.Position = g06State.badgeAnchor()
			if g06State.speedTier >= 5 then
				badge.label.TextTransparency = 0.08 + 0.42 * (0.5 + 0.5 * math.sin(now * 14))
			else
				badge.label.TextTransparency = 0
			end
		end
	end
	if g06State.trail ~= nil then
		local alpha = math.clamp((now - g06State.trailBornAt) / g06State.LAUNCH_SEC, 0, 1)
		if alpha >= 1 or g06State.trail.Parent == nil then
			g06State.destroyPart("trail")
		else
			g06State.trail.Transparency = 0.12 + 0.88 * alpha
		end
	end
	if g06State.crashRing ~= nil then
		local alpha = math.clamp((now - g06State.crashBornAt) / g06State.CRASH_SEC, 0, 1)
		if alpha >= 1 or g06State.crashRing.Parent == nil then
			g06State.destroyPart("crashRing")
		else
			g06State.crashRing.Transparency = 0.12 + 0.88 * alpha
			local diameter = 3.4 * g06State.scale * (1 + alpha * 1.6)
			g06State.crashRing.Size = Vector3.new(0.18, diameter, diameter)
		end
	end
	if g06State.knockdownBurst ~= nil then
		local alpha = math.clamp((now - g06State.knockdownBornAt) / g06State.KNOCKDOWN_SEC, 0, 1)
		if alpha >= 1 or g06State.knockdownBurst.Parent == nil then
			g06State.destroyPart("knockdownBurst")
		else
			g06State.knockdownBurst.Transparency = 0.10 + 0.90 * alpha
			g06State.knockdownBurst.Size = Vector3.one * (1.4 * g06State.scale * (1 + alpha * 1.4))
		end
	end
	g06State.stepBeltPulse(now)
	g06State.stepFloaters("dust", now)
	g06State.stepFloaters("sparks", now)
	for index = #g06State.debris, 1, -1 do
		local item = g06State.debris[index]
		local elapsed = now - item.bornAt
		local alpha = math.clamp(elapsed / item.lifeSec, 0, 1)
		if alpha >= 1 or item.inst.Parent == nil then
			item.inst:Destroy()
			table.remove(g06State.debris, index)
		else
			local pos = item.origin
				+ item.velocity * elapsed
				+ Vector3.new(0, -0.5 * g06State.GRAVITY * elapsed * elapsed, 0)
			local minY = item.floorY + 0.28
			if pos.Y < minY then
				pos = Vector3.new(pos.X, minY, pos.Z)
			end
			item.inst.CFrame = CFrame.new(pos)
				* CFrame.Angles(item.spin.X * elapsed, item.spin.Y * elapsed, item.spin.Z * elapsed)
			item.inst.Transparency = 0.08 + 0.92 * alpha
		end
	end
end

function g06State.handlePacket(packet: any, deps: ComedyVfxDeps): boolean
	if not isFinite(packet.originX) or not isFinite(packet.originZ) or not isFinite(packet.floorY) then
		return true
	end
	local originX = packet.originX :: number
	local originZ = packet.originZ :: number
	local floorY = packet.floorY :: number
	if isFinite(packet.treadmillScale) and (packet.treadmillScale :: number) > 0 then
		g06State.scale = packet.treadmillScale
	end
	g06State.originX = originX
	g06State.originZ = originZ
	g06State.floorY = floorY
	if isFinite(packet.consoleX) then
		g06State.consoleX = packet.consoleX
	end
	if isFinite(packet.consoleZ) then
		g06State.consoleZ = packet.consoleZ
	end
	if isFinite(packet.speedTier) then
		g06State.speedTier = math.clamp(math.floor(packet.speedTier), 1, 5)
	end
	if isFinite(packet.speedValue) then
		g06State.speedValue = packet.speedValue
	end
	local kind = packet.kind
	local counts = BossGymComedyRules.resolveTreadmillVfxCounts(deps.currentReducedVfx())
	if kind == "G06TreadmillSpawn" then
		g06State.clearAll(true)
		g06State.consoleX = originX
		g06State.consoleZ = originZ
		SoundManager.playCue("BossTreadmillDrop", {
			position = Vector3.new(originX, floorY + 2.0, originZ),
		})
		deps.banner("BossG06Spawn")
		g06State.landingRing = g06State.makeRing(
			deps,
			"G06LandingRing",
			originX,
			originZ,
			floorY,
			0.35,
			3.8 * g06State.scale,
			g06State.LIME
		)
		g06State.landingBornAt = Workspace:GetServerTimeNow()
		bossEmoteState.trigger(deps, "G06", packet)
		propAppearState.burst(deps, originX, originZ, floorY, g06State.scale * 0.65, Color3.fromRGB(56, 189, 248), true)
		return true
	end
	if kind == "G06TreadmillRun" then
		g06State.spawnFloaters(
			deps,
			"dust",
			if deps.currentReducedVfx() then 2 else 4,
			Vector3.new(originX, floorY + 1.0, originZ),
			g06State.DUST_COLOR,
			g06State.DUST_SEC,
			"G06ChaseDust"
		)
		return true
	end
	if kind == "G06TreadmillMount" then
		g06State.destroyPart("landingRing")
		if not isFinite(packet.consoleX) then
			g06State.consoleX = originX
		end
		if not isFinite(packet.consoleZ) then
			g06State.consoleZ = originZ
		end
		g06State.speedTier = 1
		g06State.speedValue = 10
		g06State.bindTreadmillVisuals()
		g06State.speedBadge = g06State.makeBadge(deps, g06State.badgeText(10, 1), g06State.LIME)
		return true
	end
	if kind == "G06TreadmillSpeedUp" then
		if isFinite(packet.treadmillX) then
			g06State.originX = packet.treadmillX
		end
		if isFinite(packet.treadmillZ) then
			g06State.originZ = packet.treadmillZ
		end
		g06State.consoleX = originX
		g06State.consoleZ = originZ
		if g06State.buttonPart == nil or g06State.buttonPart.Parent == nil then
			g06State.bindTreadmillVisuals()
		else
			g06State.tintSpeedButton()
			g06State.pulseActive = true
		end
		local color = g06State.tierColor(g06State.speedTier)
		local text = g06State.badgeText(g06State.speedValue, g06State.speedTier)
		if g06State.speedBadge == nil then
			g06State.speedBadge = g06State.makeBadge(deps, text, color)
		else
			g06State.speedBadge.label.Text = text
			g06State.speedBadge.label.TextColor3 = color
		end
		g06State.spawnFloaters(
			deps,
			"sparks",
			counts.buttonSparks,
			Vector3.new(originX, floorY + 5.0, originZ),
			color,
			g06State.SPARK_SEC,
			"G06ButtonSparks"
		)
		if packet.reachedOverdrive999 == true then
			SoundManager.playCue("BossTreadmillOverdrive")
			deps.banner("BossG06Overdrive")
		else
			SoundManager.playCue("BossTreadmillButtonBeep", {
				position = Vector3.new(originX, floorY + 4.5, originZ),
			})
			if g06State.speedTier == 2 or g06State.speedTier == 4 then
				deps.banner("BossG06SpeedUp")
			end
		end
		return true
	end
	if kind == "G06TreadmillLaunch" then
		g06State.restoreTreadmillVisuals()
		g06State.destroyBadge()
		g06State.destroyPart("landingRing")
		SoundManager.playCue("BossTreadmillLaunch")
		g06State.spawnFloaters(
			deps,
			"sparks",
			counts.launchSparks,
			Vector3.new(originX, floorY + 3.0, originZ),
			g06State.ORANGE,
			g06State.LAUNCH_SEC,
			"G06LaunchSparks"
		)
		if isFinite(packet.targetX) and isFinite(packet.targetZ) then
			g06State.destroyPart("trail")
			local targetX = packet.targetX :: number
			local targetZ = packet.targetZ :: number
			local dx = targetX - originX
			local dz = targetZ - originZ
			local length = math.max(math.sqrt(dx * dx + dz * dz), 0.2)
			local trail = makePart(g06State.ensureFolder(deps), g06State.GOLD, Enum.Material.Neon, 0.18)
			trail.Name = "G06LaunchTrail"
			trail.Size = Vector3.new(0.55 * g06State.scale, 0.35, length)
			trail.CFrame = CFrame.lookAt(
				Vector3.new((originX + targetX) * 0.5, floorY + 5.0, (originZ + targetZ) * 0.5),
				Vector3.new(targetX, floorY + 5.0, targetZ)
			)
			g06State.trail = trail
			g06State.trailBornAt = Workspace:GetServerTimeNow()
		end
		return true
	end
	if kind == "G06TreadmillWallCrash" then
		SoundManager.playCue("BossTreadmillWallCrash")
		deps.banner("BossG06WallCrash")
		g06State.destroyPart("crashRing")
		g06State.crashRing = g06State.makeRing(
			deps,
			"G06WallCrashRing",
			originX,
			originZ,
			floorY,
			0.45,
			3.4 * g06State.scale,
			g06State.GOLD
		)
		g06State.crashBornAt = Workspace:GetServerTimeNow()
		g06State.spawnDebris(deps, counts.wallDebris, Vector3.new(originX, floorY + 3.5, originZ), floorY)
		return true
	end
	if kind == "G06TreadmillKnockdown" then
		g06State.destroyPart("knockdownBurst")
		local burst = makePart(g06State.ensureFolder(deps), g06State.GOLD, Enum.Material.Neon, 0.10)
		burst.Name = "G06KnockdownBurst"
		burst.Shape = Enum.PartType.Ball
		burst.Size = Vector3.one * (1.4 * g06State.scale)
		burst.Position = Vector3.new(originX, floorY + 1.2, originZ)
		g06State.knockdownBurst = burst
		g06State.knockdownBornAt = Workspace:GetServerTimeNow()
		return true
	end
	if kind == "G06TreadmillEnd" then
		g06State.clearAll(false)
		if packet.reason == "Finished" then
			deps.banner("BossG06Finished")
		end
		return true
	end
	return false
end

local g05State: any = {
	folder = nil,
	landingRing = nil,
	landingBornAt = 0,
	telegraphA = nil,
	telegraphB = nil,
	telegraphBornAt = 0,
	shockA = nil,
	shockB = nil,
	shockBornAt = 0,
	crushRing = nil,
	crushBornAt = 0,
	warningRing = nil,
	warningBornAt = 0,
	pulseRing = nil,
	pulseBornAt = 0,
	overheadBadge = nil,
	dust = {},
	sparks = {},
	plateSparks = {},
	crushDebris = {},
	palmPads = {},
	scale = 2,
	floorY = 0,
	originX = 0,
	originZ = 0,
	faceX = 0,
	faceZ = -1,
	repIndex = 0,
	totalReps = 5,
	backPlates = 0,
	wavePattern = "Plus",
	laneHalfWidth = 5.5,
	laneLength = 68,
	repDurationSec = 1.5333333,
	RING_SEC = 0.9,
	DUST_SEC = 0.6,
	SHOCK_SEC = 0.38,
	PLATE_SEC = 0.55,
	CRUSH_SEC = 0.85,
	WARN_SEC = 0.55,
	PULSE_SEC = 0.45,
	GRAVITY = 30,
	TEAL = Color3.fromRGB(45, 212, 191),
	GOLD = Color3.fromRGB(250, 204, 21),
	AMBER = Color3.fromRGB(251, 191, 36),
	CYAN = Color3.fromRGB(56, 189, 248),
	ORANGE = Color3.fromRGB(249, 115, 22),
	CRIMSON = Color3.fromRGB(220, 38, 38),
	DUST_COLOR = Color3.fromRGB(226, 214, 196),
}

function g05State.ensureFolder(deps: ComedyVfxDeps): Folder
	local existing = g05State.folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "G05PushUpVfx"
	folder.Parent = deps.ensureRoot()
	g05State.folder = folder
	return folder
end

function g05State.destroyPart(slot: string)
	local part = g05State[slot]
	if part ~= nil then
		part:Destroy()
		g05State[slot] = nil
	end
end

function g05State.destroyBadge()
	local badge = g05State.overheadBadge
	if badge ~= nil then
		badge.host:Destroy()
		g05State.overheadBadge = nil
	end
end

function g05State.destroyList(slot: string)
	local list = g05State[slot]
	for _, item in list do
		if item.host ~= nil then
			item.host:Destroy()
		elseif item.inst ~= nil then
			item.inst:Destroy()
		end
	end
	table.clear(list)
end

function g05State.findMat(): Model?
	local found = Workspace:FindFirstChild("G05PushUpMat", true)
	if found ~= nil and found:IsA("Model") then
		return found
	end
	return nil
end

function g05State.restorePalmPads()
	for _, pad in g05State.palmPads do
		if pad.part ~= nil and pad.part.Parent ~= nil then
			if pad.color ~= nil then
				pad.part.Color = pad.color
			end
			if pad.material ~= nil then
				pad.part.Material = pad.material
			end
		end
	end
	table.clear(g05State.palmPads)
end

function g05State.bindPalmPads()
	g05State.restorePalmPads()
	local model = g05State.findMat()
	if model == nil then
		return
	end
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local role = desc:GetAttribute("MatRole")
			if role == "PalmPadL" or role == "PalmPadR" then
				table.insert(g05State.palmPads, {
					part = desc,
					color = desc.Color,
					material = desc.Material,
				})
			end
		end
	end
end

function g05State.pulsePalmPads()
	if #g05State.palmPads == 0 then
		g05State.bindPalmPads()
	end
	for _, pad in g05State.palmPads do
		if pad.part ~= nil and pad.part.Parent ~= nil then
			pad.part.Material = Enum.Material.Neon
			pad.part.Color = g05State.CYAN
		end
	end
end

function g05State.badgeAnchor(): Vector3
	local model = g05State.findMat()
	if model ~= nil then
		local overhead = model:FindFirstChild("UI_Overhead", true)
		if overhead ~= nil and overhead:IsA("Attachment") then
			return overhead.WorldPosition
		end
		if model.PrimaryPart ~= nil then
			return model.PrimaryPart.Position + Vector3.new(0, 8.0 * g05State.scale, -3.0 * g05State.scale)
		end
	end
	return Vector3.new(g05State.originX, g05State.floorY + 8.0 * g05State.scale, g05State.originZ)
end

function g05State.badgeText(): string
	local icon = if g05State.wavePattern == "Cross" then "×" else "+"
	return "REP "
		.. tostring(g05State.repIndex)
		.. "/"
		.. tostring(g05State.totalReps)
		.. "  •  PLATES "
		.. tostring(g05State.backPlates)
		.. "/3  "
		.. icon
end

function g05State.makeRing(
	deps: ComedyVfxDeps,
	name: string,
	originX: number,
	originZ: number,
	floorY: number,
	yOff: number,
	diameter: number,
	color: Color3
): BasePart
	local ring = makePart(g05State.ensureFolder(deps), color, Enum.Material.Neon, 0.18) :: Part
	ring.Name = name
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.16, diameter, diameter)
	ring.CFrame = CFrame.new(originX, floorY + yOff, originZ) * CFrame.Angles(0, 0, math.rad(90))
	return ring
end

function g05State.makeBadge(deps: ComedyVfxDeps, text: string, color: Color3): any
	g05State.destroyBadge()
	local host = makePart(g05State.ensureFolder(deps), color, Enum.Material.Neon, 1)
	host.Name = "G05RepBadge"
	host.Size = Vector3.new(0.2, 0.2, 0.2)
	host.Position = g05State.badgeAnchor()
	local gui = Instance.new("BillboardGui")
	gui.Name = "G05RepBadgeGui"
	gui.Size = scaledBillboardSize(7.2, 2.4)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 180
	gui.ResetOnSpawn = false
	gui.Parent = host
	local label = Instance.new("TextLabel")
	label.Name = "Glyph"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.Parent = gui
	return {
		host = host,
		label = label,
	}
end

function g05State.faceBasis(): (Vector3, Vector3)
	local face = Vector3.new(g05State.faceX, 0, g05State.faceZ)
	if face.Magnitude <= 1e-6 then
		face = Vector3.new(0, 0, -1)
	else
		face = face.Unit
	end
	local right = Vector3.new(-face.Z, 0, face.X)
	return face, right
end

function g05State.laneDirs(): (Vector3, Vector3)
	local face, right = g05State.faceBasis()
	if g05State.wavePattern == "Cross" then
		return (face + right).Unit, (face - right).Unit
	end
	return face, right
end

function g05State.makeStrip(
	deps: ComedyVfxDeps,
	name: string,
	dir: Vector3,
	length: number,
	width: number,
	color: Color3,
	transparency: number
): BasePart
	local strip = makePart(g05State.ensureFolder(deps), color, Enum.Material.Neon, transparency)
	strip.Name = name
	strip.Size = Vector3.new(width, 0.18, length)
	local origin = Vector3.new(g05State.originX, g05State.floorY + 0.16, g05State.originZ)
	strip.CFrame = CFrame.lookAt(origin, origin + dir)
	return strip
end

function g05State.clearTelegraphs()
	g05State.destroyPart("telegraphA")
	g05State.destroyPart("telegraphB")
end

function g05State.spawnTelegraphs(deps: ComedyVfxDeps)
	g05State.clearTelegraphs()
	local dirA, dirB = g05State.laneDirs()
	local length = math.max(2 * g05State.laneLength, 1)
	local width = math.max(2 * g05State.laneHalfWidth, 0.4)
	local color = if g05State.wavePattern == "Cross" then g05State.AMBER else g05State.TEAL
	g05State.telegraphA = g05State.makeStrip(deps, "G05TelegraphA", dirA, length, width, color, 0.56)
	g05State.telegraphB = g05State.makeStrip(deps, "G05TelegraphB", dirB, length, width, color, 0.56)
	g05State.telegraphBornAt = Workspace:GetServerTimeNow()
end

function g05State.spawnFloaters(
	deps: ComedyVfxDeps,
	slot: string,
	count: number,
	origin: Vector3,
	color: Color3,
	lifeSec: number,
	name: string
)
	g05State.destroyList(slot)
	local now = Workspace:GetServerTimeNow()
	local folder = g05State.ensureFolder(deps)
	local list = g05State[slot]
	for i = 1, count do
		local host = makePart(folder, color, Enum.Material.Neon, 0.12) :: Part
		host.Name = name
		host.Shape = Enum.PartType.Ball
		host.Size = Vector3.new(0.42, 0.42, 0.42)
		table.insert(list, {
			host = host,
			bornAt = now,
			origin = origin,
			angle = ((i - 1) / math.max(count, 1)) * math.pi * 2,
			radius = 0.85 + (i % 3) * 0.26,
			rise = 1.4 + (i % 2) * 0.4,
			lifeSec = lifeSec,
		})
	end
end

function g05State.spawnLaneSparks(deps: ComedyVfxDeps, count: number)
	g05State.destroyList("sparks")
	local now = Workspace:GetServerTimeNow()
	local folder = g05State.ensureFolder(deps)
	local dirA, dirB = g05State.laneDirs()
	local dirs = { dirA, -dirA, dirB, -dirB }
	local origin = Vector3.new(g05State.originX, g05State.floorY + 0.45, g05State.originZ)
	for i = 1, count do
		local dir = dirs[((i - 1) % 4) + 1]
		local color = if i % 2 == 0 then g05State.CYAN else g05State.AMBER
		local host = makePart(folder, color, Enum.Material.Neon, 0.08)
		host.Name = "G05LaneSpark"
		host.Size = Vector3.new(0.28, 0.28, 0.55)
		table.insert(g05State.sparks, {
			inst = host,
			bornAt = now,
			origin = origin,
			velocity = dir * (18 + (i % 3) * 4) + Vector3.new(0, 3.2, 0),
			spin = Vector3.new(3, 5, 2),
			floorY = g05State.floorY,
			lifeSec = g05State.SHOCK_SEC,
		})
	end
end

function g05State.spawnCrushDebris(deps: ComedyVfxDeps, count: number, origin: Vector3, floorY: number)
	g05State.destroyList("crushDebris")
	local now = Workspace:GetServerTimeNow()
	local folder = g05State.ensureFolder(deps)
	local plateDiameter = math.clamp(2.2 * g05State.scale, 2.8, 6.2)
	local plateThickness = math.clamp(0.45 * g05State.scale, 0.6, 1.3)
	-- 3 flying weight-plate discs scattering outward at 120° intervals
	for p = 1, 3 do
		local disc = makePart(folder, g05State.CRIMSON, Enum.Material.Metal, 0.02) :: Part
		disc.Name = "G05ScatteredPlate_" .. tostring(p)
		disc.Shape = Enum.PartType.Cylinder
		disc.Size = Vector3.new(plateThickness, plateDiameter, plateDiameter)
		local angle = ((p - 1) / 3) * math.pi * 2 + 0.4
		table.insert(g05State.crushDebris, {
			inst = disc,
			bornAt = now,
			origin = origin + Vector3.new(0, 1.2 + (p - 1) * 0.8, 0),
			velocity = Vector3.new(math.cos(angle) * 18, 12 + p * 1.5, math.sin(angle) * 18),
			spin = Vector3.new(7 + p, 9, 6),
			floorY = floorY + plateDiameter * 0.25,
			lifeSec = g05State.CRUSH_SEC + 0.35,
		})
	end
	for i = 1, count do
		local color = if i % 2 == 0 then g05State.CRIMSON else g05State.GOLD
		local chunk = makePart(folder, color, Enum.Material.SmoothPlastic, 0.08)
		chunk.Name = "G05CrushDebris"
		chunk.Size = Vector3.new(0.55, 0.24, 0.55)
		local angle = ((i - 1) / math.max(count, 1)) * math.pi * 2
		table.insert(g05State.crushDebris, {
			inst = chunk,
			bornAt = now,
			origin = origin,
			velocity = Vector3.new(
				math.cos(angle) * (10 + (i % 3) * 2),
				8.5 + (i % 2) * 1.5,
				math.sin(angle) * (10 + (i % 3) * 2)
			),
			spin = Vector3.new(5 + i * 0.2, 7, 4),
			floorY = floorY,
			lifeSec = g05State.CRUSH_SEC,
		})
	end
end

function g05State.clearAll(includeFolder: boolean)
	g05State.restorePalmPads()
	g05State.destroyPart("landingRing")
	g05State.clearTelegraphs()
	g05State.destroyPart("shockA")
	g05State.destroyPart("shockB")
	g05State.destroyPart("crushRing")
	g05State.destroyPart("warningRing")
	g05State.destroyPart("pulseRing")
	g05State.destroyBadge()
	g05State.destroyList("dust")
	g05State.destroyList("sparks")
	g05State.destroyList("plateSparks")
	g05State.destroyList("crushDebris")
	g05State.scale = 2
	g05State.repIndex = 0
	g05State.totalReps = 5
	g05State.backPlates = 0
	g05State.wavePattern = "Plus"
	if includeFolder and g05State.folder ~= nil then
		g05State.folder:Destroy()
		g05State.folder = nil
	end
end

function g05State.stepFloaters(slot: string, now: number)
	local list = g05State[slot]
	for index = #list, 1, -1 do
		local item = list[index]
		local alpha = math.clamp((now - item.bornAt) / math.max(item.lifeSec, 0.05), 0, 1)
		if alpha >= 1 or item.host.Parent == nil then
			item.host:Destroy()
			table.remove(list, index)
		else
			local fan = item.radius + alpha * 1.9
			item.host.Position = item.origin
				+ Vector3.new(math.cos(item.angle) * fan, item.rise * alpha, math.sin(item.angle) * fan)
			item.host.Transparency = 0.12 + 0.88 * alpha
		end
	end
end

function g05State.stepMovers(slot: string, now: number, gravity: number)
	local list = g05State[slot]
	for index = #list, 1, -1 do
		local item = list[index]
		local elapsed = now - item.bornAt
		local alpha = math.clamp(elapsed / math.max(item.lifeSec, 0.05), 0, 1)
		if alpha >= 1 or item.inst.Parent == nil then
			item.inst:Destroy()
			table.remove(list, index)
		else
			local pos = item.origin + item.velocity * elapsed
			if gravity > 0 then
				pos += Vector3.new(0, -0.5 * gravity * elapsed * elapsed, 0)
				if pos.Y < item.floorY + 0.12 then
					pos = Vector3.new(pos.X, item.floorY + 0.12, pos.Z)
				end
			end
			item.inst.CFrame = CFrame.new(pos)
				* CFrame.Angles(item.spin.X * elapsed, item.spin.Y * elapsed, item.spin.Z * elapsed)
			item.inst.Transparency = 0.08 + 0.92 * alpha
		end
	end
end

function g05State.stepRing(
	slot: string,
	bornKey: string,
	lifeSec: number,
	now: number,
	baseDiameter: number,
	grow: number
)
	local ring = g05State[slot]
	if ring == nil then
		return
	end
	local alpha = math.clamp((now - g05State[bornKey]) / lifeSec, 0, 1)
	if alpha >= 1 or ring.Parent == nil then
		g05State.destroyPart(slot)
	else
		ring.Transparency = 0.50 + 0.50 * alpha
		local diameter = baseDiameter * (1 + alpha * grow)
		ring.Size = Vector3.new(0.16, diameter, diameter)
	end
end

function g05State.step(now: number, _deps: ComedyVfxDeps?)
	g05State.stepRing("landingRing", "landingBornAt", g05State.RING_SEC, now, 3.6 * g05State.scale, 1.15)
	g05State.stepRing("crushRing", "crushBornAt", g05State.CRUSH_SEC, now, 4.2 * g05State.scale, 1.8)
	g05State.stepRing("warningRing", "warningBornAt", g05State.WARN_SEC, now, 28, 0.12)
	g05State.stepRing("pulseRing", "pulseBornAt", g05State.PULSE_SEC, now, 6, 28 / 6 - 1)
	if g05State.telegraphA ~= nil or g05State.telegraphB ~= nil then
		local duration = math.max(g05State.repDurationSec, 0.05)
		local alpha = math.clamp((now - g05State.telegraphBornAt) / duration, 0, 1)
		local transparency = 0.56 - 0.40 * alpha
		if g05State.telegraphA ~= nil then
			if g05State.telegraphA.Parent == nil then
				g05State.telegraphA = nil
			else
				g05State.telegraphA.Transparency = transparency
			end
		end
		if g05State.telegraphB ~= nil then
			if g05State.telegraphB.Parent == nil then
				g05State.telegraphB = nil
			else
				g05State.telegraphB.Transparency = transparency
			end
		end
	end
	if g05State.shockA ~= nil or g05State.shockB ~= nil then
		local alpha = math.clamp((now - g05State.shockBornAt) / g05State.SHOCK_SEC, 0, 1)
		if alpha >= 1 then
			g05State.destroyPart("shockA")
			g05State.destroyPart("shockB")
			g05State.restorePalmPads()
		else
			if g05State.shockA ~= nil and g05State.shockA.Parent ~= nil then
				g05State.shockA.Transparency = 0.08 + 0.92 * alpha
			end
			if g05State.shockB ~= nil and g05State.shockB.Parent ~= nil then
				g05State.shockB.Transparency = 0.08 + 0.92 * alpha
			end
		end
	end
	local badge = g05State.overheadBadge
	if badge ~= nil then
		if badge.host.Parent == nil then
			g05State.destroyBadge()
		else
			badge.host.Position = g05State.badgeAnchor()
		end
	end
	g05State.stepFloaters("dust", now)
	g05State.stepFloaters("plateSparks", now)
	g05State.stepMovers("sparks", now, 0)
	g05State.stepMovers("crushDebris", now, g05State.GRAVITY)
end

function g05State.applyPacketPose(packet: any)
	if isFinite(packet.matScale) and (packet.matScale :: number) > 0 then
		g05State.scale = packet.matScale
	end
	if isFinite(packet.faceX) then
		g05State.faceX = packet.faceX
	end
	if isFinite(packet.faceZ) then
		g05State.faceZ = packet.faceZ
	end
	if isFinite(packet.repIndex) then
		g05State.repIndex = math.max(0, math.floor(packet.repIndex))
	end
	if isFinite(packet.totalReps) then
		g05State.totalReps = math.max(1, math.floor(packet.totalReps))
	end
	if isFinite(packet.backPlates) then
		g05State.backPlates = math.clamp(math.floor(packet.backPlates), 0, 3)
	end
	if packet.wavePattern == "Cross" or packet.wavePattern == "Plus" then
		g05State.wavePattern = packet.wavePattern
	end
	if isFinite(packet.laneHalfWidth) and (packet.laneHalfWidth :: number) > 0 then
		g05State.laneHalfWidth = packet.laneHalfWidth
	end
	if isFinite(packet.laneLength) and (packet.laneLength :: number) > 0 then
		g05State.laneLength = packet.laneLength
	end
	if isFinite(packet.repDurationSec) and (packet.repDurationSec :: number) > 0 then
		g05State.repDurationSec = packet.repDurationSec
	end
end

function g05State.handlePacket(packet: any, deps: ComedyVfxDeps): boolean
	if not isFinite(packet.originX) or not isFinite(packet.originZ) or not isFinite(packet.floorY) then
		return true
	end
	local originX = packet.originX :: number
	local originZ = packet.originZ :: number
	local floorY = packet.floorY :: number
	g05State.originX = originX
	g05State.originZ = originZ
	g05State.floorY = floorY
	g05State.applyPacketPose(packet)
	local kind = packet.kind
	local counts = BossGymComedyRules.resolvePushUpVfxCounts(deps.currentReducedVfx())
	if kind == "G05PushUpSpawn" then
		g05State.clearAll(true)
		g05State.originX = originX
		g05State.originZ = originZ
		g05State.floorY = floorY
		g05State.applyPacketPose(packet)
		SoundManager.playCue("BossPushUpMatDrop", {
			position = Vector3.new(originX, floorY + 1.5, originZ),
		})
		deps.banner("BossG05Spawn")
		g05State.landingRing = g05State.makeRing(
			deps,
			"G05LandingRing",
			originX,
			originZ,
			floorY,
			0.35,
			3.6 * g05State.scale,
			g05State.TEAL
		)
		g05State.landingBornAt = Workspace:GetServerTimeNow()
		g05State.bindPalmPads()
		bossEmoteState.trigger(deps, "G05", packet)
		propAppearState.burst(deps, originX, originZ, floorY, g05State.scale * 0.65, Color3.fromRGB(239, 68, 68), true)
		return true
	end
	if kind == "G05PushUpRun" then
		g05State.spawnFloaters(
			deps,
			"dust",
			if deps.currentReducedVfx() then 2 else 4,
			Vector3.new(originX, floorY + 1.0, originZ),
			g05State.DUST_COLOR,
			g05State.DUST_SEC,
			"G05ChaseDust"
		)
		return true
	end
	if kind == "G05PushUpRep" then
		g05State.destroyPart("landingRing")
		g05State.clearTelegraphs()
		g05State.spawnTelegraphs(deps)
		local text = g05State.badgeText()
		if g05State.overheadBadge == nil then
			g05State.overheadBadge = g05State.makeBadge(deps, text, g05State.TEAL)
		else
			g05State.overheadBadge.label.Text = text
		end
		return true
	end
	if kind == "G05PushUpShockwave" then
		g05State.clearTelegraphs()
		SoundManager.playCue("BossPushUpShockwave", {
			position = Vector3.new(originX, floorY + 1.5, originZ),
		})
		g05State.pulsePalmPads()
		local dirA, dirB = g05State.laneDirs()
		local length = math.max(2 * g05State.laneLength, 1)
		local width = math.max(2 * g05State.laneHalfWidth, 0.4)
		g05State.destroyPart("shockA")
		g05State.destroyPart("shockB")
		g05State.shockA = g05State.makeStrip(deps, "G05ShockA", dirA, length, width, g05State.CYAN, 0.08)
		g05State.shockB = g05State.makeStrip(deps, "G05ShockB", dirB, length, width, g05State.AMBER, 0.08)
		g05State.shockBornAt = Workspace:GetServerTimeNow()
		g05State.spawnLaneSparks(deps, counts.laneSparks)
		return true
	end
	if kind == "G05PushUpBackPlate" then
		local text = g05State.badgeText()
		if g05State.overheadBadge == nil then
			g05State.overheadBadge = g05State.makeBadge(deps, text, g05State.GOLD)
		else
			g05State.overheadBadge.label.Text = text
			g05State.overheadBadge.label.TextColor3 = g05State.GOLD
		end
		SoundManager.playCue("BossPushUpPlateClang")
		g05State.spawnFloaters(
			deps,
			"plateSparks",
			counts.plateSparks,
			Vector3.new(originX, floorY + 4.5, originZ),
			g05State.GOLD,
			g05State.PLATE_SEC,
			"G05PlateSpark"
		)
		for index, item in g05State.plateSparks do
			if index % 2 == 0 and item.host ~= nil then
				item.host.Color = g05State.CRIMSON
			end
		end
		if packet.crushed == true then
			g05State.clearTelegraphs()
			g05State.destroyBadge()
			deps.banner("BossG05Crush")
			SoundManager.playCue("BossPushUpCrush")
			g05State.destroyPart("crushRing")
			g05State.crushRing = g05State.makeRing(
				deps,
				"G05CrushRing",
				originX,
				originZ,
				floorY,
				0.28,
				4.2 * g05State.scale,
				g05State.GOLD
			)
			g05State.crushBornAt = Workspace:GetServerTimeNow()
			g05State.spawnCrushDebris(deps, counts.crushDebris, Vector3.new(originX, floorY + 2.5, originZ), floorY)
		elseif g05State.backPlates == 1 or g05State.backPlates == 2 then
			deps.banner("BossG05BackPlate")
		end
		return true
	end
	if kind == "G05PushUpCrush" then
		g05State.clearTelegraphs()
		g05State.destroyBadge()
		if g05State.crushRing == nil and #g05State.crushDebris == 0 then
			SoundManager.playCue("BossPushUpCrush")
			g05State.crushRing = g05State.makeRing(
				deps,
				"G05CrushRing",
				originX,
				originZ,
				floorY,
				0.28,
				4.2 * g05State.scale,
				g05State.GOLD
			)
			g05State.crushBornAt = Workspace:GetServerTimeNow()
			g05State.spawnCrushDebris(deps, counts.crushDebris, Vector3.new(originX, floorY + 2.5, originZ), floorY)
		end
		return true
	end
	if kind == "G05PushUpFinisher" then
		g05State.clearTelegraphs()
		g05State.destroyBadge()
		if packet.isPulse == true then
			SoundManager.playCue("BossPushUpFinisherPulse")
			g05State.destroyPart("pulseRing")
			g05State.pulseRing =
				g05State.makeRing(deps, "G05FinisherPulse", originX, originZ, floorY, 0.25, 6, g05State.ORANGE)
			g05State.pulseBornAt = Workspace:GetServerTimeNow()
		else
			deps.banner("BossG05Finisher")
			g05State.destroyPart("warningRing")
			g05State.warningRing =
				g05State.makeRing(deps, "G05FinisherWarn", originX, originZ, floorY, 0.25, 28, g05State.ORANGE)
			g05State.warningBornAt = Workspace:GetServerTimeNow()
		end
		return true
	end
	if kind == "G05PushUpEnd" then
		if packet.reason == "Crushed" then
			-- Keep crush ring and scattered plates alive so they finish fading naturally in step().
			g05State.restorePalmPads()
			g05State.destroyPart("landingRing")
			g05State.clearTelegraphs()
			g05State.destroyPart("shockA")
			g05State.destroyPart("shockB")
			g05State.destroyPart("warningRing")
			g05State.destroyPart("pulseRing")
			g05State.destroyBadge()
		else
			g05State.clearAll(false)
		end
		if packet.reason == "Completed" then
			deps.banner("BossG05Completed")
		end
		return true
	end
	return false
end

local g07State: any = {
	folder = nil,
	slots = {},
	claimSparks = {},
	claimRing = nil,
	claimBornAt = 0,
	chompPuff = nil,
	chompBornAt = 0,
	warningRing = nil,
	warningBornAt = 0,
	shockRing = nil,
	shockBornAt = 0,
	slamDebris = {},
	tantrumSparks = {},
	tantrumRing = nil,
	tantrumBornAt = 0,
	knockdownRing = nil,
	knockdownBornAt = 0,
	floorY = 0,
	originX = 0,
	originZ = 0,
	pickupRadius = 5.5,
	foodScale = 1.2,
	slamDiameter = 48,
	CLAIM_SEC = 0.65,
	CHOMP_SEC = 0.55,
	WARN_SEC = 0.58,
	SLAM_SEC = 0.55,
	TANTRUM_SEC = 1.55,
	DOWN_SEC = 0.75,
	EMERALD = Color3.fromRGB(52, 211, 153),
	GOLD = Color3.fromRGB(251, 191, 36),
	ORANGE = Color3.fromRGB(249, 115, 22),
	CRIMSON = Color3.fromRGB(220, 38, 38),
}

function g07State.ensureFolder(deps: ComedyVfxDeps): Folder
	local existing = g07State.folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "G07CheatDayVfx"
	folder.Parent = deps.ensureRoot()
	g07State.folder = folder
	return folder
end

function g07State.destroyPart(slot: string)
	local part = g07State[slot]
	if part ~= nil then
		part:Destroy()
		g07State[slot] = nil
	end
end

function g07State.destroyList(slot: string)
	local list = g07State[slot]
	for _, item in list do
		if item.host ~= nil then
			item.host:Destroy()
		elseif item.inst ~= nil then
			item.inst:Destroy()
		end
	end
	table.clear(list)
end

function g07State.destroySlot(slotIndex: number)
	local slot = g07State.slots[slotIndex]
	if slot == nil then
		return
	end
	if slot.ring ~= nil then
		slot.ring:Destroy()
	end
	if slot.badgeHost ~= nil then
		slot.badgeHost:Destroy()
	end
	g07State.slots[slotIndex] = nil
end

function g07State.clearSlots()
	for slotIndex in g07State.slots do
		g07State.destroySlot(slotIndex)
	end
	table.clear(g07State.slots)
end

function g07State.clearAll(includeFolder: boolean)
	g07State.clearSlots()
	g07State.destroyList("claimSparks")
	g07State.destroyList("slamDebris")
	g07State.destroyList("tantrumSparks")
	g07State.destroyPart("claimRing")
	g07State.destroyPart("chompPuff")
	g07State.destroyPart("warningRing")
	g07State.destroyPart("shockRing")
	g07State.destroyPart("tantrumRing")
	g07State.destroyPart("knockdownRing")
	if includeFolder and g07State.folder ~= nil then
		g07State.folder:Destroy()
		g07State.folder = nil
	end
end

function g07State.dishLabel(kind: any): string
	if kind == "Pizza" then
		return Localization.getText(LocalizationKeys.Boss_Gimmick_CheatPizza)
	end
	if kind == "Chicken" then
		return Localization.getText(LocalizationKeys.Boss_Gimmick_CheatChicken)
	end
	return Localization.getText(LocalizationKeys.Boss_Gimmick_CheatBurger)
end

function g07State.makeRing(
	deps: ComedyVfxDeps,
	name: string,
	originX: number,
	originZ: number,
	floorY: number,
	yOff: number,
	diameter: number,
	color: Color3
): BasePart
	local ring = makePart(g07State.ensureFolder(deps), color, Enum.Material.Neon, 0.55) :: Part
	ring.Name = name
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.16, diameter, diameter)
	ring.CFrame = CFrame.new(originX, floorY + yOff, originZ) * CFrame.Angles(0, 0, math.rad(90))
	return ring
end

function g07State.makeBadge(deps: ComedyVfxDeps, x: number, z: number, floorY: number, text: string): any
	local host = makePart(g07State.ensureFolder(deps), g07State.GOLD, Enum.Material.Neon, 1)
	host.Name = "G07FoodBadge"
	host.Size = Vector3.new(0.2, 0.2, 0.2)
	host.Position = Vector3.new(x, floorY + 6.8, z)
	local gui = Instance.new("BillboardGui")
	gui.Name = "G07FoodBadgeGui"
	gui.Size = scaledBillboardSize(5.6, 1.8)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 180
	gui.ResetOnSpawn = false
	gui.Parent = host
	local label = Instance.new("TextLabel")
	label.Name = "DishText"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = g07State.GOLD
	label.TextStrokeTransparency = 0.25
	label.TextStrokeColor3 = Color3.fromRGB(18, 22, 32)
	label.AutoLocalize = false
	label.Parent = gui
	return {
		host = host,
		label = label,
	}
end

function g07State.spawnFloaters(
	deps: ComedyVfxDeps,
	slot: string,
	count: number,
	origin: Vector3,
	colorA: Color3,
	colorB: Color3,
	lifeSec: number,
	rise: number
)
	g07State.destroyList(slot)
	local folder = g07State.ensureFolder(deps)
	local list = g07State[slot]
	local safeCount = math.max(0, math.floor(count))
	for i = 1, safeCount do
		local color = if i % 2 == 0 then colorA else colorB
		local host = makePart(folder, color, Enum.Material.Neon, 0.08)
		host.Name = "G07Spark"
		host.Size = Vector3.new(0.28, 0.28, 0.28)
		host.Position = origin
		table.insert(list, {
			host = host,
			bornAt = Workspace:GetServerTimeNow(),
			origin = origin,
			angle = (i / math.max(safeCount, 1)) * math.pi * 2,
			radius = 0.35,
			rise = rise,
			lifeSec = lifeSec,
		})
	end
end

function g07State.spawnDebris(deps: ComedyVfxDeps, count: number, origin: Vector3, floorY: number)
	g07State.destroyList("slamDebris")
	local folder = g07State.ensureFolder(deps)
	local safeCount = math.max(0, math.floor(count))
	for i = 1, safeCount do
		local color = if i % 2 == 0 then g07State.CRIMSON else g07State.GOLD
		local spark = makePart(folder, color, Enum.Material.Neon, 0.06)
		spark.Name = "G07SlamDebris"
		spark.Size = Vector3.new(0.32, 0.32, 0.32)
		spark.Position = origin
		local angle = (i / math.max(safeCount, 1)) * math.pi * 2
		table.insert(g07State.slamDebris, {
			inst = spark,
			bornAt = Workspace:GetServerTimeNow(),
			origin = origin,
			velocity = Vector3.new(math.cos(angle) * 14, 10 + (i % 3), math.sin(angle) * 14),
			spin = Vector3.new(2, 3, 1),
			floorY = floorY,
			lifeSec = g07State.SLAM_SEC,
		})
	end
end

function g07State.stepFloaters(slot: string, now: number)
	local list = g07State[slot]
	for index = #list, 1, -1 do
		local item = list[index]
		local alpha = math.clamp((now - item.bornAt) / math.max(item.lifeSec, 0.05), 0, 1)
		if alpha >= 1 or item.host.Parent == nil then
			item.host:Destroy()
			table.remove(list, index)
		else
			local fan = item.radius + alpha * 1.9
			item.host.Position = item.origin
				+ Vector3.new(math.cos(item.angle) * fan, item.rise * alpha, math.sin(item.angle) * fan)
			item.host.Transparency = 0.12 + 0.88 * alpha
		end
	end
end

function g07State.stepDebris(now: number)
	local list = g07State.slamDebris
	for index = #list, 1, -1 do
		local item = list[index]
		local elapsed = now - item.bornAt
		local alpha = math.clamp(elapsed / math.max(item.lifeSec, 0.05), 0, 1)
		if alpha >= 1 or item.inst.Parent == nil then
			item.inst:Destroy()
			table.remove(list, index)
		else
			local pos = item.origin + item.velocity * elapsed + Vector3.new(0, -0.5 * 28 * elapsed * elapsed, 0)
			if pos.Y < item.floorY + 0.12 then
				pos = Vector3.new(pos.X, item.floorY + 0.12, pos.Z)
			end
			item.inst.CFrame = CFrame.new(pos)
				* CFrame.Angles(item.spin.X * elapsed, item.spin.Y * elapsed, item.spin.Z * elapsed)
			item.inst.Transparency = 0.08 + 0.92 * alpha
		end
	end
end

function g07State.stepRing(
	slot: string,
	bornKey: string,
	lifeSec: number,
	now: number,
	baseDiameter: number,
	grow: number
)
	local ring = g07State[slot]
	if ring == nil then
		return
	end
	local alpha = math.clamp((now - g07State[bornKey]) / lifeSec, 0, 1)
	if alpha >= 1 or ring.Parent == nil then
		g07State.destroyPart(slot)
	else
		ring.Transparency = 0.50 + 0.50 * alpha
		local diameter = baseDiameter * (1 + alpha * grow)
		ring.Size = Vector3.new(0.16, diameter, diameter)
	end
end

function g07State.step(now: number, _deps: ComedyVfxDeps?)
	for _, slot in g07State.slots do
		if slot.ring ~= nil and slot.ring.Parent ~= nil then
			local pulse = 0.5 + 0.5 * math.sin((now - slot.bornAt) * 6)
			slot.ring.Transparency = 0.62 + 0.20 * pulse
			local diameter = slot.diameter * (1 + 0.08 * pulse)
			slot.ring.Size = Vector3.new(0.16, diameter, diameter)
		end
	end
	g07State.stepRing("claimRing", "claimBornAt", g07State.CLAIM_SEC, now, 2.4, 1.6)
	g07State.stepRing("warningRing", "warningBornAt", g07State.WARN_SEC, now, g07State.slamDiameter * 0.35, 1.86)
	g07State.stepRing("shockRing", "shockBornAt", g07State.SLAM_SEC, now, g07State.slamDiameter, 0.18)
	g07State.stepRing("tantrumRing", "tantrumBornAt", g07State.TANTRUM_SEC, now, 4.2, 0.85)
	g07State.stepRing("knockdownRing", "knockdownBornAt", g07State.DOWN_SEC, now, 5.5, 1.4)
	if g07State.chompPuff ~= nil then
		local alpha = math.clamp((now - g07State.chompBornAt) / g07State.CHOMP_SEC, 0, 1)
		if alpha >= 1 or g07State.chompPuff.Parent == nil then
			g07State.destroyPart("chompPuff")
		else
			g07State.chompPuff.Transparency = 0.12 + 0.88 * alpha
			g07State.chompPuff.Size = Vector3.one * (1.2 + alpha * 2.4)
		end
	end
	g07State.stepFloaters("claimSparks", now)
	g07State.stepFloaters("tantrumSparks", now)
	g07State.stepDebris(now)
end

function g07State.handlePacket(packet: any, deps: ComedyVfxDeps): boolean
	if not isFinite(packet.originX) or not isFinite(packet.originZ) or not isFinite(packet.floorY) then
		return true
	end
	local originX = packet.originX :: number
	local originZ = packet.originZ :: number
	local floorY = packet.floorY :: number
	g07State.originX = originX
	g07State.originZ = originZ
	g07State.floorY = floorY
	local kind = packet.kind
	local counts = BossGymComedyRules.resolveCheatDayVfxCounts(deps.currentReducedVfx())

	if kind == "G07CheatDaySpawn" then
		g07State.clearAll(true)
		g07State.originX = originX
		g07State.originZ = originZ
		g07State.floorY = floorY
		if isFinite(packet.pickupRadius) and packet.pickupRadius > 0 then
			g07State.pickupRadius = packet.pickupRadius
		else
			g07State.pickupRadius = 5.5
		end
		if isFinite(packet.foodScale) and packet.foodScale > 0 then
			g07State.foodScale = packet.foodScale
		end
		SoundManager.playCue("BossCheatDaySpawn")
		deps.banner("BossG07Spawn")
		if type(packet.foods) == "table" then
			for _, food in packet.foods do
				if type(food) == "table" and isFinite(food.slotIndex) and isFinite(food.x) and isFinite(food.z) then
					local slotIndex = math.floor(food.slotIndex)
					g07State.destroySlot(slotIndex)
					local diameter = math.max(g07State.pickupRadius * 2, 1)
					local ring = g07State.makeRing(
						deps,
						"G07PickupRing",
						food.x,
						food.z,
						floorY,
						0.22,
						diameter,
						g07State.EMERALD
					)
					local badge = g07State.makeBadge(
						deps,
						food.x,
						food.z,
						floorY,
						g07State.dishLabel(food.foodKind) .. "  HEAL + ATK"
					)
					g07State.slots[slotIndex] = {
						ring = ring,
						badgeHost = badge.host,
						badgeLabel = badge.label,
						x = food.x,
						z = food.z,
						bornAt = Workspace:GetServerTimeNow(),
						diameter = diameter,
					}
				end
			end
		end
		bossEmoteState.trigger(deps, "G07", packet)
		if type(packet.foods) == "table" then
			local foodIndex = 0
			for _, food in packet.foods do
				if type(food) == "table" and isFinite(food.x) and isFinite(food.z) then
					foodIndex += 1
					propAppearState.burst(
						deps,
						food.x,
						food.z,
						floorY,
						g07State.foodScale,
						Color3.fromRGB(251, 191, 36),
						foodIndex == 1
					)
				end
			end
		end
		return true
	end

	if kind == "G07CheatDayClaim" then
		if isFinite(packet.slotIndex) then
			g07State.destroySlot(math.floor(packet.slotIndex))
		end
		if packet.claimedBy == "Player" then
			SoundManager.playCue("BossCheatDayPlayerEat")
			deps.banner("BossG07PlayerClaim")
			g07State.destroyPart("claimRing")
			g07State.claimRing =
				g07State.makeRing(deps, "G07ClaimRing", originX, originZ, floorY, 1.8, 2.4, g07State.EMERALD)
			g07State.claimBornAt = Workspace:GetServerTimeNow()
			g07State.spawnFloaters(
				deps,
				"claimSparks",
				counts.claimSparks,
				Vector3.new(originX, floorY + 1.8, originZ),
				g07State.EMERALD,
				g07State.GOLD,
				g07State.CLAIM_SEC,
				2.4
			)
		else
			SoundManager.playCue("BossCheatDayBossEat", {
				position = Vector3.new(originX, floorY + 2.0, originZ),
			})
			g07State.destroyPart("chompPuff")
			local puff = makePart(g07State.ensureFolder(deps), g07State.ORANGE, Enum.Material.Neon, 0.12)
			puff.Name = "G07ChompPuff"
			puff.Shape = Enum.PartType.Ball
			puff.Size = Vector3.one * 1.2
			puff.Position = Vector3.new(originX, floorY + 2.5, originZ)
			g07State.chompPuff = puff
			g07State.chompBornAt = Workspace:GetServerTimeNow()
		end
		return true
	end

	if kind == "G07CheatDayBellySlam" then
		local radius = if isFinite(packet.radius) and packet.radius > 0 then packet.radius else 24
		g07State.slamDiameter = math.max(radius * 2, 2)
		if packet.isImpact == true then
			SoundManager.playCue("BossCheatDayBellySlam", {
				position = Vector3.new(originX, floorY + 1.5, originZ),
			})
			g07State.destroyPart("warningRing")
			g07State.destroyPart("shockRing")
			g07State.shockRing = g07State.makeRing(
				deps,
				"G07BellyShock",
				originX,
				originZ,
				floorY,
				0.22,
				math.max(radius * 2, 2),
				g07State.CRIMSON
			)
			g07State.shockBornAt = Workspace:GetServerTimeNow()
			g07State.spawnDebris(deps, counts.bellySlamDebris, Vector3.new(originX, floorY + 1.2, originZ), floorY)
		else
			deps.banner("BossG07BellySlam")
			g07State.destroyPart("warningRing")
			g07State.warningRing = g07State.makeRing(
				deps,
				"G07BellyWarn",
				originX,
				originZ,
				floorY,
				0.22,
				math.max(radius * 2, 2),
				g07State.ORANGE
			)
			g07State.warningBornAt = Workspace:GetServerTimeNow()
		end
		return true
	end

	if kind == "G07CheatDayTantrum" then
		g07State.clearSlots()
		if packet.isKnockdown == true then
			g07State.destroyPart("tantrumRing")
			g07State.destroyList("tantrumSparks")
			g07State.destroyPart("knockdownRing")
			g07State.knockdownRing =
				g07State.makeRing(deps, "G07TantrumDown", originX, originZ, floorY, 0.3, 5.5, g07State.GOLD)
			g07State.knockdownBornAt = Workspace:GetServerTimeNow()
		else
			SoundManager.playCue("BossCheatDayTantrum")
			deps.banner("BossG07Tantrum")
			g07State.destroyPart("tantrumRing")
			g07State.tantrumRing =
				g07State.makeRing(deps, "G07TantrumRing", originX, originZ, floorY, 2.0, 4.2, g07State.CRIMSON)
			g07State.tantrumBornAt = Workspace:GetServerTimeNow()
			g07State.spawnFloaters(
				deps,
				"tantrumSparks",
				counts.tantrumSparks,
				Vector3.new(originX, floorY + 2.0, originZ),
				g07State.CRIMSON,
				g07State.GOLD,
				g07State.TANTRUM_SEC,
				2.8
			)
		end
		return true
	end

	if kind == "G07CheatDayEnd" then
		g07State.clearAll(true)
		if packet.reason == "Fed" then
			deps.banner("BossG07Fed")
		end
		return true
	end

	return false
end

local g08State: any = {
	folder = nil,
	innerRing = nil,
	shrinkRing = nil,
	nearArc = {},
	scoreboardHost = nil,
	scoreboardTitle = nil,
	scoreboardSubtitle = nil,
	counterSparks = {},
	shockwaveDebris = {},
	collapseSparks = {},
	clankPuff = nil,
	clankBornAt = 0,
	flashRing = nil,
	flashBornAt = 0,
	warningRing = nil,
	warningBornAt = 0,
	shockRing = nil,
	shockBornAt = 0,
	knockdownRing = nil,
	knockdownBornAt = 0,
	floorY = 0,
	originX = 0,
	originZ = 0,
	podiumScale = 1,
	facingYawRad = 0,
	outerRingRadius = 22,
	innerRingRadius = 11,
	playerWins = 0,
	bossWins = 0,
	roundIndex = 1,
	telegraphSec = 1.2,
	windowSec = 0.55,
	telegraphBornAt = 0,
	windowBornAt = 0,
	phase = "",
	shrinkActive = false,
	shockDiameter = 44,
	championShock = false,
	CLANK_SEC = 0.35,
	FLASH_SEC = 0.55,
	WARN_SEC = 0.42,
	SHOCK_SEC = 0.55,
	COLLAPSE_SEC = 1.2,
	DOWN_SEC = 0.75,
	GOLD = Color3.fromRGB(251, 191, 36),
	AMBER = Color3.fromRGB(245, 158, 11),
	EMERALD = Color3.fromRGB(34, 197, 94),
	EMERALD_GOLD = Color3.fromRGB(52, 211, 153),
	ORANGE = Color3.fromRGB(249, 115, 22),
	CRIMSON = Color3.fromRGB(220, 38, 38),
}

function g08State.ensureFolder(deps: ComedyVfxDeps): Folder
	local existing = g08State.folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "G08FlexBattleVfx"
	folder.Parent = deps.ensureRoot()
	g08State.folder = folder
	return folder
end

function g08State.destroyPart(slot: string)
	local part = g08State[slot]
	if part ~= nil then
		part:Destroy()
		g08State[slot] = nil
	end
end

function g08State.destroyList(slot: string)
	local list = g08State[slot]
	for _, item in list do
		if typeof(item) == "Instance" then
			item:Destroy()
		elseif type(item) == "table" then
			if item.host ~= nil then
				item.host:Destroy()
			elseif item.inst ~= nil then
				item.inst:Destroy()
			end
		end
	end
	table.clear(list)
end

function g08State.destroyScoreboard()
	if g08State.scoreboardHost ~= nil then
		g08State.scoreboardHost:Destroy()
		g08State.scoreboardHost = nil
		g08State.scoreboardTitle = nil
		g08State.scoreboardSubtitle = nil
	end
end

function g08State.hideTimingRings()
	g08State.destroyPart("shrinkRing")
	g08State.destroyList("nearArc")
	g08State.shrinkActive = false
	g08State.phase = ""
end

function g08State.hidePersistent()
	g08State.hideTimingRings()
	g08State.destroyPart("innerRing")
	g08State.destroyScoreboard()
end

function g08State.clearAll(includeFolder: boolean)
	g08State.hidePersistent()
	g08State.destroyList("counterSparks")
	g08State.destroyList("shockwaveDebris")
	g08State.destroyList("collapseSparks")
	g08State.destroyPart("clankPuff")
	g08State.destroyPart("flashRing")
	g08State.destroyPart("warningRing")
	g08State.destroyPart("shockRing")
	g08State.destroyPart("knockdownRing")
	if includeFolder and g08State.folder ~= nil then
		g08State.folder:Destroy()
		g08State.folder = nil
	end
end

function g08State.makeRing(
	deps: ComedyVfxDeps,
	name: string,
	originX: number,
	originZ: number,
	floorY: number,
	yOff: number,
	diameter: number,
	color: Color3,
	transparency: number?
): BasePart
	local ring = makePart(g08State.ensureFolder(deps), color, Enum.Material.Neon, transparency or 0.42) :: Part
	ring.Name = name
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.18, diameter, diameter)
	ring.CFrame = CFrame.new(originX, floorY + yOff, originZ) * CFrame.Angles(0, 0, math.rad(90))
	return ring
end

function g08State.nearDir(): Vector3
	local yaw = g08State.facingYawRad
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

function g08State.placeNearArc(deps: ComedyVfxDeps, radius: number, color: Color3)
	g08State.destroyList("nearArc")
	local folder = g08State.ensureFolder(deps)
	local near = g08State.nearDir()
	local tangent = Vector3.new(-near.Z, 0, near.X)
	local safeRadius = math.max(radius, 1)
	for i = 1, 5 do
		local t = (i - 3) / 2
		local offset = near * safeRadius + tangent * (t * safeRadius * 0.28)
		local marker = makePart(folder, color, Enum.Material.Neon, 0.12)
		marker.Name = "G08NearArc"
		marker.Size = Vector3.new(1.15, 0.28, 0.42)
		marker.CFrame = CFrame.lookAt(
			Vector3.new(g08State.originX, g08State.floorY + 0.28, g08State.originZ) + offset,
			Vector3.new(g08State.originX, g08State.floorY + 0.28, g08State.originZ)
		)
		table.insert(g08State.nearArc, marker)
	end
end

function g08State.updateNearArc(radius: number, color: Color3)
	if #g08State.nearArc ~= 5 then
		return
	end
	local near = g08State.nearDir()
	local tangent = Vector3.new(-near.Z, 0, near.X)
	local safeRadius = math.max(radius, 1)
	for i = 1, 5 do
		local marker = g08State.nearArc[i]
		if marker ~= nil and marker.Parent ~= nil then
			local t = (i - 3) / 2
			local offset = near * safeRadius + tangent * (t * safeRadius * 0.28)
			marker.Color = color
			marker.CFrame = CFrame.lookAt(
				Vector3.new(g08State.originX, g08State.floorY + 0.28, g08State.originZ) + offset,
				Vector3.new(g08State.originX, g08State.floorY + 0.28, g08State.originZ)
			)
		end
	end
end

function g08State.scoreboardText(): string
	local title = Localization.getText(LocalizationKeys.Boss_Gimmick_FlexPodium)
	return string.format("%s  %d : %d  R%d", title, g08State.playerWins, g08State.bossWins, g08State.roundIndex)
end

function g08State.refreshScoreboard()
	if g08State.scoreboardTitle ~= nil then
		g08State.scoreboardTitle.Text = g08State.scoreboardText()
	end
end

function g08State.setSubtitle(text: string, color: Color3)
	if g08State.scoreboardSubtitle ~= nil then
		g08State.scoreboardSubtitle.Text = text
		g08State.scoreboardSubtitle.TextColor3 = color
	end
end

function g08State.ensureScoreboard(deps: ComedyVfxDeps)
	if g08State.scoreboardHost ~= nil and g08State.scoreboardHost.Parent ~= nil then
		g08State.scoreboardHost.Position =
			Vector3.new(g08State.originX, g08State.floorY + 23.5 * g08State.podiumScale, g08State.originZ)
		g08State.refreshScoreboard()
		return
	end
	g08State.destroyScoreboard()
	local host = makePart(g08State.ensureFolder(deps), g08State.GOLD, Enum.Material.Neon, 1)
	host.Name = "G08Scoreboard"
	host.Size = Vector3.new(0.2, 0.2, 0.2)
	host.Position = Vector3.new(g08State.originX, g08State.floorY + 23.5 * g08State.podiumScale, g08State.originZ)
	local gui = Instance.new("BillboardGui")
	gui.Name = "G08ScoreboardGui"
	gui.Size = scaledBillboardSize(7.5, 2.4)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 180
	gui.ResetOnSpawn = false
	gui.Parent = host
	local title = Instance.new("TextLabel")
	title.Name = "ScoreText"
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 0.58)
	title.Position = UDim2.fromScale(0, 0)
	title.Font = Enum.Font.GothamBold
	title.TextScaled = true
	title.Text = g08State.scoreboardText()
	title.TextColor3 = g08State.GOLD
	title.TextStrokeTransparency = 0.25
	title.TextStrokeColor3 = Color3.fromRGB(18, 22, 32)
	title.AutoLocalize = false
	title.Parent = gui
	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "PromptText"
	subtitle.BackgroundTransparency = 1
	subtitle.Size = UDim2.fromScale(1, 0.42)
	subtitle.Position = UDim2.fromScale(0, 0.58)
	subtitle.Font = Enum.Font.GothamBold
	subtitle.TextScaled = true
	subtitle.Text = ""
	subtitle.TextColor3 = g08State.AMBER
	subtitle.TextStrokeTransparency = 0.25
	subtitle.TextStrokeColor3 = Color3.fromRGB(18, 22, 32)
	subtitle.AutoLocalize = false
	subtitle.Parent = gui
	g08State.scoreboardHost = host
	g08State.scoreboardTitle = title
	g08State.scoreboardSubtitle = subtitle
end

function g08State.spawnFloaters(
	deps: ComedyVfxDeps,
	slot: string,
	count: number,
	origin: Vector3,
	colorA: Color3,
	colorB: Color3,
	lifeSec: number,
	rise: number
)
	g08State.destroyList(slot)
	local folder = g08State.ensureFolder(deps)
	local list = g08State[slot]
	local safeCount = math.max(0, math.floor(count))
	for i = 1, safeCount do
		local color = if i % 2 == 0 then colorA else colorB
		local host = makePart(folder, color, Enum.Material.Neon, 0.08)
		host.Name = "G08Spark"
		host.Size = Vector3.new(0.28, 0.28, 0.28)
		host.Position = origin
		table.insert(list, {
			host = host,
			bornAt = Workspace:GetServerTimeNow(),
			origin = origin,
			angle = (i / math.max(safeCount, 1)) * math.pi * 2,
			radius = 0.35,
			rise = rise,
			lifeSec = lifeSec,
		})
	end
end

function g08State.spawnDebris(deps: ComedyVfxDeps, count: number, origin: Vector3, floorY: number, champion: boolean)
	g08State.destroyList("shockwaveDebris")
	local folder = g08State.ensureFolder(deps)
	local safeCount = math.max(0, math.floor(count))
	local colorA = if champion then g08State.CRIMSON else g08State.ORANGE
	for i = 1, safeCount do
		local color = if i % 2 == 0 then colorA else g08State.GOLD
		local spark = makePart(folder, color, Enum.Material.Neon, 0.06)
		spark.Name = "G08ShockDebris"
		spark.Size = Vector3.new(0.32, 0.32, 0.32)
		spark.Position = origin
		local angle = (i / math.max(safeCount, 1)) * math.pi * 2
		table.insert(g08State.shockwaveDebris, {
			inst = spark,
			bornAt = Workspace:GetServerTimeNow(),
			origin = origin,
			velocity = Vector3.new(math.cos(angle) * 14, 10 + (i % 3), math.sin(angle) * 14),
			spin = Vector3.new(2, 3, 1),
			floorY = floorY,
			lifeSec = g08State.SHOCK_SEC,
		})
	end
end

function g08State.stepFloaters(slot: string, now: number)
	local list = g08State[slot]
	for index = #list, 1, -1 do
		local item = list[index]
		local alpha = math.clamp((now - item.bornAt) / math.max(item.lifeSec, 0.05), 0, 1)
		if alpha >= 1 or item.host.Parent == nil then
			item.host:Destroy()
			table.remove(list, index)
		else
			local fan = item.radius + alpha * 1.9
			item.host.Position = item.origin
				+ Vector3.new(math.cos(item.angle) * fan, item.rise * alpha, math.sin(item.angle) * fan)
			item.host.Transparency = 0.12 + 0.88 * alpha
		end
	end
end

function g08State.stepDebris(now: number)
	local list = g08State.shockwaveDebris
	for index = #list, 1, -1 do
		local item = list[index]
		local elapsed = now - item.bornAt
		local alpha = math.clamp(elapsed / math.max(item.lifeSec, 0.05), 0, 1)
		if alpha >= 1 or item.inst.Parent == nil then
			item.inst:Destroy()
			table.remove(list, index)
		else
			local pos = item.origin + item.velocity * elapsed + Vector3.new(0, -0.5 * 28 * elapsed * elapsed, 0)
			if pos.Y < item.floorY + 0.12 then
				pos = Vector3.new(pos.X, item.floorY + 0.12, pos.Z)
			end
			item.inst.CFrame = CFrame.new(pos)
				* CFrame.Angles(item.spin.X * elapsed, item.spin.Y * elapsed, item.spin.Z * elapsed)
			item.inst.Transparency = 0.08 + 0.92 * alpha
		end
	end
end

function g08State.stepRing(
	slot: string,
	bornKey: string,
	lifeSec: number,
	now: number,
	baseDiameter: number,
	grow: number
)
	local ring = g08State[slot]
	if ring == nil then
		return
	end
	local alpha = math.clamp((now - g08State[bornKey]) / lifeSec, 0, 1)
	if alpha >= 1 or ring.Parent == nil then
		g08State.destroyPart(slot)
	else
		ring.Transparency = 0.42 + 0.58 * alpha
		local diameter = baseDiameter * (1 + alpha * grow)
		ring.Size = Vector3.new(0.18, diameter, diameter)
	end
end

function g08State.currentShrinkRadius(now: number): number
	if g08State.phase == "Window" then
		return g08State.innerRingRadius
	end
	if not g08State.shrinkActive then
		return g08State.outerRingRadius
	end
	local alpha = math.clamp((now - g08State.telegraphBornAt) / math.max(g08State.telegraphSec, 0.05), 0, 1)
	return g08State.outerRingRadius + (g08State.innerRingRadius - g08State.outerRingRadius) * alpha
end

function g08State.applyWins(packet: any)
	if isFinite(packet.playerWins) then
		g08State.playerWins = math.max(0, math.floor(packet.playerWins))
	end
	if isFinite(packet.bossWins) then
		g08State.bossWins = math.max(0, math.floor(packet.bossWins))
	end
	if isFinite(packet.roundIndex) then
		g08State.roundIndex = math.max(1, math.floor(packet.roundIndex))
	end
	g08State.refreshScoreboard()
end

function g08State.step(now: number, _deps: ComedyVfxDeps?)
	if g08State.innerRing ~= nil and g08State.innerRing.Parent ~= nil then
		local pulse = 0.5 + 0.5 * math.sin(now * 5)
		if g08State.phase == "Window" then
			g08State.innerRing.Color = g08State.EMERALD
			g08State.innerRing.Transparency = 0.12 + 0.18 * pulse
		else
			g08State.innerRing.Color = g08State.GOLD
			g08State.innerRing.Transparency = 0.38 + 0.16 * pulse
		end
	end
	if g08State.shrinkRing ~= nil and g08State.shrinkRing.Parent ~= nil then
		local radius = g08State.currentShrinkRadius(now)
		local diameter = math.max(radius * 2, 1)
		g08State.shrinkRing.Size = Vector3.new(0.2, diameter, diameter)
		if g08State.phase == "Window" then
			g08State.shrinkRing.Color = g08State.EMERALD
			g08State.shrinkRing.Transparency = 0.08
		else
			g08State.shrinkRing.Color = g08State.GOLD
			g08State.shrinkRing.Transparency = 0.28
		end
		g08State.updateNearArc(radius, if g08State.phase == "Window" then g08State.EMERALD else g08State.AMBER)
	end
	if g08State.phase == "Window" and now - g08State.windowBornAt >= g08State.windowSec then
		g08State.setSubtitle("", g08State.AMBER)
	end
	g08State.stepRing("flashRing", "flashBornAt", g08State.FLASH_SEC, now, 3.2, 1.4)
	g08State.stepRing("warningRing", "warningBornAt", g08State.WARN_SEC, now, g08State.shockDiameter * 0.35, 1.86)
	g08State.stepRing("shockRing", "shockBornAt", g08State.SHOCK_SEC, now, g08State.shockDiameter, 0.18)
	g08State.stepRing("knockdownRing", "knockdownBornAt", g08State.DOWN_SEC, now, 5.5, 1.4)
	if g08State.clankPuff ~= nil then
		local alpha = math.clamp((now - g08State.clankBornAt) / g08State.CLANK_SEC, 0, 1)
		if alpha >= 1 or g08State.clankPuff.Parent == nil then
			g08State.destroyPart("clankPuff")
		else
			g08State.clankPuff.Transparency = 0.12 + 0.88 * alpha
			g08State.clankPuff.Size = Vector3.one * (1.1 + alpha * 2.2)
		end
	end
	g08State.stepFloaters("counterSparks", now)
	g08State.stepFloaters("collapseSparks", now)
	g08State.stepDebris(now)
end

function g08State.handlePacket(packet: any, deps: ComedyVfxDeps): boolean
	if not isFinite(packet.originX) or not isFinite(packet.originZ) or not isFinite(packet.floorY) then
		return true
	end
	local originX = packet.originX :: number
	local originZ = packet.originZ :: number
	local floorY = packet.floorY :: number
	g08State.originX = originX
	g08State.originZ = originZ
	g08State.floorY = floorY
	local kind = packet.kind
	local counts = BossGymComedyRules.resolveFlexBattleVfxCounts(deps.currentReducedVfx())

	if kind == "G08FlexBattleSpawn" then
		g08State.clearAll(true)
		g08State.originX = originX
		g08State.originZ = originZ
		g08State.floorY = floorY
		g08State.playerWins = 0
		g08State.bossWins = 0
		g08State.roundIndex = 1
		if isFinite(packet.podiumScale) and packet.podiumScale > 0 then
			g08State.podiumScale = packet.podiumScale
		else
			g08State.podiumScale = 1
		end
		if isFinite(packet.facingYawRad) then
			g08State.facingYawRad = packet.facingYawRad
		else
			g08State.facingYawRad = 0
		end
		if isFinite(packet.innerRingRadius) and packet.innerRingRadius > 0 then
			g08State.innerRingRadius = packet.innerRingRadius
		else
			g08State.innerRingRadius = 11
		end
		if isFinite(packet.outerRingRadius) and packet.outerRingRadius > 0 then
			g08State.outerRingRadius = packet.outerRingRadius
		else
			g08State.outerRingRadius = 22
		end
		SoundManager.playCue("BossFlexBattleSpawn")
		deps.banner("BossG08Spawn")
		g08State.destroyPart("innerRing")
		g08State.innerRing = g08State.makeRing(
			deps,
			"G08InnerRing",
			originX,
			originZ,
			floorY,
			0.24,
			math.max(g08State.innerRingRadius * 2, 1),
			g08State.GOLD,
			0.38
		)
		g08State.ensureScoreboard(deps)
		g08State.setSubtitle("", g08State.AMBER)
		bossEmoteState.trigger(deps, "G08", packet)
		propAppearState.burst(
			deps,
			originX,
			originZ,
			floorY,
			g08State.podiumScale * 1.4,
			Color3.fromRGB(245, 185, 66),
			true
		)
		return true
	end

	if kind == "G08FlexBattleRound" then
		g08State.applyWins(packet)
		g08State.ensureScoreboard(deps)
		if isFinite(packet.outerRingRadius) and packet.outerRingRadius > 0 then
			g08State.outerRingRadius = packet.outerRingRadius
		end
		if isFinite(packet.innerRingRadius) and packet.innerRingRadius > 0 then
			g08State.innerRingRadius = packet.innerRingRadius
		end
		if packet.phase == "Telegraph" then
			g08State.phase = "Telegraph"
			g08State.shrinkActive = true
			g08State.telegraphSec = if isFinite(packet.telegraphSec) and packet.telegraphSec > 0
				then packet.telegraphSec
				else 1.2
			g08State.telegraphBornAt = Workspace:GetServerTimeNow()
			g08State.destroyPart("shrinkRing")
			g08State.shrinkRing = g08State.makeRing(
				deps,
				"G08ShrinkRing",
				originX,
				originZ,
				floorY,
				0.24,
				math.max(g08State.outerRingRadius * 2, 1),
				g08State.GOLD,
				0.28
			)
			g08State.placeNearArc(deps, g08State.outerRingRadius, g08State.AMBER)
			g08State.setSubtitle("WAIT...", g08State.AMBER)
			return true
		end
		if packet.phase == "Window" then
			g08State.phase = "Window"
			g08State.shrinkActive = false
			g08State.windowSec = if isFinite(packet.windowSec) and packet.windowSec > 0 then packet.windowSec else 0.55
			g08State.windowBornAt = Workspace:GetServerTimeNow()
			SoundManager.playCue("BossFlexBattleWindow")
			deps.banner("BossG08Window")
			if g08State.innerRing ~= nil then
				g08State.innerRing.Color = g08State.EMERALD
				g08State.innerRing.Transparency = 0.12
			end
			if g08State.shrinkRing == nil then
				g08State.shrinkRing = g08State.makeRing(
					deps,
					"G08ShrinkRing",
					originX,
					originZ,
					floorY,
					0.24,
					math.max(g08State.innerRingRadius * 2, 1),
					g08State.EMERALD,
					0.08
				)
			else
				g08State.shrinkRing.Color = g08State.EMERALD
				g08State.shrinkRing.Transparency = 0.08
				g08State.shrinkRing.Size = Vector3.new(
					0.2,
					math.max(g08State.innerRingRadius * 2, 1),
					math.max(g08State.innerRingRadius * 2, 1)
				)
			end
			g08State.placeNearArc(deps, g08State.innerRingRadius, g08State.EMERALD)
			g08State.setSubtitle("ATTACK NOW!", g08State.EMERALD)
			return true
		end
		return true
	end

	if kind == "G08FlexBattleHit" then
		g08State.applyWins(packet)
		if packet.outcome == "EarlyLockedOut" then
			deps.banner("BossG08EarlyMiss")
			g08State.destroyPart("clankPuff")
			local puff = makePart(g08State.ensureFolder(deps), g08State.AMBER, Enum.Material.Neon, 0.12)
			puff.Name = "G08ClankPuff"
			puff.Shape = Enum.PartType.Ball
			puff.Size = Vector3.one * 1.1
			puff.Position = Vector3.new(originX, floorY + 2.2, originZ)
			g08State.clankPuff = puff
			g08State.clankBornAt = Workspace:GetServerTimeNow()
			return true
		end
		if packet.outcome == "PlayerRoundWon" then
			g08State.hideTimingRings()
			SoundManager.playCue("BossFlexBattleCounter")
			deps.banner("BossG08PlayerRound")
			g08State.destroyPart("flashRing")
			g08State.flashRing = g08State.makeRing(
				deps,
				"G08CounterFlash",
				originX,
				originZ,
				floorY,
				2.5,
				3.2,
				g08State.EMERALD_GOLD,
				0.18
			)
			g08State.flashBornAt = Workspace:GetServerTimeNow()
			g08State.spawnFloaters(
				deps,
				"counterSparks",
				counts.counterSparks,
				Vector3.new(originX, floorY + 2.5, originZ),
				g08State.EMERALD,
				g08State.GOLD,
				g08State.FLASH_SEC,
				2.4
			)
			g08State.setSubtitle("", g08State.GOLD)
			return true
		end
		if packet.outcome == "BossRoundWon" then
			g08State.hideTimingRings()
			deps.banner("BossG08BossRound")
			g08State.setSubtitle("", g08State.ORANGE)
			return true
		end
		return true
	end

	if kind == "G08FlexBattleShockwave" then
		local radius = if isFinite(packet.radius) and packet.radius > 0 then packet.radius else 22
		g08State.shockDiameter = math.max(radius * 2, 2)
		g08State.championShock = packet.isChampion == true
		local warnColor = if g08State.championShock then g08State.CRIMSON else g08State.ORANGE
		if packet.isImpact == true then
			SoundManager.playCue("BossFlexBattleShockwave", {
				position = Vector3.new(originX, floorY + 1.5, originZ),
			})
			g08State.destroyPart("warningRing")
			g08State.destroyPart("shockRing")
			g08State.shockRing = g08State.makeRing(
				deps,
				"G08ShockRing",
				originX,
				originZ,
				floorY,
				0.24,
				g08State.shockDiameter,
				warnColor,
				0.12
			)
			g08State.shockBornAt = Workspace:GetServerTimeNow()
			g08State.spawnDebris(
				deps,
				counts.shockwaveDebris,
				Vector3.new(originX, floorY + 1.5, originZ),
				floorY,
				g08State.championShock
			)
		else
			g08State.destroyPart("warningRing")
			g08State.warningRing = g08State.makeRing(
				deps,
				"G08WarnRing",
				originX,
				originZ,
				floorY,
				0.24,
				g08State.shockDiameter,
				warnColor,
				0.32
			)
			g08State.warningBornAt = Workspace:GetServerTimeNow()
		end
		return true
	end

	if kind == "G08FlexBattleCollapse" then
		g08State.applyWins(packet)
		g08State.hidePersistent()
		if packet.isKnockdown == true then
			g08State.destroyPart("knockdownRing")
			g08State.knockdownRing =
				g08State.makeRing(deps, "G08KnockdownRing", originX, originZ, floorY, 0.3, 5.5, g08State.GOLD, 0.18)
			g08State.knockdownBornAt = Workspace:GetServerTimeNow()
			return true
		end
		SoundManager.playCue("BossFlexBattleCollapse")
		deps.banner("BossG08PlayerWin")
		g08State.spawnFloaters(
			deps,
			"collapseSparks",
			counts.collapseSparks,
			Vector3.new(originX, floorY + 3.0, originZ),
			g08State.GOLD,
			g08State.CRIMSON,
			g08State.COLLAPSE_SEC,
			3.2
		)
		return true
	end

	if kind == "G08FlexBattleEnd" then
		g08State.clearAll(true)
		if packet.reason == "BossWin" then
			deps.banner("BossG08BossWin")
		end
		return true
	end

	return false
end

function BossGymComedyVfx.clear()
	clearG02MirrorVfx(true)
	clearG03SquatVfx(true)
	clearG01ProteinVfx(true)
	g04State.clearAll(true)
	g06State.clearAll(true)
	g05State.clearAll(true)
	g07State.clearAll(true)
	g08State.clearAll(true)
	bossEmoteState.clear()
	propAppearState.clear()
end

function BossGymComedyVfx.step(now: number, deps: ComedyVfxDeps?)
	if deps ~= nil then
		state.deps = deps
	end
	if state.g02Flash ~= nil then
		local flashAlpha = math.clamp((now - state.g02FlashBornAt) / G02_FLASH_SEC, 0, 1)
		if flashAlpha >= 1 or state.g02Flash.Parent == nil then
			state.g02Flash:Destroy()
			state.g02Flash = nil
		else
			state.g02Flash.Transparency = 0.18 + 0.82 * flashAlpha
			state.g02Flash.Size = Vector3.one * (1.6 * state.g02MirrorScale * (1 + flashAlpha * 0.55))
		end
	end
	for index = #state.g02Sparkles, 1, -1 do
		local sparkle = state.g02Sparkles[index]
		local alpha = math.clamp((now - sparkle.bornAt) / G02_SPARKLE_SEC, 0, 1)
		if alpha >= 1 or sparkle.host.Parent == nil then
			sparkle.host:Destroy()
			table.remove(state.g02Sparkles, index)
		else
			local fan = sparkle.radius + alpha * 2.1
			sparkle.host.Position = sparkle.origin
				+ Vector3.new(math.cos(sparkle.angle) * fan, sparkle.rise * alpha, math.sin(sparkle.angle) * fan)
			sparkle.label.TextTransparency = alpha
		end
	end
	for index = #state.g02Shards, 1, -1 do
		local shard = state.g02Shards[index]
		local elapsed = now - shard.bornAt
		local alpha = math.clamp(elapsed / G02_SHARD_SEC, 0, 1)
		if alpha >= 1 or shard.inst.Parent == nil then
			shard.inst:Destroy()
			table.remove(state.g02Shards, index)
		else
			local pos = shard.origin
				+ shard.velocity * elapsed
				+ Vector3.new(0, -0.5 * G02_GRAVITY * elapsed * elapsed, 0)
			pivotInst(
				shard.inst,
				CFrame.new(pos) * CFrame.Angles(shard.spin.X * elapsed, shard.spin.Y * elapsed, shard.spin.Z * elapsed)
			)
			for part, base in shard.baseTransparency do
				if part.Parent ~= nil then
					part.Transparency = math.clamp(base + (1 - base) * alpha, 0, 1)
				end
			end
		end
	end

	if state.g03Flash ~= nil then
		local flashAlpha = math.clamp((now - state.g03FlashBornAt) / G03_FLASH_SEC, 0, 1)
		if flashAlpha >= 1 or state.g03Flash.Parent == nil then
			destroyG03Flash()
		else
			state.g03Flash.Transparency = 0.22 + 0.78 * flashAlpha
			local diameter = 3.4 * state.g03BarbellScale * (1 + flashAlpha * 1.35)
			state.g03Flash.Size = Vector3.new(0.18, diameter, diameter)
		end
	end
	local badge = state.g03Badge
	if badge ~= nil then
		local alpha = math.clamp((now - badge.bornAt) / G03_BADGE_SEC, 0, 1)
		if alpha >= 1 or badge.host.Parent == nil then
			destroyG03Badge()
		else
			badge.host.Position = g03BossAnchor(state.deps, badge.originX, badge.originZ, badge.floorY, badge.scale)
			badge.label.TextTransparency = alpha * 0.35
		end
	end
	for index = #state.g03Sweat, 1, -1 do
		local drop = state.g03Sweat[index]
		local alpha = math.clamp((now - drop.bornAt) / G03_SWEAT_SEC, 0, 1)
		if alpha >= 1 or drop.host.Parent == nil then
			drop.host:Destroy()
			table.remove(state.g03Sweat, index)
		else
			local fan = drop.radius + alpha * 1.8
			drop.host.Position = drop.origin
				+ Vector3.new(math.cos(drop.angle) * fan, drop.rise * alpha, math.sin(drop.angle) * fan)
			drop.label.TextTransparency = alpha
		end
	end
	for index = #state.g03Plates, 1, -1 do
		local plate = state.g03Plates[index]
		local elapsed = now - plate.bornAt
		local alpha = math.clamp(elapsed / G03_PLATE_SEC, 0, 1)
		if alpha >= 1 or plate.inst.Parent == nil then
			plate.inst:Destroy()
			table.remove(state.g03Plates, index)
		else
			local pos = plate.origin
				+ plate.velocity * elapsed
				+ Vector3.new(0, -0.5 * G03_GRAVITY * elapsed * elapsed, 0)
			local minY = plate.floorY + 0.35
			if pos.Y < minY then
				pos = Vector3.new(pos.X, minY, pos.Z)
			end
			pivotInst(
				plate.inst,
				CFrame.new(pos) * CFrame.Angles(plate.spin.X * elapsed, plate.spin.Y * elapsed, plate.spin.Z * elapsed)
			)
			for part, base in plate.baseTransparency do
				if part.Parent ~= nil then
					part.Transparency = math.clamp(base + (1 - base) * alpha, 0, 1)
				end
			end
		end
	end
	stepG01(now)
	g04State.step(now, if deps ~= nil then deps else state.deps)
	g06State.step(now, if deps ~= nil then deps else state.deps)
	g05State.step(now, if deps ~= nil then deps else state.deps)
	g07State.step(now, if deps ~= nil then deps else state.deps)
	g08State.step(now, if deps ~= nil then deps else state.deps)
	bossEmoteState.step(now, if deps ~= nil then deps else state.deps)
	propAppearState.step(now)
end

function BossGymComedyVfx.handlePacket(packet: any, deps: ComedyVfxDeps): boolean
	state.deps = deps
	local kind = packet.kind
	if
		kind == "G02MirrorSpawn"
		or kind == "G02MirrorFlexStart"
		or kind == "G02MirrorFlexBeat"
		or kind == "G02MirrorShatter"
		or kind == "G02MirrorEnd"
	then
		if not isFinite(packet.originX) or not isFinite(packet.originZ) or not isFinite(packet.floorY) then
			return true
		end
		local originX = packet.originX :: number
		local originZ = packet.originZ :: number
		local floorY = packet.floorY :: number
		local scale = resolveG02Scale(packet)
		if kind == "G02MirrorSpawn" then
			SoundManager.playCue("BossMirrorAppear", {
				position = Vector3.new(originX, floorY + 6, originZ),
			})
			spawnG02Flash(deps, originX, originZ, floorY, scale)
			deps.banner(g02BannerName(packet))
			state.g02BannerSeq = packet.seq
			bossEmoteState.trigger(deps, "G02", packet)
			propAppearState.burst(deps, originX, originZ, floorY, scale, G02_SKY, true)
			return true
		end
		if kind == "G02MirrorFlexStart" then
			if state.g02BannerSeq ~= packet.seq then
				deps.banner(g02BannerName(packet))
				state.g02BannerSeq = packet.seq
			end
			return true
		end
		if kind == "G02MirrorFlexBeat" then
			SoundManager.playCue("BossMirrorSparkle", {
				position = Vector3.new(originX, floorY + 7, originZ),
			})
			spawnG02Sparkles(deps, originX, originZ, floorY, scale)
			return true
		end
		if kind == "G02MirrorShatter" then
			SoundManager.playCue("BossMirrorShatter")
			deps.banner("BossG02Shatter")
			spawnG02Shards(deps, originX, originZ, floorY, scale)
			return true
		end
		clearG02MirrorVfx(false)
		return true
	end

	if
		kind == "G03SquatSpawn"
		or kind == "G03SquatLift"
		or kind == "G03SquatRep"
		or kind == "G03SquatShockwave"
		or kind == "G03SquatTopple"
		or kind == "G03SquatExhausted"
		or kind == "G03SquatEnd"
	then
		if not isFinite(packet.originX) or not isFinite(packet.originZ) or not isFinite(packet.floorY) then
			return true
		end
		local originX = packet.originX :: number
		local originZ = packet.originZ :: number
		local floorY = packet.floorY :: number
		if kind == "G03SquatSpawn" then
			clearG03SquatVfx(true)
			local scale = resolveG03Scale(packet)
			resolveG03PlatePairs(packet)
			SoundManager.playCue("BossBarbellDrop", {
				position = Vector3.new(originX, floorY + 2.5, originZ),
			})
			spawnG03Flash(deps, originX, originZ, floorY, scale)
			deps.banner("BossG03Squat")
			state.g03BannerSeq = packet.seq
			bossEmoteState.trigger(deps, "G03", packet)
			propAppearState.burst(deps, originX, originZ, floorY, scale, G03_AMBER, true)
			return true
		end
		local scale = resolveG03Scale(packet)
		resolveG03PlatePairs(packet)
		if kind == "G03SquatLift" then
			if state.g03BannerSeq ~= packet.seq then
				deps.banner("BossG03Squat")
				state.g03BannerSeq = packet.seq
			end
			return true
		end
		if kind == "G03SquatRep" then
			local repIndex = if isFinite(packet.repIndex) then math.max(1, math.floor(packet.repIndex)) else 1
			local totalReps = if isFinite(packet.totalReps) then math.max(1, math.floor(packet.totalReps)) else 5
			SoundManager.playCue("BossBarbellClank", {
				position = Vector3.new(originX, floorY + 12 * scale, originZ),
				playbackSpeed = 0.92 + math.clamp((repIndex - 1) * 0.08, 0, 0.36),
			})
			showG03RepBadge(deps, originX, originZ, floorY, scale, repIndex, totalReps)
			if repIndex >= math.max(2, totalReps - 1) then
				spawnG03Sweat(deps, originX, originZ, floorY, scale)
			end
			if repIndex >= totalReps then
				deps.banner("BossG03FinalRep")
			end
			return true
		end
		if kind == "G03SquatShockwave" then
			if packet.isFinisher == true then
				SoundManager.playCue("BossSquatWave", {
					position = Vector3.new(originX, floorY + 2, originZ),
					volumeMult = 1.18,
					playbackSpeed = 0.78,
				})
			else
				SoundManager.playCue("BossSquatWave", {
					position = Vector3.new(originX, floorY + 2, originZ),
				})
			end
			return true
		end
		if kind == "G03SquatTopple" then
			clearG03AmbientVfx()
			SoundManager.playCue("BossSquatTopple")
			deps.banner("BossG03Topple")
			spawnG03Plates(deps, originX, originZ, floorY, scale, state.g03PlatePairs)
			return true
		end
		if kind == "G03SquatExhausted" then
			clearG03AmbientVfx()
			SoundManager.playCue("BossBarbellDrop", {
				position = Vector3.new(originX, floorY + 2, originZ),
				volumeMult = 0.7,
			})
			deps.banner("BossG03Exhausted")
			return true
		end
		clearG03SquatVfx(false)
		return true
	end

	if type(kind) == "string" and string.sub(kind, 1, 10) == "G01Protein" then
		return handleG01Packet(packet, deps)
	end

	if type(kind) == "string" and string.sub(kind, 1, 13) == "G04Kettlebell" then
		return g04State.handlePacket(packet, deps)
	end

	if type(kind) == "string" and string.sub(kind, 1, 12) == "G06Treadmill" then
		return g06State.handlePacket(packet, deps)
	end

	if type(kind) == "string" and string.sub(kind, 1, 9) == "G05PushUp" then
		return g05State.handlePacket(packet, deps)
	end

	if type(kind) == "string" and string.sub(kind, 1, 11) == "G07CheatDay" then
		return g07State.handlePacket(packet, deps)
	end

	if type(kind) == "string" and string.sub(kind, 1, 13) == "G08FlexBattle" then
		return g08State.handlePacket(packet, deps)
	end

	return false
end

return BossGymComedyVfx
