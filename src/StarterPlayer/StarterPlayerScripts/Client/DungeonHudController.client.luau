--!strict
-- Dungeon floor selector and boss 4-axis HUD on the shared 1920x1080 canvas.
-- Every player-facing string comes from LocalizationKeys. Visuals use Style 1 UITheme.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local MonsterIconUtil = require(ReplicatedStorage.Core.MonsterIconUtil)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local TableData = require(ReplicatedStorage.Core.TableData)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local BigNumberRules = require(ReplicatedStorage.Shared.Rules.BigNumberRules)
local EquipmentUiRules = require(ReplicatedStorage.Shared.Rules.EquipmentUiRules)
local AudioZoneRules = require(ReplicatedStorage.Shared.Rules.AudioZoneRules)
local BossCutsceneRules = require(ReplicatedStorage.Shared.Rules.BossCutsceneRules)
local BossReviveRules = require(ReplicatedStorage.Shared.Rules.BossReviveRules)
local CombatFeelRules = require(ReplicatedStorage.Shared.Rules.CombatFeelRules)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local CameraShakeDriver = require(script.Parent.Systems.CameraShakeDriver)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local UITheme = require(script.Parent.UI.UITheme)
local ModalShell = require(script.Parent.UI.Components.ModalShell)
local PopButton = require(script.Parent.UI.Components.PopButton)
local ProgressBar = require(script.Parent.UI.Components.ProgressBar)
local BossCutsceneDriver = require(script.Parent.Systems.BossCutsceneDriver)
local SoundManager = require(script.Parent.Systems.SoundManager)
local VfxManager = require(script.Parent.Systems.VfxManager)

local CALLOUT_SEC = 2.2
local ENTRY_WARNING_HEIGHT = 56
local ENTRY_WARNING_GAP = 8
local ENTRY_BLOCK_KEYS: { [string]: string } = {
	CarryingCage = LocalizationKeys.EntryBlock_CarryingCage,
	CageInventoryFull = LocalizationKeys.EntryBlock_CageInventoryFull,
	EquipInventoryOverflow = LocalizationKeys.Equip_InventoryOverflow_Hint,
}
local SLOT_NAME_KEYS: { [string]: string } = {
	Head = LocalizationKeys.Slot_Head,
	Torso = LocalizationKeys.Slot_Torso,
	Shoulder = LocalizationKeys.Slot_Shoulder,
	Hands = LocalizationKeys.Slot_Hands,
	Bracers = LocalizationKeys.Slot_Bracers,
	Belt = LocalizationKeys.Slot_Belt,
	Legs = LocalizationKeys.Slot_Legs,
	Feet = LocalizationKeys.Slot_Feet,
	Necklace = LocalizationKeys.Slot_Necklace,
	Earring = LocalizationKeys.Slot_Earring,
	RingL = LocalizationKeys.Slot_RingL,
	RingR = LocalizationKeys.Slot_RingR,
	Charm = LocalizationKeys.Slot_Charm,
}
-- Break-badge strip: Tail is the only breakable seal.
local PART_ORDER = { "Tail" }
local PART_KEYS: { [string]: string } = {
	Head = LocalizationKeys.Boss_Part_Head,
	Back = LocalizationKeys.Boss_Part_Back,
	Tail = LocalizationKeys.Boss_Part_Tail,
	Leg = LocalizationKeys.Boss_Part_Leg,
	-- Legacy snapshots / previews may still reference the pre-MHW parts.
	Horn = LocalizationKeys.Boss_Part_Horn,
	Wing = LocalizationKeys.Boss_Part_Wing,
}

type OpenPartyRow = {
	ownerUserId: number,
	ownerName: string,
	playerCount: number,
	maxPlayers: number,
	inBossBattle: boolean,
}

type FloorRow = {
	floor: number,
	nameKey: string,
	unlockHunterLv: number,
	recommendedHunterLv: number,
	floorMaxItemLv: number,
	unlockEquipSlot: string,
	entryMode: string?,
	playerCount: number,
	maxPlayers: number,
	bossNameKey: string,
	bossAlive: boolean,
	canJoin: boolean?,
	joinOwnerUserId: number?,
	openParties: { OpenPartyRow },
}

type BossPartRow = {
	partId: string,
	accumulated: number,
	threshold: number,
	broken: boolean,
}

type BossHud = {
	monsterId: number,
	nameKey: string,
	phase: string,
	isEnraged: boolean,
	hp: number,
	maxHp: number,
	stunAccum: number,
	stunThreshold: number,
	knockdownAccum: number,
	knockdownThreshold: number,
	barrierActive: boolean,
	respawnRemainingSec: number,
	resetSeq: number,
	mainTargetUserId: number?,
	mainTargetName: string?,
	damageState: string?,
	encounterId: string?,
	introEpoch: number?,
	timerActive: boolean,
	timerRemainingSec: number?,
	timerLimitSec: number,
	timerWarnThresholdSec: number,
	timerExpiredSeq: number,
	parts: { BossPartRow },
}

type LocalReviveHud = {
	isDowned: boolean,
	usedCount: number,
	freeMaxCount: number,
	remainingFreeCount: number,
	isUnlimited: boolean,
	canReviveInDungeon: boolean,
	reason: string,
	cooldownRemainingSec: number,
	autoOutsideRemainingSec: number,
	cooldownSec: number,
	monthlyPriceRobux: number,
	reviveSeq: number,
	syncedAt: number,
}

type PreviewCage = {
	nameKey: string,
	chancePct: number,
}

type PreviewMaterial = {
	nameKey: string,
	minCount: number,
	maxCount: number,
	chancePct: number,
}

type PreviewPart = {
	partId: string,
	nameKey: string,
	count: number,
}

type PreviewAccessory = {
	nameKey: string,
	dropSharePct: number,
}

type BossPreview = {
	floorNameKey: string,
	unlockHunterLv: number,
	bossNameKey: string,
	baseHp: number,
	goldDrop: number,
	hunterExp: number,
	captureCage: PreviewCage?,
	materials: { PreviewMaterial },
	partBreakRewards: { PreviewPart },
	accessories: { PreviewAccessory },
}

type DungeonSync = {
	hunterLevel: number,
	highestClearedFloor: number,
	activeFloor: number?,
	inBossZone: boolean,
	openSelector: boolean,
	openBossPreview: boolean,
	entryBlockReason: string?,
	instanceEntryMode: string?,
	isInstanceOwner: boolean,
	canOpenToParty: boolean,
	clearReturnRemainingSec: number,
	floors: { FloorRow },
	boss: BossHud?,
	bossTimeout: { seq: number, hpPct: number? }?,
	bossPreview: BossPreview?,
	localRevive: LocalReviveHud?,
	syncedAt: number,
}

type PartSlot = {
	partId: string,
	label: TextLabel,
	bar: ProgressBar.ProgressBarHandle,
}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder)
local actionInstance = remotes:WaitForChild(RemoteNames.DungeonAction)
local syncInstance = remotes:WaitForChild(RemoteNames.DungeonStateSync)
if not actionInstance:IsA("RemoteEvent") or not syncInstance:IsA("RemoteEvent") then
	warn("[Dungeon] Dungeon remotes missing")
	return
end
local actionRemote = actionInstance :: RemoteEvent
local syncRemote = syncInstance :: RemoteEvent

local canvas = ResponsiveCanvas.create(playerGui, "WildHunterDungeonHud", {
	displayOrder = 22,
	resetOnSpawn = false,
	replaceExisting = true,
})
local root = canvas.root
local hud = ResponsiveUiRules.DUNGEON_HUD
local textColor = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
local mutedColor = UITheme.color(UIThemeTokens.COLORS.TextMuted)
local goldColor = UITheme.color(UIThemeTokens.COLORS.AccentGold)
local crimsonColor = UITheme.color(UIThemeTokens.COLORS.AccentCrimson)
local amberColor = UITheme.color(UIThemeTokens.COLORS.AccentAmber)
local cyanColor = UITheme.color(UIThemeTokens.COLORS.AccentCyan)
local strokeColor = UITheme.color(UIThemeTokens.COLORS.StrokeDark)

local latest: DungeonSync? = nil
local builtSignature = ""
local clearReturnUntil: number? = nil
local clearReturnStamp = -1
local cleaned = false
local dungeonCameraSnap = {
	seq = 0,
}
local lastBgmKey: AudioZoneRules.BgmKey? = nil
local pendingBgm: { activeFloor: number?, inBossZone: boolean?, bossPhase: string? }? = nil
local prevBossSnapshot: AudioZoneRules.BossAudioSnapshot? = nil
local rowButtons: { PopButton.PopButtonHandle } = {}
local rowHosts: { Frame } = {}
local connections: { RBXScriptConnection } = {}
local itemNameKeys: { [number]: string } = {}
local eggNameKeys: { [number]: string } = {}
local accessoryNameKeys: { [number]: string } = {}
local weaponNameKeys: { [number]: string } = {}
local armorNameKeys: { [number]: string } = {}
local gradeNameKeys: { [number]: string } = {}
local rewardToastToken = 0
local lastBossLoot: { [string]: any }? = nil
local lastFieldLoot: { [string]: any }? = nil
local rewardToastKind: "boss" | "field" = "boss"
local wasBossAlive = false
local lastIntro: string? = nil
local lastMainTargetUserId: number? = nil
local lastAggroResetSeq = -1

local function rememberName(map: { [number]: string }, row: { [string]: string })
	local id = tonumber(row.Id)
	local key = row.NameKey
	if id ~= nil and id == math.floor(id) and id > 0 and type(key) == "string" and key ~= "" then
		map[id] = key
	end
end

for _, row in TableData.rows("ItemDataSheet") do
	rememberName(itemNameKeys, row)
end
for _, row in TableData.rows("EggDataSheet") do
	rememberName(eggNameKeys, row)
end
for _, row in TableData.rows("AccessoryDataSheet") do
	rememberName(accessoryNameKeys, row)
end
for _, row in TableData.rows("WeaponDataSheet") do
	rememberName(weaponNameKeys, row)
end
for _, row in TableData.rows("ArmorPartDataSheet") do
	rememberName(armorNameKeys, row)
end
for _, row in TableData.rows("GradeDataSheet") do
	rememberName(gradeNameKeys, row)
end

local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local function readNumber(value: unknown): number?
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return nil
end

local function readString(value: unknown): string?
	if type(value) == "string" then
		return value
	end
	return nil
end

local function readUserId(value: unknown): number?
	local parsed = readNumber(value)
	if parsed == nil or parsed == 0 or parsed ~= math.floor(parsed) then
		return nil
	end
	return parsed
end

local function readOpenParties(value: unknown): { OpenPartyRow }
	local list: { OpenPartyRow } = {}
	if type(value) ~= "table" then
		return list
	end
	for _, entry in value :: { any } do
		if type(entry) == "table" then
			local row = entry :: { [string]: any }
			local ownerUserId = readUserId(row.ownerUserId)
			local ownerName = readString(row.ownerName)
			local playerCount = readNumber(row.playerCount)
			local maxPlayers = readNumber(row.maxPlayers)
			if
				ownerUserId ~= nil
				and ownerName ~= nil
				and ownerName ~= ""
				and playerCount ~= nil
				and maxPlayers ~= nil
			then
				table.insert(list, {
					ownerUserId = ownerUserId,
					ownerName = ownerName,
					playerCount = playerCount,
					maxPlayers = maxPlayers,
					inBossBattle = row.inBossBattle == true,
				})
			end
		end
	end
	return list
end

local function readFloor(value: unknown): FloorRow?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	local floor = readNumber(row.floor)
	local nameKey = readString(row.nameKey)
	local unlockHunterLv = readNumber(row.unlockHunterLv)
	local playerCount = readNumber(row.playerCount)
	local maxPlayers = readNumber(row.maxPlayers)
	local bossNameKey = readString(row.bossNameKey)
	if floor == nil or nameKey == nil or unlockHunterLv == nil or playerCount == nil or maxPlayers == nil then
		return nil
	end
	local joinOwnerUserId = readUserId(row.joinOwnerUserId)
	local recommendedHunterLv = readNumber(row.recommendedHunterLv) or unlockHunterLv
	local floorMaxItemLv = readNumber(row.floorMaxItemLv) or 99
	local unlockEquipSlot = readString(row.unlockEquipSlot) or ""
	return {
		floor = floor,
		nameKey = nameKey,
		unlockHunterLv = unlockHunterLv,
		recommendedHunterLv = recommendedHunterLv,
		floorMaxItemLv = floorMaxItemLv,
		unlockEquipSlot = unlockEquipSlot,
		entryMode = readString(row.entryMode),
		playerCount = playerCount,
		maxPlayers = maxPlayers,
		bossNameKey = if bossNameKey ~= nil then bossNameKey else "",
		bossAlive = row.bossAlive == true,
		canJoin = row.canJoin == true and joinOwnerUserId ~= nil,
		joinOwnerUserId = if row.canJoin == true then joinOwnerUserId else nil,
		openParties = readOpenParties(row.openParties),
	}
end

local function readPart(value: unknown): BossPartRow?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	local partId = readString(row.partId)
	local accumulated = readNumber(row.accumulated)
	local threshold = readNumber(row.threshold)
	if partId == nil or accumulated == nil or threshold == nil then
		return nil
	end
	return {
		partId = partId,
		accumulated = accumulated,
		threshold = threshold,
		broken = row.broken == true,
	}
end

local function readBoss(value: unknown): BossHud?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	local monsterId = readNumber(row.monsterId)
	local nameKey = readString(row.nameKey)
	local phase = readString(row.phase)
	local hp = readNumber(row.hp)
	local maxHp = readNumber(row.maxHp)
	local stunAccum = readNumber(row.stunAccum)
	local stunThreshold = readNumber(row.stunThreshold)
	local knockdownAccum = readNumber(row.knockdownAccum)
	local knockdownThreshold = readNumber(row.knockdownThreshold)
	local respawnRemainingSec = readNumber(row.respawnRemainingSec)
	if
		monsterId == nil
		or nameKey == nil
		or phase == nil
		or hp == nil
		or maxHp == nil
		or stunAccum == nil
		or stunThreshold == nil
		or knockdownAccum == nil
		or knockdownThreshold == nil
		or respawnRemainingSec == nil
	then
		return nil
	end
	local parts: { BossPartRow } = {}
	if type(row.parts) == "table" then
		for _, entry in row.parts :: { any } do
			local part = readPart(entry)
			if part ~= nil then
				table.insert(parts, part)
			end
		end
	end
	return {
		monsterId = monsterId,
		nameKey = nameKey,
		phase = phase,
		isEnraged = row.isEnraged == true,
		hp = hp,
		maxHp = maxHp,
		stunAccum = stunAccum,
		stunThreshold = stunThreshold,
		knockdownAccum = knockdownAccum,
		knockdownThreshold = knockdownThreshold,
		barrierActive = row.barrierActive == true,
		respawnRemainingSec = respawnRemainingSec,
		resetSeq = readNumber(row.resetSeq) or 0,
		mainTargetUserId = readUserId(row.mainTargetUserId),
		mainTargetName = readString(row.mainTargetName),
		damageState = readString(row.damageState),
		encounterId = readString(row.encounterId),
		introEpoch = readNumber(row.introEpoch),
		timerActive = row.timerActive == true,
		timerRemainingSec = readNumber(row.timerRemainingSec),
		timerLimitSec = readNumber(row.timerLimitSec) or 180,
		timerWarnThresholdSec = readNumber(row.timerWarnThresholdSec) or 10,
		timerExpiredSeq = readNumber(row.timerExpiredSeq) or 0,
		parts = parts,
	}
end

local function readLocalRevive(value: unknown, syncedAt: number): LocalReviveHud?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	return {
		isDowned = row.isDowned == true,
		usedCount = readNumber(row.usedCount) or 0,
		freeMaxCount = readNumber(row.freeMaxCount) or 2,
		remainingFreeCount = readNumber(row.remainingFreeCount) or 0,
		isUnlimited = row.isUnlimited == true,
		canReviveInDungeon = row.canReviveInDungeon == true,
		reason = readString(row.reason) or "NotDowned",
		cooldownRemainingSec = readNumber(row.cooldownRemainingSec) or 0,
		autoOutsideRemainingSec = readNumber(row.autoOutsideRemainingSec) or 0,
		cooldownSec = readNumber(row.cooldownSec) or 10,
		monthlyPriceRobux = readNumber(row.monthlyPriceRobux) or 299,
		reviveSeq = readNumber(row.reviveSeq) or 0,
		syncedAt = syncedAt,
	}
end

local function readPreviewCage(value: unknown): PreviewCage?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	local nameKey = readString(row.nameKey)
	local chancePct = readNumber(row.chancePct)
	if nameKey == nil or chancePct == nil then
		return nil
	end
	return { nameKey = nameKey, chancePct = chancePct }
end

local function readPreviewMaterials(value: unknown): { PreviewMaterial }
	local list: { PreviewMaterial } = {}
	if type(value) ~= "table" then
		return list
	end
	for _, entry in value :: { any } do
		if type(entry) == "table" then
			local row = entry :: { [string]: any }
			local nameKey = readString(row.nameKey)
			local minCount = readNumber(row.minCount)
			local maxCount = readNumber(row.maxCount)
			local chancePct = readNumber(row.chancePct)
			if nameKey ~= nil and minCount ~= nil and maxCount ~= nil and chancePct ~= nil then
				table.insert(list, {
					nameKey = nameKey,
					minCount = minCount,
					maxCount = maxCount,
					chancePct = chancePct,
				})
			end
		end
	end
	return list
end

local function readPreviewParts(value: unknown): { PreviewPart }
	local list: { PreviewPart } = {}
	if type(value) ~= "table" then
		return list
	end
	for _, entry in value :: { any } do
		if type(entry) == "table" then
			local row = entry :: { [string]: any }
			local partId = readString(row.partId)
			local nameKey = readString(row.nameKey)
			local count = readNumber(row.count)
			if partId ~= nil and nameKey ~= nil and count ~= nil then
				table.insert(list, { partId = partId, nameKey = nameKey, count = count })
			end
		end
	end
	return list
end

local function readPreviewAccessories(value: unknown): { PreviewAccessory }
	local list: { PreviewAccessory } = {}
	if type(value) ~= "table" then
		return list
	end
	for _, entry in value :: { any } do
		if type(entry) == "table" then
			local row = entry :: { [string]: any }
			local nameKey = readString(row.nameKey)
			local dropSharePct = readNumber(row.dropSharePct)
			if nameKey ~= nil and dropSharePct ~= nil then
				table.insert(list, { nameKey = nameKey, dropSharePct = dropSharePct })
			end
		end
	end
	return list
