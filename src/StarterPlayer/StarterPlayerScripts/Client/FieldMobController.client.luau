--!strict
-- Client field-mob interpolator. Server never creates these parts.
-- Nameplates and loot popups are stud-scaled BillboardGuis.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnimationDriver = require(ReplicatedStorage.Core.AnimationDriver)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local TableData = require(ReplicatedStorage.Core.TableData)
local DungeonTableLoader = require(ReplicatedStorage.Shared.Config.DungeonTableLoader)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local AnimationContractRules = require(ReplicatedStorage.Shared.Rules.AnimationContractRules)
local SettingsRules = require(ReplicatedStorage.Shared.Rules.SettingsRules)
local MobMotionBuffer = require(ReplicatedStorage.Shared.Util.MobMotionBuffer)
local MobMotionCodec = require(ReplicatedStorage.Shared.Util.MobMotionCodec)
local UITheme = require(script.Parent.UI.UITheme)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local SoundManager = require(script.Parent.Systems.SoundManager)

local LOOT_LIFE = 1.1
local LOOT_RISE = 3.2
local FLASH_SEC = 0.12
local ATTACK_LUNGE = 0.85
local ATTACK_SCALE = 1.06

type Piece = {
	name: string,
	size: Vector3,
	offset: Vector3,
	shape: Enum.PartType,
}

type Silhouette = {
	color: Color3,
	overhead: number,
	parts: { Piece },
}

type MobVisual = {
	model: Model,
	monsterId: number,
	nameKey: string,
	nameLabel: TextLabel,
	hpFill: Frame,
	billboard: BillboardGui,
	parts: { BasePart },
	baseColor: { Color3 },
	baseTransparency: { number },
	baseSize: { Vector3 },
	lastHp: number?,
	flashUntil: number,
}

type LootPopup = {
	part: Part,
	gui: BillboardGui,
	label: TextLabel,
	born: number,
	base: Vector3,
	active: boolean,
}

type LootLine = {
	text: string,
	color: Color3,
}

local TEXT_COLOR = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
local GOLD_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentGold)
local CYAN_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentCyan)
local EMERALD_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentEmerald)
local AMBER_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentAmber)
local CRIMSON_COLOR = UITheme.color(UIThemeTokens.COLORS.AccentCrimson)
local INSET_COLOR = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
local DARK_COLOR = UITheme.color(UIThemeTokens.COLORS.StrokeDark)
local CARD_COLOR = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
local FLASH_COLOR = TEXT_COLOR

local SILHOUETTES: { [string]: Silhouette } = {
	Mob_MossSlime = {
		color = EMERALD_COLOR,
		overhead = 2.8,
		parts = {
			{
				name = "Body",
				size = Vector3.new(3.4, 3.4, 3.4),
				offset = Vector3.new(0, 1.6, 0),
				shape = Enum.PartType.Ball,
			},
		},
	},
	Mob_FangBoar = {
		color = AMBER_COLOR,
		overhead = 2.6,
		parts = {
			{
				name = "Body",
				size = Vector3.new(2.2, 1.5, 3.8),
				offset = Vector3.new(0, 1.2, 0.2),
				shape = Enum.PartType.Block,
			},
			{
				name = "Head",
				size = Vector3.new(1.3, 1.15, 1.5),
				offset = Vector3.new(0, 1.45, -1.9),
				shape = Enum.PartType.Block,
			},
		},
	},
	Mob_CaveStalker = {
		color = CRIMSON_COLOR,
		overhead = 4.8,
		parts = {
			{
				name = "Body",
				size = Vector3.new(1.15, 3.5, 1.05),
				offset = Vector3.new(0, 2.15, 0),
				shape = Enum.PartType.Block,
			},
			{
				name = "Head",
				size = Vector3.new(0.95, 0.95, 0.95),
				offset = Vector3.new(0, 4.2, -0.15),
				shape = Enum.PartType.Block,
			},
			{
				name = "ArmL",
				size = Vector3.new(0.4, 2.1, 0.4),
				offset = Vector3.new(-0.95, 2.4, 0),
				shape = Enum.PartType.Block,
			},
			{
				name = "ArmR",
				size = Vector3.new(0.4, 2.1, 0.4),
				offset = Vector3.new(0.95, 2.4, 0),
				shape = Enum.PartType.Block,
			},
		},
	},
}

