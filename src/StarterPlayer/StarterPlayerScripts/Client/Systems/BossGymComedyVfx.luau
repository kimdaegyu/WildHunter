--!strict
-- Client-only VFX & SFX presentation for boss gym-comedy patterns (G02 Ego Mirror, G03 Overhead Squat, G01 Protein Rush).
-- Extracted from BossTelegraphController to keep both modules well below Luau's 200-local register limit.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BossGymComedyRules = require(ReplicatedStorage.Shared.Rules.BossGymComedyRules)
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
local G01_REACT_SEC = 1.0
local G01_REACT_FLIP_SEC = 0.45
local G01_DUST_SEC = 0.65
local G01_SPLASH_SEC = 0.55
local G01_SPIT_SEC = 0.95
local G01_FLY_SPIT_SEC = 1.05
local G01_FLY_TOSS_SEC = 0.95
local G01_SWEAT_SEC = 0.85
local G01_GRAVITY = 30
local G01_PINK = Color3.fromRGB(244, 114, 182)
local G01_AMBER = Color3.fromRGB(251, 191, 36)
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
	g01Reaction = nil :: G01Badge?,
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
		gui.Size = UDim2.fromScale(1.35, 1.35)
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
	gui.Size = UDim2.fromScale(4.6, 1.8)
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
		gui.Size = UDim2.fromScale(0.95, 0.95)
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

local function destroyG01Badge(slot: "reaction" | "drink")
	local badge = if slot == "reaction" then state.g01Reaction else state.g01Drink
	if badge ~= nil then
		badge.host:Destroy()
		if slot == "reaction" then
			state.g01Reaction = nil
		else
			state.g01Drink = nil
		end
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
	destroyG01Badge("reaction")
	destroyG01Badge("drink")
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
			gui.Size = UDim2.fromScale(0.95, 0.95)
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
	local reaction = state.g01Reaction
	if reaction ~= nil then
		local elapsed = now - reaction.bornAt
		if elapsed >= G01_REACT_SEC or reaction.host.Parent == nil then
			destroyG01Badge("reaction")
		else
			reaction.host.Position =
				g01BossAnchor(state.deps, reaction.originX, reaction.originZ, reaction.floorY, reaction.scale)
			if elapsed < G01_REACT_FLIP_SEC then
				reaction.label.Text = "!"
				reaction.label.TextColor3 = G01_AMBER
				reaction.gui.Size = UDim2.fromScale(3.6, 3.6)
			else
				reaction.label.Text = "❤"
				reaction.label.TextColor3 = G01_PINK
				local pop = 3.6 + 0.45 * math.clamp((elapsed - G01_REACT_FLIP_SEC) / 0.18, 0, 1)
				reaction.gui.Size = UDim2.fromScale(pop, pop)
			end
		end
	end
	local drink = state.g01Drink
	if drink ~= nil then
		if drink.host.Parent == nil then
			destroyG01Badge("drink")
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
		destroyG01Badge("reaction")
		state.g01Reaction = makeG01Badge(
			deps,
			"G01ProteinReact",
			UDim2.fromScale(3.6, 3.6),
			"!",
			G01_AMBER,
			originX,
			originZ,
			floorY,
			scale,
			"react"
		)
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
		destroyG01Badge("reaction")
		deps.banner("BossG01Drink")
		destroyG01Badge("drink")
		local liquidStage = if isFinite(packet.liquidStage) then packet.liquidStage else 4
		state.g01Drink = makeG01Badge(
			deps,
			"G01ProteinDrink",
			UDim2.fromScale(4.8, 1.8),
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
		destroyG01Badge("drink")
		SoundManager.playCue("BossProteinSpit")
		deps.banner("BossG01Interrupt")
		spawnG01Spit(deps, originX, originZ, floorY, scale)
		spawnG01FlyingShaker(deps, originX, originZ, floorY, scale, G01_FLY_SPIT_SEC, false)
		return true
	end
	if kind == "G01ProteinBottleToss" then
		destroyG01Badge("drink")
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
		destroyG01Badge("reaction")
		destroyG01Badge("drink")
		return true
	end
	return false
end

function BossGymComedyVfx.clear()
	clearG02MirrorVfx(true)
	clearG03SquatVfx(true)
	clearG01ProteinVfx(true)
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

	return false
end

return BossGymComedyVfx
