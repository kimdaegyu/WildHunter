--!strict
-- Thin client VFX driver. Resolves prefabs under ReplicatedStorage/Assets/VFX/<vfxName> and falls back to pooled,
-- lightweight whitebox bursts (ParticleEmitter / flat ring / Trail) when a prefab is not dropped yet. Missing folders
-- or prefabs are never warned about. Budgets (Reduced VFX + Touch) come from the pure VfxContractRules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local InputMode = require(ReplicatedStorage.Core.InputMode)
local CompanionGradeVisualRules = require(ReplicatedStorage.Shared.Rules.CompanionGradeVisualRules)
local PenWorldRules = require(ReplicatedStorage.Shared.Rules.PenWorldRules)
local TelegraphVisualRules = require(ReplicatedStorage.Shared.Rules.TelegraphVisualRules)
local VfxContractRules = require(ReplicatedStorage.Shared.Rules.VfxContractRules)
local ClientSettingsStore = require(script.Parent.ClientSettingsStore)

local VfxManager = {}

export type PlayOptions = {
	color: Color3?,
}

type Preset = {
	color: Color3,
	count: number,
	size: number,
	speed: number,
	ringDiameter: number?,
	gravity: number?,
	upward: boolean?,
}

type EmitRequest = {
	emitter: ParticleEmitter,
	count: number,
}

type Burst = {
	release: () -> (),
	done: boolean,
}

type TrailState = {
	trail: Trail,
	extras: { Instance },
	destroying: RBXScriptConnection?,
	vfxName: string,
}

type AuraState = {
	gradeId: number,
	instances: { Instance },
	destroying: RBXScriptConnection?,
}

type CharacterAuraState = {
	vfxName: string,
	instances: { Instance },
	destroying: RBXScriptConnection?,
}

type FlashState = {
	highlight: Highlight,
	token: number,
	startedAt: number,
	destroying: RBXScriptConnection?,
}

local ASSETS_FOLDER = "Assets"
local VFX_FOLDER = "VFX"
local RUNTIME_FOLDER = "WildHunterClientVfx"
local MAX_POOL = 32
local SAFETY_PAD_SEC = 0.35
local FAR_AWAY = CFrame.new(0, -5000, 0)
local MAX_ACTIVE_FLASHES = 6
local ARC_ATTACHMENTS = 3
local HIT_SLASH_VFX: { [string]: number } = {
	VFX_Hit_Normal = 0.14,
	VFX_Hit_Crit = 0.16,
	VFX_Hit_WeakPoint = 0.18,
	VFX_Boss_PartBreak = 0.22,
	VFX_Boss_GimmickHit = 0.16,
}
local ARC_SLASH_VFX: { [string]: number } = {
	VFX_Boss_CloneStrike = 0.24,
}
local BEAM_VFX: { [string]: boolean } = {
	VFX_Boss_BeamStream = true,
	VFX_Boss_ClimaxBeam = true,
}
local CRESCENT_SEGMENTS = 5
local CRESCENT_RADIUS = 6.5
local CRESCENT_HALF_DEG = 60
local BEAM_LENGTH = 48
local BEAM_OUTER_WIDTH = 4.2
local BEAM_CORE_WIDTH = 1.6
local BEAM_FADE_SEC = 0.38

local WHITE = Color3.fromRGB(255, 255, 255)

local PRESETS: { [string]: Preset } = {
	VFX_Hit_Normal = { color = Color3.fromRGB(255, 236, 190), count = 6, size = 0.5, speed = 14 },
	VFX_Hit_Crit = { color = Color3.fromRGB(255, 196, 60), count = 12, size = 0.7, speed = 18 },
	VFX_Hit_WeakPoint = { color = Color3.fromRGB(255, 90, 70), count = 14, size = 0.8, speed = 20, ringDiameter = 4 },
	VFX_Boss_PartBreak = {
		color = Color3.fromRGB(255, 140, 40),
		count = 30,
		size = 1.1,
		speed = 26,
		ringDiameter = 9,
		gravity = 40,
	},
	-- Restraint-seal shatter bursts (the live seals themselves are server-side BreakFx; these are whitebox fallbacks).
	VFX_Seal_HeadCrown = {
		color = Color3.fromRGB(250, 204, 21),
		count = 22,
		size = 0.8,
		speed = 18,
		ringDiameter = 6,
		gravity = 24,
		upward = true,
	},
	VFX_Seal_BackChains = {
		color = Color3.fromRGB(220, 38, 38),
		count = 24,
		size = 0.9,
		speed = 20,
		ringDiameter = 7,
		gravity = 36,
	},
	VFX_Seal_TailShackle = {
		color = Color3.fromRGB(34, 211, 238),
		count = 20,
		size = 1.0,
		speed = 14,
		ringDiameter = 6,
		gravity = 8,
	},
	VFX_Player_Hit = { color = Color3.fromRGB(255, 80, 80), count = 8, size = 0.6, speed = 12 },
	VFX_Player_LaunchDust = {
		color = Color3.fromRGB(190, 175, 150),
		count = 14,
		size = 1.4,
		speed = 10,
		ringDiameter = 7,
		gravity = -4,
		upward = true,
	},
	VFX_Telegraph_Circle = { color = Color3.fromRGB(255, 70, 50), count = 0, size = 1, speed = 0, ringDiameter = 10 },
	VFX_Telegraph_Cone = { color = Color3.fromRGB(255, 70, 50), count = 0, size = 1, speed = 0, ringDiameter = 8 },
	VFX_Telegraph_Line = { color = Color3.fromRGB(255, 70, 50), count = 0, size = 1, speed = 0, ringDiameter = 6 },
	VFX_Telegraph_Donut = { color = Color3.fromRGB(255, 70, 50), count = 0, size = 1, speed = 0, ringDiameter = 12 },
	VFX_Telegraph_Cross = { color = Color3.fromRGB(255, 70, 50), count = 0, size = 1, speed = 0, ringDiameter = 10 },
	VFX_Telegraph_JumpRing = {
		color = Color3.fromRGB(168, 85, 247),
		count = 10,
		size = 0.7,
		speed = 12,
		ringDiameter = 10,
		upward = true,
	},
	VFX_Boss_DetonatePillar = {
		color = Color3.fromRGB(255, 95, 75),
		count = 18,
		size = 1.0,
		speed = 20,
		ringDiameter = 8,
		upward = true,
	},
	VFX_Boss_ResidualZone = {
		color = Color3.fromRGB(245, 158, 11),
		count = 8,
		size = 0.8,
		speed = 6,
		ringDiameter = 12,
		upward = true,
	},
	VFX_JustDodge_Flash = {
		color = Color3.fromRGB(103, 232, 249),
		count = 18,
		size = 0.7,
		speed = 18,
		ringDiameter = 7,
	},
	VFX_Boss_AggroMark = {
		color = Color3.fromRGB(239, 68, 68),
		count = 16,
		size = 0.7,
		speed = 12,
		ringDiameter = 6,
		upward = true,
	},
	VFX_Boss_EyeLockTether = {
		color = Color3.fromRGB(255, 59, 107),
		count = 14,
		size = 0.6,
		speed = 14,
		ringDiameter = 5,
	},
	VFX_Boss_ApproachDust = {
		color = Color3.fromRGB(190, 175, 150),
		count = 10,
		size = 1.2,
		speed = 8,
		ringDiameter = 6,
		gravity = -3,
		upward = true,
	},
	VFX_Telegraph_Pizza = {
		color = Color3.fromRGB(239, 68, 68),
		count = 0,
		size = 1,
		speed = 0,
		ringDiameter = 12,
	},
	VFX_Telegraph_SafeArea = {
		color = Color3.fromRGB(6, 182, 212),
		count = 18,
		size = 0.8,
		speed = 10,
		ringDiameter = 14,
		upward = true,
	},
	VFX_Boss_BeamStream = {
		color = Color3.fromRGB(255, 59, 107),
		count = 16,
		size = 0.9,
		speed = 16,
		ringDiameter = 10,
	},
	VFX_Boss_StateGroggy = {
		color = Color3.fromRGB(250, 204, 21),
		count = 26,
		size = 1.0,
		speed = 18,
		ringDiameter = 11,
		upward = true,
	},
	VFX_Telegraph_Star = {
		color = Color3.fromRGB(239, 68, 68),
		count = 0,
		size = 1,
		speed = 0,
		ringDiameter = 12,
	},
	VFX_Boss_CoverRock = {
		color = Color3.fromRGB(103, 232, 249),
		count = 16,
		size = 0.9,
		speed = 12,
		ringDiameter = 10,
		upward = true,
	},
	VFX_Boss_TrackingDumbbell = {
		color = Color3.fromRGB(250, 204, 21),
		count = 24,
		size = 1.0,
		speed = 18,
		ringDiameter = 9,
		upward = true,
	},
	VFX_Boss_StateReflect = {
		color = Color3.fromRGB(248, 250, 252),
		count = 24,
		size = 1.0,
		speed = 12,
		ringDiameter = 18,
		upward = true,
	},
	VFX_Boss_StateInvuln = {
		color = Color3.fromRGB(224, 242, 254),
		count = 16,
		size = 0.85,
		speed = 14,
		ringDiameter = 14,
		upward = true,
	},
	VFX_Boss_PrisonWall = {
		color = Color3.fromRGB(56, 189, 248),
		count = 22,
		size = 1.0,
		speed = 15,
		ringDiameter = 18,
		upward = true,
	},
	VFX_Boss_CloneStrike = {
		color = Color3.fromRGB(244, 63, 94),
		count = 20,
		size = 0.95,
		speed = 16,
		ringDiameter = 12,
		upward = true,
	},
	VFX_Boss_ChainTether = {
		color = Color3.fromRGB(249, 115, 22),
		count = 18,
		size = 0.85,
		speed = 14,
		ringDiameter = 10,
		upward = true,
	},
	VFX_Boss_SpearBarrier = {
		color = Color3.fromRGB(241, 245, 249),
		count = 26,
		size = 1.0,
		speed = 16,
		ringDiameter = 16,
		upward = true,
	},
	VFX_Boss_GazeFlash = {
		color = Color3.fromRGB(251, 191, 36),
		count = 24,
		size = 1.1,
		speed = 20,
		ringDiameter = 18,
		upward = true,
	},
	VFX_Boss_SafeDome = {
		color = Color3.fromRGB(34, 211, 238),
		count = 22,
		size = 0.95,
		speed = 12,
		ringDiameter = 24,
		upward = true,
	},
	VFX_Boss_BrazierWarmth = {
		color = Color3.fromRGB(251, 146, 60),
		count = 20,
		size = 0.9,
		speed = 12,
		ringDiameter = 18,
		upward = true,
	},
	VFX_Boss_FrostShrink = {
		color = Color3.fromRGB(56, 189, 248),
		count = 28,
		size = 1.1,
		speed = 16,
		ringDiameter = 28,
		upward = true,
	},
	VFX_Boss_MovingSafeRing = {
		color = Color3.fromRGB(34, 211, 238),
		count = 22,
		size = 0.95,
		speed = 14,
		ringDiameter = 22,
		upward = true,
	},
	VFX_Boss_ClimaxBeam = {
		color = Color3.fromRGB(244, 63, 94),
		count = 30,
		size = 1.15,
		speed = 20,
		ringDiameter = 20,
		upward = true,
	},
	VFX_Boss_GimmickHit = {
		color = Color3.fromRGB(125, 211, 252),
		count = 16,
		size = 0.7,
		speed = 18,
		ringDiameter = 6,
		upward = true,
	},
	VFX_Cage_Open = {
		color = Color3.fromRGB(255, 232, 150),
		count = 24,
		size = 0.9,
		speed = 16,
		ringDiameter = 7,
		upward = true,
	},
	VFX_Facility_Upgrade = {
		color = Color3.fromRGB(120, 255, 170),
		count = 28,
		size = 0.8,
		speed = 12,
		ringDiameter = 12,
		upward = true,
		gravity = -6,
	},
	VFX_Dummy_HitSpark = { color = Color3.fromRGB(255, 255, 210), count = 5, size = 0.4, speed = 12 },
	VFX_Warp_Portal = {
		color = Color3.fromRGB(150, 120, 255),
		count = 26,
		size = 0.9,
		speed = 14,
		ringDiameter = 8,
		upward = true,
	},
	VFX_CarryCage_AutoReturn = {
		color = Color3.fromRGB(255, 220, 120),
		count = 16,
		size = 0.8,
		speed = 12,
		ringDiameter = 5,
		upward = true,
	},
}

