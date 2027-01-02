--!strict
-- Thin 1F idle runtime: PlayerStore, rate-limited IdleAction, plot prompts, and snapshot sync.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DataConfig = require(script.Parent.Parent.Core.DataConfig)
local PrefabRegistry = require(script.Parent.Parent.Core.PrefabRegistry)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local TableData = require(ReplicatedStorage.Core.TableData)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local CageCarryRules = require(ReplicatedStorage.Shared.Rules.CageCarryRules)
local LobbyLayoutRules = require(ReplicatedStorage.Shared.Rules.LobbyLayoutRules)
local EquipmentSlotUnlockRules = require(ReplicatedStorage.Shared.Rules.EquipmentSlotUnlockRules)
local HunterLevelRules = require(ReplicatedStorage.Shared.Rules.HunterLevelRules)
local MasteryRules = require(ReplicatedStorage.Shared.Rules.MasteryRules)
local MonetizationRules = require(ReplicatedStorage.Shared.Rules.MonetizationRules)
local PenIdleRules = require(ReplicatedStorage.Shared.Rules.PenIdleRules)
local PenWorkoutRules = require(ReplicatedStorage.Shared.Rules.PenWorkoutRules)
local PenWorldRules = require(ReplicatedStorage.Shared.Rules.PenWorldRules)
local PrefabContractRules = require(ReplicatedStorage.Shared.Rules.PrefabContractRules)
local IdleSessionDomain = require(script.Parent.Parent.Domain.IdleSessionDomain)
local RequestGate = require(script.Parent.Parent.Domain.RequestGate)
local LobbyWhiteboxAdapter = require(script.Parent.LobbyWhiteboxAdapter)

-- Loaded inside init after BindToClose so the idle loop can save before DocumentService closes.
local PlayerStore: any = nil

local IdleLoopAdapter = {}

local DYNAMIC_FOLDER = "IdleDynamic"
local DEFAULT_WEAPON: MasteryRules.WeaponType = "Greatsword"
local DummyAutoTrainRules = require(ReplicatedStorage.Shared.Rules.DummyAutoTrainRules)
local DEFAULT_COLOR = Color3.fromRGB(184, 192, 204)
local CAGE_HALF = 1.2
local COMPANION_BASE_HEIGHT = 1.5

type Session = {
	player: Player,
	userId: number,
	slotIndex: number?,
	profile: DataConfig.PlayerProfile,
	document: any?,
	pvpEnabled: boolean,
	dummyAutoTraining: boolean,
	activeWeaponType: MasteryRules.WeaponType,
	offlineEarned: number,
	offlineElapsedSec: number,
	showOfflineUntil: number,
	offlineAcked: boolean,
	visualSignature: string?,
	visualConnections: { RBXScriptConnection },
	hatchConnections: { [string]: RBXScriptConnection },
	appliedPenLevel: number?,
	appliedDummyLevel: number?,
	pendingSpawnUid: string?,
	pendingSpawnSlot: number?,
	characterConn: RBXScriptConnection?,
	appearanceConn: RBXScriptConnection?,
	carryAnchorConn: RBXScriptConnection?,
	carryVisual: Model?,
	closed: boolean,
}

type PlacedResult = {
	uid: string,
	eggId: number,
	gradeId: number,
	slotIndex: number,
	hatchDurationSec: number,
}

type HatchedResult = {
	uid: string,
	monsterId: number,
	gradeId: number,
	eggId: number,
	slotIndex: number?,
	destination: PenIdleRules.HatchDestination,
}

type ActionFeedback = {
	action: string,
	ok: boolean,
	reason: string?,
	changed: boolean?,
	goldGained: number?,
	dismantledCount: number?,
	hatchedResult: HatchedResult?,
	placedResult: PlacedResult?,
}

local started = false
local loopAlive = false
local sessions: { [number]: Session } = {}
local autoMasteryReadyAt: { [number]: number } = {}
local lobbySpawnSeq: { [number]: number } = {}
local companionSpawnOrder = 0
local equipmentRuntime: any = nil

local function loadEquipmentAdapter(): any
	if equipmentRuntime == nil then
		equipmentRuntime = require(script.Parent.EquipmentRuntimeAdapter)
	end
	return equipmentRuntime
end

local function idleBonuses(userId: number): IdleSessionDomain.IdleBonusOptions?
	local resolved = loadEquipmentAdapter().resolveIdleBonuses(userId)
	local bonuses: IdleSessionDomain.IdleBonusOptions = if type(resolved) == "table" then table.clone(resolved) else {}
	local session = sessions[userId]
	if session ~= nil and not session.closed then
		local now = os.time()
		bonuses.expPassMult = MonetizationRules.getStepUpMultiplier(session.profile.expPassTier)
		bonuses.monthlyBoostMult = if MonetizationRules.isMonthlyBoostActive(
				session.profile.monthlyBoostExpiresAt,
				now
			)
			then 2
			else 1
	end
	return bonuses
end
local pendingSlots: { [number]: number } = {}
local seen: { [number]: boolean } = {}
local slotState = LobbyLayoutRules.createState(0)
local idleConfig: IdleSessionDomain.IdleConfig? = nil
local equipInventoryMaxTotal = 200
local requestGate: any = nil
local idleStateEvent: RemoteEvent? = nil
local hunterLevelUpEvent: RemoteEvent? = nil
local addedConnection: RBXScriptConnection? = nil
local removingConnection: RBXScriptConnection? = nil
local actionConnection: RBXScriptConnection? = nil
local rng = Random.new()
local PenWorkoutAdapter = require(script.Parent.PenWorkoutAdapter)
local gymRng = Random.new()
local sessionReadyListeners: { (Player) -> () } = {}
local entryBlockListeners: { (Player) -> () } = {}

local monsterPrefabs: { [number]: string } = {}
local eggNames: { [number]: string } = {}
local eggGrades: { [number]: number } = {}
local gradeColors: { [number]: Color3 } = {}
local hunterLevels: { [number]: HunterLevelRules.HunterLevelConfig } = {}

local function ownerLabel(player: Player): string
	if player.DisplayName ~= "" then
		return player.DisplayName
	end
	return player.Name
end

local function newUid(prefix: string): string
	return prefix .. "-" .. HttpService:GenerateGUID(false)
end

local function colorFromHex(hex: string): Color3
	local red = tonumber(string.sub(hex, 2, 3), 16) or 184
	local green = tonumber(string.sub(hex, 4, 5), 16) or 192
	local blue = tonumber(string.sub(hex, 6, 7), 16) or 204
	return Color3.fromRGB(red, green, blue)
end

local function rememberRowId(map: { [number]: string }, row: { [string]: string })
	local id = tonumber(row.Id)
	if id ~= nil and row.NameKey ~= nil and row.NameKey ~= "" then
		map[id] = row.NameKey
	end
end

local function loadPresentation()
	table.clear(monsterPrefabs)
	table.clear(eggNames)
	table.clear(eggGrades)
	table.clear(gradeColors)
	for _, row in TableData.rows("MonsterDataSheet") do
		local monsterId = tonumber(row.Id)
		local prefabName = row.PrefabName
		if monsterId ~= nil and prefabName ~= nil and prefabName ~= "" then
			monsterPrefabs[monsterId] = prefabName
		end
	end
	for _, row in TableData.rows("EggDataSheet") do
		rememberRowId(eggNames, row)
		local id = tonumber(row.Id)
		local gradeId = tonumber(row.GradeId)
		if id ~= nil and gradeId ~= nil then
			eggGrades[id] = gradeId
		end
	end
	for _, row in TableData.rows("GradeDataSheet") do
		local id = tonumber(row.Id)
		if id ~= nil and row.ColorHex ~= nil then
			gradeColors[id] = colorFromHex(row.ColorHex)
		end
	end
end

local function readSheetNumber(row: { [string]: string }, key: string): number?
	local value = tonumber(row[key])
	if value == nil or value ~= value or value >= math.huge or value <= -math.huge then
		return nil
	end
	return value
end

local function equipTotalCount(profile: DataConfig.PlayerProfile): number
	return #profile.weapons + #profile.armors + #profile.accessories
end

local function computeTotalExpMultiplier(session: Session): number
	local bonuses = idleBonuses(session.userId)
	local dummyMult = if bonuses ~= nil and type(bonuses.dummyExpBonusMult) == "number"
		then bonuses.dummyExpBonusMult
		elseif bonuses ~= nil and type(bonuses.masteryBonusMult) == "number" then bonuses.masteryBonusMult
		else 1
	local passMult = if bonuses ~= nil and type(bonuses.expPassMult) == "number" then bonuses.expPassMult else 1
	local monthlyMult = if bonuses ~= nil and type(bonuses.monthlyBoostMult) == "number"
		then bonuses.monthlyBoostMult
		else 1
	if dummyMult ~= dummyMult or dummyMult <= 0 or dummyMult >= math.huge then
		dummyMult = 1
	end
	if passMult ~= passMult or passMult <= 0 or passMult >= math.huge then
		passMult = 1
	end
	if monthlyMult ~= monthlyMult or monthlyMult <= 0 or monthlyMult >= math.huge then
		monthlyMult = 1
	end
	local total = dummyMult * passMult * monthlyMult
	if total ~= total or total <= 0 or total >= math.huge then
		return 1
	end
	return total
end

local function computeOfflineCapSec(session: Session): number
	local config = idleConfig
	local baseSec = if config ~= nil
			and type(config.pen.offlineCapSeconds) == "number"
			and config.pen.offlineCapSeconds > 0
		then config.pen.offlineCapSeconds
		else 12 * 3600
	local bonuses = idleBonuses(session.userId)
	local mult = if bonuses ~= nil
			and type(bonuses.offlineCapMult) == "number"
			and bonuses.offlineCapMult == bonuses.offlineCapMult
			and bonuses.offlineCapMult > 0
			and bonuses.offlineCapMult < math.huge
		then bonuses.offlineCapMult
		else 1
	local cap = baseSec * mult
	if cap ~= cap or cap <= 0 or cap >= math.huge then
		return 12 * 3600
	end
	return cap
end

local function computeLiveDummyExpRate(session: Session): number
	if not session.dummyAutoTraining then
		return 0
	end
	local config = idleConfig
	if config == nil then
		return 0
	end
	local perHit = config.dummyExpPerHitByLevel[session.profile.dummyLevel]
	if type(perHit) ~= "number" or perHit ~= perHit or perHit < 0 or perHit >= math.huge then
		local dummyCfg = config.mastery.dummyLevels[session.profile.dummyLevel]
		perHit = if dummyCfg ~= nil then dummyCfg.masteryPerHit else 0
	end
	local tickSec = DummyAutoTrainRules.resolveMasteryTickSec(config.dummyAuto)
	if tickSec <= 0 then
		tickSec = 1
	end
	local rate = (perHit / tickSec) * computeTotalExpMultiplier(session)
	if rate ~= rate or rate < 0 or rate >= math.huge then
		return 0
	end
	return rate
end

local function syncHunterProgressAttributes(
	player: Player,
	hunterLevel: number,
	hunterExp: number,
	hunterLevelsById: { [number]: HunterLevelRules.HunterLevelConfig }
)
	local level = 1
	if
		type(hunterLevel) == "number"
		and hunterLevel == hunterLevel
		and hunterLevel > -math.huge
		and hunterLevel < math.huge
	then
		level = math.max(1, math.floor(hunterLevel))
	end
	local exp = 0
	if type(hunterExp) == "number" and hunterExp == hunterExp and hunterExp > -math.huge and hunterExp < math.huge then
		exp = math.max(0, hunterExp)
	end
	player:SetAttribute("HunterLevel", level)
	player:SetAttribute("HunterExp", exp)
	local currentCfg = hunterLevelsById[level]
	local nextCfg = hunterLevelsById[level + 1]
	local required = 0
	if currentCfg ~= nil and nextCfg ~= nil and currentCfg.requiredExp > 0 then
		required = currentCfg.requiredExp
	end
	player:SetAttribute("HunterRequiredExp", required)
	player:SetAttribute("HunterExpRequired", required)
end

local function syncSessionAttributes(session: Session)
	local player = session.player
	if session.closed or player.Parent == nil then
		return
	end
	local profile = session.profile
	syncHunterProgressAttributes(player, profile.hunterLevel, profile.hunterExp, hunterLevels)
	player:SetAttribute("HunterExpRate", computeLiveDummyExpRate(session))
	player:SetAttribute("TotalExpMultiplier", computeTotalExpMultiplier(session))
	player:SetAttribute(
		"HighestClearedFloor",
		if type(profile.highestClearedFloor) == "number"
			then math.max(0, math.floor(profile.highestClearedFloor))
			else 0
	)
	player:SetAttribute(
		"ExpPassTier",
		if type(profile.expPassTier) == "number" then math.clamp(math.floor(profile.expPassTier), 0, 5) else 0
	)
	player:SetAttribute(
		"MonthlyBoostExpiresAt",
		if type(profile.monthlyBoostExpiresAt) == "number" and profile.monthlyBoostExpiresAt > 0
			then math.floor(profile.monthlyBoostExpiresAt)
			else 0
	)
	player:SetAttribute("EquipInventoryOverflow", equipTotalCount(profile) > equipInventoryMaxTotal)
	local pendingOffline = if type(profile.pendingOfflineGold) == "number" and profile.pendingOfflineGold > 0
		then profile.pendingOfflineGold
		else 0
	local pendingElapsed = if type(profile.pendingOfflineElapsedSec) == "number"
			and profile.pendingOfflineElapsedSec == profile.pendingOfflineElapsedSec
			and profile.pendingOfflineElapsedSec > 0
			and profile.pendingOfflineElapsedSec < math.huge
		then profile.pendingOfflineElapsedSec
		else 0
	local offlineCapSec = computeOfflineCapSec(session)
	player:SetAttribute("PendingOfflineGold", pendingOffline)
	player:SetAttribute("PendingOfflineElapsedSec", pendingElapsed)
	player:SetAttribute("OfflineGoldCapSec", offlineCapSec)
	if session.slotIndex ~= nil then
		local plot = LobbyWhiteboxAdapter.getPlot(session.slotIndex)
		if plot ~= nil then
			plot:SetAttribute("PendingOfflineGold", pendingOffline)
			plot:SetAttribute("PendingOfflineElapsedSec", pendingElapsed)
			plot:SetAttribute("OfflineGoldCapSec", offlineCapSec)
			plot:SetAttribute(
				"HighestClearedFloor",
				if type(profile.highestClearedFloor) == "number"
					then math.max(0, math.floor(profile.highestClearedFloor))
					else 0
			)
		end
	end