end

local function readBossPreview(value: unknown): BossPreview?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	local floorNameKey = readString(row.floorNameKey)
	local unlockHunterLv = readNumber(row.unlockHunterLv)
	local bossNameKey = readString(row.bossNameKey)
	local baseHp = readNumber(row.baseHp)
	local goldDrop = readNumber(row.goldDrop)
	local hunterExp = readNumber(row.hunterExp)
	if
		floorNameKey == nil
		or unlockHunterLv == nil
		or bossNameKey == nil
		or baseHp == nil
		or goldDrop == nil
		or hunterExp == nil
	then
		return nil
	end
	return {
		floorNameKey = floorNameKey,
		unlockHunterLv = unlockHunterLv,
		bossNameKey = bossNameKey,
		baseHp = baseHp,
		goldDrop = goldDrop,
		hunterExp = hunterExp,
		captureCage = readPreviewCage(row.captureCage),
		materials = readPreviewMaterials(row.materials),
		partBreakRewards = readPreviewParts(row.partBreakRewards),
		accessories = readPreviewAccessories(row.accessories),
	}
end

local function readSync(value: unknown): DungeonSync?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	local hunterLevel = readNumber(row.hunterLevel)
	if hunterLevel == nil then
		return nil
	end
	local floors: { FloorRow } = {}
	if type(row.floors) == "table" then
		for _, entry in row.floors :: { any } do
			local floor = readFloor(entry)
			if floor ~= nil then
				table.insert(floors, floor)
			end
		end
	end
	table.sort(floors, function(a: FloorRow, b: FloorRow): boolean
		return a.floor < b.floor
	end)
	local activeFloor = readNumber(row.activeFloor)
	local clearReturnRemainingSec = readNumber(row.clearReturnRemainingSec)
	local instanceEntryMode: string? = nil
	if row.instanceEntryMode == "Solo" or row.instanceEntryMode == "Party" then
		instanceEntryMode = row.instanceEntryMode :: string
	end
	local highestClearedFloor = readNumber(row.highestClearedFloor)
	if highestClearedFloor == nil then
		local attrCleared = player:GetAttribute("HighestClearedFloor")
		if type(attrCleared) == "number" and attrCleared == attrCleared and attrCleared >= 0 then
			highestClearedFloor = math.floor(attrCleared)
		else
			highestClearedFloor = 0
		end
	end
	local entryBlockReason = readString(row.entryBlockReason)
	if entryBlockReason == nil and player:GetAttribute("EquipInventoryOverflow") == true then
		entryBlockReason = "EquipInventoryOverflow"
	end
	local syncedAt = os.clock()
	return {
		hunterLevel = hunterLevel,
		highestClearedFloor = math.max(0, math.floor(highestClearedFloor)),
		activeFloor = activeFloor,
		inBossZone = row.inBossZone == true,
		openSelector = row.openSelector == true,
		openBossPreview = row.openBossPreview == true,
		entryBlockReason = entryBlockReason,
		instanceEntryMode = instanceEntryMode,
		isInstanceOwner = row.isInstanceOwner == true,
		canOpenToParty = row.canOpenToParty == true,
		clearReturnRemainingSec = if clearReturnRemainingSec ~= nil then math.max(0, clearReturnRemainingSec) else 0,
		floors = floors,
		boss = readBoss(row.boss),
		bossTimeout = if type(row.bossTimeout) == "table" and readNumber(row.bossTimeout.seq) ~= nil
			then { seq = readNumber(row.bossTimeout.seq) :: number, hpPct = readNumber(row.bossTimeout.hpPct) }
			else nil,
		bossPreview = readBossPreview(row.bossPreview),
		localRevive = readLocalRevive(row.localRevive, syncedAt),
		syncedAt = syncedAt,
	}
end

local function makeLabel(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	font: Enum.Font,
	maxSize: number,
	xAlign: Enum.TextXAlignment
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Position = position
	label.Size = size
	label.Font = font
	label.Text = ""
	label.TextXAlignment = xAlign
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = textColor
	label.ZIndex = 4
	ResponsiveCanvas.fitText(label, maxSize, math.min(maxSize, 20))
	UITheme.applyStroke(label, strokeColor, UIThemeTokens.STROKES.text, 0)
	label.Parent = parent
	return label
end

local function ratioOf(current: number, maxValue: number): number
	if maxValue <= 0 then
		return 0
	end
	return math.clamp(current / maxValue, 0, 1)
end

local function formatPair(current: number, maxValue: number): string
	return string.format("%d / %d", math.floor(current + 0.5), math.floor(maxValue + 0.5))
end

local modal: ModalShell.ModalShellHandle

local dungeonTopbar = {
	gui = Instance.new("ScreenGui"),
	tipGui = Instance.new("ScreenGui"),
	returnButton = Instance.new("TextButton"),
	partyButton = Instance.new("TextButton"),
	returnStroke = nil :: UIStroke?,
	partyStroke = nil :: UIStroke?,
	partyDot = Instance.new("Frame"),
	tooltip = Instance.new("TextLabel"),
	returnHovered = false,
	returnPressed = false,
	partyHovered = false,
	partyPressed = false,
	partyClickable = false,
	tooltipOwner = nil :: TextButton?,
	onLayoutChanged = nil :: (() -> ())?,
}

local function assembleDungeonTopbar()
	local existingTopbar = playerGui:FindFirstChild("WildHunterDungeonTopbar")
	if existingTopbar ~= nil then
		existingTopbar:Destroy()
	end
	local existingTips = playerGui:FindFirstChild("WildHunterDungeonTopbarTips")
	if existingTips ~= nil then
		existingTips:Destroy()
	end

	dungeonTopbar.gui.Name = "WildHunterDungeonTopbar"
	dungeonTopbar.gui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
	dungeonTopbar.gui.ResetOnSpawn = false
	dungeonTopbar.gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	dungeonTopbar.gui.DisplayOrder = 26
	dungeonTopbar.gui.Parent = playerGui

	dungeonTopbar.tipGui.Name = "WildHunterDungeonTopbarTips"
	dungeonTopbar.tipGui.ResetOnSpawn = false
	dungeonTopbar.tipGui.IgnoreGuiInset = true
	dungeonTopbar.tipGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	dungeonTopbar.tipGui.DisplayOrder = 27
	dungeonTopbar.tipGui.Parent = playerGui

	local function styleTopbarButton(button: TextButton, name: string)
		button.Name = name
		button.Size = UDim2.fromOffset(44, 44)
		button.BackgroundColor3 = Color3.fromRGB(15, 20, 30)
		button.BackgroundTransparency = 0.15
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.AutoLocalize = false
		button.Text = ""
		button.Visible = false
		button.ZIndex = 2
		button.Parent = dungeonTopbar.gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = button
	end

	styleTopbarButton(dungeonTopbar.returnButton, "ReturnLobbyButton")
	styleTopbarButton(dungeonTopbar.partyButton, "PartyOpenButton")
	dungeonTopbar.returnStroke =
		UITheme.applyStroke(dungeonTopbar.returnButton, UITheme.color(UIThemeTokens.COLORS.AccentCrimson), 1.5, 0.2)
	dungeonTopbar.partyStroke =
		UITheme.applyStroke(dungeonTopbar.partyButton, UITheme.color(UIThemeTokens.COLORS.AccentGold), 1.5, 0.2)

	local function addIconFrame(
		parent: Instance,
		name: string,
		size: UDim2,
		position: UDim2,
		color: Color3,
		zIndex: number
	): Frame
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = position
		frame.Size = size
		frame.BackgroundColor3 = color
		frame.BorderSizePixel = 0
		frame.Active = false
		frame.ZIndex = zIndex
		frame.Parent = parent
		return frame
	end

	local returnEmblem = Instance.new("Frame")
	returnEmblem.Name = "ExitEmblem"
	returnEmblem.AnchorPoint = Vector2.new(0.5, 0.5)
	returnEmblem.Position = UDim2.fromScale(0.5, 0.5)
	returnEmblem.Size = UDim2.fromOffset(22, 22)
	returnEmblem.BackgroundTransparency = 1
	returnEmblem.BorderSizePixel = 0
	returnEmblem.Active = false
	returnEmblem.ZIndex = 3
	returnEmblem.Parent = dungeonTopbar.returnButton
	local door = addIconFrame(
		returnEmblem,
		"Door",
		UDim2.fromOffset(12, 18),
		UDim2.new(0.38, 0, 0.5, 0),
		Color3.fromRGB(15, 20, 30),
		3
	)
	door.BackgroundTransparency = 1
	UITheme.applyStroke(door, Color3.fromRGB(255, 236, 230), 1.6, 0)
	local doorCorner = Instance.new("UICorner")
	doorCorner.CornerRadius = UDim.new(0, 2)
	doorCorner.Parent = door
	addIconFrame(
		returnEmblem,
		"ArrowShaft",
		UDim2.fromOffset(10, 2),
		UDim2.new(0.62, 0, 0.5, 0),
		Color3.fromRGB(255, 176, 160),
		4
	)
	local arrowHead = addIconFrame(
		returnEmblem,
		"ArrowHead",
		UDim2.fromOffset(6, 6),
		UDim2.new(0.82, 0, 0.5, 0),
		Color3.fromRGB(255, 176, 160),
		4
	)
	arrowHead.Rotation = 45

	local partyEmblem = Instance.new("Frame")
	partyEmblem.Name = "PartyEmblem"
	partyEmblem.AnchorPoint = Vector2.new(0.5, 0.5)
	partyEmblem.Position = UDim2.fromScale(0.5, 0.5)
	partyEmblem.Size = UDim2.fromOffset(24, 24)
	partyEmblem.BackgroundTransparency = 1
	partyEmblem.BorderSizePixel = 0
	partyEmblem.Active = false
	partyEmblem.ZIndex = 3
	partyEmblem.Parent = dungeonTopbar.partyButton
	local partyIcon = Instance.new("ImageLabel")
	partyIcon.Name = "PartyIcon"
	partyIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	partyIcon.Position = UDim2.fromScale(0.5, 0.5)
	partyIcon.Size = UDim2.fromOffset(28, 28)
	partyIcon.BackgroundTransparency = 1
	partyIcon.BorderSizePixel = 0
	partyIcon.ScaleType = Enum.ScaleType.Fit
	partyIcon.Active = false
	partyIcon.ZIndex = 4
	partyIcon.Parent = dungeonTopbar.partyButton
	local partyAtlas = HudIconUtil.applyIcon(partyIcon, HudIconUtil.Ids.FriendBonus)
	partyIcon.Visible = partyAtlas
	partyEmblem.Visible = not partyAtlas
	if not partyAtlas then
		local headA = addIconFrame(
			partyEmblem,
			"HeadA",
			UDim2.fromOffset(7, 7),
			UDim2.new(0.36, 0, 0.32, 0),
			Color3.new(1, 1, 1),
			3
		)
		local headACorner = Instance.new("UICorner")
		headACorner.CornerRadius = UDim.new(1, 0)
		headACorner.Parent = headA
		local bodyA = addIconFrame(
			partyEmblem,
			"BodyA",
			UDim2.fromOffset(10, 8),
			UDim2.new(0.36, 0, 0.68, 0),
			Color3.new(1, 1, 1),
			3
		)
		local bodyACorner = Instance.new("UICorner")
		bodyACorner.CornerRadius = UDim.new(0.4, 0)
		bodyACorner.Parent = bodyA
		local headB = addIconFrame(
			partyEmblem,
			"HeadB",
			UDim2.fromOffset(7, 7),
			UDim2.new(0.66, 0, 0.36, 0),
			Color3.fromRGB(226, 232, 240),
			4
		)
		local headBCorner = Instance.new("UICorner")
		headBCorner.CornerRadius = UDim.new(1, 0)
		headBCorner.Parent = headB
		local bodyB = addIconFrame(
			partyEmblem,
			"BodyB",
			UDim2.fromOffset(10, 8),
			UDim2.new(0.66, 0, 0.72, 0),
			Color3.fromRGB(226, 232, 240),
			4
		)
		local bodyBCorner = Instance.new("UICorner")
		bodyBCorner.CornerRadius = UDim.new(0.4, 0)
		bodyBCorner.Parent = bodyB
	end

	dungeonTopbar.partyDot.Name = "PartyOpenDot"
	dungeonTopbar.partyDot.AnchorPoint = Vector2.new(1, 0)
	dungeonTopbar.partyDot.Position = UDim2.new(1, -2, 0, 2)
	dungeonTopbar.partyDot.Size = UDim2.fromOffset(10, 10)
	dungeonTopbar.partyDot.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.AccentEmerald)
	dungeonTopbar.partyDot.BorderSizePixel = 0
	dungeonTopbar.partyDot.Visible = false
	dungeonTopbar.partyDot.Active = false
	dungeonTopbar.partyDot.ZIndex = 5
	dungeonTopbar.partyDot.Parent = dungeonTopbar.partyButton
	local partyDotCorner = Instance.new("UICorner")
	partyDotCorner.CornerRadius = UDim.new(1, 0)
	partyDotCorner.Parent = dungeonTopbar.partyDot
	UITheme.applyStroke(dungeonTopbar.partyDot, Color3.fromRGB(15, 20, 30), 1, 0)

	dungeonTopbar.tooltip.Name = "TopbarTooltip"
	dungeonTopbar.tooltip.AnchorPoint = Vector2.new(0.5, 0)
	dungeonTopbar.tooltip.Size = UDim2.fromOffset(148, 24)
	dungeonTopbar.tooltip.BackgroundColor3 = Color3.fromRGB(15, 20, 30)
	dungeonTopbar.tooltip.BackgroundTransparency = 0.08
	dungeonTopbar.tooltip.BorderSizePixel = 0
	dungeonTopbar.tooltip.Font = Enum.Font.GothamBold
	dungeonTopbar.tooltip.Text = ""
	dungeonTopbar.tooltip.TextColor3 = Color3.new(1, 1, 1)
	dungeonTopbar.tooltip.TextSize = 14
	dungeonTopbar.tooltip.Visible = false
	dungeonTopbar.tooltip.Active = false
	dungeonTopbar.tooltip.AutoLocalize = false
	dungeonTopbar.tooltip.ZIndex = 8
	dungeonTopbar.tooltip.Parent = dungeonTopbar.tipGui
	local tooltipCorner = Instance.new("UICorner")
	tooltipCorner.CornerRadius = UDim.new(0, 8)
	tooltipCorner.Parent = dungeonTopbar.tooltip
	UITheme.applyStroke(dungeonTopbar.tooltip, UITheme.color(UIThemeTokens.COLORS.StrokeRim), 1, 0.25)
end

assembleDungeonTopbar()

local function hideDungeonTooltip()
	dungeonTopbar.tooltip.Visible = false
	dungeonTopbar.tooltipOwner = nil
end

local function showDungeonTooltip(button: TextButton, text: string)
	dungeonTopbar.tooltip.Text = text
	dungeonTopbar.tooltipOwner = button
	local abs = button.AbsolutePosition
	dungeonTopbar.tooltip.Position =
		UDim2.fromOffset(abs.X + button.AbsoluteSize.X * 0.5, abs.Y + button.AbsoluteSize.Y + 6)
	dungeonTopbar.tooltip.Visible = button.Visible
end

local function layoutDungeonTopbar()
	local inset = GuiService.TopbarInset
	local height = dungeonTopbar.gui.AbsoluteSize.Y
	local returnPlace = ResponsiveUiRules.computeTopbarIconPlacement(1, height, inset.Min.X, inset.Max.Y)
	local partyPlace = ResponsiveUiRules.computeTopbarIconPlacement(2, height, inset.Min.X, inset.Max.Y)
	dungeonTopbar.returnButton.AnchorPoint = Vector2.new(0, returnPlace.anchorY)
	dungeonTopbar.returnButton.Position = UDim2.new(0, returnPlace.x, returnPlace.anchorY, returnPlace.y)
	dungeonTopbar.returnButton.Size = UDim2.fromOffset(returnPlace.size, returnPlace.size)
	dungeonTopbar.partyButton.AnchorPoint = Vector2.new(0, partyPlace.anchorY)
	dungeonTopbar.partyButton.Position = UDim2.new(0, partyPlace.x, partyPlace.anchorY, partyPlace.y)
	dungeonTopbar.partyButton.Size = UDim2.fromOffset(partyPlace.size, partyPlace.size)
	if dungeonTopbar.tooltipOwner ~= nil then
		showDungeonTooltip(dungeonTopbar.tooltipOwner, dungeonTopbar.tooltip.Text)
	end
	if dungeonTopbar.onLayoutChanged ~= nil then
		dungeonTopbar.onLayoutChanged()
	end
end

local function refreshDungeonTopbar()
	local sync = latest
	local inDungeon = sync ~= nil and sync.activeFloor ~= nil
	local hideChrome = player:GetAttribute("FullSafeModalOpen") == true
		or player:GetAttribute("FullSafeModalOwner") == "Cutscene"
	local showReturn = inDungeon and not hideChrome
	local showOpen = sync ~= nil and sync.activeFloor ~= nil and sync.canOpenToParty == true
	local showBadge = sync ~= nil and sync.activeFloor ~= nil and sync.instanceEntryMode == "Party"
	local showParty = (showOpen or showBadge) and not hideChrome
	dungeonTopbar.returnButton.Visible = showReturn
	dungeonTopbar.partyButton.Visible = showParty
	dungeonTopbar.partyClickable = showOpen and not hideChrome
	dungeonTopbar.partyButton.Active = dungeonTopbar.partyClickable
	dungeonTopbar.partyDot.Visible = showParty and showBadge and not showOpen
	if dungeonTopbar.partyStroke ~= nil then
		dungeonTopbar.partyStroke.Color = if showOpen
			then UITheme.color(UIThemeTokens.COLORS.AccentGold)
			else UITheme.color(UIThemeTokens.COLORS.AccentEmerald)
	end
	if
		(not showReturn and not showParty)
		or (dungeonTopbar.tooltipOwner == dungeonTopbar.returnButton and not showReturn)
		or (dungeonTopbar.tooltipOwner == dungeonTopbar.partyButton and not showParty)
	then
		hideDungeonTooltip()
	end
end

local stopTopbarLayout = canvas.onResized(function()
	layoutDungeonTopbar()
end)
track(dungeonTopbar.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutDungeonTopbar))
track(GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(layoutDungeonTopbar))
layoutDungeonTopbar()