local GRADE_COLORS: { Color3 } = {
	Color3.fromRGB(184, 192, 204), -- GradeDataSheet #B8C0CC
	Color3.fromRGB(59, 130, 246), -- GradeDataSheet #3B82F6
	Color3.fromRGB(168, 85, 247), -- GradeDataSheet #A855F7
	Color3.fromRGB(245, 158, 11), -- GradeDataSheet #F59E0B
	Color3.fromRGB(239, 68, 68), -- GradeDataSheet #EF4444
}

local TRAIL_COLORS: { [string]: Color3 } = {
	VFX_Weapon_Trail_Greatsword = Color3.fromRGB(220, 235, 255),
	VFX_Weapon_Trail_Hammer = Color3.fromRGB(255, 200, 140),
	VFX_Weapon_Trail_DualBlades = Color3.fromRGB(170, 255, 230),
	VFX_Weapon_Trail_Staff = Color3.fromRGB(200, 160, 255),
}

local entriesByName: { [string]: VfxContractRules.VfxManifestEntry } = {}
for _, item in VfxContractRules.defaultZone1VfxManifest() do
	entriesByName[item.vfxName] = item
end
for _, item in VfxContractRules.bossPatternPhase2VfxManifest() do
	entriesByName[item.vfxName] = item
end
for _, item in VfxContractRules.bossPatternPhase3VfxManifest() do
	entriesByName[item.vfxName] = item
end
for _, item in VfxContractRules.bossPatternPhase4AVfxManifest() do
	entriesByName[item.vfxName] = item
end
for _, item in VfxContractRules.bossPatternPhase4BVfxManifest() do
	entriesByName[item.vfxName] = item
end
for _, item in VfxContractRules.bossPatternPhase4CVfxManifest() do
	entriesByName[item.vfxName] = item
end
for _, item in VfxContractRules.bossPatternPhase4DVfxManifest() do
	entriesByName[item.vfxName] = item
end
for _, item in VfxContractRules.bossPatternPhase5VfxManifest() do
	entriesByName[item.vfxName] = item
end
entriesByName["VFX_Boss_GimmickHit"] = {
	vfxName = "VFX_Boss_GimmickHit",
	category = "CombatHit",
	essential = true,
	defaultLifetimeSec = 0.35,
	minCooldownSec = 0.04,
}

local emitterPool: { Part } = {}
local ringPool: { Part } = {}
local activeBursts: { [Burst]: boolean } = {}
local activeCount = 0
local lastSpawnAt: { [string]: number } = {}
local trails: { [Model]: TrailState } = {}
local auras: { [Model]: AuraState } = {}
local characterAuras: { [Model]: CharacterAuraState } = {}
local flashes: { [Model]: FlashState } = {}
local runtimeFolder: Folder? = nil
local cachedBudget: VfxContractRules.VfxBudget? = nil
local cachedReduced = false
local cachedMobile = false

local function finiteVector(position: Vector3): boolean
	local x, y, z = position.X, position.Y, position.Z
	return x == x and y == y and z == z and math.abs(x) < 1e6 and math.abs(y) < 1e6 and math.abs(z) < 1e6
end

local function currentBudget(): VfxContractRules.VfxBudget
	local reduced = ClientSettingsStore.get().reducedVfx
	local mobile = InputMode.get() == "Touch"
	local budget = cachedBudget
	if budget == nil or reduced ~= cachedReduced or mobile ~= cachedMobile then
		budget = VfxContractRules.computeBudget(reduced, mobile)
		cachedBudget = budget
		cachedReduced = reduced
		cachedMobile = mobile
	end
	return budget :: VfxContractRules.VfxBudget
end

local function getRuntimeFolder(): Folder
	local folder = runtimeFolder
	if folder ~= nil and folder.Parent ~= nil then
		return folder
	end
	local existing = Workspace:FindFirstChild(RUNTIME_FOLDER)
	if existing ~= nil and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = RUNTIME_FOLDER
		folder.Parent = Workspace
	end
	runtimeFolder = folder
	return folder :: Folder
end