end

local function loadHunterLevels()
	table.clear(hunterLevels)
	for _, row in TableData.rows("HunterLevelDataSheet") do
		local level = readSheetNumber(row, "Level")
		local requiredExp = readSheetNumber(row, "RequiredExp")
		local baseHP = readSheetNumber(row, "BaseHP")
		local baseDamage = readSheetNumber(row, "BaseDamage")
		local skillPointsReward = readSheetNumber(row, "SkillPointsReward")
		if level ~= nil and requiredExp ~= nil and baseHP ~= nil and baseDamage ~= nil and skillPointsReward ~= nil then
			hunterLevels[level] = {
				level = level,
				requiredExp = requiredExp,
				baseHP = baseHP,
				baseDamage = baseDamage,
				skillPointsReward = skillPointsReward,
			}
		end
	end
end

local function ensureRemote(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("RemoteEvent") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function ensureRemotes(): (RemoteEvent, RemoteEvent, RemoteEvent)
	local existing = ReplicatedStorage:FindFirstChild(RemoteNames.Folder)
	local folder: Folder
	if existing ~= nil and existing:IsA("Folder") then
		folder = existing
	else
		if existing ~= nil then
			existing:Destroy()
		end
		folder = Instance.new("Folder")
		folder.Name = RemoteNames.Folder
		folder.Parent = ReplicatedStorage
	end
	return ensureRemote(folder, RemoteNames.IdleAction),
		ensureRemote(folder, RemoteNames.IdleStateSync),
		ensureRemote(folder, RemoteNames.HunterLevelUp)
end

local function findNamed(root: Instance, name: string): Instance?
	for _, descendant in root:GetDescendants() do
		if descendant.Name == name then
			return descendant
		end
	end
	return nil
end

local function clearPlot(plot: Model)
	local dynamic = plot:FindFirstChild(DYNAMIC_FOLDER)
	if dynamic ~= nil then
		dynamic:Destroy()
	end
end

local function textFor(player: Player, key: string, args: { [string]: string | number }?): string
	return Localization.getText(key, player, args)
end

local function makeTokenPart(name: string, color: Color3, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	return part
end

local function clampCageGrade(gradeId: number): number
	if type(gradeId) ~= "number" or gradeId ~= gradeId or gradeId >= math.huge or gradeId <= -math.huge then
		return 1
	end
	return math.clamp(math.floor(gradeId), 1, 5)
end

local function addCagePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = material
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	part.Parent = parent
	return part
end

local function addCageRing(
	parent: Instance,
	origin: CFrame,
	y: number,
	thickness: number,
	color: Color3,
	material: Enum.Material,
	name: string
)
	local side = CAGE_HALF * 2
	local beam = math.max(0.08, thickness)
	addCagePart(parent, name, Vector3.new(side, beam, beam), origin * CFrame.new(0, y, CAGE_HALF), color, material)
	addCagePart(parent, name, Vector3.new(side, beam, beam), origin * CFrame.new(0, y, -CAGE_HALF), color, material)
	addCagePart(parent, name, Vector3.new(beam, beam, side), origin * CFrame.new(CAGE_HALF, y, 0), color, material)
	addCagePart(parent, name, Vector3.new(beam, beam, side), origin * CFrame.new(-CAGE_HALF, y, 0), color, material)
end

local function addCageBars(
	parent: Instance,
	origin: CFrame,
	grade: number,
	thickness: number,
	color: Color3,
	material: Enum.Material
)
	local count = if grade <= 1 then 3 elseif grade == 2 then 4 else 5
	local span = CAGE_HALF * 0.62
	local height = 2.15
	for side = 0, 3 do
		local alongX = side < 2
		local sign = if side % 2 == 0 then 1 else -1
		for index = 1, count do
			local t = if count == 1 then 0 else ((index - 1) / (count - 1)) * 2 - 1
			local offset = if alongX
				then Vector3.new(t * span, 0, sign * CAGE_HALF)
				else Vector3.new(sign * CAGE_HALF, 0, t * span)
			addCagePart(
				parent,
				"Bar",
				Vector3.new(thickness, height, thickness),
				origin * CFrame.new(offset),
				color,
				material
			)
		end
	end
end

-- Wood -> Iron -> Heavy Iron -> Beast Bone & Rune -> Sovereign Bone & Rune.
local function cageLook(grade: number): (Enum.Material, Color3, number, boolean, boolean, boolean)
	if grade <= 1 then
		return Enum.Material.Wood, Color3.fromRGB(138, 96, 56), 0.08, false, false, false
	elseif grade == 2 then
		return Enum.Material.Metal, Color3.fromRGB(78, 86, 98), 0.11, false, false, false
	elseif grade == 3 then
		return Enum.Material.DiamondPlate, Color3.fromRGB(46, 52, 66), 0.16, true, false, false
	elseif grade == 4 then
		return Enum.Material.Slate, Color3.fromRGB(224, 212, 186), 0.14, false, true, false
	end
	return Enum.Material.Slate, Color3.fromRGB(64, 54, 62), 0.16, false, true, true
end

local function addCageSmoke(attachment: Attachment, grade: number, gradeColor: Color3)
	local rates = { 2, 6, 10, 16, 24 }
	local sizes = { 0.45, 0.7, 0.95, 1.25, 1.6 }
	local rate = rates[grade] or 2
	local size = sizes[grade] or 0.45
	local strength = if grade <= 1 then 0.1 else math.clamp(0.2 + (grade - 2) * 0.14, 0, 0.8)
	local tint = Color3.fromRGB(190, 190, 190):Lerp(gradeColor, strength)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.LightEmission = 0.05
	smoke.Rate = rate
	smoke.Lifetime = NumberRange.new(1.4, 2.2)
	smoke.Speed = NumberRange.new(0.45, 1.15)
	smoke.SpreadAngle = Vector2.new(48, 48)
	smoke.Acceleration = Vector3.new(0, 0.85, 0)
	smoke.Drag = 1.2
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-25, 25)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Transparency = NumberSequence.new(0.45, 1)
	smoke.Size = NumberSequence.new(size * 0.45, size)
	smoke.Color = ColorSequence.new(tint)
	smoke.Parent = attachment
end

local function addCageAura(attachment: Attachment, grade: number, gradeColor: Color3, ready: boolean)
	local aura = Instance.new("ParticleEmitter")
	aura.Name = "Aura"
	aura.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	aura.LightEmission = 0.8
	aura.Rate = 3 + grade * 3 + (if ready then 12 else 0)
	aura.Lifetime = NumberRange.new(0.7, 1.25)
	aura.Speed = NumberRange.new(0.35, 1.05)
	aura.SpreadAngle = Vector2.new(180, 180)
	aura.Drag = 0.6
	aura.EmissionDirection = Enum.NormalId.Top
	aura.Transparency = NumberSequence.new(0.2, 1)
	aura.Size = NumberSequence.new(0.12, 0.28 + grade * 0.06)
	aura.Color = ColorSequence.new(gradeColor)
	aura.Parent = attachment
end

local function findNamedClass(root: Instance, name: string, className: string): Instance?
	for _, descendant in root:GetDescendants() do
		if descendant.Name == name and descendant:IsA(className) then
			return descendant
		end
	end
	return nil
end

local function ensureGradePresentation(model: Model, core: BasePart, grade: number, gradeColor: Color3, ready: boolean)
	core:SetAttribute("CageGradeId", grade)
	model:SetAttribute("CageGradeId", grade)

	local origin = findNamedClass(model, "VFX_Origin", "Attachment")
	local vfx: Attachment
	if origin ~= nil and origin:IsA("Attachment") then
		vfx = origin
	else
		local created = Instance.new("Attachment")
		created.Name = "VFX_Origin"
		created.Parent = core
		vfx = created
	end
	if findNamedClass(vfx, "Smoke", "ParticleEmitter") == nil then
		addCageSmoke(vfx, grade, gradeColor)
	end
	if (grade >= 2 or ready) and findNamedClass(vfx, "Aura", "ParticleEmitter") == nil then
		addCageAura(vfx, grade, gradeColor, ready)
	end
	if findNamedClass(model, "CageLight", "PointLight") == nil then
		local light = Instance.new("PointLight")
		light.Name = "CageLight"
		light.Color = gradeColor
		light.Brightness = 0.35 + grade * 0.35 + (if ready then 1.1 else 0)
		light.Range = 4 + grade * 1.6 + (if ready then 4 else 0)
		light.Shadows = false
		light.Parent = core
	end
end

local function buildCaptureCageVisual(
	gradeId: number,
	gradeColor: Color3,
	baseCFrame: CFrame,
	ready: boolean,
	hostParent: Instance?
): BasePart
	local grade = clampCageGrade(gradeId)
	local clone =
		PrefabRegistry.clone(PrefabContractRules.resolveCagePrefabName(grade), "CaptureCage", { anchored = true })
	if clone ~= nil then
		local primary = clone.PrimaryPart
		if primary ~= nil then
			clone.Name = "CaptureCage"
			clone:PivotTo(baseCFrame * CFrame.new(0, 1.5, 0))
			local okBox, boxCf, boxSize = pcall(clone.GetBoundingBox, clone)
			if okBox and typeof(boxCf) == "CFrame" and typeof(boxSize) == "Vector3" then
				local padTopY = baseCFrame.Position.Y + 0.175
				local lowestY = boxCf.Position.Y - boxSize.Y * 0.5
				local liftY = padTopY - lowestY
				if liftY == liftY and math.abs(liftY) < 10 then
					clone:PivotTo(clone:GetPivot() + Vector3.new(0, liftY, 0))
				end
			end
			ensureGradePresentation(clone, primary, grade, gradeColor, ready)
			clone.Parent = hostParent
			return primary
		end
		clone:Destroy()
	end

	local material, structureColor, barThickness, band, runes, runeCore = cageLook(grade)
	local origin = baseCFrame * CFrame.new(0, 1.5, 0)
	local model = Instance.new("Model")
	model.Name = "CaptureCage"
	model.Parent = hostParent

	local core =
		addCagePart(model, "CageCore", Vector3.new(2.1, 2.4, 2.1), origin, gradeColor, Enum.Material.SmoothPlastic)
	core.Transparency = 1
	model.PrimaryPart = core

	local frameThickness = if grade >= 3 then 0.2 elseif grade == 2 then 0.14 else 0.12
	addCagePart(
		model,
		"BasePlate",
		Vector3.new(2.55, 0.16, 2.55),
		origin * CFrame.new(0, -1.4, 0),
		structureColor,
		material
	)
	addCageRing(model, origin, -1.22, frameThickness, structureColor, material, "BaseFrame")
	addCageRing(model, origin, 1.22, frameThickness, structureColor, material, "RoofFrame")
	if band then
		addCageRing(model, origin, 0, 0.18, structureColor, Enum.Material.Metal, "IronBand")
	end

	local postThickness = if grade >= 3 then 0.28 else 0.18
	local corners = {
		Vector3.new(CAGE_HALF, 0, CAGE_HALF),
		Vector3.new(CAGE_HALF, 0, -CAGE_HALF),
		Vector3.new(-CAGE_HALF, 0, CAGE_HALF),
		Vector3.new(-CAGE_HALF, 0, -CAGE_HALF),
	}
	for _, corner in corners do
		addCagePart(
			model,
			"Post",
			Vector3.new(postThickness, 2.55, postThickness),
			origin * CFrame.new(corner),
			structureColor,
			material
		)
		if runes then
			addCagePart(
				model,
				"RuneInlay",
				Vector3.new(postThickness * 0.62, 0.72, postThickness * 0.62),
				origin * CFrame.new(corner + Vector3.new(0, 0.55, 0)),
				gradeColor,
				Enum.Material.Neon
			)
		end
	end
	addCageBars(model, origin, grade, barThickness, structureColor, material)
	if runeCore then
		local gem = addCagePart(
			model,
			"RuneCore",
			Vector3.new(0.55, 0.55, 0.55),
			origin * CFrame.new(0, 0.15, 0),
			gradeColor,
			Enum.Material.Neon
		)
		gem.Shape = Enum.PartType.Ball
	end

	local vfx = Instance.new("Attachment")
	vfx.Name = "VFX_Origin"
	vfx.Parent = core
	addCageSmoke(vfx, grade, gradeColor)
	if grade >= 2 or ready then
		addCageAura(vfx, grade, gradeColor, ready)
	end

	local light = Instance.new("PointLight")
	light.Name = "CageLight"
	light.Color = gradeColor
	light.Brightness = 0.35 + grade * 0.35 + (if ready then 1.1 else 0)
	light.Range = 4 + grade * 1.6 + (if ready then 4 else 0)
	light.Shadows = false
	light.Parent = core

	local overhead = Instance.new("Attachment")
	overhead.Name = "UI_Overhead"
	overhead.Position = Vector3.new(0, 1.45, 0)
	overhead.Parent = core

	local carryGrip = Instance.new("Attachment")
	carryGrip.Name = "CarryGrip"
	carryGrip.Position = Vector3.new(0, -1.48, 0)
	carryGrip.Parent = core
	ensureGradePresentation(model, core, grade, gradeColor, ready)
	return core
end

-- Topmost Model above an unparented cage visual (prefab primaries may be nested below the clone root).
local function rootModelOf(part: BasePart): Model?
	local current: Instance = part
	local top: Model? = nil
	while current.Parent ~= nil do
		current = current.Parent :: Instance
		if current:IsA("Model") then
			top = current
		end
	end
	return top
end

local function cagePlateAnchor(token: BasePart): (Instance, Vector3)
	local model = rootModelOf(token)
	if model ~= nil then
		local overhead = model:FindFirstChild("UI_Overhead", true)
		if overhead ~= nil and overhead:IsA("Attachment") then
			return overhead, Vector3.new(0, 1, 0)
		end
		local ok, boxCf, boxSize = pcall(model.GetBoundingBox, model)
		if ok and typeof(boxCf) == "CFrame" and typeof(boxSize) == "Vector3" then
			local lift = boxCf.Position.Y + boxSize.Y / 2 - token.Position.Y + 1.35
			if lift ~= lift or lift >= math.huge or lift < 2.6 then
				lift = 2.6
			end
			return token, Vector3.new(0, lift, 0)
		end
	end
	return token, Vector3.new(0, 2.6, 0)
end

local function applyHatchClock(target: Instance, placedAt: number, readyAt: number, now: number, syncedAt: number)
	target:SetAttribute("HatchPlacedAt", placedAt)
	target:SetAttribute("HatchReadyAt", readyAt)
	target:SetAttribute("HatchDurationSec", math.max(1, readyAt - placedAt))
	target:SetAttribute("HatchSyncedAt", syncedAt)
	target:SetAttribute("HatchRemainingAtSync", math.max(0, readyAt - now))
end

local function addTextConstraint(label: TextLabel, maxTextSize: number)
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = maxTextSize
	constraint.Parent = label
end

local function addCageCountdownPlate(
	token: BasePart,
	eggLabel: string,
	readyText: string,
	now: number,
	placedAt: number,
	readyAt: number,
	gradeColor: Color3?
)
	local parent, studsOffset = cagePlateAnchor(token)
	local remaining = readyAt - now
	local incubating = remaining > 0
	local progress = if incubating then math.clamp((now - placedAt) / math.max(1, readyAt - placedAt), 0, 1) else 1
	local timerColor = if incubating then Color3.fromRGB(251, 191, 36) else Color3.fromRGB(34, 197, 94)
	local fillColor = if incubating then Color3.fromRGB(34, 211, 238) else timerColor

	local gui = Instance.new("BillboardGui")
	gui.Name = "Nameplate"
	gui.Size = UDim2.fromScale(6.2, 2.2)
	gui.StudsOffset = studsOffset
	gui.MaxDistance = 90
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	backdrop.BackgroundTransparency = 0.25
	backdrop.BorderSizePixel = 0
	backdrop.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.12, 0)
	corner.Parent = backdrop

	local stroke = Instance.new("UIStroke")
	stroke.Color = gradeColor or Color3.fromRGB(148, 163, 184)
	stroke.Thickness = 1.5
	stroke.Transparency = 0.35
	stroke.Parent = backdrop

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NameLabel"
	nameLabel.BackgroundTransparency = 1
	nameLabel.BorderSizePixel = 0
	nameLabel.Position = UDim2.fromScale(0, 0)
	nameLabel.Size = UDim2.fromScale(1, 0.42)
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = gradeColor or Color3.fromRGB(241, 245, 249)
	nameLabel.Text = eggLabel
	nameLabel.AutoLocalize = false
	nameLabel.Parent = backdrop
	addTextConstraint(nameLabel, 24)

	local timerLabel = Instance.new("TextLabel")
	timerLabel.Name = "TimerLabel"
	timerLabel.BackgroundTransparency = 1
	timerLabel.BorderSizePixel = 0
	timerLabel.Position = UDim2.fromScale(0, 0.42)
	timerLabel.Size = UDim2.fromScale(1, 0.38)
	timerLabel.Font = Enum.Font.GothamBlack
	timerLabel.TextScaled = true
	timerLabel.TextColor3 = timerColor
	timerLabel.Text = if incubating then PenWorldRules.formatRemainingTime(remaining) else readyText
	timerLabel.AutoLocalize = false
	timerLabel.Parent = backdrop
	addTextConstraint(timerLabel, 28)

	local progressBg = Instance.new("Frame")
	progressBg.Name = "ProgressBg"
	progressBg.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
	progressBg.BackgroundTransparency = 0.1
	progressBg.BorderSizePixel = 0
	progressBg.Position = UDim2.fromScale(0.06, 0.84)
	progressBg.Size = UDim2.fromScale(0.88, 0.14)
	progressBg.ClipsDescendants = true
	progressBg.Parent = backdrop

	local progressFill = Instance.new("Frame")
	progressFill.Name = "ProgressFill"
	progressFill.BackgroundColor3 = fillColor
	progressFill.BorderSizePixel = 0
	progressFill.Size = UDim2.fromScale(progress, 1)
	progressFill.Parent = progressBg

	gui.Parent = parent