track(dungeonTopbar.returnButton.MouseEnter:Connect(function()
	dungeonTopbar.returnHovered = true
	if not dungeonTopbar.returnPressed then
		dungeonTopbar.returnButton.BackgroundTransparency = 0
	end
	showDungeonTooltip(dungeonTopbar.returnButton, Localization.getText(LocalizationKeys.Dungeon_LeaveFloor_Btn))
end))
track(dungeonTopbar.returnButton.MouseLeave:Connect(function()
	dungeonTopbar.returnHovered = false
	dungeonTopbar.returnPressed = false
	dungeonTopbar.returnButton.BackgroundTransparency = 0.15
	hideDungeonTooltip()
end))
track(dungeonTopbar.returnButton.MouseButton1Down:Connect(function()
	dungeonTopbar.returnPressed = true
	dungeonTopbar.returnButton.BackgroundTransparency = 0.35
end))
track(dungeonTopbar.returnButton.MouseButton1Up:Connect(function()
	dungeonTopbar.returnPressed = false
	dungeonTopbar.returnButton.BackgroundTransparency = if dungeonTopbar.returnHovered then 0 else 0.15
end))
track(dungeonTopbar.returnButton.Activated:Connect(function()
	if not dungeonTopbar.returnButton.Visible then
		return
	end
	SoundManager.playCue("UiClick")
	actionRemote:FireServer("LeaveFloor", {})
end))

track(dungeonTopbar.partyButton.MouseEnter:Connect(function()
	dungeonTopbar.partyHovered = true
	if not dungeonTopbar.partyPressed then
		dungeonTopbar.partyButton.BackgroundTransparency = 0
	end
	local key = if dungeonTopbar.partyClickable
		then LocalizationKeys.Dungeon_OpenParty_Btn
		else LocalizationKeys.Dungeon_PartyOpen_Badge
	showDungeonTooltip(dungeonTopbar.partyButton, Localization.getText(key))
end))
track(dungeonTopbar.partyButton.MouseLeave:Connect(function()
	dungeonTopbar.partyHovered = false
	dungeonTopbar.partyPressed = false
	dungeonTopbar.partyButton.BackgroundTransparency = 0.15
	hideDungeonTooltip()
end))
track(dungeonTopbar.partyButton.MouseButton1Down:Connect(function()
	if not dungeonTopbar.partyClickable then
		return
	end
	dungeonTopbar.partyPressed = true
	dungeonTopbar.partyButton.BackgroundTransparency = 0.35
end))
track(dungeonTopbar.partyButton.MouseButton1Up:Connect(function()
	dungeonTopbar.partyPressed = false
	dungeonTopbar.partyButton.BackgroundTransparency = if dungeonTopbar.partyHovered then 0 else 0.15
end))
track(dungeonTopbar.partyButton.Activated:Connect(function()
	if not dungeonTopbar.partyClickable then
		return
	end
	SoundManager.playCue("UiClick")
	actionRemote:FireServer("OpenToParty", {})
end))

modal = ModalShell.create({
	name = "DungeonFloorSelector",
	parent = root,
	width = hud.floorModalWidth,
	height = hud.floorModalHeight,
	title = "",
	badgeText = "",
	themeKey = "Dungeon",
	headerIconId = HudIconUtil.Ids.SkillSpecial,
	onClose = function()
		SoundManager.playCue("UiClose")
	end,
})

local entryWarning = Instance.new("Frame")
entryWarning.Name = "EntryWarning"
entryWarning.Size = UDim2.new(1, 0, 0, ENTRY_WARNING_HEIGHT)
entryWarning.Active = false
entryWarning.Visible = false
entryWarning.ZIndex = 3
UITheme.applyPanelStyle(entryWarning, {
	corner = UIThemeTokens.CORNERS.card,
	rimColor = amberColor,
})
entryWarning.Parent = modal.content

local entryWarningBody = Instance.new("Frame")
entryWarningBody.Name = "Body"
entryWarningBody.BackgroundTransparency = 1
entryWarningBody.Size = UDim2.fromScale(1, 1)
entryWarningBody.ZIndex = 2
entryWarningBody.Parent = entryWarning

local entryWarningLabel = makeLabel(
	entryWarningBody,
	"Message",
	UDim2.fromOffset(14, 0),
	UDim2.new(1, -28, 1, 0),
	Enum.Font.GothamBold,
	26,
	Enum.TextXAlignment.Center
)
entryWarningLabel.TextColor3 = amberColor
entryWarningLabel.TextWrapped = true

local scroll = Instance.new("ScrollingFrame")
scroll.Name = "Floors"
scroll.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
scroll.BorderSizePixel = 0
scroll.Size = UDim2.fromScale(1, 1)
scroll.CanvasSize = UDim2.new()
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.ScrollBarThickness = 8
scroll.ScrollingDirection = Enum.ScrollingDirection.Y
scroll.ZIndex = 3
UITheme.applyCorner(scroll, UIThemeTokens.CORNERS.inset)
scroll.Parent = modal.content

local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 8)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = scroll

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 8)
padding.PaddingBottom = UDim.new(0, 8)
padding.PaddingLeft = UDim.new(0, 8)
padding.PaddingRight = UDim.new(0, 8)
padding.Parent = scroll

local previewModal = ModalShell.create({
	name = "BossPreviewModal",
	parent = root,
	width = 1080,
	height = 760,
	title = "",
	onClose = function()
		SoundManager.playCue("UiClose")
	end,
})

local previewScroll = Instance.new("ScrollingFrame")
previewScroll.Name = "BossPreviewBody"
previewScroll.BackgroundTransparency = 1
previewScroll.BorderSizePixel = 0
previewScroll.Size = UDim2.fromScale(1, 1)
previewScroll.CanvasSize = UDim2.new()
previewScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
previewScroll.ScrollBarThickness = 8
previewScroll.ScrollingDirection = Enum.ScrollingDirection.Y
previewScroll.ZIndex = 3
previewScroll.Parent = previewModal.content

local previewList = Instance.new("UIListLayout")
previewList.Padding = UDim.new(0, 6)
previewList.SortOrder = Enum.SortOrder.LayoutOrder
previewList.Parent = previewScroll

local previewPadding = Instance.new("UIPadding")
previewPadding.PaddingTop = UDim.new(0, 4)
previewPadding.PaddingBottom = UDim.new(0, 8)
previewPadding.PaddingLeft = UDim.new(0, 4)
previewPadding.PaddingRight = UDim.new(0, 8)
previewPadding.Parent = previewScroll

local previewOrder = 0

local function clearPreviewLines()
	for _, child in previewScroll:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	previewOrder = 0
end

local function addPreviewLine(text: string, color: Color3, height: number)
	previewOrder += 1
	local label = Instance.new("TextLabel")
	label.Name = "PreviewLine"
	label.LayoutOrder = previewOrder
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Size = UDim2.new(1, -8, 0, height)
	label.Font = Enum.Font.GothamBold
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = color
	label.Text = text
	label.TextWrapped = true
	label.AutoLocalize = false
	label.ZIndex = 4
	ResponsiveCanvas.fitText(label, 24, 20)
	UITheme.applyStroke(label, strokeColor, UIThemeTokens.STROKES.text, 0)
	label.Parent = previewScroll
end

local function formatPct(value: number): string
	return string.format("%.1f%%", value)
end

local function renderBossPreview(preview: BossPreview)
	clearPreviewLines()
	previewModal:setTitle(Localization.getText(LocalizationKeys.Boss_Preview_Title))
	previewModal:setBadge(Localization.getText(preview.floorNameKey))
	addPreviewLine(Localization.getText(preview.bossNameKey), textColor, 36)
	addPreviewLine(Localization.getText(preview.floorNameKey), mutedColor, 28)
	addPreviewLine(
		Localization.getText(LocalizationKeys.Dungeon_LockedLv_Label, nil, {
			level = math.floor(preview.unlockHunterLv + 0.5),
		}),
		mutedColor,
		28
	)
	addPreviewLine(
		Localization.getText(LocalizationKeys.Equip_Stat_HP, nil, {
			value = math.floor(preview.baseHp + 0.5),
		}),
		textColor,
		28
	)
	addPreviewLine(Localization.getText(LocalizationKeys.Boss_Preview_Rewards), goldColor, 32)
	addPreviewLine(
		Localization.getText(LocalizationKeys.Common_GoldAmount, nil, {
			amount = math.floor(preview.goldDrop + 0.5),
		}),
		goldColor,
		28
	)
	addPreviewLine(
		Localization.getText(LocalizationKeys.Loot_ExpGain, nil, {
			amount = math.floor(preview.hunterExp + 0.5),
		}),
		cyanColor,
		28
	)
	local cage = preview.captureCage
	if cage ~= nil then
		addPreviewLine(
			Localization.getText(LocalizationKeys.Boss_Preview_CageDrop)
				.. "  "
				.. Localization.getText(cage.nameKey)
				.. "  "
				.. formatPct(cage.chancePct),
			textColor,
			28
		)
	end
	for _, material in preview.materials do
		addPreviewLine(
			Localization.getText(material.nameKey)
				.. string.format("  %d-%d  ", math.floor(material.minCount), math.floor(material.maxCount))
				.. formatPct(material.chancePct),
			textColor,
			28
		)
	end
	addPreviewLine(Localization.getText(LocalizationKeys.Boss_Preview_PartBreaks), goldColor, 32)
	for _, part in preview.partBreakRewards do
		local partKey = PART_KEYS[part.partId]
		local partName = if partKey ~= nil then Localization.getText(partKey) else part.partId
		local rewardName = if part.nameKey ~= "" then Localization.getText(part.nameKey) else ""
		addPreviewLine(
			partName .. "  " .. rewardName .. string.format("  x%d", math.floor(part.count + 0.5)),
			textColor,
			28
		)
	end
	addPreviewLine(Localization.getText(LocalizationKeys.Boss_Preview_Accessories), goldColor, 32)
	for _, accessory in preview.accessories do
		addPreviewLine(
			Localization.getText(accessory.nameKey) .. "  " .. formatPct(accessory.dropSharePct),
			textColor,
			28
		)
	end
end

local BOSS_HP_CORNER = UIThemeTokens.CORNERS.panel

local bossPanel = Instance.new("Frame")
bossPanel.Name = "BossHud"
bossPanel.AnchorPoint = Vector2.new(0.5, 0)
bossPanel.Position = UDim2.new(0.5, 0, 0, hud.bossHudOffsetY)
bossPanel.Size = UDim2.fromOffset(hud.bossHudWidth, hud.bossHudHeight)
bossPanel.Visible = false
bossPanel.ClipsDescendants = false
bossPanel.ZIndex = 5
UITheme.applyPanelStyle(bossPanel, { corner = BOSS_HP_CORNER })
bossPanel.Parent = root
local bossOuterStroke = bossPanel:FindFirstChild("ThemeStroke")
local bossStrokeRest = UITheme.color(UIThemeTokens.COLORS.StrokeDark)
local enragedPulseActive = false
local enragedPulseClock = 0

local clearReturnBanner = Instance.new("Frame")
clearReturnBanner.Name = "ClearReturnBanner"
clearReturnBanner.AnchorPoint = Vector2.new(0.5, 0)
clearReturnBanner.Position = UDim2.new(0.5, 0, 0, hud.bossCalloutOffsetY)
clearReturnBanner.Size = UDim2.fromOffset(920, 64)
clearReturnBanner.Visible = false
clearReturnBanner.Active = false
clearReturnBanner.ZIndex = 8
UITheme.applyPanelStyle(clearReturnBanner, {
	corner = UIThemeTokens.CORNERS.card,
	rimColor = goldColor,
})
clearReturnBanner.Parent = root

local clearReturnLabel = makeLabel(
	clearReturnBanner,
	"Message",
	UDim2.fromOffset(18, 0),
	UDim2.new(1, -36, 1, 0),
	Enum.Font.GothamBlack,
	28,
	Enum.TextXAlignment.Center
)
clearReturnLabel.Position = UDim2.fromOffset(14, 0)
clearReturnLabel.Size = UDim2.new(1, -28, 1, 0)
clearReturnLabel.TextColor3 = goldColor
clearReturnLabel.TextWrapped = false
ResponsiveCanvas.fitText(clearReturnLabel, 28, 6)

local hpBar = ProgressBar.create({
	name = "BossHp",
	parent = bossPanel,
	position = UDim2.fromScale(0, 0),
	size = UDim2.fromScale(1, 1),
	variant = "BossHp",
	initialRatio = 1,
	damageTrail = true,
	stripeOverlay = true,
})
hpBar.root.ZIndex = 6
hpBar.root.BackgroundTransparency = 1
local hpInnerStroke = hpBar.root:FindFirstChildOfClass("UIStroke")
if hpInnerStroke ~= nil then
	hpInnerStroke:Destroy()
end
local hpCorner = hpBar.root:FindFirstChildOfClass("UICorner")
if hpCorner ~= nil then
	hpCorner.CornerRadius = UDim.new(0, BOSS_HP_CORNER)
end
local hpFill = hpBar.root:FindFirstChild("Fill")
if hpFill ~= nil then
	local fillCorner = hpFill:FindFirstChildOfClass("UICorner")
	if fillCorner ~= nil then
		fillCorner.CornerRadius = UDim.new(0, BOSS_HP_CORNER)
	end
	local fillGloss = hpFill:FindFirstChild("Gloss")
	if fillGloss ~= nil then
		local glossCorner = fillGloss:FindFirstChildOfClass("UICorner")
		if glossCorner ~= nil then
			glossCorner.CornerRadius = UDim.new(0, BOSS_HP_CORNER)
		end
	end
end

local bossPortraitBadge = Instance.new("Frame")
bossPortraitBadge.Name = "BossPortrait"
bossPortraitBadge.AnchorPoint = Vector2.new(0, 0.5)
bossPortraitBadge.Position = UDim2.new(0, -14, 0.5, 0)
bossPortraitBadge.Size = UDim2.fromOffset(58, 58)
bossPortraitBadge.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
bossPortraitBadge.BorderSizePixel = 0
bossPortraitBadge.ClipsDescendants = true
bossPortraitBadge.Active = false
bossPortraitBadge.ZIndex = 10
UITheme.applyCorner(bossPortraitBadge, 29)
UITheme.applyStroke(bossPortraitBadge, UITheme.color("#EF4444"), 3, 0)
bossPortraitBadge.Parent = bossPanel

local bossPortrait = Instance.new("ImageLabel")
bossPortrait.Name = "Icon"
bossPortrait.BackgroundTransparency = 1
bossPortrait.BorderSizePixel = 0
bossPortrait.AnchorPoint = Vector2.new(0.5, 0.5)
bossPortrait.Position = UDim2.fromScale(0.5, 0.5)
bossPortrait.Size = UDim2.fromOffset(50, 50)
bossPortrait.ScaleType = Enum.ScaleType.Fit
bossPortrait.Active = false
bossPortrait.ZIndex = 11
bossPortrait.Parent = bossPortraitBadge

local bossName = makeLabel(
	bossPanel,
	"BossName",
	UDim2.fromOffset(54, 0),
	UDim2.new(0.62, -58, 1, 0),
	UITheme.resolveFont("display"),
	20,
	Enum.TextXAlignment.Left
)
bossName.TextWrapped = false
bossName.ZIndex = 9
ResponsiveCanvas.fitText(bossName, 20, 11)
UITheme.applyGradientText(bossName, "Primary", 3)
local phaseLabel = makeLabel(
	bossPanel,
	"Phase",
	UDim2.fromOffset(0, 0),
	UDim2.fromOffset(0, 0),
	Enum.Font.GothamBold,
	18,
	Enum.TextXAlignment.Center
)
phaseLabel.Visible = false
local hpLabel = makeLabel(
	bossPanel,
	"HpValue",
	UDim2.new(0.62, 4, 0, 0),
	UDim2.new(0.38, -22, 1, 0),
	UITheme.resolveFont("display"),
	18,
	Enum.TextXAlignment.Right
)
hpLabel.TextWrapped = false
hpLabel.ZIndex = 9
ResponsiveCanvas.fitText(hpLabel, 18, 11)
UITheme.applyGradientText(hpLabel, "Gold", 2.5)

local stunCaption = makeLabel(
	bossPanel,
	"StunCaption",
	UDim2.fromOffset(0, 0),
	UDim2.fromOffset(0, 0),
	Enum.Font.GothamBold,
	20,
	Enum.TextXAlignment.Left
)
stunCaption.Visible = false
local stunBar = ProgressBar.create({
	name = "Stun",
	parent = bossPanel,
	position = UDim2.fromOffset(0, 0),
	size = UDim2.fromOffset(0, 0),
	variant = "Stun",
	initialRatio = 0,
})
stunBar.root.Visible = false
local knockdownCaption = makeLabel(
	bossPanel,
	"KnockdownCaption",
	UDim2.fromOffset(0, 0),
	UDim2.fromOffset(0, 0),
	Enum.Font.GothamBold,
	20,
	Enum.TextXAlignment.Left
)
knockdownCaption.Visible = false
local knockdownBar = ProgressBar.create({
	name = "Knockdown",
	parent = bossPanel,
	position = UDim2.fromOffset(0, 0),
	size = UDim2.fromOffset(0, 0),
	variant = "CombatGauge",
	initialRatio = 0,
})
knockdownBar.root.Visible = false

local partsCaption = makeLabel(
	bossPanel,
	"PartsCaption",
	UDim2.fromOffset(0, 0),
	UDim2.fromOffset(0, 0),
	Enum.Font.GothamBold,
	20,
	Enum.TextXAlignment.Left
)
partsCaption.Visible = false
local partSlots: { PartSlot } = {}
for _, partId in PART_ORDER do
	local label = makeLabel(
		bossPanel,
		partId .. "Label",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(0, 0),
		Enum.Font.GothamBold,
		20,
		Enum.TextXAlignment.Left
	)
	label.Visible = false
	local bar = ProgressBar.create({
		name = partId .. "Break",
		parent = bossPanel,
		position = UDim2.fromOffset(0, 0),
		size = UDim2.fromOffset(0, 0),
		variant = "PartBreak",
		initialRatio = 0,
	})
	bar.root.Visible = false
	table.insert(partSlots, {
		partId = partId,
		label = label,
		bar = bar,
	})
end

local targetBadge = Instance.new("Frame")
targetBadge.Name = "BossTargetBadge"
targetBadge.Position = UDim2.fromOffset(0, 0)
targetBadge.Size = UDim2.fromOffset(0, 0)
targetBadge.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
targetBadge.BackgroundTransparency = 0.15