-- Prefab lookup never yields and never warns; the folder is optional until artists drop assets.
local function findPrefab(vfxName: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild(ASSETS_FOLDER)
	if assets == nil then
		return nil
	end
	local folder = assets:FindFirstChild(VFX_FOLDER)
	if folder == nil then
		return nil
	end
	return folder:FindFirstChild(vfxName)
end

local function configureInertPart(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

local function makeCarrier(): Part
	local part = Instance.new("Part")
	part.Name = "VfxCarrier"
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Transparency = 1
	configureInertPart(part)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Burst"
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.LightEmission = 0.6
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Parent = part
	return part
end

local function makeRing(): Part
	local ring = Instance.new("Part")
	ring.Name = "VfxRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Size = Vector3.new(0.15, 1, 1)
	ring.Transparency = 1
	configureInertPart(ring)
	return ring
end

local function takeFromPool(pool: { Part }, make: () -> Part): Part
	local part = table.remove(pool)
	if part ~= nil then
		return part
	end
	return make()
end

local function returnToPool(pool: { Part }, part: Part)
	part.Parent = nil
	part.CFrame = FAR_AWAY
	if #pool < MAX_POOL then
		table.insert(pool, part)
	else
		part:Destroy()
	end
end

local function finishBurst(burst: Burst)
	if burst.done then
		return
	end
	burst.done = true
	if activeBursts[burst] then
		activeBursts[burst] = nil
		activeCount = math.max(0, activeCount - 1)
	end
	burst.release()
end

local function registerBurst(burst: Burst, lifetimeSec: number)
	activeBursts[burst] = true
	activeCount += 1
	task.delay(lifetimeSec + SAFETY_PAD_SEC, finishBurst, burst)
end

local function lifetimeRange(seconds: number): NumberRange
	return NumberRange.new(math.max(0.05, seconds * 0.6), math.max(0.05, seconds))
end

local function spawnHitSlashFlash(cframe: CFrame, color: Color3, durationSec: number, folder: Folder): { BasePart }
	local strips: { BasePart } = {}
	local length = 2.4
	for index = 1, 2 do
		local strip = Instance.new("Part")
		strip.Name = "HitSlashFlash" .. tostring(index)
		strip.Material = Enum.Material.Neon
		strip.Color = color
		strip.Size = Vector3.new(0.08, 0.08, length * 0.45)
		strip.Transparency = 0.08
		configureInertPart(strip)
		local yaw = if index == 1 then math.rad(38) else math.rad(-38)
		strip.CFrame = cframe * CFrame.Angles(0, yaw, math.rad(18))
		strip.Parent = folder
		table.insert(strips, strip)
		local tween =
			TweenService:Create(strip, TweenInfo.new(durationSec, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = Vector3.new(0.05, 0.05, length),
				Transparency = 1,
				CFrame = cframe * CFrame.Angles(0, yaw + math.rad(if index == 1 then 22 else -22), math.rad(8)),
			})
		tween:Play()
	end
	return strips
end

local function spawnCrescentArc(
	cframe: CFrame,
	color: Color3,
	durationSec: number,
	folder: Folder
): ({ BasePart }, { Tween })
	local blades: { BasePart } = {}
	local tweens: { Tween } = {}
	local halfRad = math.rad(CRESCENT_HALF_DEG)
	local span = halfRad * 2
	for index = 1, CRESCENT_SEGMENTS do
		local t0 = (index - 1) / CRESCENT_SEGMENTS
		local t1 = index / CRESCENT_SEGMENTS
		local a0 = -halfRad + t0 * span
		local a1 = -halfRad + t1 * span
		local mid = (a0 + a1) * 0.5
		local p0 = Vector3.new(math.sin(a0) * CRESCENT_RADIUS, 0, -math.cos(a0) * CRESCENT_RADIUS)
		local p1 = Vector3.new(math.sin(a1) * CRESCENT_RADIUS, 0, -math.cos(a1) * CRESCENT_RADIUS)
		local chord = (p1 - p0).Magnitude
		local blade = Instance.new("Part")
		blade.Name = "CloneCrescent" .. tostring(index)
		blade.Material = Enum.Material.Neon
		blade.Color = color
		blade.Size = Vector3.new(0.18, 0.42, math.max(0.2, chord))
		blade.Transparency = 0.06
		configureInertPart(blade)
		local outward = Vector3.new(math.sin(mid), 0, -math.cos(mid))
		local startCf = cframe * CFrame.new(outward * CRESCENT_RADIUS) * CFrame.Angles(0, -mid, math.rad(12))
		blade.CFrame = startCf
		blade.Parent = folder
		table.insert(blades, blade)
		local endRadius = CRESCENT_RADIUS * 1.38
		local tween =
			TweenService:Create(blade, TweenInfo.new(durationSec, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				CFrame = cframe * CFrame.new(outward * endRadius) * CFrame.Angles(0, -mid, math.rad(4)),
				Size = Vector3.new(0.08, 0.18, math.max(0.2, chord * 1.12)),
				Transparency = 1,
			})
		tween:Play()
		table.insert(tweens, tween)
	end
	return blades, tweens
end

local function spawnDualBeam(cframe: CFrame, color: Color3, folder: Folder): (Part, { Tween })
	local anchor = Instance.new("Part")
	anchor.Name = "BossDualBeam"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	configureInertPart(anchor)
	anchor.CFrame = cframe
	anchor.Parent = folder

	local att0 = Instance.new("Attachment")
	att0.Name = "BeamStart"
	att0.Position = Vector3.zero
	att0.Parent = anchor
	local att1 = Instance.new("Attachment")
	att1.Name = "BeamEnd"
	att1.Position = Vector3.new(0, 0, -BEAM_LENGTH)
	att1.Parent = anchor

	local outer = Instance.new("Beam")
	outer.Name = "OuterBeam"
	outer.Attachment0 = att0
	outer.Attachment1 = att1
	outer.Width0 = BEAM_OUTER_WIDTH
	outer.Width1 = BEAM_OUTER_WIDTH
	outer.Color = ColorSequence.new(color)
	outer.Transparency = NumberSequence.new(0.18)
	outer.LightEmission = 1
	outer.LightInfluence = 0
	outer.FaceCamera = true
	outer.Parent = anchor

	local core = Instance.new("Beam")
	core.Name = "CoreBeam"
	core.Attachment0 = att0
	core.Attachment1 = att1
	core.Width0 = BEAM_CORE_WIDTH
	core.Width1 = BEAM_CORE_WIDTH
	core.Color = ColorSequence.new(WHITE)
	core.Transparency = NumberSequence.new(0.04)
	core.LightEmission = 1
	core.LightInfluence = 0
	core.FaceCamera = true
	core.Parent = anchor

	local fadeInfo = TweenInfo.new(BEAM_FADE_SEC, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local outerTween = TweenService:Create(outer, fadeInfo, { Width0 = 0, Width1 = 0 })
	local coreTween = TweenService:Create(core, fadeInfo, { Width0 = 0, Width1 = 0 })
	outerTween:Play()
	coreTween:Play()
	return anchor, { outerTween, coreTween }
end

local function spawnWhitebox(
	preset: Preset,
	entry: VfxContractRules.VfxManifestEntry,
	cframe: CFrame,
	budget: VfxContractRules.VfxBudget,
	color: Color3,
	vfxName: string
): boolean
	local scaled =
		VfxContractRules.scaleParticleParams(0, preset.count, entry.defaultLifetimeSec, budget, entry.essential)
	local diameter = preset.ringDiameter
	local wantsRing = diameter ~= nil and (scaled.enabled or preset.count == 0)
	local slashDuration = HIT_SLASH_VFX[vfxName]
	local wantsSlash = slashDuration ~= nil
	local arcDuration = ARC_SLASH_VFX[vfxName]
	local wantsArc = arcDuration ~= nil
	local wantsBeam = BEAM_VFX[vfxName] == true
	if not scaled.enabled and not wantsRing and not wantsSlash and not wantsArc and not wantsBeam then
		return false
	end
	local lifetimeSec = if scaled.lifetimeSec > 0
		then scaled.lifetimeSec
		else entry.defaultLifetimeSec * budget.lifetimeScale
	if wantsSlash and slashDuration ~= nil then
		lifetimeSec = math.max(lifetimeSec, slashDuration)
	end
	if wantsArc and arcDuration ~= nil then
		lifetimeSec = math.max(lifetimeSec, arcDuration)
	end
	if wantsBeam then
		lifetimeSec = math.max(lifetimeSec, BEAM_FADE_SEC)
	end

	local carrier: Part? = nil
	local ring: Part? = nil
	local tween: Tween? = nil
	local slashStrips: { BasePart } = {}
	local crescentBlades: { BasePart } = {}
	local extraTweens: { Tween } = {}
	local beamAnchor: Part? = nil
	local folder = getRuntimeFolder()

	if scaled.enabled then
		local part = takeFromPool(emitterPool, makeCarrier)
		local emitter = part:FindFirstChildOfClass("ParticleEmitter")
		if emitter == nil then
			part:Destroy()
			return false
		end
		part.CFrame = cframe
		emitter.Color = ColorSequence.new(color)
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, preset.size),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.7, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = lifetimeRange(lifetimeSec)
		emitter.Speed = NumberRange.new(preset.speed * 0.5, preset.speed)
		emitter.Acceleration = Vector3.new(0, -(preset.gravity or 0), 0)
		if wantsSlash then
			emitter.Squash = NumberSequence.new(0.8)
			emitter.EmissionDirection = Enum.NormalId.Front
			emitter.SpreadAngle = Vector2.new(22, 22)
			emitter.LightEmission = 0.9
		else
			emitter.Squash = NumberSequence.new(0)
			emitter.EmissionDirection = Enum.NormalId.Top
			emitter.SpreadAngle = if preset.upward == true then Vector2.new(55, 55) else Vector2.new(180, 180)
			emitter.LightEmission = 0.6
		end
		emitter.Rate = 0
		emitter.Enabled = false
		part.Parent = folder
		carrier = part
		emitter:Emit(scaled.burstCount)
	end

	if wantsSlash and slashDuration ~= nil then
		slashStrips = spawnHitSlashFlash(cframe, color, slashDuration, folder)
	end

	if wantsArc and arcDuration ~= nil then
		local blades, tweens = spawnCrescentArc(cframe, color, arcDuration, folder)
		crescentBlades = blades
		for _, created in tweens do
			table.insert(extraTweens, created)
		end
	end

	if wantsBeam then
		local anchor, tweens = spawnDualBeam(cframe, color, folder)
		beamAnchor = anchor
		for _, created in tweens do
			table.insert(extraTweens, created)
		end
	end

	if wantsRing and diameter ~= nil then
		local part = takeFromPool(ringPool, makeRing)
		part.Color = color
		part.Transparency = 0.45
		part.Size = Vector3.new(0.15, diameter * 0.2, diameter * 0.2)
		part.CFrame = cframe * CFrame.Angles(0, 0, math.pi / 2)
		part.Parent = folder
		ring = part
		local created = TweenService:Create(
			part,
			TweenInfo.new(math.max(0.1, lifetimeSec), Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.15, diameter, diameter), Transparency = 1 }
		)
		tween = created
		created:Play()
	end

	local burst: Burst
	burst = {
		done = false,
		release = function()
			if tween ~= nil then
				tween:Cancel()
				tween:Destroy()
				tween = nil
			end
			for _, extra in extraTweens do
				extra:Cancel()
				extra:Destroy()
			end
			table.clear(extraTweens)
			if carrier ~= nil then
				returnToPool(emitterPool, carrier)
				carrier = nil
			end
			if ring ~= nil then
				returnToPool(ringPool, ring)
				ring = nil
			end
			for _, strip in slashStrips do
				strip:Destroy()
			end
			table.clear(slashStrips)
			for _, blade in crescentBlades do
				blade:Destroy()
			end
			table.clear(crescentBlades)
			if beamAnchor ~= nil then
				beamAnchor:Destroy()
				beamAnchor = nil
			end
		end,
	}
	registerBurst(burst, lifetimeSec)
	return true
end

local function readNumberAttribute(instance: Instance, name: string): number?
	local value = instance:GetAttribute(name)
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge and value >= 0 then
		return value
	end
	return nil
end

local function scalePrefabEffects(
	root: Instance,
	budget: VfxContractRules.VfxBudget,
	essential: boolean
): ({ EmitRequest }, number)
	local emits: { EmitRequest } = {}
	local longest = 0
	local nodes = root:GetDescendants()
	table.insert(nodes, root)
	for _, node in nodes do
		if node:IsA("BasePart") then
			configureInertPart(node)
		elseif node:IsA("ParticleEmitter") then
			local baseBurst = readNumberAttribute(node, "EmitCount") or 0
			local scaled =
				VfxContractRules.scaleParticleParams(node.Rate, baseBurst, node.Lifetime.Max, budget, essential)
			node.Rate = scaled.rate
			node.Lifetime = NumberRange.new(node.Lifetime.Min * budget.lifetimeScale, scaled.lifetimeSec)
			if not scaled.enabled then
				node.Enabled = false
			end
			if scaled.burstCount > 0 then
				table.insert(emits, { emitter = node, count = scaled.burstCount })
			end
			longest = math.max(longest, scaled.lifetimeSec)
		elseif node:IsA("Trail") then
			node.Lifetime = node.Lifetime * budget.lifetimeScale
			longest = math.max(longest, node.Lifetime)
		end
	end
	return emits, longest
end

local function spawnPrefab(
	prefab: Instance,
	entry: VfxContractRules.VfxManifestEntry,
	cframe: CFrame,
	budget: VfxContractRules.VfxBudget
): boolean
	local clone = prefab:Clone()
	local emits, longest = scalePrefabEffects(clone, budget, entry.essential)
	if clone:IsA("Model") then
		clone:PivotTo(cframe)
	elseif clone:IsA("BasePart") then
		clone.CFrame = cframe
	end
	local authored = readNumberAttribute(clone, "LifetimeSec")
	local lifetimeSec = math.max(longest, (authored or entry.defaultLifetimeSec) * budget.lifetimeScale)
	clone.Parent = getRuntimeFolder()
	for _, request in emits do
		request.emitter:Emit(request.count)
	end
	local burst: Burst
	burst = {
		done = false,
		release = function()
			clone:Destroy()
		end,
	}
	registerBurst(burst, lifetimeSec)
	return true
end

-- Plays a one-shot VFX at a world CFrame. Returns false when throttled, budgeted out, unknown, or invalid.
function VfxManager.playAt(vfxName: string, cframe: CFrame, options: PlayOptions?): boolean
	local entry = entriesByName[vfxName]
	if entry == nil or typeof(cframe) ~= "CFrame" or not finiteVector(cframe.Position) then
		return false
	end
	local budget = currentBudget()
	if not entry.essential and not budget.allowNonEssential then
		return false
	end
	local now = os.clock()
	if
		VfxContractRules.shouldThrottleSpawn(
			activeCount,
			budget.maxConcurrentBursts,
			lastSpawnAt[vfxName],
			now,
			entry.minCooldownSec
		)
	then
		return false
	end
	local spawned = false
	local prefab = findPrefab(vfxName)
	if prefab ~= nil then
		spawned = spawnPrefab(prefab, entry, cframe, budget)
	else
		local preset = PRESETS[vfxName]
		if preset ~= nil then
			local color = if options ~= nil and options.color ~= nil then options.color else preset.color
			spawned = spawnWhitebox(preset, entry, cframe, budget, color, vfxName)
		end
	end
	if spawned then
		lastSpawnAt[vfxName] = now
	end
	return spawned
end

local function destroyAll(instances: { Instance })
	for _, instance in instances do
		instance:Destroy()
	end
	table.clear(instances)
end

local function stopTrailState(character: Model, state: TrailState, immediate: boolean)
	if trails[character] == state then
		trails[character] = nil
	end
	if state.destroying ~= nil then
		state.destroying:Disconnect()
		state.destroying = nil
	end
	state.trail.Enabled = false
	if immediate then
		state.trail:Destroy()
		destroyAll(state.extras)
		return
	end
	local fade = state.trail.Lifetime + 0.1
	task.delay(fade, function()
		state.trail:Destroy()
		destroyAll(state.extras)
	end)
end

local function findTrailAttachments(character: Model): (Attachment?, Attachment?, { Instance })
	local startAttachment = character:FindFirstChild("TrailStart", true)
	local endAttachment = character:FindFirstChild("TrailEnd", true)
	if
		startAttachment ~= nil
		and endAttachment ~= nil
		and startAttachment:IsA("Attachment")
		and endAttachment:IsA("Attachment")
	then
		return startAttachment, endAttachment, {}
	end
	-- Whitebox characters have no authored weapon rig; sweep a ribbon from the swinging hand instead.
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if hand == nil or not hand:IsA("BasePart") then
		return nil, nil, {}
	end
	local a = Instance.new("Attachment")
	a.Name = "WildHunterTrailA"
	a.Position = Vector3.new(0, -0.2, 0)
	a.Parent = hand
	local b = Instance.new("Attachment")
	b.Name = "WildHunterTrailB"
	b.Position = Vector3.new(0, -3.2, 0)
	b.Parent = hand
	return a, b, { a, b }
end

local function buildTrail(character: Model, vfxName: string, budget: VfxContractRules.VfxBudget): TrailState?
	local a, b, extras = findTrailAttachments(character)
	if a == nil or b == nil then
		return nil
	end
	local trail: Trail? = nil
	local prefab = findPrefab(vfxName)
	if prefab ~= nil then
		local source = if prefab:IsA("Trail") then prefab else prefab:FindFirstChildWhichIsA("Trail", true)
		if source ~= nil then
			trail = source:Clone()
		end
	end
	if trail == nil then
		local accent = TRAIL_COLORS[vfxName] or WHITE
		local tail = Color3.new(accent.R * 0.42, accent.G * 0.38, accent.B * 0.55)
		local created = Instance.new("Trail")
		created.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, WHITE),
			ColorSequenceKeypoint.new(0.42, accent),
			ColorSequenceKeypoint.new(1, tail),
		})
		created.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.08),
			NumberSequenceKeypoint.new(1, 1),
		})
		created.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0),
		})
		created.LightEmission = 0.85
		created.LightInfluence = 0
		created.MinLength = 0.1
		created.FaceCamera = false
		created.TextureMode = Enum.TextureMode.Stretch
		created.Lifetime = entriesByName[vfxName].defaultLifetimeSec
		trail = created
	end
	local built = trail :: Trail
	built.Lifetime = built.Lifetime * budget.lifetimeScale
	built.Attachment0 = a
	built.Attachment1 = b
	built.Enabled = true
	built.Parent = a.Parent
	return { trail = built, extras = extras, destroying = nil, vfxName = vfxName }