local player = Players.LocalPlayer
local cleaned = false
local activeFloor: number? = nil
local syncFloor: number? = nil
local haveSync = false
local revision = 1
local histories: { [number]: MobMotionBuffer.History } = {}
local trackedMonsters: { [number]: number } = {}
local visuals: { [number]: MobVisual } = {}
local lootPopups: { LootPopup } = {}
local connections: { RBXScriptConnection } = {}

local monsterNames: { [number]: string } = {}
local monsterPrefabs: { [number]: string } = {}
local itemNames: { [number]: string } = {}
local eggNames: { [number]: string } = {}
local accessoryNames: { [number]: string } = {}
local gradeNames: { [number]: string } = {}

local stale = Workspace:FindFirstChild("WildHunterFieldMobs")
if stale ~= nil then
	stale:Destroy()
end
local mobFolder = Instance.new("Folder")
mobFolder.Name = "WildHunterFieldMobs"
mobFolder.Parent = Workspace

local function readFinite(value: unknown): number?
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return nil
end

local function rememberName(map: { [number]: string }, row: { [string]: string })
	local id = tonumber(row.Id)
	local key = row.NameKey
	if id ~= nil and id == math.floor(id) and id > 0 and type(key) == "string" and key ~= "" then
		map[id] = key
	end
end

local dungeonData = DungeonTableLoader.build({
	consts = TableData.rows("ConstDataSheet"),
	dungeons = TableData.rows("DungeonDataSheet"),
	monsters = TableData.rows("MonsterDataSheet"),
	bossParts = TableData.rows("BossPartDataSheet"),
	bossPatterns = TableData.rows("BossPatternDataSheet"),
})
for monsterId, monster in dungeonData.monstersById do
	monsterNames[monsterId] = monster.nameKey
	monsterPrefabs[monsterId] = monster.prefabName
end
for _, row in TableData.rows("ItemDataSheet") do
	rememberName(itemNames, row)
end
for _, row in TableData.rows("EggDataSheet") do
	rememberName(eggNames, row)
end
for _, row in TableData.rows("AccessoryDataSheet") do
	rememberName(accessoryNames, row)
end
for _, row in TableData.rows("GradeDataSheet") do
	rememberName(gradeNames, row)
end