local ReviveUi = {} :: { [string]: any }
do
	local metaH = hud.bossMetaHeight
	local timerW = hud.bossMetaTimerWidth
	local reviveW = hud.bossMetaReviveWidth
	local pillGap = hud.bossMetaGap

	local subBar = Instance.new("Frame")
	subBar.Name = "BossTimerReviveTopRight"
	subBar.AnchorPoint = Vector2.new(1, 0)
	subBar.Position = UDim2.new(1, -hud.bossMetaMarginX, 0, hud.bossMetaOffsetY)
	subBar.Size = UDim2.fromOffset(hud.bossMetaWidth, metaH)
	subBar.BackgroundTransparency = 1
	subBar.Visible = false
	subBar.ZIndex = 6
	subBar.Parent = root

	local timerPill = Instance.new("Frame")
	timerPill.Name = "BossTimerPill"
	timerPill.AnchorPoint = Vector2.new(1, 0)
	timerPill.Position = UDim2.new(1, -(reviveW + pillGap), 0, 0)
	timerPill.Size = UDim2.fromOffset(timerW, metaH)
	timerPill.ZIndex = 6
	UITheme.applyPanelStyle(timerPill, { corner = UIThemeTokens.CORNERS.pill })
	timerPill.Parent = subBar
	local timerStroke = timerPill:FindFirstChildOfClass("UIStroke")

	-- Crisp vector clock icon (circle + hour/minute hands) so it never breaks across fonts.
	local clockIcon = Instance.new("Frame")
	clockIcon.Name = "ClockIcon"
	clockIcon.AnchorPoint = Vector2.new(0, 0.5)
	clockIcon.Position = UDim2.new(0, 13, 0.5, 0)
	clockIcon.Size = UDim2.fromOffset(22, 22)
	clockIcon.BackgroundTransparency = 1
	clockIcon.BorderSizePixel = 0
	clockIcon.ZIndex = 7
	clockIcon.Parent = timerPill
	local clockCorner = Instance.new("UICorner")
	clockCorner.CornerRadius = UDim.new(1, 0)
	clockCorner.Parent = clockIcon
	local clockRing = UITheme.applyStroke(clockIcon, textColor, 2.2, 0)
	local clockHandV = Instance.new("Frame")
	clockHandV.Name = "HandV"
	clockHandV.AnchorPoint = Vector2.new(0.5, 1)
	clockHandV.Position = UDim2.fromScale(0.5, 0.52)
	clockHandV.Size = UDim2.fromOffset(2, 7)
	clockHandV.BackgroundColor3 = textColor
	clockHandV.BorderSizePixel = 0
	clockHandV.ZIndex = 8
	clockHandV.Parent = clockIcon
	local clockHandH = Instance.new("Frame")
	clockHandH.Name = "HandH"
	clockHandH.AnchorPoint = Vector2.new(0, 0.5)
	clockHandH.Position = UDim2.fromScale(0.48, 0.52)
	clockHandH.Size = UDim2.fromOffset(6, 2)
	clockHandH.BackgroundColor3 = textColor
	clockHandH.BorderSizePixel = 0
	clockHandH.ZIndex = 8
	clockHandH.Parent = clockIcon

	local timerLabel = makeLabel(
		timerPill,
		"TimerLabel",
		UDim2.fromOffset(40, 0),
		UDim2.new(1, -50, 1, 0),
		Enum.Font.GothamBlack,
		24,
		Enum.TextXAlignment.Center
	)
	ResponsiveCanvas.fitText(timerLabel, 24, 14)

	local revivePill = Instance.new("Frame")
	revivePill.Name = "BossRevivePill"
	revivePill.AnchorPoint = Vector2.new(1, 0)
	revivePill.Position = UDim2.new(1, 0, 0, 0)
	revivePill.Size = UDim2.fromOffset(reviveW, metaH)
	revivePill.ZIndex = 6
	UITheme.applyPanelStyle(revivePill, { corner = UIThemeTokens.CORNERS.pill })
	revivePill.Parent = subBar
	local reviveStroke = revivePill:FindFirstChildOfClass("UIStroke")

	local reviveIcon = Instance.new("ImageLabel")
	reviveIcon.Name = "ReviveIcon"
	reviveIcon.AnchorPoint = Vector2.new(0, 0.5)
	reviveIcon.Position = UDim2.new(0, 12, 0.5, 0)
	reviveIcon.Size = UDim2.fromOffset(24, 24)
	reviveIcon.BackgroundTransparency = 1
	reviveIcon.BorderSizePixel = 0
	reviveIcon.ScaleType = Enum.ScaleType.Fit
	reviveIcon.ZIndex = 7
	reviveIcon.Parent = revivePill
	local hasReviveAtlas = HudIconUtil.applyIcon(reviveIcon, HudIconUtil.Ids.StatMaxHP)
	reviveIcon.Visible = hasReviveAtlas

	-- Fallback plus/revive cross icon if atlas image is unavailable.
	local reviveFallback = Instance.new("Frame")
	reviveFallback.Name = "ReviveCross"
	reviveFallback.AnchorPoint = Vector2.new(0, 0.5)
	reviveFallback.Position = UDim2.new(0, 13, 0.5, 0)
	reviveFallback.Size = UDim2.fromOffset(20, 20)
	reviveFallback.BackgroundTransparency = 1
	reviveFallback.Visible = not hasReviveAtlas
	reviveFallback.ZIndex = 7
	reviveFallback.Parent = revivePill
	local crossV = Instance.new("Frame")
	crossV.AnchorPoint = Vector2.new(0.5, 0.5)
	crossV.Position = UDim2.fromScale(0.5, 0.5)
	crossV.Size = UDim2.fromOffset(5, 18)
	crossV.BackgroundColor3 = crimsonColor
	crossV.BorderSizePixel = 0
	crossV.ZIndex = 8
	crossV.Parent = reviveFallback
	local crossH = Instance.new("Frame")
	crossH.AnchorPoint = Vector2.new(0.5, 0.5)
	crossH.Position = UDim2.fromScale(0.5, 0.5)
	crossH.Size = UDim2.fromOffset(18, 5)
	crossH.BackgroundColor3 = crimsonColor
	crossH.BorderSizePixel = 0
	crossH.ZIndex = 8
	crossH.Parent = reviveFallback

	local reviveLabel = makeLabel(
		revivePill,
		"ReviveCountLabel",
		UDim2.fromOffset(40, 0),
		UDim2.new(1, -50, 1, 0),
		Enum.Font.GothamBlack,
		24,
		Enum.TextXAlignment.Center
	)
	ResponsiveCanvas.fitText(reviveLabel, 24, 14)

	-- Center Downed / Death Choice Overlay (fits well inside 1280x860 virtual bounds; avoids Bottom-Right mobile zone).
	local overlay = Instance.new("Frame")
	overlay.Name = "BossDownedOverlay"
	overlay.AnchorPoint = Vector2.new(0.5, 0.5)
	overlay.Position = UDim2.fromScale(0.5, 0.5)
	overlay.Size = UDim2.fromScale(1.2, 1.2)
	overlay.BackgroundColor3 = Color3.fromRGB(10, 6, 12)
	overlay.BackgroundTransparency = 0.35
	overlay.BorderSizePixel = 0
	overlay.Visible = false
	overlay.Active = true
	overlay.ZIndex = 24
	overlay.Parent = root

	local modalCard = Instance.new("Frame")
	modalCard.Name = "ReviveModalCard"
	modalCard.AnchorPoint = Vector2.new(0.5, 0.5)
	modalCard.Position = UDim2.fromScale(0.5, 0.48)
	modalCard.Size = UDim2.fromOffset(620, 380)
	modalCard.ZIndex = 25
	UITheme.applyPanelStyle(modalCard, {
		corner = UIThemeTokens.CORNERS.modal,
		rimColor = crimsonColor,
	})
	modalCard.Parent = overlay

	local modalTitle = makeLabel(
		modalCard,
		"Title",
		UDim2.fromOffset(24, 22),
		UDim2.new(1, -48, 0, 44),
		Enum.Font.GothamBlack,
		38,
		Enum.TextXAlignment.Center
	)
	modalTitle.TextColor3 = crimsonColor
	modalTitle.ZIndex = 26

	local modalStatus = makeLabel(
		modalCard,
		"ReviveStatus",
		UDim2.fromOffset(24, 78),
		UDim2.new(1, -48, 0, 34),
		Enum.Font.GothamBold,
		24,
		Enum.TextXAlignment.Center
	)
	modalStatus.ZIndex = 26

	local modalAutoNotice = makeLabel(
		modalCard,
		"AutoOutsideNotice",
		UDim2.fromOffset(24, 118),
		UDim2.new(1, -48, 0, 28),
		Enum.Font.GothamMedium,
		20,
		Enum.TextXAlignment.Center
	)
	modalAutoNotice.TextColor3 = mutedColor
	modalAutoNotice.ZIndex = 26

	local inDungeonBtn = PopButton.create({
		name = "ReviveInDungeonBtn",
		parent = modalCard,
		anchorPoint = Vector2.new(0.5, 0),
		position = UDim2.new(0.5, 0, 0, 168),
		size = UDim2.fromOffset(520, 74),
		variant = "Action",
		text = "",
		maxTextSize = 26,
		minTextSize = 18,
		onActivated = function()
			SoundManager.playCue("UiClick")
			actionRemote:FireServer("ReviveInDungeon", {})
		end,
	})
	inDungeonBtn.root.ZIndex = 26

	local upsellBtn = PopButton.create({
		name = "ReviveMonthlyUpsellBtn",
		parent = modalCard,
		anchorPoint = Vector2.new(0.5, 0),
		position = UDim2.new(0.5, 0, 0, 168),
		size = UDim2.fromOffset(520, 74),
		variant = "Reward",
		text = "",
		maxTextSize = 24,
		minTextSize = 16,
		onActivated = function()
			SoundManager.playCue("UiClick")
			local monRemote = remotes:FindFirstChild(RemoteNames.MonetizationAction)
			if monRemote ~= nil and monRemote:IsA("RemoteEvent") then
				monRemote:FireServer("PromptMonthlyBoost", {})
			end
		end,
	})
	upsellBtn.root.ZIndex = 26
	upsellBtn.root.Visible = false

	local outsideBtn = PopButton.create({
		name = "ReviveOutsideBtn",
		parent = modalCard,
		anchorPoint = Vector2.new(0.5, 0),
		position = UDim2.new(0.5, 0, 0, 264),
		size = UDim2.fromOffset(520, 68),
		variant = "Danger",
		text = "",
		maxTextSize = 24,
		minTextSize = 18,
		onActivated = function()
			SoundManager.playCue("UiClick")
			actionRemote:FireServer("ReviveOutside", {})
		end,
	})
	outsideBtn.root.ZIndex = 26

	ReviveUi.subBar = subBar
	ReviveUi.timerPill = timerPill
	ReviveUi.timerStroke = timerStroke
	ReviveUi.timerLabel = timerLabel
	ReviveUi.revivePill = revivePill
	ReviveUi.reviveStroke = reviveStroke
	ReviveUi.reviveLabel = reviveLabel
	ReviveUi.overlay = overlay
	ReviveUi.modalTitle = modalTitle
	ReviveUi.modalStatus = modalStatus
	ReviveUi.modalAutoNotice = modalAutoNotice
	ReviveUi.inDungeonBtn = inDungeonBtn
	ReviveUi.upsellBtn = upsellBtn
	ReviveUi.outsideBtn = outsideBtn
	ReviveUi.lastWarnSec = -1
	ReviveUi.lastTimerExpiredSeq = -1
	ReviveUi.gimmickRules = require(ReplicatedStorage.Shared.Rules.BossGimmickRules)
	ReviveUi.timeoutSeq = 0
	ReviveUi.lastReviveSeq = -1

	function ReviveUi.destroy()
		inDungeonBtn:destroy()
		upsellBtn:destroy()
		outsideBtn:destroy()
	end

	function ReviveUi.render(sync: DungeonSync?)
		local fullModalOpen = player:GetAttribute("FullSafeModalOpen") == true
		local boss = if sync ~= nil then sync.boss else nil
		local revive = if sync ~= nil then sync.localRevive else nil
		local now = os.clock()

		local timeout = if sync ~= nil then sync.bossTimeout else nil
		local expired = false
		if boss ~= nil then
			if ReviveUi.lastTimerExpiredSeq == -1 or boss.timerExpiredSeq < ReviveUi.lastTimerExpiredSeq then
				ReviveUi.lastTimerExpiredSeq = boss.timerExpiredSeq
			elseif boss.timerExpiredSeq > ReviveUi.lastTimerExpiredSeq then
				ReviveUi.lastTimerExpiredSeq = boss.timerExpiredSeq
				expired = true
			end
		end
		local notice = nil
		if timeout ~= nil then
			notice = ReviveUi.gimmickRules.latchTimeoutNotice(
				ReviveUi.timeoutSeq,
				timeout.seq,
				timeout.hpPct,
				ReviveUi.lastBossHp,
				ReviveUi.lastBossMaxHp,
				now
			)
			if notice ~= nil then
				ReviveUi.timeoutSeq = notice.seq
			end
		elseif expired and boss ~= nil and ReviveUi.timeoutSeq == 0 then
			-- Fallback for a payload without the pre-reset HP: use the last values seen in the fight.
			notice = ReviveUi.gimmickRules.latchTimeoutNotice(
				0,
				boss.timerExpiredSeq,
				nil,
				ReviveUi.lastBossHp or boss.hp,
				ReviveUi.lastBossMaxHp or boss.maxHp,
				now
			)
		end
		if notice ~= nil then
			ReviveUi.lastTimeoutHpPct = notice.hpPct
			if type(ReviveUi.onTimerExpired) == "function" then
				ReviveUi.onTimerExpired(notice)
			end
			SoundManager.playCue("UiError")
		end
		if boss ~= nil and boss.timerActive then
			ReviveUi.lastBossHp = boss.hp
			ReviveUi.lastBossMaxHp = boss.maxHp
		end
		if
			ReviveUi.gimmickRules.isTimeoutNoticeLocked(ReviveUi.timeoutNotice, now)
			and type(ReviveUi.syncTimeoutVisibility) == "function"
		then
			ReviveUi.syncTimeoutVisibility(not fullModalOpen)
		end

		if revive ~= nil then
			if ReviveUi.lastReviveSeq == -1 then
				ReviveUi.lastReviveSeq = revive.reviveSeq
			elseif revive.reviveSeq > ReviveUi.lastReviveSeq then
				ReviveUi.lastReviveSeq = revive.reviveSeq
				SoundManager.playCue("PlayerRevive")
			end
		end

		local showStrip = sync ~= nil
			and sync.activeFloor ~= nil
			and sync.inBossZone
			and boss ~= nil
			and boss.phase ~= "Dead"
			and not fullModalOpen
			and sync.entryBlockReason ~= "CarryingCage"
		local showTimer = showStrip and boss ~= nil and boss.timerActive and boss.timerRemainingSec ~= nil
		local showReviveCount = showStrip and revive ~= nil
		subBar.Visible = showTimer or showReviveCount

		if showTimer and sync ~= nil and boss ~= nil and boss.timerRemainingSec ~= nil then
			timerPill.Visible = true
			local elapsed = math.max(0, now - sync.syncedAt)
			local remaining = math.max(0, (boss.timerRemainingSec :: number) - elapsed)
			local warnThreshold = boss.timerWarnThresholdSec
			local isWarn = remaining > 0 and remaining <= warnThreshold
			timerLabel.Text = BossReviveRules.formatTimerMMSS(remaining)
			if isWarn then
				timerLabel.TextColor3 = crimsonColor
				clockRing.Color = crimsonColor
				clockHandV.BackgroundColor3 = crimsonColor
				clockHandH.BackgroundColor3 = crimsonColor
				if timerStroke ~= nil then
					timerStroke.Color = crimsonColor
				end
				local secWhole = math.ceil(remaining - 1e-4)
				if secWhole > 0 and secWhole ~= ReviveUi.lastWarnSec then
					ReviveUi.lastWarnSec = secWhole
					SoundManager.playCue("BossTimerWarn")
				end
			else
				ReviveUi.lastWarnSec = -1
				timerLabel.TextColor3 = textColor
				clockRing.Color = textColor
				clockHandV.BackgroundColor3 = textColor
				clockHandH.BackgroundColor3 = textColor
				if timerStroke ~= nil then
					timerStroke.Color = UITheme.color(UIThemeTokens.COLORS.StrokePanel)
				end
			end
		else
			timerPill.Visible = false
			ReviveUi.lastWarnSec = -1
		end

		if showReviveCount and revive ~= nil then
			revivePill.Visible = true
			if revive.isUnlimited then
				reviveLabel.Text = "∞"
				reviveLabel.TextColor3 = goldColor
				crossV.BackgroundColor3 = goldColor
				crossH.BackgroundColor3 = goldColor
				if reviveStroke ~= nil then
					reviveStroke.Color = goldColor
				end
			else
				reviveLabel.Text = string.format("%d/%d", revive.remainingFreeCount, revive.freeMaxCount)
				local tint = if revive.remainingFreeCount > 0 then textColor else crimsonColor
				reviveLabel.TextColor3 = tint
				crossV.BackgroundColor3 = crimsonColor
				crossH.BackgroundColor3 = crimsonColor
				if reviveStroke ~= nil then
					reviveStroke.Color = if revive.remainingFreeCount > 0
						then UITheme.color(UIThemeTokens.COLORS.StrokePanel)
						else crimsonColor
				end
			end
		else
			revivePill.Visible = false
		end

		local showDownedModal = sync ~= nil
			and sync.activeFloor ~= nil
			and sync.inBossZone
			and revive ~= nil
			and revive.isDowned
			and not fullModalOpen
		overlay.Visible = showDownedModal
		if not showDownedModal or revive == nil then
			return
		end

		local elapsedDown = math.max(0, now - revive.syncedAt)
		local cdRem = math.max(0, revive.cooldownRemainingSec - elapsedDown)
		local autoRem = math.max(0, revive.autoOutsideRemainingSec - elapsedDown)

		modalTitle.Text = Localization.getText(LocalizationKeys.Boss_Revive_ModalTitle)
		outsideBtn:setText(Localization.getText(LocalizationKeys.Boss_Revive_OutsideBtn))
		outsideBtn:setEnabled(true)

		if revive.isUnlimited then
			modalStatus.Text = Localization.getText(LocalizationKeys.Boss_Revive_HudUnlimited)
			modalStatus.TextColor3 = goldColor
		elseif revive.remainingFreeCount > 0 then
			modalStatus.Text = Localization.getText(LocalizationKeys.Boss_Revive_HudCount, nil, {
				remaining = revive.remainingFreeCount,
				max = revive.freeMaxCount,
			})
			modalStatus.TextColor3 = textColor
		else
			modalStatus.Text = Localization.getText(LocalizationKeys.Boss_Revive_NoRevivesLeft)
			modalStatus.TextColor3 = crimsonColor
		end

		if cdRem <= 0 and autoRem > 0 then
			modalAutoNotice.Visible = true
			modalAutoNotice.Text = Localization.getText(LocalizationKeys.Boss_Revive_AutoOutsideNotice, nil, {
				sec = math.max(1, math.ceil(autoRem - 1e-4)),
			})
		else
			modalAutoNotice.Visible = false
		end

		local showUpsell = not revive.isUnlimited and revive.remainingFreeCount <= 0
		if showUpsell then
			inDungeonBtn.root.Visible = false
			upsellBtn.root.Visible = true
			upsellBtn:setEnabled(true)
			upsellBtn:setText(Localization.getText(LocalizationKeys.Boss_Revive_MonthlyUpsellBtn, nil, {
				price = math.floor(revive.monthlyPriceRobux + 0.5),
			}))
		else
			upsellBtn.root.Visible = false
			inDungeonBtn.root.Visible = true
			if cdRem > 0 then
				inDungeonBtn:setEnabled(false)
				inDungeonBtn:setText(Localization.getText(LocalizationKeys.Boss_Revive_InDungeonCooldown, nil, {
					sec = math.max(1, math.ceil(cdRem - 1e-4)),
				}))
			else
				inDungeonBtn:setEnabled(true)
				inDungeonBtn:setText(Localization.getText(LocalizationKeys.Boss_Revive_InDungeonBtn))
			end
		end
	end