end

-- Toggles the weapon swing ribbon for a character. Trails are non-essential and vanish under Reduced VFX.
function VfxManager.setWeaponTrail(character: Model?, weaponType: string, active: boolean)
	if character == nil or typeof(character) ~= "Instance" or not character:IsA("Model") then
		return
	end
	local existing = trails[character]
	if not active then
		if existing ~= nil then
			stopTrailState(character, existing, false)
		end
		return
	end
	local budget = currentBudget()
	if not budget.allowNonEssential then
		if existing ~= nil then
			stopTrailState(character, existing, true)
		end
		return
	end
	local vfxName = VfxContractRules.resolveWeaponTrailVfx(weaponType)
	if existing ~= nil then
		if existing.vfxName == vfxName and existing.trail.Parent ~= nil then
			existing.trail.Enabled = true
			return
		end
		stopTrailState(character, existing, true)
	end
	local state = buildTrail(character, vfxName, budget)
	if state == nil then
		return
	end
	state.destroying = character.Destroying:Connect(function()
		stopTrailState(character, state, true)
	end)
	trails[character] = state
end

local function findCageOrigin(cageModel: Model): Instance?
	local origin = cageModel:FindFirstChild("VFX_Origin", true)
	if origin ~= nil and (origin:IsA("Attachment") or origin:IsA("BasePart")) then
		return origin
	end
	local primary = cageModel.PrimaryPart or cageModel:FindFirstChildWhichIsA("BasePart", true)
	if primary == nil then
		return nil
	end
	local created = Instance.new("Attachment")
	created.Name = "VFX_Origin"
	created.Parent = primary
	return created
end

local function addAuraInstances(
	host: Instance,
	gradeId: number,
	vfxName: string,
	budget: VfxContractRules.VfxBudget
): { Instance }
	local created: { Instance } = {}
	local prefab = findPrefab(vfxName)
	if prefab ~= nil then
		local sources: { Instance } = {}
		if prefab:IsA("ParticleEmitter") or prefab:IsA("Light") then
			table.insert(sources, prefab)
		end
		for _, node in prefab:GetDescendants() do
			if node:IsA("ParticleEmitter") or node:IsA("Light") then
				table.insert(sources, node)
			end
		end
		for _, source in sources do
			local clone = source:Clone()
			if clone:IsA("ParticleEmitter") then
				local scaled = VfxContractRules.scaleParticleParams(clone.Rate, 0, clone.Lifetime.Max, budget, false)
				clone.Rate = scaled.rate
				clone.Lifetime = NumberRange.new(clone.Lifetime.Min * budget.lifetimeScale, scaled.lifetimeSec)
			end
			clone.Parent = host
			table.insert(created, clone)
		end
		return created
	end
	local color = GRADE_COLORS[math.clamp(gradeId, 1, #GRADE_COLORS)]
	local scaled = VfxContractRules.scaleParticleParams(5 + gradeId * 2, 0, 2.0, budget, false)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "WildHunterCageAura"
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.5
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.6) })
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = lifetimeRange(scaled.lifetimeSec)
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = scaled.rate
	emitter.Parent = host
	table.insert(created, emitter)
	local light = Instance.new("PointLight")
	light.Name = "WildHunterCageGlow"
	light.Color = color
	light.Brightness = 0.6 + gradeId * 0.2
	light.Range = 6 + gradeId
	light.Parent = host
	table.insert(created, light)
	return created
end

local function detachAura(cageModel: Model)
	local state = auras[cageModel]
	if state == nil then
		return
	end
	auras[cageModel] = nil
	if state.destroying ~= nil then
		state.destroying:Disconnect()
		state.destroying = nil
	end
	destroyAll(state.instances)
end

local function buildAura(cageModel: Model, gradeId: number): boolean
	local budget = currentBudget()
	if not budget.allowNonEssential then
		return false
	end
	local origin = findCageOrigin(cageModel)
	if origin == nil then
		return false
	end
	local vfxName = VfxContractRules.resolveCageAuraVfx(gradeId)
	local state: AuraState = {
		gradeId = gradeId,
		instances = addAuraInstances(origin, gradeId, vfxName, budget),
		destroying = cageModel.Destroying:Connect(function()
			detachAura(cageModel)
		end),
	}
	auras[cageModel] = state
	return true
end

-- Attaches a persistent grade aura to a Capture Cage. Returns a detach function. Replaces any previous aura.
function VfxManager.attachCageAura(cageModel: Model, gradeId: number): () -> ()
	if typeof(cageModel) ~= "Instance" or not cageModel:IsA("Model") then
		return function() end
	end
	local safeGrade = tonumber(string.match(VfxContractRules.resolveCageAuraVfx(gradeId), "%d+$")) or 1
	detachAura(cageModel)
	if not buildAura(cageModel, safeGrade) then
		-- Remember the grade so a later settings refresh can bring the aura back when Reduced VFX is turned off.
		auras[cageModel] = {
			gradeId = safeGrade,
			instances = {},
			destroying = cageModel.Destroying:Connect(function()
				detachAura(cageModel)
			end),
		}
	end
	return function()
		detachAura(cageModel)
	end
end

local function rgbColor(color: VfxContractRules.RgbColor): Color3
	return Color3.fromRGB(color.r, color.g, color.b)
end

local function countActiveFlashes(): number
	local total = 0
	for _, state in flashes do
		if state.highlight.Enabled then
			total += 1
		end
	end
	return total
end

local function disableFlash(state: FlashState)
	state.highlight.Enabled = false
end

local function destroyFlash(model: Model)
	local state = flashes[model]
	if state == nil then
		return
	end
	flashes[model] = nil
	if state.destroying ~= nil then
		state.destroying:Disconnect()
		state.destroying = nil
	end
	state.highlight:Destroy()
end

local function evictOldestFlash()
	local oldestModel: Model? = nil
	local oldestAt = math.huge
	for model, state in flashes do
		if state.highlight.Enabled and state.startedAt < oldestAt then
			oldestAt = state.startedAt
			oldestModel = model
		end
	end
	if oldestModel ~= nil then
		local state = flashes[oldestModel]
		if state ~= nil then
			state.token += 1
			disableFlash(state)
		end
	end
end

-- Applies a short client-local Highlight blink to a struck boss or field mob.
function VfxManager.flashModel(model: Model?, spec: VfxContractRules.HitFlashSpec)
	if model == nil or typeof(model) ~= "Instance" or not model:IsA("Model") or model.Parent == nil then
		return
	end
	if type(spec) ~= "table" or type(spec.durationSec) ~= "number" or spec.durationSec <= 0 then
		return
	end
	local state = flashes[model]
	if state == nil then
		local highlight = Instance.new("Highlight")
		highlight.Name = "WildHunterHitFlash"
		highlight.Enabled = false
		highlight.Parent = getRuntimeFolder()
		state = {
			highlight = highlight,
			token = 0,
			startedAt = 0,
			destroying = model.Destroying:Connect(function()
				destroyFlash(model)
			end),
		}
		flashes[model] = state
	end
	if not state.highlight.Enabled and countActiveFlashes() >= MAX_ACTIVE_FLASHES then
		evictOldestFlash()
	end
	state.token += 1
	local token = state.token
	state.startedAt = os.clock()
	local highlight = state.highlight
	highlight.Adornee = model
	highlight.FillColor = rgbColor(spec.color)
	highlight.OutlineColor = highlight.FillColor
	local durationSec = spec.durationSec
	if model:GetAttribute("IsBoss") == true or model:HasTag("BossArenaModel") or model.Name == "Boss_AshWyvern" then
		-- Bosses get a rim flash so their pose stays readable under rapid hits.
		local bossSpec =
			TelegraphVisualRules.resolveBossHighlightSpec("HitFlash", ClientSettingsStore.get().reducedVfx == true)
		highlight.FillTransparency = math.max(0.85, bossSpec.fillTransparency)
		highlight.OutlineTransparency = bossSpec.outlineTransparency
		durationSec = math.min(durationSec, bossSpec.durationSec)
	else
		highlight.FillTransparency = spec.fillTransparency
		highlight.OutlineTransparency = math.min(0.6, spec.fillTransparency * 0.25)
	end
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = true
	highlight.Parent = getRuntimeFolder()
	task.delay(durationSec, function()
		local current = flashes[model]
		if current ~= nil and current.token == token then
			current.highlight.Enabled = false
		end
	end)