end

local function requireConfig(): IdleSessionDomain.IdleConfig?
	return idleConfig
end

local function setPvpEnabled(session: Session, enabled: boolean)
	session.pvpEnabled = enabled
	slotState = LobbyLayoutRules.setPvpEnabled(slotState, session.userId, enabled)
	session.player:SetAttribute("LobbyPvpEnabled", enabled)
end

local function clearCarryVisual(session: Session)
	if session.carryAnchorConn ~= nil then
		session.carryAnchorConn:Disconnect()
		session.carryAnchorConn = nil
	end
	if session.carryVisual ~= nil then
		session.carryVisual:Destroy()
		session.carryVisual = nil
	end
end

local function measureHeadTopLocalY(character: Model, anchor: BasePart): number?
	local head = character:FindFirstChild("Head")
	if head == nil or not head:IsA("BasePart") then
		return nil
	end
	local localPos = anchor.CFrame:PointToObjectSpace(head.Position)
	return localPos.Y + head.Size.Y * 0.5
end

local function carryAnchorOf(character: Model): (BasePart?, CFrame)
	local upper = character:FindFirstChild("UpperTorso")
	if upper ~= nil and upper:IsA("BasePart") then
		local y = CageCarryRules.computeCarryHeightOffset("UpperTorso", measureHeadTopLocalY(character, upper))
		return upper, CFrame.new(0, y, 0)
	end
	local torso = character:FindFirstChild("Torso")
	if torso ~= nil and torso:IsA("BasePart") then
		local y = CageCarryRules.computeCarryHeightOffset("Torso", measureHeadTopLocalY(character, torso))
		return torso, CFrame.new(0, y, 0)
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		local y = CageCarryRules.computeCarryHeightOffset("HumanoidRootPart", measureHeadTopLocalY(character, root))
		return root, CFrame.new(0, y, 0)
	end
	return nil, CFrame.identity
end

local function syncCarryVisual(session: Session)
	clearCarryVisual(session)
	local carried = session.profile.carryingCage
	local player = session.player
	player:SetAttribute("CarryingCage", carried ~= nil)

	local character = player.Character
	if character == nil then
		return
	end
	local existing = character:FindFirstChild("CarriedCaptureCage")
	if existing ~= nil then
		existing:Destroy()
	end
	if carried == nil then
		return
	end

	local anchor, offset = carryAnchorOf(character)
	if anchor == nil then
		-- CharacterAdded can fire before the rig's parts are available.
		session.carryAnchorConn = character.ChildAdded:Connect(function(child)
			if
				not session.closed
				and player.Character == character
				and child:IsA("BasePart")
				and (child.Name == "UpperTorso" or child.Name == "Torso" or child.Name == "HumanoidRootPart")
			then
				syncCarryVisual(session)
			end
		end)
		return
	end

	local grade = CageCarryRules.resolveCageVisualGrade(carried.rolledGradeId, eggGrades[carried.eggId])
	local core = buildCaptureCageVisual(grade, gradeColors[grade] or DEFAULT_COLOR, CFrame.identity, false, nil)
	local model = rootModelOf(core)
	if model == nil then
		core:Destroy()
		return
	end
	model.Name = "CarriedCaptureCage"
	model:ScaleTo(0.65)
	local target = anchor.CFrame * offset
	model:PivotTo(target)
	-- Align CarryGrip (bottom-center) straight onto the raised palms without inheriting attachment rotation.
	local grip = model:FindFirstChild("CarryGrip", true)
	if grip ~= nil and grip:IsA("Attachment") then
		model:PivotTo(model:GetPivot() + (target.Position - grip.WorldPosition))
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Massless = true
			if part ~= core then
				local constraint = Instance.new("WeldConstraint")
				constraint.Part0 = core
				constraint.Part1 = part
				constraint.Parent = part
			end
		end
	end
	local weld = Instance.new("Weld")
	weld.Part0 = anchor
	weld.Part1 = core
	weld.C0 = anchor.CFrame:ToObjectSpace(core.CFrame)
	weld.Parent = core
	model.Parent = character
	session.carryVisual = model
end

local function entryBlockReason(profile: DataConfig.PlayerProfile): CageCarryRules.EntryBlockReason?
	local config = requireConfig()
	if config == nil then
		return nil
	end
	local _, reason = IdleSessionDomain.canEnterDungeon(profile, config)
	return reason
end

local function notifyEntryBlockChanged(player: Player)
	for _, callback in table.clone(entryBlockListeners) do
		local ok, err = pcall(callback, player)
		if not ok then
			warn("[IdleLoop] entry block listener failed: " .. tostring(err))
		end
	end
end

local function commitProfile(session: Session, nextProfile: DataConfig.PlayerProfile)
	local previousProfile = session.profile
	session.profile = nextProfile
	local document = session.document
	if document ~= nil then
		pcall(function()
			document:SetCache(nextProfile)
		end)
	end
	local previousCarry = previousProfile.carryingCage
	local nextCarry = nextProfile.carryingCage
	if nextCarry ~= nil then
		session.dummyAutoTraining = false
	end
	local previousUid = if previousCarry ~= nil then previousCarry.uid else nil
	local nextUid = if nextCarry ~= nil then nextCarry.uid else nil
	local reason = entryBlockReason(nextProfile)
	if reason ~= nil and session.pvpEnabled then
		setPvpEnabled(session, false)
	end
	if previousUid ~= nextUid then
		syncCarryVisual(session)
	end
	syncSessionAttributes(session)
	if reason ~= entryBlockReason(previousProfile) then
		notifyEntryBlockChanged(session.player)
	end
end

local function closeDocument(document: any?)
	if document == nil then
		return
	end
	pcall(document.Close, document)
end

local releasePending: (number) -> ()
local refreshVisuals: (Session, number) -> ()
local pushState: (Session, ActionFeedback?) -> ()

local function offlineToSend(session: Session): (number, number)
	if session.offlineAcked or session.offlineEarned <= 0 or os.clock() > session.showOfflineUntil then
		return 0, 0
	end
	return session.offlineEarned, session.offlineElapsedSec
end