end
targetBadge.BorderSizePixel = 0
targetBadge.Visible = false
targetBadge.ZIndex = 4
UITheme.applyCorner(targetBadge, UIThemeTokens.CORNERS.badge)
UITheme.applyStroke(targetBadge, amberColor, UIThemeTokens.STROKES.rim, 0)
targetBadge.Parent = bossPanel

local targetBadgeLabel = makeLabel(
	targetBadge,
	"TargetText",
	UDim2.fromOffset(10, 0),
	UDim2.new(1, -20, 1, 0),
	Enum.Font.GothamBlack,
	18,
	Enum.TextXAlignment.Center
)
targetBadgeLabel.ZIndex = 5
targetBadgeLabel.TextWrapped = false
ResponsiveCanvas.fitText(targetBadgeLabel, 18, 6)

local calloutPill = Instance.new("Frame")
calloutPill.Name = "BossCallout"
calloutPill.AnchorPoint = Vector2.new(0.5, 0)
calloutPill.Position = UDim2.new(0.5, 0, 0, hud.bossCalloutOffsetY)
calloutPill.Size = UDim2.fromOffset(hud.bossCalloutWidth, hud.bossCalloutHeight)
calloutPill.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
calloutPill.BorderSizePixel = 0
calloutPill.Visible = false
calloutPill.ZIndex = 7
UITheme.applyCorner(calloutPill, UIThemeTokens.CORNERS.card)
local calloutStroke = UITheme.applyStroke(calloutPill, goldColor, UIThemeTokens.STROKES.outer, 0)
calloutPill.Parent = root

local calloutLabel = makeLabel(
	calloutPill,
	"CalloutText",
	UDim2.fromOffset(16, 0),
	UDim2.new(1, -32, 1, 0),
	Enum.Font.GothamBlack,
	30,
	Enum.TextXAlignment.Center
)
calloutLabel.ZIndex = 8
calloutLabel.TextWrapped = true

local frostBar = Instance.new("Frame")
frostBar.Name = "BossFrostBar"
frostBar.AnchorPoint = Vector2.new(0.5, 0)
frostBar.Position = UDim2.new(0.5, 0, 0, hud.bossCalloutOffsetY + hud.bossCalloutHeight + 8)
frostBar.Size = UDim2.fromOffset(360, 36)
frostBar.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
frostBar.BackgroundTransparency = 0.08
frostBar.BorderSizePixel = 0
frostBar.Visible = false
frostBar.ZIndex = 6
UITheme.applyCorner(frostBar, UIThemeTokens.CORNERS.badge)
local frostBarStroke = UITheme.applyStroke(frostBar, cyanColor, UIThemeTokens.STROKES.rim, 0)
frostBar.Parent = root

local frostTrack = Instance.new("Frame")
frostTrack.Name = "FrostTrack"
frostTrack.Position = UDim2.fromOffset(6, 5)
frostTrack.Size = UDim2.new(1, -12, 1, -10)
frostTrack.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
frostTrack.BorderSizePixel = 0
frostTrack.ClipsDescendants = true
frostTrack.ZIndex = 6
UITheme.applyCorner(frostTrack, UIThemeTokens.CORNERS.badge)
frostTrack.Parent = frostBar

local frostFill = Instance.new("Frame")
frostFill.Name = "FrostFill"
frostFill.Size = UDim2.fromScale(0, 1)
frostFill.BackgroundColor3 = cyanColor
frostFill.BorderSizePixel = 0
frostFill.ZIndex = 7
frostFill.Parent = frostTrack

local frostLabel = makeLabel(
	frostBar,
	"FrostText",
	UDim2.fromOffset(10, 0),
	UDim2.new(1, -20, 1, 0),
	Enum.Font.GothamBlack,
	20,
	Enum.TextXAlignment.Center
)
frostLabel.ZIndex = 8
frostLabel.AutoLocalize = false
ResponsiveCanvas.fitText(frostLabel, 20, 8)

local rewardToast = Instance.new("Frame")
rewardToast.Name = "BossRewardToast"
rewardToast.AnchorPoint = Vector2.new(0.5, 0)
rewardToast.Position = UDim2.new(0.5, 0, 0, hud.bossCalloutOffsetY + hud.bossCalloutHeight + 10)
rewardToast.Size = UDim2.fromOffset(720, 112)
rewardToast.Active = false
rewardToast.ZIndex = 7
rewardToast.Visible = false
UITheme.applyPanelStyle(rewardToast, {
	corner = UIThemeTokens.CORNERS.card,
	rimColor = goldColor,
})
rewardToast.Parent = root

local rewardTitle = makeLabel(
	rewardToast,
	"RewardTitle",
	UDim2.fromOffset(16, 8),
	UDim2.new(1, -32, 0, 34),
	Enum.Font.GothamBlack,
	26,
	Enum.TextXAlignment.Center
)
rewardTitle.ZIndex = 8
rewardTitle.TextColor3 = goldColor
rewardTitle.AutoLocalize = false

local rewardSummary = makeLabel(
	rewardToast,
	"RewardSummary",
	UDim2.fromOffset(16, 44),
	UDim2.new(1, -32, 0, 60),
	Enum.Font.GothamBold,
	22,
	Enum.TextXAlignment.Center
)
rewardSummary.ZIndex = 8
rewardSummary.TextWrapped = true
rewardSummary.AutoLocalize = false

local function alignBossHudToTopbar()
	if cleaned then
		return
	end
	local inset = GuiService.TopbarInset
	local rawHeight = dungeonTopbar.gui.AbsoluteSize.Y
	local topbarHeight = if rawHeight > 0 then rawHeight else (if inset.Max.Y > 0 then inset.Max.Y else 58)
	local place = ResponsiveUiRules.computeTopbarIconPlacement(1, topbarHeight, inset.Min.X, inset.Max.Y)
	local buttonTopScreenY = dungeonTopbar.gui.AbsolutePosition.Y
		+ if place.anchorY == 1 then (topbarHeight - place.size + place.y) else place.y
	local scale = canvas.uiScale.Scale
	if type(scale) ~= "number" or scale ~= scale or scale <= 1e-3 then
		scale = 1
	end
	local alignedBossY = math.max(0, math.floor((buttonTopScreenY - root.AbsolutePosition.Y) / scale + 0.5))
	bossPanel.Position = UDim2.new(0.5, 0, 0, alignedBossY)
	if ReviveUi.subBar ~= nil then
		ReviveUi.subBar.Position = UDim2.new(1, -hud.bossMetaMarginX, 0, alignedBossY)
	end
	local calloutY = alignedBossY + hud.bossHudHeight + 10
	calloutPill.Position = UDim2.new(0.5, 0, 0, calloutY)
	frostBar.Position = UDim2.new(0.5, 0, 0, calloutY + hud.bossCalloutHeight + 8)
	rewardToast.Position = UDim2.new(0.5, 0, 0, calloutY + hud.bossCalloutHeight + 10)
end

dungeonTopbar.onLayoutChanged = alignBossHudToTopbar
alignBossHudToTopbar()
task.defer(alignBossHudToTopbar)

local CALLOUT_STYLES: { [string]: { key: string, color: Color3, durationSec: number? } } = {
	CarryAutoReturn = {
		key = LocalizationKeys.Carry_Toast_AutoReturn,
		color = goldColor,
		durationSec = 3,
	},
	BossPartBreak = {
		key = LocalizationKeys.Boss_Callout_PartBreak,
		color = goldColor,
	},
	BossStun = {
		key = LocalizationKeys.Boss_Callout_Stunned,
		color = cyanColor,
	},
	BossKnockdown = {
		key = LocalizationKeys.Boss_Callout_KnockedDown,
		color = amberColor,
	},
	BossEyeLock = {
		key = LocalizationKeys.Boss_Callout_EyeLock,
		color = crimsonColor,
		durationSec = 1.6,
	},
	BossGroggyBreak = {
		key = LocalizationKeys.Boss_Callout_GroggyBreak,
		color = goldColor,
		durationSec = 2.4,
	},
	BossCleanseReady = {
		key = LocalizationKeys.Boss_Callout_CleanseReady,
		color = cyanColor,
		durationSec = 2.0,
	},
	BossCoverWarning = {
		key = LocalizationKeys.Boss_Callout_HideBehindRock,
		color = cyanColor,
		durationSec = 3.0,
	},
	BossPillarSmash = {
		key = LocalizationKeys.Boss_Callout_PillarSmash,
		color = goldColor,
		durationSec = 2.4,
	},
	BossReflectShield = {
		key = LocalizationKeys.Boss_Callout_ReflectShield,
		color = Color3.fromRGB(248, 250, 252),
		durationSec = 3.2,
	},
	BossReflectCounter = {
		key = LocalizationKeys.Boss_Banner_P046_Counter,
		color = UITheme.color(UIThemeTokens.COLORS.AccentEmerald),
		durationSec = 3.0,
	},
	BossDumbbellLure = {
		key = LocalizationKeys.Boss_Banner_P058_Lure,
		color = goldColor,
		durationSec = 3.5,
	},
	BossCoverSafe = {
		key = LocalizationKeys.Boss_Banner_P056_Safe,
		color = UITheme.color(UIThemeTokens.COLORS.AccentEmerald),
		durationSec = 2.5,
	},
	BossPrisonTrap = {
		key = LocalizationKeys.Boss_Callout_PrisonTrap,
		color = cyanColor,
		durationSec = 3.2,
	},
	BossCloneSnipe = {
		key = LocalizationKeys.Boss_Callout_CloneSnipe,
		color = Color3.fromRGB(251, 113, 133),
		durationSec = 2.4,
	},
	BossChainSeparate = {
		key = LocalizationKeys.Boss_Callout_ChainSeparate,
		color = Color3.fromRGB(251, 146, 60),
		durationSec = 3.2,
	},
	BossChainStayClose = {
		key = LocalizationKeys.Boss_Callout_ChainStayClose,
		color = Color3.fromRGB(251, 146, 60),
		durationSec = 3.2,
	},
	BossBreakSpear = {
		key = LocalizationKeys.Boss_Callout_BreakSpear,
		color = Color3.fromRGB(248, 250, 252),
		durationSec = 3.5,
	},
	BossWarmthBrazier = {
		key = LocalizationKeys.Boss_Callout_WarmthBrazier,
		color = Color3.fromRGB(251, 146, 60),
		durationSec = 3.2,
	},
	BossCrossBoomerang = {
		key = LocalizationKeys.Boss_Callout_CrossBoomerang,
		color = Color3.fromRGB(56, 189, 248),
		durationSec = 3.2,
	},
	BossFrostPaused = {
		key = LocalizationKeys.Boss_Callout_FrostPaused,
		color = Color3.fromRGB(134, 239, 172),
		durationSec = 2.6,
	},
	BossArcticShrink = {
		key = LocalizationKeys.Boss_Callout_ArcticShrink,
		color = Color3.fromRGB(56, 189, 248),
		durationSec = 3.6,
	},
	BossMovingSafeRing = {
		key = LocalizationKeys.Boss_Callout_MovingSafeRing,
		color = cyanColor,
		durationSec = 3.4,
	},
	BossClimaxCombo = {
		key = LocalizationKeys.Boss_Callout_ClimaxCombo,
		color = Color3.fromRGB(251, 113, 133),
		durationSec = 3.4,
	},
	BossFrozen = {
		key = LocalizationKeys.Boss_Callout_Frozen,
		color = Color3.fromRGB(125, 211, 252),
		durationSec = 2.6,
	},
	BossTimerExpired = {
		key = LocalizationKeys.Boss_Timeout_Detail,
		color = crimsonColor,
		durationSec = ReviveUi.gimmickRules.TIMEOUT_NOTICE_SEC,
	},
	BossG02Mirror = {
		key = LocalizationKeys.Boss_Callout_G02_Mirror,
		color = Color3.fromRGB(56, 189, 248),
		durationSec = 3.2,
	},
	BossG02MirrorNoTail = {
		key = LocalizationKeys.Boss_Callout_G02_MirrorNoTail,
		color = Color3.fromRGB(56, 189, 248),
		durationSec = 3.2,
	},
	BossG02Shatter = {
		key = LocalizationKeys.Boss_Callout_G02_Shatter,
		color = goldColor,
		durationSec = 2.6,
	},
	BossG03Squat = {
		key = LocalizationKeys.Boss_Callout_G03_Squat,
		color = Color3.fromRGB(251, 146, 60),
		durationSec = 3.2,
	},
	BossG03FinalRep = {
		key = LocalizationKeys.Boss_Callout_G03_FinalRep,
		color = Color3.fromRGB(248, 113, 113),
		durationSec = 2.4,
	},
	BossG03Topple = {
		key = LocalizationKeys.Boss_Callout_G03_Topple,
		color = goldColor,
		durationSec = 2.6,
	},
	BossG03Exhausted = {
		key = LocalizationKeys.Boss_Callout_G03_Exhausted,
		color = Color3.fromRGB(56, 189, 248),
		durationSec = 2.4,
	},
	BossG01Protein = {
		key = LocalizationKeys.Boss_Callout_G01_Protein,
		color = Color3.fromRGB(244, 114, 182),
		durationSec = 2.8,
	},
	BossG01Drink = {
		key = LocalizationKeys.Boss_Callout_G01_Drink,
		color = Color3.fromRGB(251, 113, 133),
		durationSec = 3.2,
	},
	BossG01Interrupt = {
		key = LocalizationKeys.Boss_Callout_G01_Interrupt,
		color = goldColor,
		durationSec = 2.6,
	},
	BossG01Rage = {
		key = LocalizationKeys.Boss_Callout_G01_Rage,
		color = Color3.fromRGB(239, 68, 68),
		durationSec = 2.8,
	},
	BossG01Exhausted = {
		key = LocalizationKeys.Boss_Callout_G01_Exhausted,
		color = Color3.fromRGB(56, 189, 248),
		durationSec = 2.2,
	},
	BossG04Spawn = {
		key = LocalizationKeys.Boss_Callout_G04_Spawn,
		color = Color3.fromRGB(251, 146, 60),
		durationSec = 2.6,
	},
	BossG04Slip = {
		key = LocalizationKeys.Boss_Callout_G04_Slip,
		color = Color3.fromRGB(249, 115, 22),
		durationSec = 2.8,
	},
	BossG04OffBalance = {
		key = LocalizationKeys.Boss_Callout_G04_OffBalance,
		color = Color3.fromRGB(250, 204, 21),
		durationSec = 3.2,
	},
	BossG04Topple = {
		key = LocalizationKeys.Boss_Callout_G04_Topple,
		color = goldColor,
		durationSec = 2.6,
	},
	BossG04Recovered = {
		key = LocalizationKeys.Boss_Callout_G04_Recovered,
		color = Color3.fromRGB(148, 163, 184),
		durationSec = 2.0,
	},
	BossG06Spawn = {
		key = LocalizationKeys.Boss_Callout_G06_Spawn,
		color = Color3.fromRGB(74, 222, 128),
		durationSec = 2.6,
	},
	BossG06SpeedUp = {
		key = LocalizationKeys.Boss_Callout_G06_SpeedUp,
		color = Color3.fromRGB(250, 204, 21),
		durationSec = 2.2,
	},
	BossG06Overdrive = {
		key = LocalizationKeys.Boss_Callout_G06_Overdrive,
		color = Color3.fromRGB(249, 115, 22),
		durationSec = 2.6,
	},
	BossG06WallCrash = {
		key = LocalizationKeys.Boss_Callout_G06_WallCrash,
		color = goldColor,
		durationSec = 2.6,
	},
	BossG06Finished = {
		key = LocalizationKeys.Boss_Callout_G06_Finished,
		color = Color3.fromRGB(148, 163, 184),
		durationSec = 2.0,
	},
	BossG05Spawn = {
		key = LocalizationKeys.Boss_Callout_G05_Spawn,
		color = Color3.fromRGB(45, 212, 191),
		durationSec = 2.6,
	},
	BossG05BackPlate = {
		key = LocalizationKeys.Boss_Callout_G05_BackPlate,
		color = Color3.fromRGB(250, 204, 21),
		durationSec = 2.0,
	},
	BossG05Crush = {
		key = LocalizationKeys.Boss_Callout_G05_Crush,
		color = goldColor,
		durationSec = 2.6,
	},
	BossG05Finisher = {
		key = LocalizationKeys.Boss_Callout_G05_Finisher,
		color = Color3.fromRGB(249, 115, 22),
		durationSec = 2.4,
	},
	BossG05Completed = {
		key = LocalizationKeys.Boss_Callout_G05_Completed,
		color = Color3.fromRGB(148, 163, 184),
		durationSec = 2.0,
	},
	BossG07Spawn = {
		key = LocalizationKeys.Boss_Callout_G07_Spawn,
		color = Color3.fromRGB(251, 191, 36),
		durationSec = 2.6,
	},
	BossG07PlayerClaim = {
		key = LocalizationKeys.Boss_Callout_G07_PlayerClaim,
		color = Color3.fromRGB(52, 211, 153),
		durationSec = 2.0,
	},
	BossG07BellySlam = {
		key = LocalizationKeys.Boss_Callout_G07_BellySlam,
		color = Color3.fromRGB(249, 115, 22),
		durationSec = 2.2,
	},
	BossG07Tantrum = {
		key = LocalizationKeys.Boss_Callout_G07_Tantrum,
		color = goldColor,
		durationSec = 2.8,
	},
	BossG07Fed = {
		key = LocalizationKeys.Boss_Callout_G07_Fed,
		color = Color3.fromRGB(148, 163, 184),
		durationSec = 2.0,
	},
	BossG08Spawn = {
		key = LocalizationKeys.Boss_Callout_G08_Spawn,
		color = Color3.fromRGB(251, 191, 36),
		durationSec = 2.6,
	},
	BossG08Window = {
		key = LocalizationKeys.Boss_Callout_G08_Window,
		color = Color3.fromRGB(34, 197, 94),
		durationSec = 0.85,
	},
	BossG08EarlyMiss = {
		key = LocalizationKeys.Boss_Callout_G08_EarlyMiss,
		color = Color3.fromRGB(245, 158, 11),
		durationSec = 1.1,
	},
	BossG08PlayerRound = {
		key = LocalizationKeys.Boss_Callout_G08_PlayerRound,
		color = Color3.fromRGB(52, 211, 153),
		durationSec = 1.8,
	},
	BossG08BossRound = {
		key = LocalizationKeys.Boss_Callout_G08_BossRound,
		color = Color3.fromRGB(249, 115, 22),
		durationSec = 1.8,
	},
	BossG08PlayerWin = {
		key = LocalizationKeys.Boss_Callout_G08_PlayerWin,
		color = goldColor,
		durationSec = 2.8,
	},
	BossG08BossWin = {
		key = LocalizationKeys.Boss_Callout_G08_BossWin,
		color = Color3.fromRGB(148, 163, 184),
		durationSec = 2.0,
	},
}