end

local function slashBeamTransparency(segmentIndex: number, startValue: number, progress: number): NumberSequence
	local fade = if progress <= 0.5 then 0 else (progress - 0.5) * 2
	local body = startValue + (1 - startValue) * fade
	if segmentIndex == 1 then
		return NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.28, body),
			NumberSequenceKeypoint.new(1, body),
		})
	end
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, body),
		NumberSequenceKeypoint.new(0.72, body),
		NumberSequenceKeypoint.new(1, 1),
	})
end

local function placeArcAttachments(attachments: { Attachment }, radius: number, halfArc: number)
	local last = #attachments
	for index, attachment in attachments do
		local t = if last <= 1 then 0.5 else (index - 1) / (last - 1)
		local angle = -halfArc + t * (halfArc * 2)
		local pos = Vector3.new(math.sin(angle) * radius, 0, -math.cos(angle) * radius)
		local tangent = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local radial = Vector3.new(math.sin(angle), 0, -math.cos(angle))
		attachment.CFrame = CFrame.fromMatrix(pos, tangent, radial)
	end
end

-- Spawns a multi-layer curved Beam crescent slash that sweeps, expands, and fades.
function VfxManager.playSlashArc(originCf: CFrame, spec: VfxContractRules.SlashArcSpec)
	if typeof(originCf) ~= "CFrame" or not finiteVector(originCf.Position) or type(spec) ~= "table" then
		return
	end
	local budget = currentBudget()
	if not spec.essential and not budget.allowNonEssential then
		return
	end
	if activeCount >= budget.maxConcurrentBursts then
		return
	end
	local durationSec = if type(spec.durationSec) == "number" and spec.durationSec > 0 then spec.durationSec else 0.2
	local radiusStuds = if type(spec.radiusStuds) == "number" and spec.radiusStuds > 0 then spec.radiusStuds else 7.2
	local ribbonWidth = if type(spec.ribbonWidthStuds) == "number" and spec.ribbonWidthStuds > 0
		then spec.ribbonWidthStuds
		else 2.4
	local sparkCount = if type(spec.sparkCount) == "number" then math.max(0, math.floor(spec.sparkCount)) else 0
	local sweepDeg = if type(spec.sweepDeg) == "number" then spec.sweepDeg else 42
	local tiltDeg = if type(spec.tiltDeg) == "number" then spec.tiltDeg else 0
	local arcAngleDeg = if type(spec.arcAngleDeg) == "number" and spec.arcAngleDeg > 0 then spec.arcAngleDeg else 95
	local auraColor = if type(spec.color) == "table" then rgbColor(spec.color) else WHITE
	local coreColor = if type(spec.coreColor) == "table" then rgbColor(spec.coreColor) else WHITE
	local sweepRad = math.rad(sweepDeg)
	local tiltRad = math.rad(tiltDeg)
	local halfArc = math.rad(arcAngleDeg * 0.5)
	local sweepStart = -sweepRad * 0.45
	local sweepEnd = sweepRad * 0.55
	local folder = getRuntimeFolder()

	local carrier = Instance.new("Part")
	carrier.Name = "SlashArcCarrier"
	carrier.Size = Vector3.new(0.2, 0.2, 0.2)
	carrier.Transparency = 1
	configureInertPart(carrier)
	carrier.CFrame = originCf * CFrame.Angles(0, sweepStart, 0) * CFrame.Angles(0, 0, tiltRad)
	carrier.Parent = folder

	local attachments: { Attachment } = {}
	for index = 1, ARC_ATTACHMENTS do
		local attachment = Instance.new("Attachment")
		attachment.Name = "SlashArcAtt" .. tostring(index)
		attachment.Parent = carrier
		table.insert(attachments, attachment)
	end
	local startRadius = radiusStuds * 0.88
	placeArcAttachments(attachments, startRadius, halfArc)

	local slice = (halfArc * 2) / (ARC_ATTACHMENTS - 1)
	local curve = (4 / 3) * startRadius * math.tan(slice * 0.25)
	local auraBeams: { Beam } = {}
	local coreBeams: { Beam } = {}
	local auraWidth0: { number } = {}
	local auraWidth1: { number } = {}
	for index = 1, ARC_ATTACHMENTS - 1 do
		local w0 = if index == 1 then 0.06 else ribbonWidth
		local w1 = if index == 1 then ribbonWidth else 0.06
		auraWidth0[index] = w0
		auraWidth1[index] = w1

		local aura = Instance.new("Beam")
		aura.Name = "AuraBeam"
		aura.Attachment0 = attachments[index]
		aura.Attachment1 = attachments[index + 1]
		aura.Width0 = w0
		aura.Width1 = w1
		aura.Color = ColorSequence.new(auraColor)
		aura.Transparency = slashBeamTransparency(index, 0.18, 0)
		aura.LightEmission = 0.9
		aura.LightInfluence = 0
		aura.Segments = 14
		aura.FaceCamera = false
		aura.CurveSize0 = curve
		aura.CurveSize1 = curve
		aura.Parent = carrier
		table.insert(auraBeams, aura)

		local core = Instance.new("Beam")
		core.Name = "CoreBeam"
		core.Attachment0 = attachments[index]
		core.Attachment1 = attachments[index + 1]
		core.Width0 = 0.38 * w0
		core.Width1 = 0.38 * w1
		core.Color = ColorSequence.new(coreColor)
		core.Transparency = slashBeamTransparency(index, 0.05, 0)
		core.LightEmission = 1
		core.LightInfluence = 0
		core.Segments = 14
		core.FaceCamera = false
		core.CurveSize0 = curve
		core.CurveSize1 = curve
		core.Parent = carrier
		table.insert(coreBeams, core)
	end

	local leadingIndex = if sweepDeg >= 0 then ARC_ATTACHMENTS else 1
	local sparkCarrier: Part? = nil
	if sparkCount > 0 then
		local scaledSparks = math.max(1, math.floor(sparkCount * budget.burstScale + 0.5))
		local part = takeFromPool(emitterPool, makeCarrier)
		local emitter = part:FindFirstChildOfClass("ParticleEmitter")
		if emitter ~= nil then
			part.CFrame = attachments[leadingIndex].WorldCFrame
			emitter.Color = ColorSequence.new(auraColor)
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.22),
				NumberSequenceKeypoint.new(1, 0.02),
			})
			emitter.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.05),
				NumberSequenceKeypoint.new(1, 1),
			})
			emitter.Lifetime = lifetimeRange(durationSec)
			emitter.Speed = NumberRange.new(12, 24)
			emitter.Squash = NumberSequence.new(0.8)
			emitter.SpreadAngle = Vector2.new(14, 14)
			emitter.EmissionDirection = Enum.NormalId.Right
			emitter.LightEmission = 0.95
			emitter.Rate = 0
			emitter.Enabled = false
			part.Parent = folder
			emitter:Emit(scaledSparks)
			sparkCarrier = part
		else
			part:Destroy()
		end
	end

	local shockRing: Part? = nil
	local shockTween: Tween? = nil
	local emberCarrier: Part? = nil
	if spec.hasShockwave == true then
		local ring = takeFromPool(ringPool, makeRing)
		local diameter = math.max(2.4, radiusStuds * 0.95)
		ring.Color = auraColor
		ring.Transparency = 0.28
		ring.Size = Vector3.new(0.12, diameter * 0.22, diameter * 0.22)
		ring.CFrame = originCf * CFrame.new(0, -1.0, -radiusStuds * 0.45) * CFrame.Angles(0, 0, math.pi / 2)
		ring.Parent = folder
		shockRing = ring
		local created = TweenService:Create(
			ring,
			TweenInfo.new(math.max(0.12, durationSec), Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.12, diameter, diameter), Transparency = 1 }
		)
		shockTween = created
		created:Play()

		local ember = takeFromPool(emitterPool, makeCarrier)
		local emberEmitter = ember:FindFirstChildOfClass("ParticleEmitter")
		if emberEmitter ~= nil then
			ember.CFrame = originCf * CFrame.new(0, -0.6, -radiusStuds * 0.45)
			emberEmitter.Color = ColorSequence.new(auraColor)
			emberEmitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.28),
				NumberSequenceKeypoint.new(1, 0),
			})
			emberEmitter.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1),
				NumberSequenceKeypoint.new(1, 1),
			})
			emberEmitter.Lifetime = lifetimeRange(durationSec)
			emberEmitter.Speed = NumberRange.new(8, 16)
			emberEmitter.Acceleration = Vector3.new(0, 10, 0)
			emberEmitter.EmissionDirection = Enum.NormalId.Top
			emberEmitter.SpreadAngle = Vector2.new(40, 40)
			emberEmitter.Squash = NumberSequence.new(0.35)
			emberEmitter.LightEmission = 0.9
			emberEmitter.Rate = 0
			emberEmitter.Enabled = false
			ember.Parent = folder
			emberEmitter:Emit(math.max(4, math.floor(10 * budget.burstScale + 0.5)))
			emberCarrier = ember
		else
			ember:Destroy()
		end
	end

	local startedAt = os.clock()
	local connection: RBXScriptConnection? = nil
	local burst: Burst
	burst = {
		done = false,
		release = function()
			if connection ~= nil then
				connection:Disconnect()
				connection = nil
			end
			if shockTween ~= nil then
				shockTween:Cancel()
				shockTween:Destroy()
				shockTween = nil
			end
			if sparkCarrier ~= nil then
				returnToPool(emitterPool, sparkCarrier)
				sparkCarrier = nil
			end
			if emberCarrier ~= nil then
				returnToPool(emitterPool, emberCarrier)
				emberCarrier = nil
			end
			if shockRing ~= nil then
				returnToPool(ringPool, shockRing)
				shockRing = nil
			end
			carrier:Destroy()
		end,
	}
	registerBurst(burst, durationSec)
	connection = RunService.Heartbeat:Connect(function()
		if burst.done then
			return
		end
		local progress = math.clamp((os.clock() - startedAt) / durationSec, 0, 1)
		local eased = 1 - (1 - progress) ^ 3
		local sweep = sweepStart + (sweepEnd - sweepStart) * eased
		local radius = radiusStuds * (0.88 + (1.14 - 0.88) * eased)
		local widthScale = 1 + (0.25 - 1) * eased
		carrier.CFrame = originCf * CFrame.Angles(0, sweep, 0) * CFrame.Angles(0, 0, tiltRad)
		placeArcAttachments(attachments, radius, halfArc)
		local liveCurve = (4 / 3) * radius * math.tan(slice * 0.25)
		for index, aura in auraBeams do
			aura.Width0 = auraWidth0[index] * widthScale
			aura.Width1 = auraWidth1[index] * widthScale
			aura.Transparency = slashBeamTransparency(index, 0.18, progress)
			aura.CurveSize0 = liveCurve
			aura.CurveSize1 = liveCurve
		end
		for index, core in coreBeams do
			core.Width0 = 0.38 * auraWidth0[index] * widthScale
			core.Width1 = 0.38 * auraWidth1[index] * widthScale
			core.Transparency = slashBeamTransparency(index, 0.05, progress)
			core.CurveSize0 = liveCurve
			core.CurveSize1 = liveCurve
		end
		if sparkCarrier ~= nil then
			sparkCarrier.CFrame = attachments[leadingIndex].WorldCFrame
		end
		if progress >= 1 then
			finishBurst(burst)
		end
	end)