local function configurePart(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
end

local function isRigged(model: Model): boolean
	return model:FindFirstChildWhichIsA("Humanoid") ~= nil or model:FindFirstChildWhichIsA("AnimationController") ~= nil
end

-- Rigged prefabs keep only the root anchored so Motor6D joints can animate the limbs freely.
local function configureRiggedPart(part: BasePart, root: BasePart)
	part.Anchored = part == root
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
end

local function ensureOverhead(root: BasePart, height: number): Attachment
	local existing = root:FindFirstChild("UI_Overhead")
	if existing ~= nil and existing:IsA("Attachment") then
		return existing
	end
	local parentModel = root.Parent
	if parentModel ~= nil then
		local found = parentModel:FindFirstChild("UI_Overhead", true)
		if found ~= nil and found:IsA("Attachment") then
			return found
		end
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "UI_Overhead"
	attachment.Position = Vector3.new(0, height, 0)
	attachment.Parent = root
	return attachment
end

local function makeNameplate(adornee: Attachment): (BillboardGui, TextLabel, Frame)
	local gui = Instance.new("BillboardGui")
	gui.Name = "MobOverhead"
	gui.Size = UDim2.fromScale(4.8, 1.3)
	gui.StudsOffset = Vector3.new(0, 0.35, 0)
	gui.MaxDistance = 75
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.AutoLocalize = false
	gui.Adornee = adornee
	gui.Parent = adornee

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "Name"
	nameLabel.BackgroundTransparency = 1
	nameLabel.Size = UDim2.fromScale(1, 0.58)
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Text = ""
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = TEXT_COLOR
	nameLabel.AutoLocalize = false
	UITheme.applyStroke(nameLabel, DARK_COLOR, UIThemeTokens.STROKES.text, 0)
	nameLabel.Parent = gui

	local track = Instance.new("Frame")
	track.Name = "HpTrack"
	track.BackgroundColor3 = INSET_COLOR
	track.BorderSizePixel = 0
	track.Size = UDim2.fromScale(0.84, 0.26)
	track.Position = UDim2.fromScale(0.08, 0.66)
	track.Parent = gui

	local fill = Instance.new("Frame")
	fill.Name = "HpFill"
	fill.BackgroundColor3 = CRIMSON_COLOR
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = track
	return gui, nameLabel, fill
end

local function buildWhitebox(prefabName: string): Model
	local style = SILHOUETTES[prefabName]
	local model = Instance.new("Model")
	model.Name = prefabName
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	root.CFrame = CFrame.new()
	configurePart(root)
	root.Parent = model
	model.PrimaryPart = root

	local pieces = if style ~= nil
		then style.parts
		else {
			{
				name = "Body",
				size = Vector3.new(2.2, 2.4, 2.2),
				offset = Vector3.new(0, 1.4, 0),
				shape = Enum.PartType.Block,
			},
		}
	local color = if style ~= nil then style.color else CARD_COLOR
	for _, piece in pieces do
		local part = Instance.new("Part")
		part.Name = piece.name
		part.Shape = piece.shape
		part.Size = piece.size
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.CFrame = CFrame.new(piece.offset)
		configurePart(part)
		part.Parent = model
	end
	local overhead = if style ~= nil then style.overhead else 2.6
	ensureOverhead(root, overhead)
	return model
end

local function adoptPrefab(prefabName: string): Model?
	local prefabs = ReplicatedStorage:FindFirstChild("Prefabs")
	if prefabs == nil then
		return nil
	end
	local template = prefabs:FindFirstChild(prefabName)
	if template == nil or not template:IsA("Model") then
		return nil
	end
	local clone = template:Clone()
	local root = clone.PrimaryPart
	if root == nil then
		local found = clone:FindFirstChild("HumanoidRootPart", true)
		if found ~= nil and found:IsA("BasePart") then
			root = found
			clone.PrimaryPart = found
		end
	end
	if root == nil then
		clone:Destroy()
		return nil
	end
	local rigged = isRigged(clone)
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			if rigged then
				configureRiggedPart(descendant, root)
			else
				configurePart(descendant)
			end
		elseif descendant:IsA("Humanoid") then
			descendant.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			descendant.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end
	ensureOverhead(root, 2.6)
	return clone
end

local function clearMobs()
	for _, visual in visuals do
		AnimationDriver.cleanup(visual.model)
		visual.model:Destroy()
	end
	table.clear(visuals)
	table.clear(histories)
	table.clear(trackedMonsters)
end

local function ensureVisual(mobId: number, monsterId: number): MobVisual?
	local existing = visuals[mobId]
	if existing ~= nil and existing.monsterId == monsterId then
		return existing
	end
	if existing ~= nil then
		AnimationDriver.cleanup(existing.model)
		existing.model:Destroy()
		visuals[mobId] = nil
	end
	local prefabName = monsterPrefabs[monsterId]
	if prefabName == nil or prefabName == "" then
		prefabName = "Mob_MossSlime"
	end
	local model = adoptPrefab(prefabName)
	if model == nil then
		model = buildWhitebox(prefabName)
	end
	local root = model.PrimaryPart
	if root == nil then
		model:Destroy()
		return nil
	end
	model.Name = prefabName
	model:SetAttribute("MobId", mobId)
	model:SetAttribute("MonsterId", monsterId)
	model:SetAttribute("Alive", true)
	model:SetAttribute("Floor", activeFloor)
	local nameKey = monsterNames[monsterId] or ""
	local attachment = ensureOverhead(root, 2.6)
	local billboard, nameLabel, hpFill = makeNameplate(attachment)
	local parts: { BasePart } = {}
	local baseColor: { Color3 } = {}
	local baseTransparency: { number } = {}
	local baseSize: { Vector3 } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
			table.insert(baseColor, descendant.Color)
			table.insert(baseTransparency, descendant.Transparency)
			table.insert(baseSize, descendant.Size)
		end
	end
	model.Parent = mobFolder
	local visual: MobVisual = {
		model = model,
		monsterId = monsterId,
		nameKey = nameKey,
		nameLabel = nameLabel,
		hpFill = hpFill,
		billboard = billboard,
		parts = parts,
		baseColor = baseColor,
		baseTransparency = baseTransparency,
		baseSize = baseSize,
		lastHp = nil,
		flashUntil = 0,
	}
	visual.nameLabel.Text = if nameKey ~= "" then Localization.getText(nameKey, player) else ""
	visuals[mobId] = visual
	return visual
end

local function hideMob(mobId: number, pose: MobMotionBuffer.SampledPose)
	local visual = visuals[mobId]
	if visual == nil then
		return
	end
	AnimationDriver.cleanup(visual.model)
	visual.model:SetAttribute("Alive", false)
	visual.billboard.Enabled = false
	visual.lastHp = pose.hpRatio
	for index, part in visual.parts do
		part.Transparency = 1
		part.Size = visual.baseSize[index]
		part.Color = visual.baseColor[index]
	end
	visual.model:PivotTo(CFrame.new(pose.x, pose.y - 40, pose.z))
end

local function isLoopedMobClip(clipName: string): boolean
	return string.sub(clipName, -5) == "_Idle" or string.sub(clipName, -5) == "_Walk"
end

-- Plays the state clip, falling back to the locomotion clip for partially authored rigs.
-- Returns true while an authored clip animates the mob (whitebox lunge/scale is skipped then).
local function playMobClip(model: Model, state: string, moving: boolean): boolean
	local clip = AnimationContractRules.resolveMobClip(model.Name, state, moving)
	if AnimationDriver.playClip(model, clip, { looped = isLoopedMobClip(clip) }) then
		return true
	end
	local locomotion = AnimationContractRules.resolveMobClip(model.Name, "Idle", moving)
	if locomotion ~= clip and AnimationDriver.playClip(model, locomotion, { looped = true }) then
		return true
	end
	AnimationDriver.stop(model)
	return false
end

local function presentMob(visual: MobVisual, pose: MobMotionBuffer.SampledPose, now: number)
	local previous = visual.lastHp
	if previous ~= nil and pose.hpRatio < previous - 0.001 and not ClientSettingsStore.get().reducedVfx then
		visual.flashUntil = now + FLASH_SEC
	end
	visual.lastHp = pose.hpRatio
	local animated = playMobClip(visual.model, pose.state, pose.state == "Chase")
	local attacking = pose.state == "Attack" and not animated
	local flashing = now < visual.flashUntil
	local lunge = if attacking then ATTACK_LUNGE else 0
	visual.model:PivotTo(
		CFrame.new(pose.x, pose.y, pose.z) * CFrame.Angles(0, pose.yawRad, 0) * CFrame.new(0, 0, -lunge)
	)
	for index, part in visual.parts do
		local baseSize = visual.baseSize[index]
		part.Size = if attacking then baseSize * ATTACK_SCALE else baseSize
		part.Transparency = visual.baseTransparency[index]
		part.Color = if flashing then FLASH_COLOR else visual.baseColor[index]
	end
	visual.hpFill.Size = UDim2.fromScale(math.clamp(pose.hpRatio, 0, 1), 1)
	visual.billboard.Enabled = true
	visual.model:SetAttribute("Alive", true)
	visual.model:SetAttribute("MonsterId", visual.monsterId)
	if activeFloor ~= nil then
		visual.model:SetAttribute("Floor", activeFloor)
	end
end

local function makeLootPopup(): LootPopup
	local part = Instance.new("Part")
	part.Name = "LootPopup"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Parent = mobFolder

	local gui = Instance.new("BillboardGui")
	gui.Name = "LootBillboard"
	gui.Size = UDim2.fromScale(6.2, 1.35)
	gui.StudsOffset = Vector3.new(0, 0.2, 0)
	gui.MaxDistance = 90
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.AutoLocalize = false
	gui.Enabled = false
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "LootText"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = ""
	label.TextScaled = true
	label.TextColor3 = TEXT_COLOR
	label.AutoLocalize = false
	UITheme.applyStroke(label, DARK_COLOR, UIThemeTokens.STROKES.text, 0)
	label.Parent = gui

	return {
		part = part,
		gui = gui,
		label = label,
		born = 0,
		base = Vector3.zero,
		active = false,
	}
end

local function acquireLoot(): LootPopup
	for _, popup in lootPopups do
		if not popup.active then
			return popup
		end
	end
	if #lootPopups >= 24 then
		return lootPopups[1]
	end
	local created = makeLootPopup()
	table.insert(lootPopups, created)
	return created
end

local function showLootLines(origin: Vector3, lines: { LootLine })
	local now = os.clock()
	for index, line in lines do
		local popup = acquireLoot()
		popup.active = true
		popup.born = now
		popup.base = origin + Vector3.new(0, (index - 1) * 1.45, 0)
		popup.label.Text = line.text
		popup.label.TextColor3 = line.color
		popup.label.TextTransparency = 0
		popup.gui.Enabled = true
		popup.part.Position = popup.base
	end
end

local function updateLoot(now: number)
	for _, popup in lootPopups do
		if popup.active then
			local alpha = math.clamp((now - popup.born) / LOOT_LIFE, 0, 1)
			popup.part.Position = popup.base + Vector3.new(0, alpha * LOOT_RISE, 0)
			popup.label.TextTransparency = alpha
			if alpha >= 1 then
				popup.active = false
				popup.gui.Enabled = false
			end
		end
	end
end

local function refreshNames()
	for _, visual in visuals do
		if visual.nameKey ~= "" then
			visual.nameLabel.Text = Localization.getText(visual.nameKey, player)
		end
	end
end

local function renderMobs()
	local now = os.clock()
	updateLoot(now)
	if activeFloor == nil then
		return
	end
	local renderTime = Workspace:GetServerTimeNow() - MobMotionBuffer.DEFAULT_INTERP_DELAY_SEC
	for mobId, history in histories do
		local pose = MobMotionBuffer.sample(history, renderTime, MobMotionBuffer.DEFAULT_MAX_EXTRAPOLATION_SEC)
		if pose ~= nil then
			local monsterId = trackedMonsters[mobId] or 0
			if pose.state == "Dead" or pose.hpRatio <= 0 then
				hideMob(mobId, pose)
			else
				local visual = ensureVisual(mobId, monsterId)
				if visual ~= nil then
					presentMob(visual, pose, now)
				end
			end
		end
	end
end

local function onMotion(packet: unknown)
	if typeof(packet) ~= "buffer" then
		return
	end
	local packetFloor, serverTime, entries = MobMotionCodec.decode(packet :: buffer)
	if packetFloor == nil or serverTime == nil or entries == nil then
		return
	end
	if haveSync and packetFloor ~= syncFloor then
		return
	end
	if packetFloor ~= activeFloor then
		clearMobs()
		revision += 1
		activeFloor = packetFloor
	end
	for _, entry in entries do
		local history, _reset = MobMotionBuffer.push(
			histories[entry.mobId],
			revision,
			serverTime,
			entry.x,
			entry.y,
			entry.z,
			entry.yawRad,
			entry.hpRatio,
			entry.state
		)
		histories[entry.mobId] = history
		trackedMonsters[entry.mobId] = entry.monsterId
	end
end

local function onDungeonSync(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local body = payload :: { [string]: any }
	local nextFloor: number? = nil
	if body.activeFloor ~= nil then
		local parsed = readFinite(body.activeFloor)
		if parsed == nil then
			return
		end
		nextFloor = parsed
	end
	if nextFloor ~= activeFloor then
		clearMobs()
		revision += 1
	end
	activeFloor = nextFloor
	syncFloor = nextFloor
	haveSync = true
end

local function localizedName(map: { [number]: string }, id: number): string?
	local key = map[id]
	if key == nil or key == "" then
		return nil
	end
	return Localization.getText(key, player)
end

local function appendCounted(lines: { LootLine }, value: unknown, color: Color3)
	if type(value) ~= "table" then
		return
	end
	for _, entry in value :: { any } do
		if type(entry) == "table" then
			local row = entry :: { [string]: any }
			local itemId = readFinite(row.itemId)
			local count = readFinite(row.count)
			if itemId ~= nil and count ~= nil and count > 0 then
				local name = localizedName(itemNames, math.floor(itemId))
				if name ~= nil then
					table.insert(lines, {
						text = Localization.getText(LocalizationKeys.Loot_ItemGain, player, {
							count = math.floor(count),
							name = name,
						}),
						color = color,
					})
				end
			end
		end
	end
end

local function appendEggs(lines: { LootLine }, value: unknown, key: string, color: Color3)
	if type(value) ~= "table" then
		return
	end
	for _, eggId in value :: { any } do
		local parsed = readFinite(eggId)
		if parsed ~= nil then
			local name = localizedName(eggNames, math.floor(parsed))
			if name ~= nil then
				table.insert(lines, {
					text = Localization.getText(key, player, { name = name }),
					color = color,
				})
			end
		end
	end
end

local function onLoot(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local body = payload :: { [string]: any }
	local x = readFinite(body.x)
	local y = readFinite(body.y)
	local z = readFinite(body.z)
	if x == nil or y == nil or z == nil then
		return
	end
	SoundManager.playCue("Reward")
	local lines: { LootLine } = {}
	if type(body.accessory) == "table" then
		local accessory = body.accessory :: { [string]: any }
		local templateId = readFinite(accessory.templateId)
		local gradeId = readFinite(accessory.gradeId)
		if
			templateId ~= nil
			and gradeId ~= nil
			and templateId == math.floor(templateId)
			and gradeId == math.floor(gradeId)
		then
			local gradeText = localizedName(gradeNames, math.floor(gradeId))
			local accName = localizedName(accessoryNames, math.floor(templateId))
			if gradeText ~= nil and accName ~= nil then
				local style = UIThemeTokens.getGradeStyle(math.floor(gradeId))
				table.insert(lines, {
					text = Localization.getText(LocalizationKeys.Loot_AccessoryDrop, player, {
						grade = gradeText,
						name = accName,
					}),
					color = UITheme.color(style.textHex),
				})
			end
		end
	end
	appendEggs(lines, body.placedEggIds, LocalizationKeys.Loot_EggToPen, EMERALD_COLOR)
	appendEggs(lines, body.penFullEggIds, LocalizationKeys.Loot_EggPenFull, AMBER_COLOR)
	appendCounted(lines, body.items, CYAN_COLOR)
	local exp = readFinite(body.hunterExp)
	if exp ~= nil and exp > 0 then
		table.insert(lines, {
			text = Localization.getText(LocalizationKeys.Loot_ExpGain, player, { amount = exp }),
			color = GOLD_COLOR,
		})
	end
	if ClientSettingsStore.get().reducedVfx then
		local cap = math.max(1, SettingsRules.effectiveVfxCount(#lines, true))
		while #lines > cap do
			table.remove(lines)
		end
	end
	if #lines > 0 then
		showLootLines(Vector3.new(x, y + 3, z), lines)
	end
end

local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local stopLocale: (() -> ())? = nil

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	local stop = stopLocale
	stopLocale = nil
	if stop ~= nil then
		stop()
	end
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	clearMobs()
	if mobFolder.Parent ~= nil then
		mobFolder:Destroy()
	end
end

stopLocale = Localization.onChanged(refreshNames)
local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
if remotes == nil then
	warn("[FieldMob] Remotes folder missing")
	cleanup()
	return
end
local motionInstance = remotes:WaitForChild(RemoteNames.MobMotionSync, 30)
local syncInstance = remotes:WaitForChild(RemoteNames.DungeonStateSync, 30)
local lootInstance = remotes:WaitForChild(RemoteNames.FieldLootNotify, 30)
if
	motionInstance == nil
	or syncInstance == nil
	or lootInstance == nil
	or not motionInstance:IsA("UnreliableRemoteEvent")
	or not syncInstance:IsA("RemoteEvent")
	or not lootInstance:IsA("RemoteEvent")
then
	warn("[FieldMob] Motion remotes missing")
	cleanup()
	return
end

local motionRemote = motionInstance :: UnreliableRemoteEvent
local syncRemote = syncInstance :: RemoteEvent
local lootRemote = lootInstance :: RemoteEvent
track(motionRemote.OnClientEvent:Connect(onMotion))
track(syncRemote.OnClientEvent:Connect(onDungeonSync))
track(lootRemote.OnClientEvent:Connect(onLoot))
track(RunService.RenderStepped:Connect(renderMobs))
script.Destroying:Connect(cleanup)