local Callout = {
	rules = require(ReplicatedStorage.Shared.Rules.BossGymComedyRules),
	token = 0,
	key = nil :: string?,
	activeName = nil :: string?,
	-- Localization key of the broken part named inside a BossPartBreak banner (nil for other callouts).
	partKey = nil :: string?,
}

local function calloutText(key: string): string
	if key == LocalizationKeys.Boss_Timeout_Detail then
		return Localization.getText(key, nil, { pct = ReviveUi.lastTimeoutHpPct or 0 })
	end
	local base = Localization.getText(key)
	if Callout.partKey ~= nil then
		return string.format("%s  %s", Localization.getText(Callout.partKey), base)
	end
	return base
end

local function hideCallout()
	-- The timeout notice outlives the arena exit that follows it.
	if not cleaned and ReviveUi.gimmickRules.isTimeoutNoticeLocked(ReviveUi.timeoutNotice, os.clock()) then
		return
	end
	Callout.token += 1
	Callout.key = nil
	Callout.partKey = nil
	Callout.activeName = nil
	calloutPill.Visible = false
end

local function refreshCalloutText()
	if calloutPill.Visible and Callout.key ~= nil then
		calloutLabel.Text = calloutText(Callout.key)
	end
end

local function showCallout(eventName: string, partId: string?)
	local style = CALLOUT_STYLES[eventName]
	if style == nil then
		return
	end
	local isTimeout = eventName == "BossTimerExpired"
	if not isTimeout then
		if ReviveUi.gimmickRules.isTimeoutNoticeLocked(ReviveUi.timeoutNotice, os.clock()) then
			return
		end
		-- A pillar crash knockdown keeps its own banner over the generic one.
		if
			eventName == "BossKnockdown"
			and Callout.key == LocalizationKeys.Boss_Callout_PillarSmash
			and calloutPill.Visible
		then
			return
		end
	end
	if Callout.activeName ~= nil and not Callout.rules.shouldPreemptCallout(Callout.activeName, eventName) then
		return
	end
	calloutPill.Size = if isTimeout
		then UDim2.fromOffset(760, hud.bossCalloutHeight * 2)
		else UDim2.fromOffset(hud.bossCalloutWidth, hud.bossCalloutHeight)
	Callout.token += 1
	local token = Callout.token
	Callout.key = style.key
	Callout.activeName = eventName
	Callout.partKey = if eventName == "BossPartBreak" and partId ~= nil then PART_KEYS[partId] else nil
	calloutLabel.Text = calloutText(style.key)
	calloutLabel.TextColor3 = style.color
	calloutStroke.Color = style.color
	calloutPill.Visible = player:GetAttribute("FullSafeModalOpen") ~= true
	task.delay(style.durationSec or CALLOUT_SEC, function()
		if cleaned or token ~= Callout.token then
			return
		end
		Callout.key = nil
		Callout.partKey = nil
		Callout.activeName = nil
		calloutPill.Visible = false
		if isTimeout then
			ReviveUi.timeoutNotice = nil
		end
	end)
end

ReviveUi.onTimerExpired = function(notice: any)
	ReviveUi.timeoutNotice = notice
	showCallout("BossTimerExpired")
end

ReviveUi.syncTimeoutVisibility = function(visible: boolean)
	if Callout.key == LocalizationKeys.Boss_Timeout_Detail then
		calloutPill.Visible = visible
	end
end

local function clearRows()
	for _, handle in rowButtons do
		handle:destroy()
	end
	table.clear(rowButtons)
	for _, host in rowHosts do
		host:Destroy()
	end
	table.clear(rowHosts)
end

local function addPartyCard(sync: DungeonSync, floor: FloorRow, party: OpenPartyRow, index: number)
	local host = Instance.new("Frame")
	host.Name = "OpenParty"
	host.LayoutOrder = floor.floor * 100 + index
	host.Size = UDim2.new(1, -8, 0, 68)
	host.BackgroundTransparency = 1
	host.BorderSizePixel = 0
	host.ZIndex = 3
	host.Parent = scroll
	table.insert(rowHosts, host)

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.Position = UDim2.fromOffset(28, 0)
	card.Size = UDim2.new(1, -28, 1, 0)
	card.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
	card.BorderSizePixel = 0
	card.ZIndex = 3
	UITheme.applyCorner(card, UIThemeTokens.CORNERS.card)
	UITheme.applyStroke(card, strokeColor, UIThemeTokens.STROKES.outer, 0)
	card.Parent = host

	local nameWidth = if party.inBossBattle then -430 else -280
	local nameLabel = makeLabel(
		card,
		"HostName",
		UDim2.fromOffset(14, 0),
		UDim2.new(1, nameWidth, 1, 0),
		Enum.Font.GothamBold,
		22,
		Enum.TextXAlignment.Left
	)
	nameLabel.Text = Localization.getText(LocalizationKeys.Dungeon_HostMaster_Label, nil, {
		name = party.ownerName,
	})

	if party.inBossBattle then
		local tag = Instance.new("TextLabel")
		tag.Name = "InBattle"
		tag.AnchorPoint = Vector2.new(1, 0.5)
		tag.Position = UDim2.new(1, -292, 0.5, 0)
		tag.Size = UDim2.fromOffset(128, 32)
		tag.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
		tag.BorderSizePixel = 0
		tag.Font = Enum.Font.GothamBold
		tag.TextColor3 = crimsonColor
		tag.TextXAlignment = Enum.TextXAlignment.Center
		tag.Text = Localization.getText(LocalizationKeys.Dungeon_PartyInBattle_Tag)
		tag.ZIndex = 4
		ResponsiveCanvas.fitText(tag, 20, 20)
		UITheme.applyCorner(tag, UIThemeTokens.CORNERS.badge)
		UITheme.applyStroke(tag, crimsonColor, UIThemeTokens.STROKES.text, 0)
		tag.Parent = card
	end

	local pill = Instance.new("TextLabel")
	pill.Name = "Occupancy"
	pill.AnchorPoint = Vector2.new(1, 0.5)
	pill.Position = UDim2.new(1, -164, 0.5, 0)
	pill.Size = UDim2.fromOffset(88, 32)
	pill.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
	pill.BorderSizePixel = 0
	pill.Font = Enum.Font.GothamBold
	pill.TextColor3 = textColor
	pill.TextXAlignment = Enum.TextXAlignment.Center
	pill.Text = string.format("%d/%d", math.floor(party.playerCount + 0.5), math.floor(party.maxPlayers + 0.5))
	pill.ZIndex = 4
	ResponsiveCanvas.fitText(pill, 20, 20)
	UITheme.applyCorner(pill, UIThemeTokens.CORNERS.badge)
	UITheme.applyStroke(pill, strokeColor, UIThemeTokens.STROKES.text, 0)
	pill.Parent = card

	local floorNumber = floor.floor
	local ownerUserId = party.ownerUserId
	local floorLocked = floor.floor > sync.highestClearedFloor + 1
	local canJoin = not floorLocked and sync.entryBlockReason == nil
	local joinButton = PopButton.create({
		name = "Join",
		parent = card,
		anchorPoint = Vector2.new(1, 0.5),
		position = UDim2.new(1, -12, 0.5, 0),
		size = UDim2.fromOffset(140, 48),
		variant = if canJoin then "Primary" else "Neutral",
		text = Localization.getText(LocalizationKeys.Dungeon_JoinFloor_Btn),
		maxTextSize = 22,
		minTextSize = 20,
		onActivated = function()
			SoundManager.playCue("UiClick")
			actionRemote:FireServer("JoinFloor", {
				floor = floorNumber,
				ownerUserId = ownerUserId,
			})
			modal:close()
		end,
	})
	joinButton.root.ZIndex = 5
	joinButton:setEnabled(canJoin)
	table.insert(rowButtons, joinButton)
end

local function addRow(sync: DungeonSync, floor: FloorRow)
	local host = Instance.new("Frame")
	host.Name = "Floor" .. tostring(floor.floor)
	host.LayoutOrder = floor.floor * 100
	host.Size = UDim2.new(1, -8, 0, 96)
	host.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceCard)
	host.BorderSizePixel = 0
	host.ZIndex = 3
	UITheme.applyCorner(host, UIThemeTokens.CORNERS.card)
	UITheme.applyStroke(host, strokeColor, UIThemeTokens.STROKES.outer, 0)
	host.Parent = scroll
	table.insert(rowHosts, host)

	local nameLabel = makeLabel(
		host,
		"FloorName",
		UDim2.fromOffset(16, 10),
		UDim2.new(1, -480, 0, 32),
		Enum.Font.GothamBlack,
		26,
		Enum.TextXAlignment.Left
	)
	nameLabel.Text = Localization.getText(floor.nameKey)
	local bossLabel = makeLabel(
		host,
		"BossName",
		UDim2.fromOffset(16, 44),
		UDim2.new(1, -490, 0, 28),
		Enum.Font.GothamBold,
		20,
		Enum.TextXAlignment.Left
	)
	bossLabel.TextColor3 = mutedColor
	local metaParts = {
		Localization.getText(floor.bossNameKey),
		Localization.getText(LocalizationKeys.Dungeon_RecommendedLv_Label, nil, {
			level = math.floor(floor.recommendedHunterLv + 0.5),
		}),
		Localization.getText(LocalizationKeys.Dungeon_MaxItemLv_Label, nil, {
			level = math.floor(floor.floorMaxItemLv + 0.5),
		}),
	}
	local slotKey = SLOT_NAME_KEYS[floor.unlockEquipSlot]
	if slotKey ~= nil then
		table.insert(metaParts, Localization.getText(slotKey))
	end
	bossLabel.Text = table.concat(metaParts, " · ")

	local pill = Instance.new("TextLabel")
	pill.Name = "Occupancy"
	pill.AnchorPoint = Vector2.new(1, 0.5)
	pill.Position = UDim2.new(1, -336, 0.5, 0)
	pill.Size = UDim2.fromOffset(140, 36)
	pill.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
	pill.BorderSizePixel = 0
	pill.Font = Enum.Font.GothamBold
	pill.TextColor3 = textColor
	pill.TextXAlignment = Enum.TextXAlignment.Center
	pill.ZIndex = 4
	pill.Text = Localization.getText(LocalizationKeys.Dungeon_PlayersCount_Label, nil, {
		count = floor.playerCount,
		max = floor.maxPlayers,
	})
	ResponsiveCanvas.fitText(pill, 20, 20)
	UITheme.applyCorner(pill, UIThemeTokens.CORNERS.badge)
	UITheme.applyStroke(pill, strokeColor, UIThemeTokens.STROKES.text, 0)
	pill.Parent = host

	local locked = floor.floor > sync.highestClearedFloor + 1
	local floorNumber = floor.floor
	local blocked = sync.entryBlockReason ~= nil
	local createEnabled = not blocked and not locked
	if locked then
		nameLabel.Text = nameLabel.Text
			.. "  "
			.. Localization.getText(LocalizationKeys.Dungeon_LockedFloor_Label, nil, {
				floor = math.max(1, floor.floor - 1),
			})
	end

	local function addStartButton(mode: "Solo" | "Party", offsetX: number)
		local textKey = if mode == "Solo"
			then LocalizationKeys.Dungeon_StartSolo_Btn
			else LocalizationKeys.Dungeon_StartParty_Btn
		local button = PopButton.create({
			name = if mode == "Solo" then "StartSolo" else "StartParty",
			parent = host,
			anchorPoint = Vector2.new(1, 0.5),
			position = UDim2.new(1, offsetX, 0.5, 0),
			size = UDim2.fromOffset(150, 56),
			variant = if createEnabled then "Primary" else "Neutral",
			text = Localization.getText(textKey),
			maxTextSize = 24,
			minTextSize = 20,
			onActivated = function()
				SoundManager.playCue("UiClick")
				actionRemote:FireServer("CreateFloor", {
					floor = floorNumber,
					entryMode = mode,
				})
				modal:close()
			end,
		})
		button.root.ZIndex = 5
		button:setEnabled(createEnabled)
		table.insert(rowButtons, button)
	end

	if floor.entryMode == "Party" then
		addStartButton("Solo", -174)
		addStartButton("Party", -12)
	else
		addStartButton("Solo", -12)
	end
	for index, party in floor.openParties do
		addPartyCard(sync, floor, party, index)
	end
end

local function floorSignature(sync: DungeonSync): string
	local chunks = { tostring(sync.hunterLevel), tostring(sync.highestClearedFloor), sync.entryBlockReason or "" }
	for _, floor in sync.floors do
		local partyBits = ""
		for _, party in floor.openParties do
			partyBits ..= string.format(
				";%d:%s:%d:%s",
				party.ownerUserId,
				string.gsub(party.ownerName, "[|:;]", " "),
				party.playerCount,
				if party.inBossBattle then "1" else "0"
			)
		end
		table.insert(
			chunks,
			string.format(
				"%d:%d:%d:%d:%s:%s:%s:%s%s",
				floor.floor,
				floor.playerCount,
				floor.unlockHunterLv,
				floor.maxPlayers,
				floor.bossNameKey,
				floor.entryMode or "",
				if floor.canJoin == true then "1" else "0",
				tostring(floor.joinOwnerUserId or 0),
				partyBits
			)
		)
	end
	return table.concat(chunks, "|")
end

local function partById(boss: BossHud, partId: string): BossPartRow?
	for _, part in boss.parts do
		if part.partId == partId then
			return part
		end
	end
	return nil
end

local function phasePresentation(boss: BossHud): (string, Color3)
	if boss.phase == "Dead" or boss.respawnRemainingSec > 0 then
		local sec = math.max(0, math.ceil(boss.respawnRemainingSec - 1e-4))
		return Localization.getText(LocalizationKeys.Boss_Phase_Respawning, nil, { sec = sec }), mutedColor
	end
	if boss.phase == "Stunned" then
		return Localization.getText(LocalizationKeys.Boss_Phase_Stunned), amberColor
	end
	if boss.phase == "KnockedDown" then
		return Localization.getText(LocalizationKeys.Boss_Phase_KnockedDown), cyanColor
	end
	if boss.damageState == "GroggyExpose" then
		return Localization.getText(LocalizationKeys.Boss_Phase_Groggy), goldColor
	end
	if boss.phase == "PartBreak" then
		return Localization.getText(LocalizationKeys.Boss_Phase_PartBreak), goldColor
	end
	if boss.phase == "Approach" then
		return Localization.getText(LocalizationKeys.Boss_Phase_Approach), amberColor
	end
	if boss.phase == "Telegraph" then
		return Localization.getText(LocalizationKeys.Boss_Phase_Telegraph), crimsonColor
	end
	if boss.isEnraged then
		return Localization.getText(LocalizationKeys.Boss_Phase_Enraged), crimsonColor
	end
	if boss.barrierActive then
		return Localization.getText(LocalizationKeys.Boss_ArenaLocked_Label), crimsonColor
	end
	return "", mutedColor
end

local function renderClearReturn(sync: DungeonSync)
	local remaining = 0
	if sync.activeFloor ~= nil and clearReturnUntil ~= nil then
		remaining = math.max(0, clearReturnUntil - os.clock())
	end
	if remaining <= 0 then
		clearReturnBanner.Visible = false
		return
	end
	-- Keep the lobby-return countdown in the top band (112..184px) above the level-up toast (Y = 216px)
	-- and below the boss-clear cutscene top letterbox (0..108px); CarryCageBar is hidden inside dungeons.
	clearReturnBanner.Position = UDim2.new(0.5, 0, 0, 112)
	clearReturnBanner.Visible = player:GetAttribute("FullSafeModalOpen") ~= true
	clearReturnLabel.Text = Localization.getText(LocalizationKeys.Dungeon_ClearReturn_Banner, nil, {
		sec = math.max(1, math.ceil(remaining - 1e-4)),
	})
end