end

-- Expanding charge-stage ring plus upward burst sparks, reusing the whitebox pools.
function VfxManager.playChargePulse(origin: Vector3, spec: VfxContractRules.ChargePulseSpec)
	if typeof(origin) ~= "Vector3" or not finiteVector(origin) or type(spec) ~= "table" then
		return
	end
	local budget = currentBudget()
	if not spec.essential and not budget.allowNonEssential then
		return
	end
	if activeCount >= budget.maxConcurrentBursts then
		return
	end
	local color = rgbColor(spec.color)
	local durationSec = if type(spec.durationSec) == "number" and spec.durationSec > 0 then spec.durationSec else 0.28
	local sparkCount = if type(spec.sparkCount) == "number" then math.max(0, math.floor(spec.sparkCount)) else 0
	local diameter = if type(spec.ringDiameter) == "number" and spec.ringDiameter > 0 then spec.ringDiameter else 5.5
	local folder = getRuntimeFolder()
	local cframe = CFrame.new(origin)

	local carrier = takeFromPool(emitterPool, makeCarrier)
	local emitter = carrier:FindFirstChildOfClass("ParticleEmitter")
	if emitter == nil then
		carrier:Destroy()
		return
	end
	carrier.CFrame = cframe
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = lifetimeRange(durationSec)
	emitter.Speed = NumberRange.new(8, 16)
	emitter.Acceleration = Vector3.new(0, 6, 0)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.SpreadAngle = Vector2.new(55, 55)
	emitter.Rate = 0
	emitter.Enabled = false
	carrier.Parent = folder
	if sparkCount > 0 then
		emitter:Emit(sparkCount)
	end

	local ring = takeFromPool(ringPool, makeRing)
	ring.Color = color
	ring.Transparency = 0.35
	ring.Size = Vector3.new(0.15, diameter * 0.2, diameter * 0.2)
	ring.CFrame = cframe * CFrame.Angles(0, 0, math.pi / 2)
	ring.Parent = folder
	local tween = TweenService:Create(
		ring,
		TweenInfo.new(math.max(0.1, durationSec), Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.15, diameter, diameter), Transparency = 1 }
	)
	tween:Play()

	local burst: Burst
	burst = {
		done = false,
		release = function()
			tween:Cancel()
			tween:Destroy()
			returnToPool(emitterPool, carrier)
			returnToPool(ringPool, ring)
		end,
	}
	registerBurst(burst, durationSec)
end

local function characterAuraHost(character: Model): BasePart?
	local torso = character:FindFirstChild("UpperTorso")
	if torso ~= nil and torso:IsA("BasePart") then
		return torso
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function detachCharacterAura(character: Model)
	local state = characterAuras[character]
	if state == nil then
		return
	end
	characterAuras[character] = nil
	if state.destroying ~= nil then
		state.destroying:Disconnect()
		state.destroying = nil
	end
	destroyAll(state.instances)
end

local function weldAuraClone(clone: Instance, host: BasePart)
	if clone:IsA("Model") then
		clone:PivotTo(host.CFrame)
		local primary = clone.PrimaryPart or clone:FindFirstChildWhichIsA("BasePart", true)
		if primary ~= nil then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = host
			weld.Part1 = primary
			weld.Parent = primary
			primary.Anchored = false
			primary.CanCollide = false
			primary.Massless = true
		end
	elseif clone:IsA("BasePart") then
		clone.CFrame = host.CFrame
		clone.Anchored = false
		clone.CanCollide = false
		clone.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = host
		weld.Part1 = clone
		weld.Parent = clone
	end
end

local function buildCharacterAura(character: Model, spec: VfxContractRules.CharacterAuraSpec): boolean
	local host = characterAuraHost(character)
	if host == nil then
		return false
	end
	local created: { Instance } = {}
	local prefab = findPrefab(spec.vfxName)
	if prefab ~= nil then
		local clone = prefab:Clone()
		weldAuraClone(clone, host)
		clone.Parent = character
		table.insert(created, clone)
	else
		local color = rgbColor(spec.primaryColor)
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "CombatOverdriveAuraEmitter"
		emitter.Color = ColorSequence.new(color)
		emitter.LightEmission = 0.65
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1.1) })
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(0.35, 0.7)
		emitter.Speed = NumberRange.new(1.4, 3.2)
		emitter.SpreadAngle = Vector2.new(40, 40)
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.Rate = spec.particleRate
		emitter.Parent = host
		table.insert(created, emitter)
		local light = Instance.new("PointLight")
		light.Name = "CombatOverdriveAuraLight"
		light.Color = color
		light.Brightness = 1.1
		light.Range = 8
		light.Parent = host
		table.insert(created, light)
		local highlight = Instance.new("Highlight")
		highlight.Name = "CombatOverdriveAura"
		highlight.Adornee = character
		highlight.FillColor = color
		highlight.OutlineColor = rgbColor(spec.rimColor)
		highlight.FillTransparency = spec.fillTransparency
		highlight.OutlineTransparency = 0.15
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Parent = character
		table.insert(created, highlight)
	end
	characterAuras[character] = {
		vfxName = spec.vfxName,
		instances = created,
		destroying = character.Destroying:Connect(function()
			detachCharacterAura(character)
		end),
	}
	return true
end

-- Attaches or clears a Full-Charge overdrive body aura. Same vfxName is a no-op.
function VfxManager.setCharacterAura(character: Model, vfxName: string?)
	if typeof(character) ~= "Instance" or not character:IsA("Model") then
		return
	end
	if vfxName == nil or vfxName == "" then
		detachCharacterAura(character)
		return
	end
	local spec = VfxContractRules.resolveCharacterAuraSpec(vfxName, ClientSettingsStore.get().reducedVfx)
	if spec == nil then
		detachCharacterAura(character)
		return
	end
	local existing = characterAuras[character]
	if existing ~= nil and existing.vfxName == spec.vfxName and character.Parent ~= nil then
		return
	end
	detachCharacterAura(character)
	if character.Parent == nil then
		return
	end
	buildCharacterAura(character, spec)
end

type CompanionAuraState = {
	gradeId: number,
	attachment: Attachment,
	steam: ParticleEmitter,
	sparks: ParticleEmitter?,
	bodyScale: number,
	depthOffset: number,
	visible: boolean,
	destroying: RBXScriptConnection?,
}

local companionAuras: { [Model]: CompanionAuraState } = {}

local function noopCleanup() end

local function companionAuraHost(visual: Model): (BasePart?, boolean)
	local torso = visual:FindFirstChild("UpperTorso", true)
	if torso ~= nil and torso:IsA("BasePart") then
		return torso, true
	end
	return visual.PrimaryPart or visual:FindFirstChildWhichIsA("BasePart", true), false
end

local function makePumpingSparks(state: CompanionAuraState, spec: CompanionGradeVisualRules.PumpingAuraSpec)
	local scale = state.bodyScale * spec.sizeScale
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "PumpingSparks"
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(rgbColor(spec.accentColor), rgbColor(spec.primaryColor))
	sparks.LightEmission = 0.9
	sparks.LightInfluence = 0
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45 * scale),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.Lifetime = NumberRange.new(0.5, 0.9)
	sparks.Speed = NumberRange.new(3 * state.bodyScale, 5.5 * state.bodyScale)
	sparks.SpreadAngle = Vector2.new(55, 55)
	sparks.Acceleration = Vector3.new(0, 2 * state.bodyScale, 0)
	sparks.Drag = 1.5
	sparks.ZOffset = state.depthOffset
	sparks.Rate = spec.sparkRate
	sparks.Enabled = state.visible
	sparks.Parent = state.attachment
	return sparks
end

local function applyCompanionAuraRates(state: CompanionAuraState, spec: CompanionGradeVisualRules.PumpingAuraSpec)
	state.steam.Rate = spec.steamRate
	state.steam.Enabled = state.visible
	local sparks = state.sparks
	if spec.sparkRate > 0 then
		if sparks == nil then
			state.sparks = makePumpingSparks(state, spec)
		else
			sparks.Rate = spec.sparkRate
			sparks.Enabled = state.visible
		end
	elseif sparks ~= nil then
		state.sparks = nil
		sparks:Destroy()
	end
end

function VfxManager.detachCompanionGradeAura(visual: Model)
	local state = companionAuras[visual]
	if state == nil then
		return
	end
	companionAuras[visual] = nil
	if state.destroying ~= nil then
		state.destroying:Disconnect()
		state.destroying = nil
	end
	state.attachment:Destroy()
end