local function visualSignature(session: Session, now: number): string
	local chunks = {
		tostring(session.profile.penLevel),
		tostring(session.profile.dummyLevel),
		tostring(#session.profile.penMonsters),
	}
	for _, egg in session.profile.penEggs do
		local ready = if now >= egg.hatchReadyAt then "1" else "0"
		table.insert(chunks, egg.uid .. ":" .. ready)
	end
	for _, monster in session.profile.penMonsters do
		table.insert(chunks, monster.uid .. ":" .. tostring(monster.monsterId) .. ":" .. tostring(monster.gradeId))
	end
	return table.concat(chunks, "|")
end

local revealTasks: { [number]: { [string]: thread } } = {}
local function retainReveal(userId: number, result: HatchedResult)
	local path = monsterPrefabs[result.monsterId]
	if not path then
		return
	end
	local tasks = revealTasks[userId] or {}
	revealTasks[userId] = tasks
	local owner = "Reveal/" .. userId .. "/" .. result.uid
	if tasks[owner] then
		task.cancel(tasks[owner])
	end
	PrefabRegistry.setMirrors(owner, { [path] = true })
	tasks[owner] = task.delay(15, function()
		PrefabRegistry.setMirrors(owner, {})
		tasks[owner] = nil
		if not next(tasks) then
			revealTasks[userId] = nil
		end
	end)
end

local function clearSessionVisuals(session: Session)
	PrefabRegistry.setMirrors("Pen/" .. session.userId, {})
	for owner, worker in revealTasks[session.userId] or {} do
		task.cancel(worker)
		PrefabRegistry.setMirrors(owner, {})
	end
	revealTasks[session.userId] = nil

	for _, connection in session.visualConnections do
		connection:Disconnect()
	end
	table.clear(session.visualConnections)
	for uid, connection in session.hatchConnections do
		connection:Disconnect()
		session.hatchConnections[uid] = nil
	end
	session.visualSignature = nil
	session.appliedPenLevel = nil
	session.appliedDummyLevel = nil
	session.pendingSpawnUid = nil
	session.pendingSpawnSlot = nil
	if session.slotIndex == nil then
		return
	end
	local plot = LobbyWhiteboxAdapter.getPlot(session.slotIndex)
	if plot ~= nil then
		clearPlot(plot)
	end
end

local function rollAcquisitionGrade(config: IdleSessionDomain.IdleConfig, eggId: number): number
	return IdleSessionDomain.rollCageGrade(eggId, config, function()
		return rng:NextNumber()
	end)
end

local function commitPlacement(
	session: Session,
	action: string,
	uid: string,
	ok: boolean,
	nextProfile: DataConfig.PlayerProfile | string
): ActionFeedback
	if not ok or type(nextProfile) ~= "table" then
		return { action = action, ok = false, reason = if type(nextProfile) == "string" then nextProfile else nil }
	end
	local result: PlacedResult? = nil
	for _, egg in nextProfile.penEggs do
		if egg.uid == uid and egg.slotIndex ~= nil then
			result = {
				uid = egg.uid,
				eggId = egg.eggId,
				gradeId = CageCarryRules.resolveCageVisualGrade(egg.rolledGradeId, eggGrades[egg.eggId]),
				slotIndex = egg.slotIndex,
				hatchDurationSec = math.max(0, egg.hatchReadyAt - egg.placedAt),
			}
			break
		end
	end
	commitProfile(session, nextProfile)
	return { action = action, ok = true, placedResult = result }
end

local function placeStarterEgg(session: Session): ActionFeedback
	local config = requireConfig()
	if config == nil then
		return { action = "PlaceStarterEgg", ok = false }
	end
	local uid = newUid("egg")
	local ok, nextProfile = IdleSessionDomain.placeEgg(
		session.profile,
		config,
		config.starterEggId,
		uid,
		os.time(),
		rollAcquisitionGrade(config, config.starterEggId)
	)
	return commitPlacement(session, "PlaceStarterEgg", uid, ok, nextProfile)
end

local function hatchEgg(
	session: Session,
	eggUid: string?,
	destination: PenIdleRules.HatchDestination?
): (boolean, string?, HatchedResult?)
	local config = requireConfig()
	if config == nil then
		return false, nil, nil
	end
	local hatchedOk, nextProfile, monster, slotIndex, hatchedDestination, eggId = IdleSessionDomain.hatchEgg(
		session.profile,
		config,
		eggUid,
		destination,
		newUid("monster"),
		os.time(),
		function()
			return rng:NextNumber()
		end
	)
	if not (hatchedOk and type(nextProfile) == "table") then
		return false, if type(nextProfile) == "string" then nextProfile else nil, nil
	end
	if monster ~= nil and type(slotIndex) == "number" then
		session.pendingSpawnUid = monster.uid
		session.pendingSpawnSlot = slotIndex
	end
	if type(slotIndex) == "number" and session.slotIndex ~= nil then
		local plot = LobbyWhiteboxAdapter.getPlot(session.slotIndex)
		if plot ~= nil then
			plot:SetAttribute("LastHatchSlot", slotIndex)
			plot:SetAttribute("LastHatchAt", Workspace:GetServerTimeNow())
		end
	end
	commitProfile(session, nextProfile :: DataConfig.PlayerProfile)
	local result: HatchedResult? = nil
	if
		monster ~= nil
		and type(eggId) == "number"
		and (hatchedDestination == "Pen" or hatchedDestination == "Inventory")
	then
		result = {
			uid = monster.uid,
			monsterId = monster.monsterId,
			gradeId = monster.gradeId,
			eggId = eggId,
			slotIndex = if type(slotIndex) == "number" then slotIndex else nil,
			destination = hatchedDestination,
		}
	end
	return true, nil, result
end

local function bumpPlotAttributeSeq(slotIndex: number?, attrName: string)
	if slotIndex == nil then
		return
	end
	local plot = LobbyWhiteboxAdapter.getPlot(slotIndex)
	if plot == nil then
		return
	end
	local current = plot:GetAttribute(attrName)
	local nextSeq = if type(current) == "number" and current == current then math.floor(current) + 1 else 1
	plot:SetAttribute(attrName, nextSeq)
end

local function upgradePen(session: Session): (boolean, string?)
	local config = requireConfig()
	if config == nil then
		return false, "MissingConfig"
	end
	local upgradedOk, nextOrReason = IdleSessionDomain.upgradePen(session.profile, config)
	if upgradedOk and type(nextOrReason) == "table" then
		bumpPlotAttributeSeq(session.slotIndex, "PenUpgradeSeq")
		commitProfile(session, nextOrReason :: DataConfig.PlayerProfile)
		return true, nil
	end
	return false, if type(nextOrReason) == "string" then nextOrReason else "UpgradeFailed"
end

local function upgradeDummy(session: Session): (boolean, string?)
	local config = requireConfig()
	if config == nil then
		return false, "MissingConfig"
	end
	local upgradedOk, nextOrReason = IdleSessionDomain.upgradeDummy(session.profile, config)
	if upgradedOk and type(nextOrReason) == "table" then
		bumpPlotAttributeSeq(session.slotIndex, "DummyUpgradeSeq")
		commitProfile(session, nextOrReason :: DataConfig.PlayerProfile)
		return true, nil
	end
	return false, if type(nextOrReason) == "string" then nextOrReason else "UpgradeFailed"
end

local function applyDummyHitExpAndLevelUp(
	session: Session,
	weaponType: MasteryRules.WeaponType,
	autoTrain: boolean?
): (boolean, number?)
	local config = requireConfig()
	if config == nil or session.profile.carryingCage ~= nil then
		return false, nil
	end
	local hitOk, expProfileOrReason, gainedExp =
		IdleSessionDomain.hitDummy(session.profile, config, weaponType, idleBonuses(session.userId))
	if not hitOk or type(expProfileOrReason) ~= "table" then
		return false, nil
	end
	local expAmount = if type(gainedExp) == "number"
			and gainedExp == gainedExp
			and gainedExp > 0
			and gainedExp < math.huge
		then gainedExp
		else 0
	local oldLevel = session.profile.hunterLevel
	local progress = HunterLevelRules.addExp({
		hunterLevel = session.profile.hunterLevel,
		hunterExp = session.profile.hunterExp,
		skillPoints = session.profile.skillPoints,
	}, hunterLevels, expAmount)
	local nextProfile = IdleSessionDomain.cloneProfile(session.profile)
	nextProfile.hunterLevel = progress.state.hunterLevel
	nextProfile.hunterExp = progress.state.hunterExp
	nextProfile.skillPoints = progress.state.skillPoints
	session.activeWeaponType = weaponType
	if autoTrain == true then
		session.dummyAutoTraining = true
	end
	commitProfile(session, nextProfile)
	if progress.levelsGained > 0 then
		local milestones = HunterLevelRules.collectReachedMilestones(oldLevel, nextProfile.hunterLevel)
		IdleLoopAdapter.fireHunterLevelUp(session.player, {
			oldLevel = oldLevel,
			newLevel = nextProfile.hunterLevel,
			skillPointsGained = progress.skillPointsGained,
			milestones = milestones,
			newlyUnlockedSlot = nil,
		})
		loadEquipmentAdapter().pushState(session.userId)
	end
	return true, expAmount
end

local function hitDummy(session: Session, weaponType: MasteryRules.WeaponType, autoTrain: boolean?)
	local config = requireConfig()
	if config == nil or session.profile.carryingCage ~= nil then
		return
	end
	-- Distance guard for auto-train
	if autoTrain == true then
		local player = session.player
		if player.Parent == nil then
			return
		end
		local character = player.Character
		if character == nil then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root == nil or not root:IsA("BasePart") then
			return
		end
		local slotIndex = session.slotIndex
		if slotIndex == nil then
			return
		end
		local plot = LobbyWhiteboxAdapter.getPlot(slotIndex)
		if plot == nil then
			return
		end
		local dummy = findNamed(plot, "TrainingDummy")
		if dummy == nil then
			return
		end
		local dummyRoot = dummy.PrimaryPart or dummy:FindFirstChild("Body")
		if dummyRoot == nil or not dummyRoot:IsA("BasePart") then
			return
		end
		local dummyRadius = plot:GetAttribute("DummyAutoRadius")
		local radius = if type(dummyRadius) == "number"
				and dummyRadius == dummyRadius
				and dummyRadius > 0
			then dummyRadius
			else 5
		local dx = root.Position.X - dummyRoot.Position.X
		local dz = root.Position.Z - dummyRoot.Position.Z
		local distSq = dx * dx + dz * dz
		local maxDistSq = (radius + 3) * (radius + 3)
		if distSq > maxDistSq then
			return
		end
		local tickSec = DummyAutoTrainRules.resolveMasteryTickSec(config.dummyAuto)
		local now = os.clock()
		local readyAt = autoMasteryReadyAt[session.userId]
		if readyAt ~= nil and now + 0.05 < readyAt then
			return
		end
		autoMasteryReadyAt[session.userId] = now + tickSec
	end

	applyDummyHitExpAndLevelUp(session, weaponType, autoTrain)
end

local function attachPrompt(
	host: BasePart,
	name: string,
	actionText: string,
	objectText: string,
	ownerUserId: number,
	distance: number,
	onTrigger: () -> ()
): RBXScriptConnection
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = distance
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt:SetAttribute("OwnerUserId", ownerUserId)
	prompt.Parent = host
	return prompt.Triggered:Connect(function(triggerPlayer: Player)
		if triggerPlayer.UserId ~= ownerUserId then
			return
		end
		onTrigger()
	end)
end

local function gated(session: Session, action: string): boolean
	if requestGate == nil or session.closed then
		return false
	end
	return requestGate:check(session.userId, action) == true
end

local function cageCoreOf(model: Model): BasePart?
	local primary = model.PrimaryPart
	if primary ~= nil and type(primary:GetAttribute("CageUid")) == "string" then
		return primary
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			local uid = descendant:GetAttribute("CageUid")
			if type(uid) == "string" and uid ~= "" then
				return descendant
			end
		end
	end
	return primary
end

local function readCageUid(model: Model): string?
	local core = cageCoreOf(model)
	if core == nil then
		return nil
	end
	local uid = core:GetAttribute("CageUid")
	if type(uid) == "string" and uid ~= "" then
		return uid
	end
	return nil
end

local function eggSlotNumber(egg: DataConfig.ProfileEgg, fallback: number): number
	local slot = egg.slotIndex
	if type(slot) == "number" and slot == slot and slot % 1 == 0 and slot >= 1 and slot <= 8 then
		return slot
	end
	return fallback
end

local function cagePadCFrame(plot: Model, slotNumber: number): CFrame
	local slot = findNamed(plot, "EggSlot_" .. tostring(slotNumber))
	if slot ~= nil and slot:IsA("BasePart") then
		return slot.CFrame
	end
	return plot:GetPivot() * CFrame.new((slotNumber - 2.5) * 4, 0, 4)
end

local function readPlotDim(plot: Model, name: string, fallback: number): number
	local attr = plot:GetAttribute(name)
	if type(attr) == "number" and attr == attr and attr > 0 and attr < math.huge then
		return attr
	end
	return fallback
end

local function companionSpreadCFrame(plot: Model, index: number, totalCount: number?): CFrame
	local side = readPlotDim(plot, "PlotSideLength", 50)
	local depth = readPlotDim(plot, "PlotDepth", 130)
	local track = PenWorkoutRules.buildPatrolTrack(side, depth)
	local x, z, yaw = PenWorkoutRules.spawnPointOnTrack(track, index, totalCount or 1)
	return plot:GetPivot() * CFrame.new(x, COMPANION_BASE_HEIGHT, z) * CFrame.Angles(0, yaw, 0)
end

local function findOwnPlot(session: Session): Model?
	if session.slotIndex ~= nil then
		local slotted = LobbyWhiteboxAdapter.getPlot(session.slotIndex)
		if slotted ~= nil then
			return slotted
		end
	end
	local lobby = Workspace:FindFirstChild("WildHunterLobby")
	if lobby == nil then
		return nil
	end
	for _, child in lobby:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == session.userId then
			return child
		end
	end
	return nil
end

local function isPlayerInsideOwnPen(session: Session): boolean
	local plot = findOwnPlot(session)
	if plot == nil then
		return false
	end
	local ground = plot:FindFirstChild("PlotGround")
	if ground == nil or not ground:IsA("BasePart") then
		return false
	end
	local minAtt = ground:FindFirstChild("PenBoundsMin")
	local maxAtt = ground:FindFirstChild("PenBoundsMax")
	if minAtt == nil or maxAtt == nil or not minAtt:IsA("Attachment") or not maxAtt:IsA("Attachment") then
		return false
	end
	local character = session.player.Character
	if character == nil then
		return false
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	local pivot = plot:GetPivot()
	local localPos = pivot:PointToObjectSpace(root.Position)
	local minLocal = pivot:PointToObjectSpace(minAtt.WorldPosition)
	local maxLocal = pivot:PointToObjectSpace(maxAtt.WorldPosition)
	return CageCarryRules.isPointInsidePenBounds(
		localPos.X,
		localPos.Z,
		minLocal.X,
		minLocal.Z,
		maxLocal.X,
		maxLocal.Z,
		1.5
	)
end

local function clampCFrameToPen(plot: Model, cf: CFrame): CFrame
	local ground = plot:FindFirstChild("PlotGround")
	if ground == nil or not ground:IsA("BasePart") then
		return cf
	end
	local minAtt = ground:FindFirstChild("PenBoundsMin")
	local maxAtt = ground:FindFirstChild("PenBoundsMax")
	if minAtt == nil or maxAtt == nil or not minAtt:IsA("Attachment") or not maxAtt:IsA("Attachment") then
		return cf
	end
	local pivot = plot:GetPivot()
	local localPos = pivot:PointToObjectSpace(cf.Position)
	local minLocal = pivot:PointToObjectSpace(minAtt.WorldPosition)
	local maxLocal = pivot:PointToObjectSpace(maxAtt.WorldPosition)
	local x = math.clamp(localPos.X, math.min(minLocal.X, maxLocal.X), math.max(minLocal.X, maxLocal.X))
	local z = math.clamp(localPos.Z, math.min(minLocal.Z, maxLocal.Z), math.max(minLocal.Z, maxLocal.Z))
	local world = pivot:PointToWorldSpace(Vector3.new(x, localPos.Y, z))
	return cf + (world - cf.Position)
end

local function applyReadyGlow(core: BasePart)
	if core:GetAttribute("ReadyGlowApplied") == true then
		return
	end
	local light = core:FindFirstChild("CageLight")
	if light ~= nil and light:IsA("PointLight") then
		light.Brightness += 1.1
		light.Range += 4
	end
	local vfx = core:FindFirstChild("VFX_Origin")
	if vfx ~= nil and vfx:IsA("Attachment") then
		local aura = vfx:FindFirstChild("Aura")
		if aura ~= nil and aura:IsA("ParticleEmitter") then
			aura.Rate += 12
		else
			local color = if light ~= nil and light:IsA("PointLight") then light.Color else DEFAULT_COLOR
			addCageAura(vfx, 1, color, true)
		end
	end
	core:SetAttribute("ReadyGlowApplied", true)
end

local function disconnectHatch(session: Session, uid: string)
	local connection = session.hatchConnections[uid]
	if connection ~= nil then
		connection:Disconnect()
		session.hatchConnections[uid] = nil
	end
end

local function attachHatchPrompt(session: Session, core: BasePart, eggUid: string, objectText: string)
	if session.hatchConnections[eggUid] ~= nil then
		return
	end
	local existingPrompt = core:FindFirstChild("HatchPrompt")
	if existingPrompt ~= nil then
		existingPrompt:Destroy()
	end
	local connection = attachPrompt(
		core,
		"HatchPrompt",
		textFor(session.player, LocalizationKeys.Prompt_HatchEgg),
		objectText,
		session.userId,
		10,
		function()
			if session.closed or not gated(session, "HatchEgg") then
				return
			end
			local ok, _reason, hatchedResult = hatchEgg(session, eggUid, nil)
			pushState(session, {
				action = "HatchEgg",
				ok = ok,
				changed = ok,
				hatchedResult = if ok then hatchedResult else nil,
			})
		end
	)
	session.hatchConnections[eggUid] = connection
end

local function parentCageModel(token: BasePart, folder: Folder)
	local cageModel = rootModelOf(token)
	if cageModel ~= nil then
		cageModel.Parent = folder
	else
		token.Parent = folder
	end
end

refreshVisuals = function(session: Session, now: number)
	local slotIndex = session.slotIndex
	if session.closed or slotIndex == nil then
		return
	end
	local signature = visualSignature(session, now)
	if signature == session.visualSignature then
		return
	end
	local plot = LobbyWhiteboxAdapter.getPlot(slotIndex)
	if plot == nil then
		return
	end
	local config = requireConfig()
	local penLevel = session.profile.penLevel
	local dummyLevel = session.profile.dummyLevel
	local penLevelChanged = session.appliedPenLevel ~= penLevel
	if penLevelChanged then
		local levelCfg = if config ~= nil then config.pen.penLevels[penLevel] else nil
		LobbyWhiteboxAdapter.setPlotPenTier(
			slotIndex,
			penLevel,
			if levelCfg ~= nil then levelCfg.penPrefabName else nil,
			if levelCfg ~= nil then levelCfg.penSlots else nil
		)
		session.appliedPenLevel = penLevel
	end
	if session.appliedDummyLevel ~= dummyLevel then
		LobbyWhiteboxAdapter.setPlotDummyTier(slotIndex, dummyLevel)
		session.appliedDummyLevel = dummyLevel
	end

	local existing = plot:FindFirstChild(DYNAMIC_FOLDER)
	local folder: Folder
	if existing ~= nil and existing:IsA("Folder") then
		folder = existing
	else
		if existing ~= nil then
			existing:Destroy()
		end
		folder = Instance.new("Folder")
		folder.Name = DYNAMIC_FOLDER
		folder.Parent = plot
	end

	if penLevelChanged then
		PenWorkoutAdapter.cancel(folder)
	end
	local eggsByUid: { [string]: DataConfig.ProfileEgg } = {}
	for _, egg in session.profile.penEggs do
		eggsByUid[egg.uid] = egg
	end
	local mirrors: { [string]: boolean } = {}
	local monstersByUid: { [string]: DataConfig.ProfileMonster } = {}
	for _, monster in session.profile.penMonsters do
		monstersByUid[monster.uid] = monster
		local path = monsterPrefabs[monster.monsterId]
		if path then
			mirrors[path] = true
		end
	end
	PrefabRegistry.setMirrors("Pen/" .. session.userId, mirrors)

	local cagesByUid: { [string]: Model } = {}
	local companionsByUid: { [string]: BasePart } = {}
	for _, child in folder:GetChildren() do
		if child:IsA("Model") and child.Name == "CaptureCage" then
			local uid = readCageUid(child)
			if uid ~= nil and eggsByUid[uid] ~= nil and cagesByUid[uid] == nil then
				cagesByUid[uid] = child
			else
				if uid ~= nil then
					disconnectHatch(session, uid)
				end
				child:Destroy()
			end
		elseif child:IsA("BasePart") and child.Name == "Companion" then
			local uid = child:GetAttribute("CompanionUid")
			if type(uid) == "string" and uid ~= "" and monstersByUid[uid] ~= nil and companionsByUid[uid] == nil then
				companionsByUid[uid] = child
			else
				child:Destroy()
			end
		end
	end

	local player = session.player
	local spawnUid = session.pendingSpawnUid
	local spawnSlot = session.pendingSpawnSlot
	session.pendingSpawnUid = nil
	session.pendingSpawnSlot = nil

	for index, egg in session.profile.penEggs do
		local ready = now >= egg.hatchReadyAt
		local slotNumber = eggSlotNumber(egg, index)
		local kept = cagesByUid[egg.uid]
		local eggKey = eggNames[egg.eggId]
		local eggLabel = if eggKey ~= nil then textFor(player, eggKey) else ""
		local objectText = if eggLabel ~= "" then eggLabel else textFor(player, LocalizationKeys.Common_Ready)
		if kept ~= nil then
			local core = cageCoreOf(kept)
			if core ~= nil and core:GetAttribute("IsCageReady") ~= true and ready then
				applyReadyGlow(core)
				core:SetAttribute("IsCageReady", true)
				attachHatchPrompt(session, core, egg.uid, objectText)
			end
		else
			local gradeId = CageCarryRules.resolveCageVisualGrade(egg.rolledGradeId, eggGrades[egg.eggId])
			local color = gradeColors[gradeId] or DEFAULT_COLOR
			local token = buildCaptureCageVisual(gradeId, color, cagePadCFrame(plot, slotNumber), ready, nil)
			token:SetAttribute("CageUid", egg.uid)
			token:SetAttribute("EggId", egg.eggId)
			token:SetAttribute("CageSlotIndex", slotNumber)
			token:SetAttribute("EggNameKey", eggNames[egg.eggId] or "")
			token:SetAttribute("IsCageReady", ready)
			local syncedAt = Workspace:GetServerTimeNow()
			applyHatchClock(token, egg.placedAt, egg.hatchReadyAt, now, syncedAt)
			local cageRoot = rootModelOf(token)
			if cageRoot ~= nil then
				applyHatchClock(cageRoot, egg.placedAt, egg.hatchReadyAt, now, syncedAt)
			end
			addCageCountdownPlate(
				token,
				eggLabel,
				textFor(player, LocalizationKeys.Common_Ready),
				now,
				egg.placedAt,
				egg.hatchReadyAt,
				color
			)
			parentCageModel(token, folder)
			if ready then
				attachHatchPrompt(session, token, egg.uid, objectText)
			end
		end
	end

	for index, monster in session.profile.penMonsters do
		local keptPart = companionsByUid[monster.uid]
		if keptPart ~= nil then
			if penLevelChanged then
				keptPart:SetAttribute(
					"GoldPerSec",
					if config ~= nil then PenIdleRules.getMonsterGoldPerSec(monster, config.pen, penLevel) else 0
				)
			end
		else
			local spawnCf = companionSpreadCFrame(plot, index, #session.profile.penMonsters)
			local isNewHatch = spawnUid ~= nil and spawnSlot ~= nil and monster.uid == spawnUid
			if isNewHatch then
				local pad = findNamed(plot, "EggSlot_" .. tostring(spawnSlot))
				if pad ~= nil and pad:IsA("BasePart") then
					spawnCf = pad.CFrame + Vector3.new(0, COMPANION_BASE_HEIGHT, 0)
				else
					spawnCf = companionSpreadCFrame(plot, spawnSlot :: number, #session.profile.penMonsters)
				end
			end
			spawnCf = clampCFrameToPen(plot, spawnCf)
			local color = gradeColors[monster.gradeId] or DEFAULT_COLOR
			local token = makeTokenPart("Companion", color, Vector3.new(2.3, 2.3, 2.3), spawnCf)
			companionSpawnOrder += 1
			token:SetAttribute("SpawnOrder", companionSpawnOrder)
			token:SetAttribute("CompanionUid", monster.uid)
			token:SetAttribute("MonsterId", monster.monsterId)
			token:SetAttribute("GradeId", monster.gradeId)
			if isNewHatch then
				token:SetAttribute("HatchedAt", Workspace:GetServerTimeNow())
			end
			token:SetAttribute(
				"GoldPerSec",
				if config ~= nil then PenIdleRules.getMonsterGoldPerSec(monster, config.pen, penLevel) else 0
			)
			token:SetAttribute("BaseHeight", COMPANION_BASE_HEIGHT)
			token:SetAttribute("PrefabName", monsterPrefabs[monster.monsterId] or "")
			-- Companion gold feedback uses rising tick popups only; no persistent mid-body Gold/sec nameplate.
			token.Parent = folder
		end
	end

	session.visualSignature = signature
end

pushState = function(session: Session, feedback: ActionFeedback?)
	if session.closed or session.player.Parent == nil or idleStateEvent == nil then
		return
	end
	local config = requireConfig()
	if config == nil then
		return
	end
	local now = os.time()
	local offlineEarned, offlineElapsedSec = offlineToSend(session)
	local snapshot = IdleSessionDomain.buildSnapshot(
		session.profile,
		config,
		now,
		session.pvpEnabled,
		session.activeWeaponType,
		offlineEarned,
		idleBonuses(session.userId),
		offlineElapsedSec
	)
	local outgoing: { [string]: any } = snapshot :: any
	if feedback ~= nil then
		outgoing.lastAction = feedback.action
		outgoing.actionOk = feedback.ok
		outgoing.actionReason = feedback.reason
		outgoing.actionChanged = feedback.changed
		outgoing.goldGained = feedback.goldGained
		outgoing.dismantledCount = feedback.dismantledCount
		if feedback.placedResult ~= nil then
			outgoing.placedResult = feedback.placedResult
		end
		if feedback.hatchedResult ~= nil then
			retainReveal(session.userId, feedback.hatchedResult)
			outgoing.hatchedResult = feedback.hatchedResult
		end
	end
	idleStateEvent:FireClient(session.player, outgoing)
	task.defer(function()
		if session.closed then
			return
		end
		refreshVisuals(session, os.time())
	end)
end

local function finalize(session: Session)
	if session.closed then
		return
	end
	session.dummyAutoTraining = false
	session.closed = true
	if session.characterConn ~= nil then
		session.characterConn:Disconnect()
		session.characterConn = nil
	end
	if session.appearanceConn ~= nil then
		session.appearanceConn:Disconnect()
		session.appearanceConn = nil
	end
	lobbySpawnSeq[session.userId] = nil
	clearCarryVisual(session)
	if session.player.Parent ~= nil then
		session.player:SetAttribute("LobbyPvpEnabled", false)
		session.player:SetAttribute("CarryingCage", false)
	end
	local config = requireConfig()
	if config ~= nil then
		local nextProfile = IdleSessionDomain.tick(session.profile, config, os.time(), idleBonuses(session.userId))
		session.profile = nextProfile
	end
	local document = session.document
	if document ~= nil then
		pcall(function()
			document:SetCache(session.profile)
		end)
		pcall(document.Close, document)
	end
	if requestGate ~= nil then
		requestGate:forget(session.userId)
	end
	clearSessionVisuals(session)
	local slotIndex = session.slotIndex
	slotState = LobbyLayoutRules.releaseSlot(slotState, session.userId)
	if slotIndex ~= nil then
		LobbyWhiteboxAdapter.setPlotOwner(slotIndex, nil, nil)
	end
	sessions[session.userId] = nil
	autoMasteryReadyAt[session.userId] = nil
	pendingSlots[session.userId] = nil
	seen[session.userId] = nil
end

releasePending = function(userId: number)
	local slotIndex = pendingSlots[userId]
	pendingSlots[userId] = nil
	if slotIndex == nil then
		return
	end
	slotState = LobbyLayoutRules.releaseSlot(slotState, userId)
	LobbyWhiteboxAdapter.setPlotOwner(slotIndex, nil, nil)
	local plot = LobbyWhiteboxAdapter.getPlot(slotIndex)
	if plot ~= nil then
		clearPlot(plot)
	end
end

local function openProfile(player: Player): (any?, DataConfig.PlayerProfile?)
	local ok, document, profile = pcall(function()
		local doc = PlayerStore.getDocument(player.UserId)
		local opened = doc:Open()
		if type(opened) ~= "table" or opened.success ~= true then
			return nil, nil
		end
		local cache = doc:GetCache()
		return doc, IdleSessionDomain.cloneProfile(cache)
	end)
	if ok and document ~= nil and profile ~= nil and DataConfig.check(profile) == true then
		return document, profile
	end
	if ok and document ~= nil then
		closeDocument(document)
	end
	if RunService:IsStudio() then
		warn("[IdleLoop] Profile open failed in Studio; using an in-memory default profile")
		return nil, IdleSessionDomain.cloneProfile(DataConfig.default)
	end
	player:Kick("Failed to load profile")
	return nil, nil
end

local function notifySessionReady(player: Player)
	local snapshot: { (Player) -> () } = {}
	for index, callback in sessionReadyListeners do
		snapshot[index] = callback
	end
	for _, callback in snapshot do
		local ok, err = pcall(callback, player)
		if not ok then
			warn("[IdleLoop] session ready listener failed: " .. tostring(err))
		end
	end
end

local function sheetNumber(key: string, fallback: number): number
	local rows = TableData.rows("ConstDataSheet")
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

local function isLobbyFloor(player: Player): boolean
	local floor = player:GetAttribute("ActiveDungeonFloor")
	if type(floor) ~= "number" then
		floor = player:GetAttribute("ActiveFloor")
	end
	return not (type(floor) == "number" and floor == floor and floor > 0 and floor < math.huge)
end

local function applyLobbySpawn(player: Player): (boolean, CFrame?)
	if player.Parent == nil or not isLobbyFloor(player) then
		return true, nil
	end
	local cf = IdleLoopAdapter.getLobbyReturnCFrame(player.UserId)
	if cf == nil then
		return false, nil
	end
	local character = player.Character
	if character == nil or not character:IsDescendantOf(Workspace) then
		return false, cf
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false, cf
	end
	character:PivotTo(cf)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	return true, cf
end

local function teleportToLobbySpawn(player: Player)
	local userId = player.UserId
	local seq = (lobbySpawnSeq[userId] or 0) + 1
	lobbySpawnSeq[userId] = seq

	task.spawn(function()
		local deadline = os.clock() + 8
		local character = player.Character
		while
			(character == nil or not character:IsDescendantOf(Workspace))
			and player.Parent ~= nil
			and lobbySpawnSeq[userId] == seq
			and os.clock() < deadline
		do
			RunService.Heartbeat:Wait()
			character = player.Character
		end
		if player.Parent == nil or lobbySpawnSeq[userId] ~= seq or character == nil then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root == nil then
			root = character:WaitForChild("HumanoidRootPart", 8)
		end
		if player.Parent == nil or lobbySpawnSeq[userId] ~= seq or root == nil or not root:IsA("BasePart") then
			return
		end

		-- Wait one Heartbeat so Roblox's internal LoadCharacter/SpawnLocation placement finishes first.
		RunService.Heartbeat:Wait()
		if player.Parent == nil or lobbySpawnSeq[userId] ~= seq or not isLobbyFloor(player) then
			return
		end

		local _, targetCf = applyLobbySpawn(player)
		-- Re-verify over a short settle window in case appearance build or network ownership snaps back to origin.
		for _ = 1, 4 do
			task.wait(0.08)
			if
				player.Parent == nil
				or lobbySpawnSeq[userId] ~= seq
				or player.Character ~= character
				or not isLobbyFloor(player)
			then
				return
			end
			if targetCf ~= nil then
				local flatDistFromOrigin = Vector3.new(root.Position.X, 0, root.Position.Z).Magnitude
				local distToTarget = (root.Position - targetCf.Position).Magnitude
				if flatDistFromOrigin < 35 or distToTarget > 12 then
					applyLobbySpawn(player)
				end
			else
				local ok, resolvedCf = applyLobbySpawn(player)
				if ok then
					targetCf = resolvedCf
				end
			end
		end
	end)
end

local function onPlayerAdded(player: Player)
	if seen[player.UserId] then
		return
	end
	seen[player.UserId] = true
	if player.Parent == nil then
		seen[player.UserId] = nil
		return
	end

	local slotIndex: number? = nil
	local assigned, nextState, assignedSlot = LobbyLayoutRules.assignSlot(slotState, player.UserId)
	if assigned == true and type(nextState) == "table" and type(assignedSlot) == "number" then
		slotState = nextState :: LobbyLayoutRules.LobbySlotState
		slotIndex = assignedSlot
		pendingSlots[player.UserId] = assignedSlot
		LobbyWhiteboxAdapter.setPlotOwner(assignedSlot, player.UserId, ownerLabel(player))
	end

	local document, profile = openProfile(player)
	if player.Parent == nil or profile == nil then
		closeDocument(document)
		releasePending(player.UserId)
		if profile == nil then
			seen[player.UserId] = nil
		end
		return
	end

	pendingSlots[player.UserId] = nil
	local config = requireConfig()
	if config == nil then
		closeDocument(document)
		releasePending(player.UserId)
		return
	end
	local session: Session = {
		player = player,
		userId = player.UserId,
		slotIndex = slotIndex,
		profile = profile,
		document = document,
		pvpEnabled = slotState.pvpEnabledByUser[player.UserId] == true,
		dummyAutoTraining = false,
		activeWeaponType = DEFAULT_WEAPON,
		offlineEarned = 0,
		offlineElapsedSec = 0,
		showOfflineUntil = 0,
		offlineAcked = false,
		visualSignature = nil,
		visualConnections = {},
		hatchConnections = {},
		appliedPenLevel = nil,
		appliedDummyLevel = nil,
		pendingSpawnUid = nil,
		pendingSpawnSlot = nil,
		closed = false,
	}
	sessions[player.UserId] = session
	local joined, _offlineEarned, offlineElapsedSec =
		IdleSessionDomain.onJoin(profile, config, os.time(), idleBonuses(player.UserId))
	session.profile = joined
	commitProfile(session, joined)
	session.offlineEarned = 0
	session.offlineElapsedSec = if type(offlineElapsedSec) == "number" then offlineElapsedSec else 0
	session.showOfflineUntil = 0
	session.offlineAcked = true
	setPvpEnabled(session, session.pvpEnabled and entryBlockReason(joined) == nil)
	if IdleLoopAdapter.needsTutorial(player.UserId) then
		player:SetAttribute("TutorialActive", true)
	end
	session.characterConn = player.CharacterAdded:Connect(function()
		if session.closed then
			return
		end
		session.dummyAutoTraining = false
		syncCarryVisual(session)
		if player:GetAttribute("TutorialActive") == true then
			return
		end
		teleportToLobbySpawn(player)
	end)
	session.appearanceConn = player.CharacterAppearanceLoaded:Connect(function()
		if session.closed or player:GetAttribute("TutorialActive") == true or not isLobbyFloor(player) then
			return
		end
		local character = player.Character
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if root ~= nil and root:IsA("BasePart") then
			local flatOriginDist = Vector3.new(root.Position.X, 0, root.Position.Z).Magnitude
			if flatOriginDist < 35 then
				teleportToLobbySpawn(player)
			end
		end
	end)
	syncCarryVisual(session)
	if player:GetAttribute("TutorialActive") ~= true then
		teleportToLobbySpawn(player)
	end
	if document ~= nil then
		pcall(function()
			document:SetCache(joined)
		end)
	end
	pushState(session)
	if entryBlockReason(joined) ~= nil then
		notifyEntryBlockChanged(player)
	end
	notifySessionReady(player)
end

local function onPlayerRemoving(player: Player)
	local session = sessions[player.UserId]
	if session ~= nil then
		finalize(session)
		return
	end
	releasePending(player.UserId)
	seen[player.UserId] = nil
end

local function readPayload(value: unknown): { [string]: any }?
	if value == nil then
		return {}
	end
	if type(value) ~= "table" then
		return nil
	end
	return value :: { [string]: any }
end

local function readUid(value: unknown): string?
	if type(value) == "string" and #value > 0 and #value <= 80 then
		return value
	end
	return nil
end

local function readMonsterUids(value: unknown): { string }?
	if type(value) ~= "table" then
		return nil
	end
	local length = #value
	if length < 1 or length > 100 then
		return nil
	end
	local uids: { string } = {}
	local count = 0
	for index, rawUid in value do
		local uid = readUid(rawUid)
		if type(index) ~= "number" or index < 1 or index > length or index % 1 ~= 0 or uid == nil then
			return nil
		end
		uids[index] = uid
		count += 1
	end
	return if count == length then uids else nil
end

local function readWeapon(value: unknown): MasteryRules.WeaponType?
	if value == nil then
		return DEFAULT_WEAPON
	end
	if type(value) ~= "string" or not MasteryRules.isValidWeaponType(value) then
		return nil
	end
	return value :: MasteryRules.WeaponType
end

local function isNearOwnDummy(session: Session, padding: number): boolean
	local player = session.player
	if player.Parent == nil then
		return false
	end
	local character = player.Character
	if character == nil then
		return false
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	local slotIndex = session.slotIndex
	if slotIndex == nil then
		return false
	end
	local plot = LobbyWhiteboxAdapter.getPlot(slotIndex)
	if plot == nil then
		return false
	end
	local dummy = findNamed(plot, "TrainingDummy")
	if dummy == nil then
		return false
	end
	local dummyRoot = dummy.PrimaryPart or dummy:FindFirstChild("Body")
	if dummyRoot == nil or not dummyRoot:IsA("BasePart") then
		return false
	end
	local config = requireConfig()
	local fallbackRadius = if config ~= nil then config.dummyAuto.autoRadiusStuds else 5
	local dummyRadius = plot:GetAttribute("DummyAutoRadius")
	local radius = if type(dummyRadius) == "number"
			and dummyRadius == dummyRadius
			and dummyRadius > 0
		then dummyRadius
		else fallbackRadius
	local dx = root.Position.X - dummyRoot.Position.X
	local dz = root.Position.Z - dummyRoot.Position.Z
	local limit = radius + padding
	return dx * dx + dz * dz <= limit * limit
end

local function applyRemote(session: Session, action: string, payload: { [string]: any })
	local feedback: ActionFeedback? = nil
	if action == "PlaceStarterEgg" then
		feedback = placeStarterEgg(session)
	elseif action == "HatchEgg" then
		local eggUid = payload.eggUid
		if eggUid ~= nil and (type(eggUid) ~= "string" or #eggUid == 0 or #eggUid > 80) then
			return
		end
		local destination = payload.destination
		if destination ~= nil and destination ~= "Pen" and destination ~= "Inventory" then
			return
		end
		local resolvedDestination: PenIdleRules.HatchDestination? = nil
		if destination == "Pen" or destination == "Inventory" then
			resolvedDestination = destination
		end
		local hatchedOk, reason, hatchedResult =
			hatchEgg(session, if type(eggUid) == "string" then eggUid else nil, resolvedDestination)
		feedback = {
			action = "HatchEgg",
			ok = hatchedOk,
			reason = if not hatchedOk then reason else nil,
			changed = hatchedOk,
			hatchedResult = if hatchedOk then hatchedResult else nil,
		}
	elseif action == "UpgradePen" then
		local ok, reason = upgradePen(session)
		feedback = {
			action = "UpgradePen",
			ok = ok,
			reason = reason,
			changed = ok,
		}
	elseif action == "UpgradeDummy" then
		local ok, reason = upgradeDummy(session)
		feedback = {
			action = "UpgradeDummy",
			ok = ok,
			reason = reason,
			changed = ok,
		}
	elseif action == "HitDummy" then
		local weaponType = readWeapon(payload.weaponType)
		if weaponType == nil then
			return
		end
		local autoTrain = payload.autoTrain == true
		hitDummy(session, weaponType, autoTrain)
	elseif action == "SetDummyAutoTrain" then
		local active = payload.active == true
		if not active then
			session.dummyAutoTraining = false
		elseif session.profile.carryingCage == nil and isNearOwnDummy(session, 4) then
			session.dummyAutoTraining = true
		end
		syncSessionAttributes(session)
	elseif action == "TogglePvp" then
		if not isLobbyFloor(session.player) then
			feedback = { action = action, ok = false, reason = "InDungeon" }
		else
			local enabled = not session.pvpEnabled
			local ok = true
			local reason: CageCarryRules.EntryBlockReason? = nil
			if enabled then
				ok, reason = IdleLoopAdapter.canEnablePvp(session.userId)
			end
			if ok then
				setPvpEnabled(session, enabled)
			end
			feedback = { action = action, ok = ok, reason = reason }
		end
	elseif action == "PlaceCarriedCage" or action == "StoreCarriedCage" or action == "PlaceStoredCage" then
		local config = requireConfig()
		if config == nil then
			return
		end
		if action == "PlaceCarriedCage" or action == "StoreCarriedCage" then
			local insidePen = isPlayerInsideOwnPen(session)
			local allowed, blockReason = CageCarryRules.canResolveCarriedCageAction(
				session.profile.carryingCage,
				not isLobbyFloor(session.player),
				insidePen
			)
			if not allowed then
				feedback = { action = action, ok = false, reason = blockReason }
			elseif action == "PlaceCarriedCage" then
				local carried = session.profile.carryingCage
				if carried == nil then
					return
				end
				local ok, nextOrReason = IdleSessionDomain.placeCarriedCageInPen(session.profile, config, os.time())
				feedback = commitPlacement(session, action, carried.uid, ok, nextOrReason)
			else
				local ok, nextOrReason = IdleSessionDomain.storeCarriedCageInInventory(session.profile, config)
				if ok and type(nextOrReason) == "table" then
					commitProfile(session, nextOrReason)
				end
				feedback =
					{ action = action, ok = ok, reason = if type(nextOrReason) == "string" then nextOrReason else nil }
			end
		else
			local cageUid = readUid(payload.cageUid)
			if cageUid == nil then
				return
			end
			local ok, nextOrReason = IdleSessionDomain.placeStoredCageInPen(session.profile, config, cageUid, os.time())
			feedback = commitPlacement(session, action, cageUid, ok, nextOrReason)
		end
	elseif action == "AckOfflineReward" then
		session.offlineAcked = true
		session.offlineEarned = 0
		session.offlineElapsedSec = 0
	elseif action == "ExitDummyTrain" then
		session.dummyAutoTraining = false
		syncSessionAttributes(session)
		if session.profile.carryingCage ~= nil then
			return
		end
		local player = session.player
		if player.Parent == nil then
			return
		end
		local character = player.Character
		if character == nil then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root == nil or not root:IsA("BasePart") then
			return
		end
		local slotIndex = session.slotIndex
		if slotIndex == nil then
			return
		end
		local plot = LobbyWhiteboxAdapter.getPlot(slotIndex)
		if plot == nil then
			return
		end
		local dummy = findNamed(plot, "TrainingDummy")
		if dummy == nil then
			return
		end
		local dummyRoot = dummy.PrimaryPart or dummy:FindFirstChild("Body")
		if dummyRoot == nil or not dummyRoot:IsA("BasePart") then
			return
		end
		local dummyPos = { x = dummyRoot.Position.X, y = dummyRoot.Position.Y, z = dummyRoot.Position.Z }
		local plotPivot = plot:GetPivot()
		local dummyFacing = { x = plotPivot.LookVector.X, z = plotPivot.LookVector.Z }
		local config = requireConfig()
		local exitOffset = if config ~= nil then config.dummyAuto.exitOffsetRightStuds else 5
		local exitPos = DummyAutoTrainRules.computeExitPosition(dummyPos, dummyFacing, exitOffset)
		local depthAttr = plot:GetAttribute("PlotDepth")
		local depth = 0
		if
			type(depthAttr) == "number"
			and depthAttr == depthAttr
			and depthAttr > -math.huge
			and depthAttr < math.huge
		then
			depth = depthAttr
		end
		local gate = plotPivot.Position + plotPivot.LookVector * (depth * 0.5)
		local origin = Vector3.new(exitPos.x, root.Position.Y, exitPos.z)
		local look = Vector3.new(gate.X, origin.Y, gate.Z)
		if (look - origin).Magnitude < 1e-3 then
			root.CFrame = CFrame.new(origin)
		else
			root.CFrame = CFrame.lookAt(origin, look)
		end
		root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
	elseif action == "DeployMonster" then
		local uid = readUid(payload.monsterUid)
		if uid == nil then
			return
		end
		local config = requireConfig()
		if config == nil then
			return
		end
		local deployedOk, nextOrReason = IdleSessionDomain.deployMonster(session.profile, config, uid)
		if deployedOk and type(nextOrReason) == "table" then
			commitProfile(session, nextOrReason :: DataConfig.PlayerProfile)
		end
		feedback = {
			action = "DeployMonster",
			ok = deployedOk == true and type(nextOrReason) == "table",
			reason = if type(nextOrReason) == "string" then nextOrReason else nil,
		}
	elseif action == "RecallMonster" then
		local uid = readUid(payload.monsterUid)
		if uid == nil then
			return
		end
		local config = requireConfig()
		if config == nil then
			return
		end
		local recalledOk, nextOrReason = IdleSessionDomain.recallMonster(session.profile, uid, config)
		if recalledOk and type(nextOrReason) == "table" then
			commitProfile(session, nextOrReason :: DataConfig.PlayerProfile)
		end
		feedback = {
			action = "RecallMonster",
			ok = recalledOk == true and type(nextOrReason) == "table",
			reason = if type(nextOrReason) == "string" then nextOrReason else nil,
		}
	elseif action == "SwapMonster" then
		local deployedUid = readUid(payload.deployedUid)
		local inventoryUid = readUid(payload.inventoryUid)
		if deployedUid == nil or inventoryUid == nil then
			return
		end
		local swappedOk, nextOrReason = IdleSessionDomain.swapMonster(session.profile, deployedUid, inventoryUid)
		if swappedOk and type(nextOrReason) == "table" then
			commitProfile(session, nextOrReason :: DataConfig.PlayerProfile)
		end
		feedback = {
			action = "SwapMonster",
			ok = swappedOk == true and type(nextOrReason) == "table",
			reason = if type(nextOrReason) == "string" then nextOrReason else nil,
		}
	elseif action == "AutoDeployBest" then
		local config = requireConfig()
		if config == nil then
			return
		end
		local optimizedOk, nextOrReason, changed = IdleSessionDomain.autoDeployBest(session.profile, config)
		if optimizedOk and type(nextOrReason) == "table" and changed == true then
			commitProfile(session, nextOrReason :: DataConfig.PlayerProfile)
		end
		feedback = {
			action = "AutoDeployBest",
			ok = optimizedOk == true and type(nextOrReason) == "table",
			reason = if type(nextOrReason) == "string" then nextOrReason else nil,
			changed = changed == true,
		}
	elseif action == "ReleaseMonster" then
		local uid = readUid(payload.monsterUid)
		if uid == nil then
			return
		end
		local releasedOk, nextOrReason = IdleSessionDomain.releaseMonster(session.profile, uid)
		if releasedOk and type(nextOrReason) == "table" then
			commitProfile(session, nextOrReason :: DataConfig.PlayerProfile)
		end
		feedback = {
			action = "ReleaseMonster",
			ok = releasedOk == true and type(nextOrReason) == "table",
			reason = if type(nextOrReason) == "string" then nextOrReason else nil,
		}
	elseif action == "SetMonsterLocked" then
		local uid = readUid(payload.monsterUid)
		local locked = payload.locked
		if uid == nil or type(locked) ~= "boolean" then
			return
		end
		local ok, nextOrReason = IdleSessionDomain.setMonsterLocked(session.profile, uid, locked)
		if ok and type(nextOrReason) == "table" then
			commitProfile(session, nextOrReason)
		end
		feedback = { action = action, ok = ok, reason = if type(nextOrReason) == "string" then nextOrReason else nil }
	elseif action == "DismantleMonsters" or action == "DismantleMonstersByGrade" then
		local config = requireConfig()
		if config == nil then
			return
		end
		local ok, nextOrReason, result
		if action == "DismantleMonsters" then
			local uids = readMonsterUids(payload.monsterUids)
			if uids == nil then
				return
			end
			ok, nextOrReason, result = IdleSessionDomain.dismantleMonsters(session.profile, config, uids)
		else
			local maxGradeId = payload.maxGradeId
			if type(maxGradeId) ~= "number" or maxGradeId < 1 or maxGradeId > 5 or maxGradeId % 1 ~= 0 then
				return
			end
			ok, nextOrReason, result =
				IdleSessionDomain.dismantleMonstersByMaxGrade(session.profile, config, maxGradeId)
		end
		if ok and type(nextOrReason) == "table" then
			commitProfile(session, nextOrReason)
		end
		feedback = {
			action = action,
			ok = ok,
			reason = if type(nextOrReason) == "string" then nextOrReason else nil,
			goldGained = if ok and result ~= nil then result.goldGained else nil,
			dismantledCount = if ok and result ~= nil then #result.dismantledUids else nil,
		}
	elseif action == "SetCageLocked" then
		local uid = readUid(payload.cageUid)
		local locked = payload.locked
		if uid == nil or type(locked) ~= "boolean" then
			return
		end
		local ok, nextOrReason = IdleSessionDomain.setCageLocked(session.profile, uid, locked)
		if ok and type(nextOrReason) == "table" then
			commitProfile(session, nextOrReason)
		end
		feedback = { action = action, ok = ok, reason = if type(nextOrReason) == "string" then nextOrReason else nil }
	elseif action == "SellCages" or action == "SellCagesByGrade" then
		local config = requireConfig()
		if config == nil then
			return
		end
		local ok, nextOrReason, result
		if action == "SellCages" then
			local uids = readMonsterUids(payload.cageUids)
			if uids == nil then
				return
			end
			ok, nextOrReason, result = IdleSessionDomain.sellCages(session.profile, config, uids)
		else
			local maxGradeId = payload.maxGradeId
			if type(maxGradeId) ~= "number" or maxGradeId < 1 or maxGradeId > 5 or maxGradeId % 1 ~= 0 then
				return
			end
			ok, nextOrReason, result = IdleSessionDomain.sellCagesByMaxGrade(session.profile, config, maxGradeId)
		end
		if ok and type(nextOrReason) == "table" then
			commitProfile(session, nextOrReason)
		end
		feedback = {
			action = action,
			ok = ok,
			reason = if type(nextOrReason) == "string" then nextOrReason else nil,
			goldGained = if ok and result ~= nil then result.goldGained else nil,
			dismantledCount = if ok and result ~= nil then #result.soldUids else nil,
		}
	elseif action == "SellCarriedCage" then
		local config = requireConfig()
		if config == nil then
			return
		end
		local ok, nextOrReason, refund = IdleSessionDomain.sellCarriedCage(session.profile, config)
		if ok and type(nextOrReason) == "table" then
			commitProfile(session, nextOrReason)
		end
		feedback = {
			action = action,
			ok = ok,
			reason = if type(nextOrReason) == "string" then nextOrReason else nil,
			goldGained = if ok then refund else nil,
			dismantledCount = if ok then 1 else nil,
		}
	elseif action == "ClaimOfflineGold" then
		if not isLobbyFloor(session.player) or session.slotIndex == nil then
			return
		end
		local plot = LobbyWhiteboxAdapter.getPlot(session.slotIndex)
		local character = session.player.Character
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if plot == nil or root == nil or not root:IsA("BasePart") then
			return
		end
		local anchorInst = plot:FindFirstChild("OfflineGoldPileAnchor", true)
		local anchorPos: Vector3? = nil
		if anchorInst ~= nil and anchorInst:IsA("BasePart") then
			anchorPos = anchorInst.Position
		elseif anchorInst ~= nil and anchorInst:IsA("Attachment") then
			anchorPos = anchorInst.WorldPosition
		else
			local sign = plot:FindFirstChild("PenUpgradeSign", true)
			if sign ~= nil and sign:IsA("BasePart") then
				local pivot = plot:GetPivot()
				anchorPos = sign.Position - pivot.RightVector * 8 - pivot.LookVector * 8
			else
				local pivot = plot:GetPivot()
				local depthAttr = plot:GetAttribute("PlotDepth")
				local depth = if type(depthAttr) == "number" and depthAttr > 0 then depthAttr else 130
				anchorPos = pivot:PointToWorldSpace(Vector3.new(-15, 0, -(depth * 0.5 + 10)))
			end
		end
		if anchorPos ~= nil then
			local dx = root.Position.X - anchorPos.X
			local dz = root.Position.Z - anchorPos.Z
			if dx * dx + dz * dz > 18 * 18 then
				return
			end
		end
		local ok, nextOrReason, claimed = IdleSessionDomain.claimOfflineGold(session.profile)
		if ok and type(nextOrReason) == "table" then
			commitProfile(session, nextOrReason)
		end
		feedback = {
			action = action,
			ok = ok,
			reason = if type(nextOrReason) == "string" then nextOrReason else nil,
			goldGained = if ok then claimed else nil,
		}
	end
	pushState(session, feedback)
end

local function tickSessions()
	local config = requireConfig()
	if config == nil then
		return
	end
	local now = os.time()
	local active: { Session } = {}
	for _, session in sessions do
		table.insert(active, session)
	end
	for _, session in active do
		if not session.closed and session.player.Parent ~= nil then
			if session.slotIndex then
				PenWorkoutAdapter.step(LobbyWhiteboxAdapter.getPlot(session.slotIndex), gymRng)
			end
			local previousGold = session.profile.gold
			local previousStamp = session.profile.lastActiveUnix
			local nextProfile = IdleSessionDomain.tick(session.profile, config, now, idleBonuses(session.userId))
			if nextProfile.gold ~= previousGold or nextProfile.lastActiveUnix ~= previousStamp then
				commitProfile(session, nextProfile)
			end
			pushState(session)
		end
	end
end

local function shutdown()
	loopAlive = false
	if addedConnection ~= nil then
		addedConnection:Disconnect()
		addedConnection = nil
	end
	if removingConnection ~= nil then
		removingConnection:Disconnect()
		removingConnection = nil
	end
	if actionConnection ~= nil then
		actionConnection:Disconnect()
		actionConnection = nil
	end
	local pending: { Session } = {}
	for _, session in sessions do
		table.insert(pending, session)
	end
	for _, session in pending do
		finalize(session)
	end
end

function IdleLoopAdapter.init(boot: LobbyWhiteboxAdapter.LobbyBoot)
	if started then
		return
	end
	started = true
	loopAlive = true
	-- Register before PlayerStore so this final tick runs while documents are still open.
	game:BindToClose(shutdown)
	PlayerStore = require(script.Parent.Parent.Core.PlayerStore)
	slotState = LobbyLayoutRules.createState(boot.maxPlayers)
	PenWorkoutAdapter.publish()

	local constRows = TableData.rows("ConstDataSheet")
	equipInventoryMaxTotal = math.max(1, math.floor(sheetNumber("EquipInventoryMaxTotal", 200)))
	idleConfig = IdleSessionDomain.buildConfig({
		consts = constRows,
		grades = TableData.rows("GradeDataSheet"),
		monsters = TableData.rows("MonsterDataSheet"),
		eggs = TableData.rows("EggDataSheet"),
		facilities = TableData.rows("FacilityUpgradeDataSheet"),
	})
	loadPresentation()
	loadHunterLevels()

	local idleAction: RemoteEvent
	idleAction, idleStateEvent, hunterLevelUpEvent = ensureRemotes()
	requestGate = RequestGate.new({
		Actions = {
			PlaceStarterEgg = 0.25,
			HatchEgg = 0.25,
			UpgradePen = 0.25,
			UpgradeDummy = 0.25,
			HitDummy = 0.15,
			TogglePvp = 0.5,
			DeployMonster = 0.25,
			RecallMonster = 0.25,
			SwapMonster = 0.25,
			AutoDeployBest = 0.25,
			ReleaseMonster = 0.25,
			SetMonsterLocked = 0.15,
			DismantleMonsters = 0.25,
			DismantleMonstersByGrade = 0.35,
			ExitDummyTrain = 0.25,
			SetDummyAutoTrain = 0.15,
			AckOfflineReward = 0.25,
			PlaceCarriedCage = 0.25,
			StoreCarriedCage = 0.25,
			PlaceStoredCage = 0.25,
			SetCageLocked = 0.15,
			SellCages = 0.25,
			SellCagesByGrade = 0.35,
			SellCarriedCage = 0.25,
			ClaimOfflineGold = 0.35,
		},
		Capacity = 12,
		RefillPerSecond = 6,
		MaxActionLength = 32,
		Clock = os.clock,
	})

	actionConnection = idleAction.OnServerEvent:Connect(function(player: Player, action: unknown, payload: unknown)
		if player.Parent == nil or type(action) ~= "string" then
			return
		end
		local session = sessions[player.UserId]
		if session == nil or session.closed or requestGate == nil then
			return
		end
		if requestGate:check(player.UserId, action) ~= true then
			return
		end
		local body = readPayload(payload)
		if body == nil then
			return
		end
		applyRemote(session, action, body)
	end)

	addedConnection = Players.PlayerAdded:Connect(function(player)
		task.spawn(onPlayerAdded, player)
	end)
	removingConnection = Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		while loopAlive do
			task.wait(1)
			if loopAlive then
				tickSessions()
			end
		end
	end)
end

local function masteryValue(mastery: DataConfig.WeaponMastery, weaponType: MasteryRules.WeaponType): number
	local value = if weaponType == "Greatsword"
		then mastery.Greatsword
		elseif weaponType == "Hammer" then mastery.Hammer
		elseif weaponType == "DualBlades" then mastery.DualBlades
		else mastery.Staff
	if type(value) ~= "number" or value ~= value or value >= math.huge or value <= -math.huge then
		return 0
	end
	return value
end

function IdleLoopAdapter.getActiveMastery(userId: number, weaponType: MasteryRules.WeaponType): number
	local session = sessions[userId]
	if session == nil or session.closed or not MasteryRules.isValidWeaponType(weaponType) then
		return 0
	end
	return masteryValue(session.profile.weaponMastery, weaponType)
end

function IdleLoopAdapter.applyCombatDummyHit(userId: number, weaponType: MasteryRules.WeaponType): (boolean, number?)
	local session = sessions[userId]
	if
		session == nil
		or session.closed
		or session.profile.carryingCage ~= nil
		or not MasteryRules.isValidWeaponType(weaponType)
	then
		return false, nil
	end
	local ok, expGained = applyDummyHitExpAndLevelUp(session, weaponType, nil)
	if not ok then
		return false, nil
	end
	pushState(session)
	return true, expGained
end

function IdleLoopAdapter.fireHunterLevelUp(
	player: Player?,
	payload: {
		oldLevel: number,
		newLevel: number,
		skillPointsGained: number,
		milestones: { number },
		newlyUnlockedSlot: string?,
		baseHpDelta: number?,
		baseDamageDelta: number?,
	}
)
	local remote = hunterLevelUpEvent
	if remote == nil or player == nil or player.Parent == nil then
		return
	end
	local hpDelta, damageDelta = HunterLevelRules.getBaseStatDelta(payload.oldLevel, payload.newLevel, hunterLevels)
	if type(payload.baseHpDelta) == "number" and payload.baseHpDelta == payload.baseHpDelta then
		hpDelta = math.max(0, payload.baseHpDelta)
	end
	if type(payload.baseDamageDelta) == "number" and payload.baseDamageDelta == payload.baseDamageDelta then
		damageDelta = math.max(0, payload.baseDamageDelta)
	end
	remote:FireClient(player, {
		oldLevel = payload.oldLevel,
		newLevel = payload.newLevel,
		skillPointsGained = payload.skillPointsGained,
		milestones = payload.milestones,
		newlyUnlockedSlot = payload.newlyUnlockedSlot,
		baseHpDelta = hpDelta,
		baseDamageDelta = damageDelta,
	})
end

function IdleLoopAdapter.hasEquipInventoryOverflow(userId: number): boolean
	local session = sessions[userId]
	if session == nil or session.closed then
		return false
	end
	return equipTotalCount(session.profile) > equipInventoryMaxTotal
end

function IdleLoopAdapter.getHighestClearedFloor(userId: number): number
	local session = sessions[userId]
	if session == nil or session.closed then
		return 0
	end
	local cleared = session.profile.highestClearedFloor
	if type(cleared) ~= "number" or cleared ~= cleared or cleared < 0 or cleared >= math.huge then
		return 0
	end
	return math.clamp(math.floor(cleared), 0, 15)
end

function IdleLoopAdapter.recordBossClear(
	userId: number,
	floorNumber: number,
	floorConfigs: { [number]: EquipmentSlotUnlockRules.FloorUnlockConfig }
): (boolean, string?)
	local session = sessions[userId]
	if session == nil or session.closed then
		return false, nil
	end
	if type(floorNumber) ~= "number" or floorNumber ~= floorNumber or floorNumber < 1 or floorNumber > 15 then
		return false, nil
	end
	local cleared = math.floor(floorNumber)
	local previous = IdleLoopAdapter.getHighestClearedFloor(userId)
	if cleared <= previous then
		return false, nil
	end
	local nextProfile = IdleSessionDomain.cloneProfile(session.profile)
	nextProfile.highestClearedFloor = cleared
	commitProfile(session, nextProfile)
	pushState(session)
	local newlyUnlockedSlot = EquipmentSlotUnlockRules.getNewlyUnlockedSlotOnClear(cleared, floorConfigs)
	return true, newlyUnlockedSlot
end

function IdleLoopAdapter.syncAttributes(userId: number)
	local session = sessions[userId]
	if session == nil or session.closed then
		return
	end
	syncSessionAttributes(session)
end

function IdleLoopAdapter.flushDocument(userId: number): boolean
	local session = sessions[userId]
	if session == nil or session.closed then
		return false
	end
	local document = session.document
	if document == nil then
		-- Studio fallback in-memory session
		return RunService:IsStudio()
	end
	local cacheOk = pcall(function()
		document:SetCache(session.profile)
	end)
	if not cacheOk then
		return false
	end
	local saveOk, result = pcall(function()
		return document:Save()
	end)
	if not saveOk then
		return false
	end
	if type(result) == "table" then
		return result.success == true
	end
	return result == true or result == nil
end

export type CombatBridge = {
	weaponType: MasteryRules.WeaponType,
	pvpEnabled: boolean,
	dummyAutoTraining: boolean,
	slotIndex: number?,
}

function IdleLoopAdapter.getCombatBridge(userId: number): CombatBridge?
	local session = sessions[userId]
	if session == nil or session.closed then
		return nil
	end
	return {
		weaponType = session.activeWeaponType,
		pvpEnabled = session.pvpEnabled,
		dummyAutoTraining = session.dummyAutoTraining == true,
		slotIndex = session.slotIndex,
	}
end

local function wholeNumber(value: number, minimum: number): number
	if value ~= value or value >= math.huge or value <= -math.huge then
		return minimum
	end
	local whole = math.floor(value)
	if whole < minimum then
		return minimum
	end
	return whole
end

function IdleLoopAdapter.getHunterLevel(userId: number): number
	local session = sessions[userId]
	if session == nil or session.closed then
		return 1
	end
	return wholeNumber(session.profile.hunterLevel, 1)
end

function IdleLoopAdapter.getSlotIndex(userId: number): number?
	local slotIndex = slotState.slotByUser[userId]
	if type(slotIndex) ~= "number" then
		return nil
	end
	return slotIndex
end

function IdleLoopAdapter.canEnterDungeon(userId: number): (boolean, CageCarryRules.EntryBlockReason?)
	local session = sessions[userId]
	local config = requireConfig()
	if session == nil or session.closed or config == nil then
		return true, nil
	end
	return IdleSessionDomain.canEnterDungeon(session.profile, config)
end

function IdleLoopAdapter.canEnablePvp(userId: number): (boolean, CageCarryRules.EntryBlockReason?)
	local session = sessions[userId]
	local config = requireConfig()
	if session == nil or session.closed or config == nil then
		return true, nil
	end
	return IdleSessionDomain.canEnablePvp(session.profile, config)
end

function IdleLoopAdapter.onEntryBlockChanged(callback: (Player) -> ()): () -> ()
	table.insert(entryBlockListeners, callback)
	return function()
		local index = table.find(entryBlockListeners, callback)
		if index ~= nil then
			table.remove(entryBlockListeners, index)
		end
	end
end

function IdleLoopAdapter.isCarryingCage(userId: number): boolean
	local session = sessions[userId]
	return session ~= nil and not session.closed and session.profile.carryingCage ~= nil
end

function IdleLoopAdapter.needsTutorial(userId: number): boolean
	local session = sessions[userId]
	if session == nil or session.closed then
		return false
	end
	return not DataConfig.isTutorialCompleted(session.profile)
end

function IdleLoopAdapter.markTutorialCompleted(userId: number)
	local session = sessions[userId]
	if session == nil or session.closed then
		return
	end
	local nextProfile = IdleSessionDomain.cloneProfile(session.profile)
	nextProfile.tutorialCompleted = true
	commitProfile(session, nextProfile)
	session.player:SetAttribute("TutorialActive", false)
	pushState(session)
end

function IdleLoopAdapter.clearDummyAutoTraining(userId: number)
	local session = sessions[userId]
	if session == nil or session.closed then
		return
	end
	session.dummyAutoTraining = false
	syncSessionAttributes(session)
end

function IdleLoopAdapter.startCarryCage(userId: number, eggId: number, sourceFloor: number): boolean
	local session = sessions[userId]
	local config = requireConfig()
	if session == nil or session.closed or session.player.Parent == nil or config == nil then
		return false
	end
	local ok, nextProfile = IdleSessionDomain.startCarryCage(
		session.profile,
		config,
		newUid("cage"),
		eggId,
		os.time(),
		sourceFloor,
		rollAcquisitionGrade(config, eggId)
	)
	if not ok or type(nextProfile) ~= "table" then
		return false
	end
	commitProfile(session, nextProfile)
	pushState(session)
	return true
end

function IdleLoopAdapter.getLobbyReturnCFrame(userId: number): CFrame?
	local session = sessions[userId]
	local slotIndex = if session ~= nil and not session.closed then session.slotIndex else nil
	if slotIndex == nil then
		return nil
	end
	local side = sheetNumber("LobbyPlotSideLength", 50)
	local depth = sheetNumber("LobbyPlotDepth", side)
	local layout: LobbyLayoutRules.LobbyLayoutConfig = {
		maxPlayers = math.max(slotIndex, sheetNumber("LobbyMaxPlayers", 12)),
		plotCenterDist = sheetNumber("LobbyPlotCenterDist", 155),
		plotSideLength = side,
		plotDepth = depth,
		dummyOffset = sheetNumber("LobbyPlotDummyOffset", 59),
		dummyLateralOffset = sheetNumber("LobbyPlotDummyLateralOffset", 16),
		groundY = 0,
	}
	local plot: LobbyLayoutRules.PlotTransform? = nil
	for _, candidate in LobbyLayoutRules.computeAllPlots(layout) do
		if candidate.slotIndex == slotIndex then
			plot = candidate
			break
		end
	end
	if plot == nil then
		return nil
	end
	local exitOffset = if idleConfig ~= nil
		then idleConfig.dummyAuto.exitOffsetRightStuds
		else sheetNumber("DummyExitOffsetRightStuds", -14)
	local spawn = LobbyLayoutRules.computeLobbySpawn(plot, depth, exitOffset)
	local height = (layout.groundY or 0) + 4
	local origin = Vector3.new(spawn.position.x, height, spawn.position.z)
	local look = Vector3.new(spawn.lookTarget.x, height, spawn.lookTarget.z)
	if (origin - look).Magnitude < 1e-3 then
		return CFrame.new(origin)
	end
	return CFrame.lookAt(origin, look)
end

function IdleLoopAdapter.getLobbyReturnPosition(userId: number): Vector3?
	local cf = IdleLoopAdapter.getLobbyReturnCFrame(userId)
	return if cf ~= nil then cf.Position else nil
end

function IdleLoopAdapter.grantDroppedEgg(userId: number, eggId: number): boolean
	local session = sessions[userId]
	local config = idleConfig
	if session == nil or session.closed or config == nil then
		return false
	end
	if type(eggId) ~= "number" or eggId ~= eggId or eggId <= 0 or eggId >= math.huge or eggId ~= math.floor(eggId) then
		return false
	end
	local placedOk, placedOrReason = IdleSessionDomain.placeEgg(
		session.profile,
		config,
		eggId,
		newUid("egg"),
		os.time(),
		rollAcquisitionGrade(config, eggId)
	)
	if placedOk ~= true or type(placedOrReason) ~= "table" then
		return false
	end
	commitProfile(session, placedOrReason :: DataConfig.PlayerProfile)
	pushState(session)
	return true
end

function IdleLoopAdapter.getProfile(userId: number): DataConfig.PlayerProfile?
	local session = sessions[userId]
	if session == nil or session.closed then
		return nil
	end
	return IdleSessionDomain.cloneProfile(session.profile)
end

function IdleLoopAdapter.updateProfile(
	userId: number,
	nextProfile: DataConfig.PlayerProfile,
	syncIdleHud: boolean?
): boolean
	local session = sessions[userId]
	if session == nil or session.closed or DataConfig.check(nextProfile) ~= true then
		return false
	end
	commitProfile(session, IdleSessionDomain.cloneProfile(nextProfile))
	if syncIdleHud ~= false then
		pushState(session)
	end
	return true
end

function IdleLoopAdapter.onSessionReady(callback: (player: Player) -> ()): () -> ()
	table.insert(sessionReadyListeners, callback)
	local pending: { Player } = {}
	for _, session in sessions do
		if not session.closed and session.player.Parent ~= nil then
			table.insert(pending, session.player)
		end
	end
	for _, readyPlayer in pending do
		task.defer(function()
			if table.find(sessionReadyListeners, callback) == nil then
				return
			end
			local session = sessions[readyPlayer.UserId]
			if session == nil or session.closed or readyPlayer.Parent == nil then
				return
			end
			local ok, err = pcall(callback, readyPlayer)
			if not ok then
				warn("[IdleLoop] session ready listener failed: " .. tostring(err))
			end
		end)
	end
	return function()
		local index = table.find(sessionReadyListeners, callback)
		if index ~= nil then
			table.remove(sessionReadyListeners, index)
		end
	end
end

function IdleLoopAdapter.grantGold(userId: number, amount: number): boolean
	local session = sessions[userId]
	if session == nil or session.closed then
		return false
	end
	local granted, nextOrReason = IdleSessionDomain.grantGold(session.profile, amount)
	if not granted or type(nextOrReason) ~= "table" then
		return false
	end
	commitProfile(session, nextOrReason)
	pushState(session)
	return true
end

function IdleLoopAdapter.setGold(userId: number, amount: number): boolean
	local session = sessions[userId]
	if session == nil or session.closed then
		return false
	end
	local replaced, nextOrReason = IdleSessionDomain.setGold(session.profile, amount)
	if not replaced or type(nextOrReason) ~= "table" then
		return false
	end
	commitProfile(session, nextOrReason)
	pushState(session)
	return true
end

function IdleLoopAdapter.grantHunterExp(userId: number, amount: number): (boolean, number, number)
	local session = sessions[userId]
	if session == nil or session.closed then
		return false, 0, 0
	end
	local oldLevel = session.profile.hunterLevel
	local gained = HunterLevelRules.addExp({
		hunterLevel = session.profile.hunterLevel,
		hunterExp = session.profile.hunterExp,
		skillPoints = session.profile.skillPoints,
	}, hunterLevels, amount)
	local nextProfile = IdleSessionDomain.cloneProfile(session.profile)
	nextProfile.hunterLevel = wholeNumber(gained.state.hunterLevel, 1)
	nextProfile.hunterExp = math.max(0, gained.state.hunterExp)
	nextProfile.skillPoints = wholeNumber(gained.state.skillPoints, 0)
	commitProfile(session, nextProfile)
	pushState(session)
	if gained.levelsGained > 0 and session.player.Parent ~= nil then
		IdleLoopAdapter.fireHunterLevelUp(session.player, {
			oldLevel = oldLevel,
			newLevel = nextProfile.hunterLevel,
			skillPointsGained = gained.skillPointsGained,
			milestones = HunterLevelRules.collectReachedMilestones(oldLevel, nextProfile.hunterLevel),
			newlyUnlockedSlot = nil,
		})
	end
	return true, nextProfile.hunterLevel, nextProfile.hunterExp
end

function IdleLoopAdapter.setActiveWeapon(userId: number, weaponType: MasteryRules.WeaponType): boolean
	local session = sessions[userId]
	if session == nil or session.closed or not MasteryRules.isValidWeaponType(weaponType) then
		return false
	end
	if session.activeWeaponType ~= weaponType then
		session.activeWeaponType = weaponType
		pushState(session)
	end
	return true
end

return IdleLoopAdapter