local function renderBoss(sync: DungeonSync)
	local boss = sync.boss
	local clearReturnActive = sync.activeFloor ~= nil and clearReturnUntil ~= nil and os.clock() < clearReturnUntil
	-- The carry bar and the clear-return banner occupy the boss panel's top-center space.
	if boss == nil or sync.activeFloor == nil or sync.entryBlockReason == "CarryingCage" or clearReturnActive then
		bossPanel.Visible = false
		enragedPulseActive = false
		targetBadge.Visible = false
		if boss == nil or sync.activeFloor == nil then
			lastMainTargetUserId = nil
			lastAggroResetSeq = -1
		end
		return
	end
	bossPanel.Visible = player:GetAttribute("FullSafeModalOpen") ~= true
	bossName.Text = Localization.getText(boss.nameKey)
	hpLabel.Text = formatPair(boss.hp, boss.maxHp)
	local portraitApplied = MonsterIconUtil.apply(bossPortrait, boss.monsterId)
	bossPortrait.Visible = portraitApplied
	enragedPulseActive = boss.isEnraged == true
	if not enragedPulseActive and bossOuterStroke ~= nil and bossOuterStroke:IsA("UIStroke") then
		bossOuterStroke.Color = bossStrokeRest
	end
	local phaseText, phaseColor = phasePresentation(boss)
	phaseLabel.Text = phaseText
	phaseLabel.TextColor3 = phaseColor
	if boss.resetSeq ~= lastAggroResetSeq or boss.phase == "Dead" or boss.hp <= 0 then
		lastAggroResetSeq = boss.resetSeq
		lastMainTargetUserId = nil
	end
	local mainId = boss.mainTargetUserId
	targetBadge.Visible = false
	if mainId ~= nil and boss.phase ~= "Dead" and boss.hp > 0 then
		if mainId == player.UserId then
			if lastMainTargetUserId ~= player.UserId then
				SoundManager.playCue("BossAggroSwitch")
				local character = player.Character
				local charRoot = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
				if charRoot ~= nil and charRoot:IsA("BasePart") then
					VfxManager.playAt("VFX_Boss_AggroMark", charRoot.CFrame * CFrame.new(0, 3.5, 0))
				end
			end
		end
		lastMainTargetUserId = mainId
	else
		lastMainTargetUserId = nil
	end
	hpBar:setRatio(ratioOf(boss.hp, boss.maxHp), false)
	stunCaption.Text = Localization.getText(LocalizationKeys.Boss_Hud_Stun)
	knockdownCaption.Text = Localization.getText(LocalizationKeys.Boss_Hud_Knockdown)
	partsCaption.Text = Localization.getText(LocalizationKeys.Boss_Hud_PartBreak)
	stunBar:setRatio(ratioOf(boss.stunAccum, boss.stunThreshold), false)
	knockdownBar:setRatio(ratioOf(boss.knockdownAccum, boss.knockdownThreshold), false)
	for _, slot in partSlots do
		local part = partById(boss, slot.partId)
		local key = PART_KEYS[slot.partId]
		if part ~= nil and part.broken then
			slot.label.Text = Localization.getText(LocalizationKeys.Boss_Part_Broken)
			slot.label.TextColor3 = goldColor
			slot.bar:setRatio(1, false)
		else
			slot.label.Text = Localization.getText(if key ~= nil then key else slot.partId)
			slot.label.TextColor3 = textColor
			local accumulated = if part ~= nil then part.accumulated else 0
			local threshold = if part ~= nil then part.threshold else 0
			slot.bar:setRatio(ratioOf(accumulated, threshold), false)
		end
	end
end

local function render(forceRows: boolean)
	modal:setTitle(Localization.getText(LocalizationKeys.Dungeon_SelectModal_Title))
	modal:setBadge(Localization.getText(LocalizationKeys.Dungeon_SelectModal_Badge))
	local sync = latest
	local blockReason = if sync ~= nil then sync.entryBlockReason else nil
	local warningKey = if blockReason ~= nil then ENTRY_BLOCK_KEYS[blockReason] else nil
	entryWarning.Visible = warningKey ~= nil
	entryWarningLabel.Text = if warningKey ~= nil then Localization.getText(warningKey) else ""
	local scrollInset = if warningKey ~= nil then ENTRY_WARNING_HEIGHT + ENTRY_WARNING_GAP else 0
	scroll.Position = UDim2.fromOffset(0, scrollInset)
	scroll.Size = UDim2.new(1, 0, 1, -scrollInset)
	refreshDungeonTopbar()
	if sync == nil then
		bossPanel.Visible = false
		enragedPulseActive = false
		clearReturnBanner.Visible = false
		clearReturnUntil = nil
		clearReturnStamp = -1
		if player:GetAttribute("FullSafeModalOpen") == true then
			entryWarning.Visible = false
			calloutPill.Visible = false
			rewardToast.Visible = false
		end
		return
	end
	if sync.activeFloor == nil or sync.clearReturnRemainingSec <= 0 then
		clearReturnUntil = nil
		clearReturnStamp = -1
	elseif clearReturnStamp ~= sync.clearReturnRemainingSec then
		clearReturnStamp = sync.clearReturnRemainingSec
		clearReturnUntil = os.clock() + sync.clearReturnRemainingSec
	end
	renderClearReturn(sync)
	local signature = floorSignature(sync)
	if forceRows or signature ~= builtSignature then
		builtSignature = signature
		clearRows()
		for _, floor in sync.floors do
			addRow(sync, floor)
		end
	end
	renderBoss(sync)
	ReviveUi.render(sync)
	if player:GetAttribute("FullSafeModalOpen") == true then
		refreshDungeonTopbar()
		bossPanel.Visible = false
		clearReturnBanner.Visible = false
		calloutPill.Visible = false
		entryWarning.Visible = false
		rewardToast.Visible = false
		ReviveUi.subBar.Visible = false
		ReviveUi.overlay.Visible = false
	end
end

local function localizedLookup(map: { [number]: string }, id: number): string?
	local key = map[id]
	if key == nil or key == "" then
		return nil
	end
	return Localization.getText(key, player)
end

local function appendRewardPart(parts: { string }, text: string?)
	if type(text) == "string" and text ~= "" then
		table.insert(parts, text)
	end
end

local function appendEggRewards(parts: { string }, value: unknown)
	if type(value) ~= "table" then
		return
	end
	for _, eggId in value :: { any } do
		local parsed = readNumber(eggId)
		if parsed ~= nil and parsed > 0 and parsed == math.floor(parsed) then
			local name = localizedLookup(eggNameKeys, math.floor(parsed))
			if name ~= nil then
				appendRewardPart(parts, Localization.getText(LocalizationKeys.Loot_CageDrop, player, { name = name }))
			end
		end
	end
end

local function dungeonGearName(entry: EquipmentUiRules.GearDropDisplayEntry): string?
	local explicitKey = entry.nameKey
	if type(explicitKey) == "string" and explicitKey ~= "" then
		return Localization.getText(explicitKey, player)
	end
	local nameMap = accessoryNameKeys
	if entry.category == "Weapon" then
		nameMap = weaponNameKeys
	elseif entry.category == "Armor" then
		nameMap = armorNameKeys
	end
	return localizedLookup(nameMap, entry.templateId)
end

local function appendGearDropLines(parts: { string }, payload: { [string]: any })
	local entries = EquipmentUiRules.extractGearDropEntries(payload.droppedGear, payload.accessory)
	for _, entry in entries do
		local gradeText = localizedLookup(gradeNameKeys, entry.gradeId)
		local gearName = dungeonGearName(entry)
		if gradeText ~= nil and gearName ~= nil then
			appendRewardPart(
				parts,
				Localization.getText(LocalizationKeys.Loot_GearDrop, player, {
					grade = gradeText,
					name = gearName,
				})
			)
		end
	end
end

local function appendBagFullLine(parts: { string }, payload: { [string]: any })
	if payload.equipInventoryFull == true then
		appendRewardPart(parts, Localization.getText(LocalizationKeys.Loot_BagFull, player))
	end
end

local function buildFieldLootSummary(payload: { [string]: any }): string
	local parts: { string } = {}
	appendGearDropLines(parts, payload)
	appendBagFullLine(parts, payload)
	return table.concat(parts, "  ·  ")
end

local function buildBossRewardSummary(payload: { [string]: any }): string
	local parts: { string } = {}
	local gold = readNumber(payload.gold)
	if gold ~= nil and gold > 0 then
		appendRewardPart(
			parts,
			Localization.getText(LocalizationKeys.Loot_GoldGain, player, { amount = BigNumberRules.format(gold) })
		)
	end
	local exp = readNumber(payload.hunterExp)
	if exp ~= nil and exp > 0 then
		appendRewardPart(parts, Localization.getText(LocalizationKeys.Loot_ExpGain, player, { amount = exp }))
	end
	appendGearDropLines(parts, payload)
	local carriedEggId = readNumber(payload.carriedEggId)
	if carriedEggId ~= nil and carriedEggId > 0 and carriedEggId == math.floor(carriedEggId) then
		local cageName = localizedLookup(eggNameKeys, math.floor(carriedEggId))
		if cageName ~= nil then
			appendRewardPart(parts, Localization.getText(LocalizationKeys.Loot_CageDrop, player, { name = cageName }))
		end
	end
	appendEggRewards(parts, payload.placedEggIds)
	appendEggRewards(parts, payload.penFullEggIds)
	if type(payload.items) == "table" then
		for _, entry in payload.items :: { any } do
			if type(entry) == "table" then
				local row = entry :: { [string]: any }
				local itemId = readNumber(row.itemId)
				local count = readNumber(row.count)
				if itemId ~= nil and count ~= nil and count > 0 then
					local name = localizedLookup(itemNameKeys, math.floor(itemId))
					if name ~= nil then
						appendRewardPart(
							parts,
							Localization.getText(LocalizationKeys.Loot_ItemGain, player, {
								count = math.floor(count),
								name = name,
							})
						)
					end
				end
			end
		end
	end
	appendBagFullLine(parts, payload)
	return table.concat(parts, "  ·  ")
end

local function hideBossRewardToast()
	rewardToast.Visible = false
	lastBossLoot = nil
	lastFieldLoot = nil
	rewardToastKind = "boss"
end

local function renderBossRewardToast(payload: { [string]: any })
	rewardTitle.Text = Localization.getText(LocalizationKeys.Boss_Reward_Title, player)
	rewardSummary.Text = buildBossRewardSummary(payload)
	rewardToast.Visible = player:GetAttribute("FullSafeModalOpen") ~= true
end

local function renderFieldLootToast(payload: { [string]: any })
	local entries = EquipmentUiRules.extractGearDropEntries(payload.droppedGear, payload.accessory)
	local highestGrade = select(2, EquipmentUiRules.shouldHighlightFieldLoot(entries, payload.equipInventoryFull, 3))
	local titleKey = LocalizationKeys.Loot_FieldDropTitle
	if payload.equipInventoryFull == true and highestGrade < 3 then
		titleKey = LocalizationKeys.Loot_BagFull
	end
	rewardTitle.Text = Localization.getText(titleKey, player)
	rewardSummary.Text = buildFieldLootSummary(payload)
	rewardToast.Visible = player:GetAttribute("FullSafeModalOpen") ~= true
end

local function showBossRewardToast(payload: { [string]: any })
	rewardToastToken += 1
	local token = rewardToastToken
	rewardToastKind = "boss"
	lastBossLoot = payload
	lastFieldLoot = nil
	renderBossRewardToast(payload)
	task.delay(4.5, function()
		if token == rewardToastToken then
			hideBossRewardToast()
		end
	end)
end

local function showFieldLootToast(payload: { [string]: any })
	rewardToastToken += 1
	local token = rewardToastToken
	rewardToastKind = "field"
	lastFieldLoot = payload
	lastBossLoot = nil
	renderFieldLootToast(payload)
	task.delay(2.5, function()
		if token == rewardToastToken then
			hideBossRewardToast()
		end
	end)
end

-- Decorative gate meshes can have CanQuery disabled. Clip the camera segment
-- against their oriented bounds without changing collision or server state.
local function crossesGatePart(part: BasePart, eye: Vector3, focus: Vector3): boolean
	local p = part.CFrame:PointToObjectSpace(eye)
	local d = part.CFrame:VectorToObjectSpace(focus - eye)
	local half = part.Size * 0.5
	local near, far = 0, 1
	local function clip(start: number, delta: number, radius: number): boolean
		if math.abs(delta) < 1e-5 then
			return math.abs(start) <= radius
		end
		local a, b = (-radius - start) / delta, (radius - start) / delta
		near = math.max(near, math.min(a, b))
		far = math.min(far, math.max(a, b))
		return near <= far
	end
	return clip(p.X, d.X, half.X) and clip(p.Y, d.Y, half.Y) and clip(p.Z, d.Z, half.Z)
end

local fadedParts: { [BasePart]: number } = {}
local function updateGateFade(dt: number)
	local camera = workspace.CurrentCamera
	local visible: { [BasePart]: boolean } = {}
	local floor = player:GetAttribute("ActiveDungeonFloor")
	if camera and not cleaned and player.Character and type(floor) == "number" and floor > 0 then
		local eye, focus = camera.CFrame.Position, camera.Focus.Position
		for _, scenery in game:GetService("CollectionService"):GetTagged("WildHunterEnvironment") do
			if not scenery:IsDescendantOf(workspace) then
				continue
			end
			local gate = scenery:FindFirstChild("Prop_BossEntranceGate")
			if not gate or not gate:IsA("Model") then
				continue
			end
			if (gate:GetPivot().Position - eye).Magnitude > (focus - eye).Magnitude + 100 then
				continue
			end
			local parts = gate:GetDescendants()
			for _, part in parts do
				if part:IsA("BasePart") and part.Transparency < 1 and crossesGatePart(part, eye, focus) then
					for _, child in parts do
						if child:IsA("BasePart") and child.LocalTransparencyModifier < 1 then
							visible[child] = true
							fadedParts[child] = fadedParts[child] or child.LocalTransparencyModifier
						end
					end
					break
				end
			end
		end
	end
	for part, initial in fadedParts do
		-- EnvironmentController owns full hiding when the active floor changes.
		if part.LocalTransparencyModifier == 1 then
			fadedParts[part] = nil
			continue
		end
		local target = if visible[part] then math.max(initial, 0.8) else initial
		local value = target + (part.LocalTransparencyModifier - target) * math.exp(-16 * dt)
		if
			cleaned
			or not part:IsDescendantOf(workspace)
			or (not visible[part] and math.abs(value - initial) < 0.005)
		then
			part.LocalTransparencyModifier = initial
			fadedParts[part] = nil
		else
			part.LocalTransparencyModifier = value
		end
	end
end
track(game:GetService("RunService").RenderStepped:Connect(updateGateFade))
track(game:GetService("RunService").Heartbeat:Connect(function(dt: number)
	if cleaned or not enragedPulseActive or not bossPanel.Visible then
		return
	end
	local stroke = bossOuterStroke
	if stroke == nil or not stroke:IsA("UIStroke") then
		return
	end
	if ClientSettingsStore.get().reducedVfx then
		stroke.Color = UITheme.color("#EF4444")
		return
	end
	if type(dt) ~= "number" or dt ~= dt or dt <= 0 or dt >= math.huge then
		return
	end
	enragedPulseClock += dt
	local wave = (math.sin(enragedPulseClock * math.pi * 2) + 1) * 0.5
	local fromColor = UITheme.color("#EF4444")
	local toColor = UITheme.color("#FCA5A5")
	stroke.Color = fromColor:Lerp(toColor, wave)
end))

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	updateGateFade(0)
	dungeonCameraSnap.seq += 1
	stopTopbarLayout()
	hideCallout()
	hideBossRewardToast()
	ReviveUi.destroy()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	clearRows()
	enragedPulseActive = false
	hpBar:destroy()
	stunBar:destroy()
	knockdownBar:destroy()
	for _, slot in partSlots do
		slot.bar:destroy()
	end
	BossCutsceneDriver.cancel()
	BossCutsceneDriver.setTrackedBoss(nil)
	require(script.Parent.Systems.BossTelegraphController).destroy()
	hideDungeonTooltip()
	dungeonTopbar.gui:Destroy()
	dungeonTopbar.tipGui:Destroy()
	modal:destroy()
	previewModal:destroy()
	canvas.destroy()
end

local function syncBgm(activeFloor: number?, inBossZone: boolean?, bossPhase: string?)
	if player:GetAttribute("ClientAssetsLoaded") == false then
		pendingBgm = {
			activeFloor = activeFloor,
			inBossZone = inBossZone,
			bossPhase = bossPhase,
		}
		return
	end
	pendingBgm = nil
	local key = AudioZoneRules.resolveBgmKey(activeFloor, inBossZone, bossPhase)
	if key == lastBgmKey then
		return
	end
	lastBgmKey = key
	SoundManager.playBgm(key)
end

local function toBossAudio(boss: BossHud): AudioZoneRules.BossAudioSnapshot
	local parts: { AudioZoneRules.BossPartSnapshot } = {}
	for _, part in boss.parts do
		table.insert(parts, {
			partId = part.partId,
			broken = part.broken,
		})
	end
	return {
		monsterId = boss.monsterId,
		phase = boss.phase,
		parts = parts,
	}
end

local function newlyBrokenPartId(
	prev: AudioZoneRules.BossAudioSnapshot?,
	nextSnapshot: AudioZoneRules.BossAudioSnapshot?
): string?
	if prev == nil or nextSnapshot == nil then
		return nil
	end
	for _, part in nextSnapshot.parts do
		if part.broken then
			local wasBroken = false
			for _, old in prev.parts do
				if old.partId == part.partId and old.broken then
					wasBroken = true
					break
				end
			end
			if not wasBroken then
				return part.partId
			end
		end
	end
	return nil
end

local floorBaselineKnown = false
local lastActiveFloor: number? = nil