-- Attaches rising heat steam (and embers on higher grades) to a tamed companion. Replaces any previous aura.
function VfxManager.attachCompanionGradeAura(visual: Model, gradeId: number): () -> ()
	if typeof(visual) ~= "Instance" or not visual:IsA("Model") then
		return noopCleanup
	end
	VfxManager.detachCompanionGradeAura(visual)
	local spec = CompanionGradeVisualRules.getPumpingAura(gradeId, ClientSettingsStore.get().reducedVfx)
	if not spec.enabled then
		return noopCleanup
	end
	local host, isTorso = companionAuraHost(visual)
	if host == nil then
		return noopCleanup
	end

	local boxCf, boxSize = host.CFrame, host.Size
	local ok, measuredCf, measuredSize = pcall(visual.GetBoundingBox, visual)
	if ok and typeof(measuredCf) == "CFrame" and typeof(measuredSize) == "Vector3" then
		boxCf, boxSize = measuredCf, measuredSize
	end
	local bodyHeight = math.max(1, boxSize.Y)
	local bodyScale = math.clamp(bodyHeight / 5.5, 0.7, 3)
	local chest = if isTorso
		then host.Position + Vector3.new(0, host.Size.Y * 0.2, 0)
		else boxCf.Position + Vector3.new(0, bodyHeight * 0.15, 0)
	-- Emitters sit inside the body, so pull particles toward the camera to keep them visible.
	local depthOffset = math.clamp(math.min(boxSize.X, boxSize.Z) * 0.4, 0.5, 3)

	local attachment = Instance.new("Attachment")
	attachment.Name = "CompanionGradeAuraAttachment"
	attachment.CFrame = host.CFrame:ToObjectSpace(CFrame.new(chest))
	attachment.Parent = host

	local scale = bodyScale * spec.sizeScale
	local steam = Instance.new("ParticleEmitter")
	steam.Name = "PumpingSteam"
	steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
	steam.Color = ColorSequence.new(rgbColor(spec.primaryColor), rgbColor(spec.accentColor))
	steam.LightEmission = spec.lightEmission
	steam.LightInfluence = 0.3
	steam.EmissionDirection = Enum.NormalId.Top
	steam.Speed = NumberRange.new(1.2, 2.8)
	steam.Lifetime = NumberRange.new(0.7, 1.2)
	steam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	steam.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.0 * scale),
		NumberSequenceKeypoint.new(1, 2.4 * scale),
	})
	steam.SpreadAngle = Vector2.new(50, 50)
	steam.Acceleration = Vector3.new(0, 1.5 * bodyScale, 0)
	steam.Rotation = NumberRange.new(0, 360)
	steam.RotSpeed = NumberRange.new(-30, 30)
	steam.ZOffset = depthOffset
	steam.Parent = attachment

	local state: CompanionAuraState = {
		gradeId = spec.gradeId,
		attachment = attachment,
		steam = steam,
		sparks = nil,
		bodyScale = bodyScale,
		depthOffset = depthOffset,
		visible = true,
		destroying = nil,
	}
	applyCompanionAuraRates(state, spec)
	state.destroying = visual.Destroying:Connect(function()
		VfxManager.detachCompanionGradeAura(visual)
	end)
	companionAuras[visual] = state
	return function()
		if companionAuras[visual] == state then
			VfxManager.detachCompanionGradeAura(visual)
		end
	end
end

-- Pauses or resumes a companion's aura emitters (distance culling, concealed companions).
function VfxManager.setCompanionGradeAuraVisible(visual: Model, visible: boolean)
	local state = companionAuras[visual]
	if state == nil or state.visible == visible then
		return
	end
	state.visible = visible
	state.steam.Enabled = visible
	if not visible then
		state.steam:Clear()
	end
	local sparks = state.sparks
	if sparks ~= nil then
		sparks.Enabled = visible
		if not visible then
			sparks:Clear()
		end
	end
end

export type PoofCloudHandle = {
	fadeOut: (durationSec: number?) -> (),
	destroy: () -> (),
}

-- Item 10: Upward rising ring + perimeter particles + energy pillars for Training Dummy Lv.3..30.
-- Spawns at `groundCenter` around a circle 2.4 studs wider in diameter than `baseRingDiameter`.
function VfxManager.playDummyTierRingBurst(groundCenter: Vector3, baseRingDiameter: number, dummyLevel: number)
	if not finiteVector(groundCenter) then
		return
	end
	local reduced = ClientSettingsStore.get().reducedVfx
	local spec = VfxContractRules.resolveDummyTierRingSpec(dummyLevel, baseRingDiameter, reduced)
	if spec == nil then
		return
	end
	local budget = currentBudget()
	local now = os.clock()
	if
		VfxContractRules.shouldThrottleSpawn(
			activeCount,
			budget.maxConcurrentBursts,
			lastSpawnAt["DummyTierRing"],
			now,
			spec.minCooldownSec
		)
	then
		return
	end
	lastSpawnAt["DummyTierRing"] = now

	local folder = getRuntimeFolder()
	local primary = rgbColor(spec.primaryColor)
	local secondary = rgbColor(spec.secondaryColor)
	local radius = spec.ringDiameterStuds * 0.5
	local created: { Instance } = {}

	-- Build perimeter ring segments around radius R = (D + 2.4) / 2 so it forms an open glowing halo.
	local segCount = math.clamp(spec.emitterPoints, 6, 18)
	local segArcLen = (2 * math.pi * radius) / segCount * 1.08
	local ringHost = Instance.new("Model")
	ringHost.Name = "DummyTierRingVfx"
	ringHost.Parent = folder
	table.insert(created, ringHost)

	local function spawnRingBand(yStart: number, riseDist: number, thickness: number, color: Color3, duration: number)
		for i = 1, segCount do
			local angle = (i - 1) * (2 * math.pi / segCount)
			local cosA = math.cos(angle)
			local sinA = math.sin(angle)
			local seg = Instance.new("Part")
			seg.Name = "RingSeg"
			configureInertPart(seg)
			seg.Material = Enum.Material.Neon
			seg.Color = color
			seg.Transparency = 0.18
			seg.Size = Vector3.new(segArcLen, thickness, thickness)
			local pos0 = groundCenter + Vector3.new(cosA * radius, yStart, sinA * radius)
			local cf0 = CFrame.lookAt(pos0, groundCenter + Vector3.new(0, yStart, 0))
			seg.CFrame = cf0
			seg.Parent = ringHost
			TweenService:Create(seg, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				CFrame = cf0 + Vector3.new(0, riseDist, 0),
				Transparency = 1,
				Size = Vector3.new(segArcLen * 1.06, thickness * 0.45, thickness * 0.45),
			}):Play()
		end
	end

	spawnRingBand(0.18, spec.riseHeightStuds, spec.ringThicknessStuds, primary, spec.durationSec)
	if spec.hasDoubleRing then
		spawnRingBand(
			0.55,
			spec.riseHeightStuds * 0.72,
			spec.ringThicknessStuds * 0.75,
			secondary,
			spec.durationSec * 0.85
		)
	end

	-- Rising perimeter particles emitted straight upward along the outer circle.
	local perEmitterCount = math.max(1, math.floor(spec.particleCount / segCount + 0.5))
	local particleHost = Instance.new("Part")
	particleHost.Name = "DummyTierParticles"
	configureInertPart(particleHost)
	particleHost.Transparency = 1
	particleHost.Size = Vector3.new(0.2, 0.2, 0.2)
	particleHost.CFrame = CFrame.new(groundCenter)
	particleHost.Parent = ringHost
	for i = 1, segCount do
		local angle = (i - 1) * (2 * math.pi / segCount)
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(math.cos(angle) * radius, 0.15, math.sin(angle) * radius)
		att.Parent = particleHost
		local emitter = Instance.new("ParticleEmitter")
		emitter.Color = ColorSequence.new(primary, secondary)
		emitter.LightEmission = 0.85
		emitter.Lifetime = NumberRange.new(spec.durationSec * 0.65, spec.durationSec)
		emitter.Speed = NumberRange.new(spec.riseHeightStuds * 1.15, spec.riseHeightStuds * 1.65)
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.SpreadAngle = Vector2.new(8, 8)
		emitter.Acceleration = Vector3.new(0, 8, 0)
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, (0.28 + spec.intensity * 0.42) * 1.2),
			NumberSequenceKeypoint.new(0.6, (0.42 + spec.intensity * 0.55) * 1.2),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.75, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Rate = 0
		emitter.Parent = att
		emitter:Emit(perEmitterCount)
	end

	-- Rising vertical energy pillars on higher dummy tiers (Lv.5..30).
	if spec.pillarCount > 0 then
		local pillarHeight = spec.riseHeightStuds * 0.85
		local pillarWidth = (0.2 + spec.intensity * 0.28) * 1.2
		for i = 1, spec.pillarCount do
			local angle = (i - 1) * (2 * math.pi / spec.pillarCount) + math.pi / spec.pillarCount
			local pillar = Instance.new("Part")
			pillar.Name = "TierPillar"
			configureInertPart(pillar)
			pillar.Shape = Enum.PartType.Cylinder
			pillar.Material = Enum.Material.Neon
			pillar.Color = if i % 2 == 0 then secondary else primary
			pillar.Transparency = 0.25
			local px = groundCenter.X + math.cos(angle) * radius
			local pz = groundCenter.Z + math.sin(angle) * radius
			pillar.Size = Vector3.new(0.4, pillarWidth, pillarWidth)
			pillar.CFrame = CFrame.new(px, groundCenter.Y + 0.2, pz) * CFrame.Angles(0, 0, math.rad(90))
			pillar.Parent = ringHost
			TweenService
				:Create(
					pillar,
					TweenInfo.new(spec.durationSec * 0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{
						Size = Vector3.new(pillarHeight, pillarWidth * 0.45, pillarWidth * 0.45),
						CFrame = CFrame.new(px, groundCenter.Y + pillarHeight * 0.65, pz)
							* CFrame.Angles(0, 0, math.rad(90)),
						Transparency = 1,
					}
				)
				:Play()
		end
	end

	local burst: Burst = {
		done = false,
		release = function()
			for _, inst in created do
				if inst.Parent ~= nil then
					inst:Destroy()
				end
			end
		end,
	}
	activeBursts[burst] = true
	activeCount += 1
	task.delay(spec.durationSec + 0.3, function()
		finishBurst(burst)
	end)
end

-- Items 6, 7, 11: Persistent "Poof!" smoke cloud that stays visible while assets load and smoothly fades out on command.
function VfxManager.spawnPoofCloud(
	center: Vector3,
	radiusStuds: number,
	color: Color3?,
	multiPoints: { Vector3 }?
): PoofCloudHandle
	local reduced = ClientSettingsStore.get().reducedVfx
	local cloudColor = color or Color3.fromRGB(246, 242, 234)
	local folder = getRuntimeFolder()
	local host = Instance.new("Folder")
	host.Name = "PoofCloudVfx"
	host.Parent = folder

	local points: { Vector3 } = if multiPoints ~= nil and #multiPoints > 0 then multiPoints else { center }
	local puffsPerPoint = if reduced then 3 else (if #points > 1 then 4 else 7)
	local puffParts: { BasePart } = {}
	local emitters: { ParticleEmitter } = {}
	local cleanedUp = false

	for pIdx, origin in points do
		if finiteVector(origin) then
			local baseR = math.max(1.2, radiusStuds)
			for i = 1, puffsPerPoint do
				local angle = ((i - 1) / puffsPerPoint) * math.pi * 2 + pIdx * 0.7
				local radial = if i == 1 then 0 else baseR * (0.35 + ((i % 3) * 0.22))
				local lift = baseR * (0.25 + ((i % 2) * 0.35))
				local targetDiam = baseR * (0.85 + ((i % 3) * 0.22))
				local puff = Instance.new("Part")
				puff.Name = "PoofPuff"
				configureInertPart(puff)
				puff.Shape = Enum.PartType.Ball
				puff.Material = Enum.Material.SmoothPlastic
				puff.Color = cloudColor
				puff.Transparency = 0.08
				local targetPos = origin + Vector3.new(math.cos(angle) * radial, lift, math.sin(angle) * radial)
				puff.Size = Vector3.new(0.25, 0.25, 0.25)
				puff.CFrame = CFrame.new(origin + Vector3.new(0, baseR * 0.2, 0))
				puff.Parent = host
				table.insert(puffParts, puff)

				TweenService:Create(puff, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Size = Vector3.new(targetDiam, targetDiam, targetDiam),
					CFrame = CFrame.new(targetPos),
					Transparency = 0.14,
				}):Play()
			end

			local sparkHost = Instance.new("Part")
			sparkHost.Name = "PoofSparks"
			configureInertPart(sparkHost)
			sparkHost.Transparency = 1
			sparkHost.Size = Vector3.new(0.2, 0.2, 0.2)
			sparkHost.CFrame = CFrame.new(origin + Vector3.new(0, baseR * 0.35, 0))
			sparkHost.Parent = host
			local emitter = Instance.new("ParticleEmitter")
			emitter.Color = ColorSequence.new(cloudColor, Color3.fromRGB(255, 240, 170))
			emitter.LightEmission = 0.45
			emitter.Lifetime = NumberRange.new(0.35, 0.65)
			emitter.Speed = NumberRange.new(baseR * 1.4, baseR * 2.8)
			emitter.SpreadAngle = Vector2.new(180, 180)
			emitter.Drag = 3.5
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, math.clamp(baseR * 0.35, 0.5, 2.2)),
				NumberSequenceKeypoint.new(1, 0),
			})
			emitter.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1),
				NumberSequenceKeypoint.new(1, 1),
			})
			emitter.Rate = 0
			emitter.Parent = sparkHost
			emitter:Emit(if reduced then 5 else (if #points > 1 then 8 else 16))
			table.insert(emitters, emitter)
		end
	end

	local function destroyCloud()
		if cleanedUp then
			return
		end
		cleanedUp = true
		if host.Parent ~= nil then
			host:Destroy()
		end
	end

	local function fadeOut(durationSec: number?)
		if cleanedUp then
			return
		end
		local dur = if type(durationSec) == "number" and durationSec > 0 then durationSec else 0.42
		for _, puff in puffParts do
			if puff.Parent ~= nil then
				TweenService:Create(puff, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Size = puff.Size * 1.35,
					CFrame = puff.CFrame + Vector3.new(0, 1.4, 0),
					Transparency = 1,
				}):Play()
			end
		end
		for _, emitter in emitters do
			if emitter.Parent ~= nil then
				emitter.Enabled = false
			end
		end
		task.delay(dur + 0.15, destroyCloud)
	end

	-- Safety timeout so an orphaned cloud can never linger forever.
	task.delay(6.0, destroyCloud)

	return {
		fadeOut = fadeOut,
		destroy = destroyCloud,
	}
end

local FENCE_POOF_TONES = {
	Color3.fromRGB(255, 252, 244),
	Color3.fromRGB(242, 238, 228),
	Color3.fromRGB(224, 222, 218),
}

function VfxManager.spawnFenceUpgradePoof(
	pivot: CFrame,
	halfX: number,
	halfZ: number,
	wallHeight: number,
	accentColor: Color3?
): PoofCloudHandle
	local reduced = ClientSettingsStore.get().reducedVfx
	local plan = PenWorldRules.buildFencePoofPlan(halfX, halfZ, wallHeight, reduced)
	local accent = accentColor or FENCE_POOF_TONES[1]
	local runtime = getRuntimeFolder()
	local host = Instance.new("Folder")
	host.Name = "FenceUpgradePoofVfx"
	host.Parent = runtime

	local puffParts: { BasePart } = {}
	local cleanedUp = false
	for _, node in plan.nodes do
		local tone = FENCE_POOF_TONES[node.toneIndex] or FENCE_POOF_TONES[1]
		local puff = Instance.new("Part")
		puff.Name = "FencePoofPuff"
		puff.Shape = Enum.PartType.Ball
		puff.Material = Enum.Material.SmoothPlastic
		configureInertPart(puff)
		puff.Color = tone
		puff.CastShadow = false
		local diameter = node.diameter
		puff.Size = Vector3.new(diameter * 0.15, diameter * 0.15, diameter * 0.15)
		puff.Transparency = 0.35
		puff.CFrame = pivot * CFrame.new(node.x, node.y, node.z)
		puff.Parent = host
		table.insert(puffParts, puff)
		local delaySec = node.delaySec
		task.delay(delaySec, function()
			if puff.Parent == nil then
				return
			end
			TweenService:Create(puff, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Size = Vector3.new(diameter, diameter * 0.88, diameter),
				Transparency = 0.04,
			}):Play()
		end)
	end

	for _, origin in plan.emitterOrigins do
		local emitterHost = Instance.new("Part")
		emitterHost.Name = "FencePoofEmit"
		configureInertPart(emitterHost)
		emitterHost.Transparency = 1
		emitterHost.Size = Vector3.new(0.2, 0.2, 0.2)
		emitterHost.CFrame = pivot * CFrame.new(origin.x, origin.y, origin.z)
		emitterHost.Parent = host

		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "FenceSmoke"
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Color = ColorSequence.new(FENCE_POOF_TONES[2], FENCE_POOF_TONES[3])
		smoke.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 8),
			NumberSequenceKeypoint.new(0.3, 14),
			NumberSequenceKeypoint.new(1, 24),
		})
		smoke.Lifetime = NumberRange.new(0.9, 1.4)
		smoke.Speed = NumberRange.new(6, 14)
		smoke.EmissionDirection = Enum.NormalId.Top
		smoke.Drag = 2.5
		smoke.Acceleration = Vector3.new(0, 2.5, 0)
		smoke.SpreadAngle = Vector2.new(24, 24)
		smoke.Rate = 0
		smoke.Parent = emitterHost
		smoke:Emit(if reduced then 4 else 9)

		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "FenceSparks"
		sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparks.Color = ColorSequence.new(accent)
		sparks.LightEmission = 0.85
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.4),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Lifetime = NumberRange.new(0.45, 0.9)
		sparks.Speed = NumberRange.new(8, 16)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Rate = 0
		sparks.Parent = emitterHost
		sparks:Emit(if reduced then 3 else 6)
	end

	local shockwave = Instance.new("Part")
	shockwave.Name = "FenceShockwave"
	shockwave.Shape = Enum.PartType.Cylinder
	shockwave.Material = Enum.Material.Neon
	configureInertPart(shockwave)
	shockwave.Color = accent
	shockwave.Transparency = 0.2
	local startDiameter = plan.shockwaveDiameter * 0.25
	shockwave.Size = Vector3.new(0.18, startDiameter, startDiameter)
	shockwave.CFrame = pivot * CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, math.rad(90))
	shockwave.Parent = host
	TweenService:Create(shockwave, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.18, plan.shockwaveDiameter, plan.shockwaveDiameter),
		Transparency = 1,
	}):Play()

	local function destroyCloud()
		if cleanedUp then
			return
		end
		cleanedUp = true
		if host.Parent ~= nil then
			host:Destroy()
		end
	end

	local function fadeOut(durationSec: number?)
		if cleanedUp then
			return
		end
		local duration = if type(durationSec) == "number"
				and durationSec == durationSec
				and durationSec > 0
			then durationSec
			else 0.55
		for index, puff in puffParts do
			if puff.Parent ~= nil then
				local stagger = (index % 5) * 0.03
				task.delay(stagger, function()
					if puff.Parent == nil then
						return
					end
					local offset = puff.Position - pivot.Position
					local flat = Vector3.new(offset.X, 0, offset.Z)
					local outward = if flat.Magnitude > 0.1 then flat.Unit * (puff.Size.X * 0.12) else Vector3.zero
					TweenService
						:Create(puff, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
							Size = puff.Size * 1.28,
							CFrame = puff.CFrame + Vector3.new(0, 4.5, 0) + outward,
							Transparency = 1,
						})
						:Play()
				end)
			end
		end
		task.delay(duration + 0.25, destroyCloud)
	end

	task.delay(7.0, destroyCloud)
	return {
		fadeOut = fadeOut,
		destroy = destroyCloud,
	}
end

-- Re-applies Reduced VFX / input-mode budgets to live trails and cage auras.
function VfxManager.refreshSettings()
	cachedBudget = nil
	for model in table.clone(flashes) do
		destroyFlash(model)
	end
	local budget = currentBudget()
	if not budget.allowNonEssential then
		for character, state in table.clone(trails) do
			stopTrailState(character, state, true)
		end
	end
	for cageModel, state in table.clone(auras) do
		local gradeId = state.gradeId
		detachAura(cageModel)
		if cageModel.Parent ~= nil then
			if not buildAura(cageModel, gradeId) then
				auras[cageModel] = {
					gradeId = gradeId,
					instances = {},
					destroying = cageModel.Destroying:Connect(function()
						detachAura(cageModel)
					end),
				}
			end
		end
	end
	for character, state in table.clone(characterAuras) do
		local vfxName = state.vfxName
		detachCharacterAura(character)
		if character.Parent ~= nil then
			VfxManager.setCharacterAura(character, vfxName)
		end
	end
	local reduced = ClientSettingsStore.get().reducedVfx
	for _, state in companionAuras do
		applyCompanionAuraRates(state, CompanionGradeVisualRules.getPumpingAura(state.gradeId, reduced))
	end
end

-- Destroys every live burst, trail, and aura and empties the pools.
function VfxManager.cleanup()
	for burst in table.clone(activeBursts) do
		finishBurst(burst)
	end
	table.clear(activeBursts)
	activeCount = 0
	for character, state in table.clone(trails) do
		stopTrailState(character, state, true)
	end
	for cageModel in table.clone(auras) do
		detachAura(cageModel)
	end
	for character in table.clone(characterAuras) do
		detachCharacterAura(character)
	end
	for visual in table.clone(companionAuras) do
		VfxManager.detachCompanionGradeAura(visual)
	end
	for model in table.clone(flashes) do
		destroyFlash(model)
	end
	for _, part in emitterPool do
		part:Destroy()
	end
	for _, part in ringPool do
		part:Destroy()
	end
	table.clear(emitterPool)
	table.clear(ringPool)
	table.clear(lastSpawnAt)
	if runtimeFolder ~= nil then
		runtimeFolder:Destroy()
		runtimeFolder = nil
	end
	cachedBudget = nil
end

return VfxManager