local function scheduleDungeonCameraSnap(fromLobby: boolean)
	dungeonCameraSnap.seq += 1
	local seq = dungeonCameraSnap.seq
	local startCharacter = player.Character
	local startRoot = if startCharacter ~= nil then startCharacter:FindFirstChild("HumanoidRootPart") else nil
	local startPos = if startRoot ~= nil and startRoot:IsA("BasePart") then startRoot.Position else nil
	local startedAt = os.clock()
	task.spawn(function()
		for _ = 1, 15 do
			task.wait(0.1)
			if cleaned or dungeonCameraSnap.seq ~= seq then
				return
			end
			local floor = player:GetAttribute("ActiveDungeonFloor")
			if type(floor) ~= "number" then
				floor = player:GetAttribute("ActiveFloor")
			end
			local syncFloor = if latest ~= nil then latest.activeFloor else nil
			local activeFloor = if type(floor) == "number"
					and floor == floor
					and floor > 0
					and floor < math.huge
				then floor
				elseif type(syncFloor) == "number" and syncFloor > 0 then syncFloor
				else 0
			if activeFloor <= 0 then
				return
			end
			local character = player.Character
			if character == nil then
				continue
			end
			local rootPart = character:FindFirstChild("HumanoidRootPart")
			if rootPart == nil or not rootPart:IsA("BasePart") then
				continue
			end
			if player:GetAttribute("InputLockedByCutscene") == true then
				continue
			end
			local camera = game:GetService("Workspace").CurrentCamera
			if camera == nil or camera.CameraType ~= Enum.CameraType.Custom then
				continue
			end
			if fromLobby then
				local moved = startPos ~= nil and (rootPart.Position - startPos).Magnitude > 2
				if not moved and os.clock() - startedAt < 0.15 then
					continue
				end
			end
			local look = rootPart.CFrame.LookVector
			local pose = ResponsiveUiRules.computeBehindCameraPose(
				rootPart.Position.X,
				rootPart.Position.Y,
				rootPart.Position.Z,
				look.X,
				look.Z
			)
			camera.CFrame = CFrame.lookAt(
				Vector3.new(pose.eyeX, pose.eyeY, pose.eyeZ),
				Vector3.new(pose.targetX, pose.targetY, pose.targetZ)
			)
			return
		end
	end)
end

local function findFloorBossModel(floorNumber: number, encounterId: string?): Model?
	local folder = game:GetService("Workspace"):FindFirstChild("WildHunterDungeons")
	if folder == nil then
		return nil
	end
	local character = player.Character
	local rootPart = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	local origin = if rootPart ~= nil and rootPart:IsA("BasePart") then rootPart.Position else nil
	local best: Model? = nil
	local bestDistance = math.huge
	for _, child in folder:GetChildren() do
		if
			child:IsA("Model")
			and child:GetAttribute("Floor") == floorNumber
			and (not encounterId or child:GetAttribute("EncounterId") == encounterId)
		then
			for _, descendant in child:GetDescendants() do
				if descendant:IsA("Model") and descendant:GetAttribute("IsBoss") == true then
					if origin == nil then
						return descendant
					end
					local distance = (descendant:GetPivot().Position - origin).Magnitude
					if distance < bestDistance then
						bestDistance = distance
						best = descendant
					end
				end
			end
		end
	end
	return best
end

local function bossIsAlive(boss: BossHud?): boolean
	return boss ~= nil and boss.hp > 0 and boss.phase ~= "Dead"
end

local function syncBossCutscenes(parsed: DungeonSync)
	local floor = parsed.activeFloor
	local boss = parsed.boss
	local nextAlive = bossIsAlive(boss)
	local nextZone = parsed.inBossZone
	local resetSeq = if boss ~= nil then boss.resetSeq else 0
	if floor and boss and nextZone and nextAlive and boss.encounterId and boss.introEpoch then
		local key = boss.encounterId .. "/" .. resetSeq
		local elapsed = math.max(0, workspace:GetServerTimeNow() - boss.introEpoch)
		if key ~= lastIntro and elapsed < BossCutsceneRules.INTRO_DURATION_SEC then
			local model = findFloorBossModel(floor, boss.encounterId)
			if
				model
				and BossCutsceneDriver.playIntro({
					bossModel = model,
					bossName = Localization.getText(boss.nameKey, player),
					elapsedSec = elapsed,
				})
			then
				lastIntro = key
			end
		end
	end
	if
		floor ~= nil
		and boss ~= nil
		and BossCutsceneRules.shouldPlayDefeatCutscene(nextZone, wasBossAlive, nextAlive)
	then
		local model = findFloorBossModel(floor, boss.encounterId)
		if model ~= nil then
			BossCutsceneDriver.playDefeat({
				bossModel = model,
				bossName = Localization.getText(boss.nameKey, player),
			})
		end
	end
	wasBossAlive = nextAlive
end

-- Entering a floor or returning to the 1F Lobby plays a warp portal burst at the player's root.
local function playWarpOnFloorChange(activeFloor: number?)
	local previousFloor = lastActiveFloor
	local changed = floorBaselineKnown and activeFloor ~= lastActiveFloor
	local firstSync = not floorBaselineKnown
	floorBaselineKnown = true
	lastActiveFloor = activeFloor
	local previousValue = if type(previousFloor) == "number" then previousFloor else 0
	local nextValue = if type(activeFloor) == "number" then activeFloor else 0
	if nextValue <= 0 then
		dungeonCameraSnap.seq += 1
	elseif firstSync or previousValue ~= nextValue then
		scheduleDungeonCameraSnap(previousValue <= 0)
	end
	if not changed then
		return
	end
	local character = player.Character
	local rootPart = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if rootPart ~= nil and rootPart:IsA("BasePart") then
		VfxManager.playAt("VFX_Warp_Portal", rootPart.CFrame)
	end
end

track(syncRemote.OnClientEvent:Connect(function(payload: unknown)
	local parsed = readSync(payload)
	if parsed == nil then
		return
	end
	latest = parsed
	if player:GetAttribute("InBossZone") ~= parsed.inBossZone then
		player:SetAttribute("InBossZone", parsed.inBossZone)
	end
	syncBossCutscenes(parsed)
	if parsed.activeFloor ~= nil then
		BossCutsceneDriver.setTrackedBoss(
			findFloorBossModel(parsed.activeFloor, if parsed.boss then parsed.boss.encounterId else nil)
		)
	else
		BossCutsceneDriver.setTrackedBoss(nil)
	end
	playWarpOnFloorChange(parsed.activeFloor)
	local bossPhase: string? = nil
	if parsed.boss ~= nil then
		bossPhase = parsed.boss.phase
	end
	syncBgm(parsed.activeFloor, parsed.inBossZone, bossPhase)
	local nextBoss: AudioZoneRules.BossAudioSnapshot? = nil
	if parsed.inBossZone and parsed.boss ~= nil then
		nextBoss = toBossAudio(parsed.boss)
	end
	local delta = AudioZoneRules.detectBossTransitionCues(prevBossSnapshot, nextBoss)
	for _, cue in delta.sfxCues do
		SoundManager.playCue(cue)
	end
	for _, eventName in delta.feedbackEvents do
		CameraShakeDriver.trigger(eventName :: CombatFeelRules.FeedbackEvent)
	end
	local bossChanged = prevBossSnapshot ~= nil and nextBoss ~= nil and prevBossSnapshot.monsterId ~= nextBoss.monsterId
	-- The carry notice owns this slot during the countdown, including the return sync.
	if Callout.key ~= LocalizationKeys.Carry_Toast_AutoReturn then
		if nextBoss == nil or bossChanged then
			hideCallout()
		elseif #delta.feedbackEvents > 0 then
			local firstEvent = delta.feedbackEvents[1]
			showCallout(
				firstEvent,
				if firstEvent == "BossPartBreak" then newlyBrokenPartId(prevBossSnapshot, nextBoss) else nil
			)
		end
	end
	prevBossSnapshot = nextBoss
	render(false)
	if parsed.bossPreview ~= nil and (parsed.openBossPreview or previewModal:isOpen()) then
		renderBossPreview(parsed.bossPreview)
	end
	if parsed.openBossPreview and parsed.bossPreview ~= nil and not previewModal:isOpen() then
		previewModal:open()
		SoundManager.playCue("UiOpen")
	end
	if parsed.openSelector and not modal:isOpen() then
		modal:open()
		SoundManager.playCue("UiOpen")
	end
end))

local stopLocale = Localization.onChanged(function()
	builtSignature = ""
	render(true)
	refreshCalloutText()
	if rewardToast.Visible then
		if rewardToastKind == "field" then
			local fieldLoot = lastFieldLoot
			if fieldLoot ~= nil then
				renderFieldLootToast(fieldLoot)
			end
		else
			local loot = lastBossLoot
			if loot ~= nil then
				renderBossRewardToast(loot)
			end
		end
	end
	local sync = latest
	if sync ~= nil and sync.bossPreview ~= nil and previewModal:isOpen() then
		renderBossPreview(sync.bossPreview)
	end
end)
track(script.Destroying:Connect(function()
	stopLocale()
	cleanup()
end))

require(script.Parent.Systems.BossTelegraphController).init()
render(true)
syncBgm(nil, false, nil)
task.spawn(function()
	while not cleaned do
		task.wait(0.25)
		if cleaned then
			break
		end
		local sync = latest
		local activeFloor = if sync ~= nil then sync.activeFloor else nil
		if activeFloor ~= nil then
			BossCutsceneDriver.setTrackedBoss(
				findFloorBossModel(activeFloor, if sync and sync.boss then sync.boss.encounterId else nil)
			)
		else
			BossCutsceneDriver.setTrackedBoss(nil)
		end
		if sync ~= nil and sync.activeFloor ~= nil and clearReturnUntil ~= nil then
			renderClearReturn(sync)
			renderBoss(sync)
		end
		if
			sync ~= nil
			and sync.activeFloor ~= nil
			and (
				(sync.boss ~= nil and sync.boss.timerActive)
				or (sync.localRevive ~= nil and sync.localRevive.isDowned)
			)
		then
			ReviveUi.render(sync)
		end
	end
end)
track(player:GetAttributeChangedSignal("FullSafeModalOpen"):Connect(function()
	if player:GetAttribute("FullSafeModalOpen") == true then
		if modal:isOpen() then
			modal:close()
		end
		if previewModal:isOpen() then
			previewModal:close()
		end
	end
	render(false)
end))
track(player:GetAttributeChangedSignal("FullSafeModalOwner"):Connect(function()
	render(false)
end))
track(player:GetAttributeChangedSignal("ActiveDungeonFloor"):Connect(function()
	SoundManager.clearCombatVoices()
	local floor = player:GetAttribute("ActiveDungeonFloor")
	local nextFloor = if type(floor) == "number" then floor else 0
	local previous = if type(lastActiveFloor) == "number" then lastActiveFloor else 0
	if nextFloor <= 0 then
		dungeonCameraSnap.seq += 1
	elseif previous ~= nextFloor then
		scheduleDungeonCameraSnap(previous <= 0)
	end
end))
track(player:GetAttributeChangedSignal("ActiveFloor"):Connect(function()
	local floor = player:GetAttribute("ActiveFloor")
	local nextFloor = if type(floor) == "number" then floor else 0
	local previous = if type(lastActiveFloor) == "number" then lastActiveFloor else 0
	if nextFloor <= 0 then
		dungeonCameraSnap.seq += 1
	elseif previous ~= nextFloor then
		scheduleDungeonCameraSnap(previous <= 0)
	end
end))
track(player.CharacterAdded:Connect(function()
	local floor = player:GetAttribute("ActiveDungeonFloor")
	if type(floor) ~= "number" then
		floor = player:GetAttribute("ActiveFloor")
	end
	local syncFloor = if latest ~= nil then latest.activeFloor else nil
	if (type(floor) == "number" and floor > 0) or (type(syncFloor) == "number" and syncFloor > 0) then
		scheduleDungeonCameraSnap(false)
	end
end))
if
	(
		type(player:GetAttribute("ActiveDungeonFloor")) == "number"
		and (player:GetAttribute("ActiveDungeonFloor") :: number) > 0
	) or (type(player:GetAttribute("ActiveFloor")) == "number" and (player:GetAttribute("ActiveFloor") :: number) > 0)
then
	scheduleDungeonCameraSnap(false)
end
track(player:GetAttributeChangedSignal("BossEyeLockSeq"):Connect(function()
	if player:GetAttribute("BossEyeLockSeq") ~= nil then
		showCallout("BossEyeLock")
	end
end))
track(player:GetAttributeChangedSignal("BossGroggyBreakSeq"):Connect(function()
	if player:GetAttribute("BossGroggyBreakSeq") ~= nil then
		showCallout("BossGroggyBreak")
	end
end))
track(player:GetAttributeChangedSignal("BossCleanseSeq"):Connect(function()
	if player:GetAttribute("BossCleanseSeq") ~= nil then
		showCallout("BossCleanseReady")
	end
end))
track(player:GetAttributeChangedSignal("BossCoverWarnSeq"):Connect(function()
	if player:GetAttribute("BossCoverWarnSeq") ~= nil then
		showCallout("BossCoverWarning")
	end
end))
track(player:GetAttributeChangedSignal("BossPillarSmashSeq"):Connect(function()
	if player:GetAttribute("BossPillarSmashSeq") ~= nil then
		showCallout("BossPillarSmash")
	end
end))
track(player:GetAttributeChangedSignal("BossGimmickBanner"):Connect(function()
	local value = player:GetAttribute("BossGimmickBanner")
	local eventName = if type(value) == "string" then string.match(value, "^(%w+):") else nil
	if eventName ~= nil then
		showCallout(eventName)
	end
end))
track(player:GetAttributeChangedSignal("BossReflectWarnSeq"):Connect(function()
	if player:GetAttribute("BossReflectWarnSeq") ~= nil then
		showCallout("BossReflectShield")
	end
end))
track(player:GetAttributeChangedSignal("BossPrisonTrapSeq"):Connect(function()
	if player:GetAttribute("BossPrisonTrapSeq") ~= nil then
		showCallout("BossPrisonTrap")
	end
end))
track(player:GetAttributeChangedSignal("BossCloneSnipeSeq"):Connect(function()
	if player:GetAttribute("BossCloneSnipeSeq") ~= nil then
		showCallout("BossCloneSnipe")
	end
end))
track(player:GetAttributeChangedSignal("BossChainSeparateSeq"):Connect(function()
	if player:GetAttribute("BossChainSeparateSeq") ~= nil then
		showCallout("BossChainSeparate")
	end
end))
track(player:GetAttributeChangedSignal("BossChainStayCloseSeq"):Connect(function()
	if player:GetAttribute("BossChainStayCloseSeq") ~= nil then
		showCallout("BossChainStayClose")
	end
end))
track(player:GetAttributeChangedSignal("BossBreakSpearSeq"):Connect(function()
	if player:GetAttribute("BossBreakSpearSeq") ~= nil then
		showCallout("BossBreakSpear")
	end
end))
track(player:GetAttributeChangedSignal("BossWarmthBrazierSeq"):Connect(function()
	if player:GetAttribute("BossWarmthBrazierSeq") ~= nil then
		showCallout("BossWarmthBrazier")
	end
end))
track(player:GetAttributeChangedSignal("BossCrossBoomerangSeq"):Connect(function()
	if player:GetAttribute("BossCrossBoomerangSeq") ~= nil then
		showCallout("BossCrossBoomerang")
	end
end))
track(player:GetAttributeChangedSignal("BossFrostPausedSeq"):Connect(function()
	if player:GetAttribute("BossFrostPausedSeq") ~= nil then
		showCallout("BossFrostPaused")
	end
end))
track(player:GetAttributeChangedSignal("BossArcticShrinkSeq"):Connect(function()
	if player:GetAttribute("BossArcticShrinkSeq") ~= nil then
		showCallout("BossArcticShrink")
	end
end))
track(player:GetAttributeChangedSignal("BossMovingSafeRingSeq"):Connect(function()
	if player:GetAttribute("BossMovingSafeRingSeq") ~= nil then
		showCallout("BossMovingSafeRing")
	end
end))
track(player:GetAttributeChangedSignal("BossClimaxComboSeq"):Connect(function()
	if player:GetAttribute("BossClimaxComboSeq") ~= nil then
		showCallout("BossClimaxCombo")
	end
end))
track(player:GetAttributeChangedSignal("BossFrozenSeq"):Connect(function()
	if player:GetAttribute("BossFrozenSeq") ~= nil then
		showCallout("BossFrozen")
	end
end))
local function refreshFrostBar()
	local rawChill = player:GetAttribute("BossFrostChill")
	if type(rawChill) ~= "number" or player:GetAttribute("FullSafeModalOpen") == true then
		frostBar.Visible = false
		return
	end
	local pct = math.clamp(math.floor(rawChill + 0.5), 0, 100)
	local state = player:GetAttribute("BossFrostState")
	frostBar.Visible = true
	frostFill.Size = UDim2.fromScale(pct / 100, 1)
	if state == "Warming" then
		frostFill.BackgroundColor3 = Color3.fromRGB(251, 146, 60)
		frostBarStroke.Color = Color3.fromRGB(251, 146, 60)
		frostLabel.Text = Localization.getText(LocalizationKeys.Boss_Frost_Warming, nil, { pct = pct })
	elseif state == "Paused" then
		frostFill.BackgroundColor3 = Color3.fromRGB(74, 222, 128)
		frostBarStroke.Color = Color3.fromRGB(74, 222, 128)
		frostLabel.Text = Localization.getText(LocalizationKeys.Boss_Frost_Paused, nil, { pct = pct })
	else
		local barColor = if pct >= 70 then crimsonColor else Color3.fromRGB(56, 189, 248)
		frostFill.BackgroundColor3 = barColor
		frostBarStroke.Color = barColor
		frostLabel.Text = Localization.getText(LocalizationKeys.Boss_Frost_Label, nil, { pct = pct })
	end
end
track(player:GetAttributeChangedSignal("BossFrostChill"):Connect(refreshFrostBar))
track(player:GetAttributeChangedSignal("BossFrostState"):Connect(refreshFrostBar))
track(player:GetAttributeChangedSignal("FullSafeModalOpen"):Connect(refreshFrostBar))
refreshFrostBar()
track(player:GetAttributeChangedSignal("ClientAssetsLoaded"):Connect(function()
	if player:GetAttribute("ClientAssetsLoaded") == false then
		return
	end
	local pending = pendingBgm
	if pending ~= nil then
		syncBgm(pending.activeFloor, pending.inBossZone, pending.bossPhase)
	else
		syncBgm(nil, false, nil)
	end
end))
actionRemote:FireServer("RequestSync", {})

local lootInstance = remotes:WaitForChild(RemoteNames.FieldLootNotify, 30)
if not cleaned and lootInstance ~= nil and lootInstance:IsA("RemoteEvent") then
	track(lootInstance.OnClientEvent:Connect(function(payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local body = payload :: { [string]: any }
		if readNumber(body.carriedEggId) ~= nil then
			showCallout("CarryAutoReturn")
		end
		if body.isBossKill == true then
			showBossRewardToast(body)
		else
			local entries = EquipmentUiRules.extractGearDropEntries(body.droppedGear, body.accessory)
			local highlight = EquipmentUiRules.shouldHighlightFieldLoot(entries, body.equipInventoryFull, 3)
			if highlight and not (rewardToast.Visible and rewardToastKind == "boss") then
				showFieldLootToast(body)
			end
		end
	end))
end
