--!strict
-- Mid-right icon-only Beasts button and the centered Pen Beast Roster modal.
-- Every player-facing string comes from LocalizationKeys. Visuals use Style 1 UITheme.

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
local PenIdleRules = require(ReplicatedStorage.Shared.Rules.PenIdleRules)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local UITheme = require(script.Parent.UI.UITheme)
local GradeCard = require(script.Parent.UI.Components.GradeCard)
local ModalShell = require(script.Parent.UI.Components.ModalShell)
local PopButton = require(script.Parent.UI.Components.PopButton)
local SoundManager = require(script.Parent.Systems.SoundManager)

local TOAST_SECONDS = 2.5
local RELEASE_CONFIRM_SECONDS = 4
local SUMMARY_HEIGHT = 68
local BANNER_HEIGHT = 46
local SECTION_GAP = 8
local CARD_WIDTH = 200
local CARD_HEIGHT = 278
local GRADE_CARD_HEIGHT = 222
local ACTION_HEIGHT = 46
local ACTION_GAP = 8

type Beast = PenIdleRules.MonsterInstance

type PenSnapshot = {
	penLevel: number,
	penSlotsMax: number,
	goldPerSec: number,
	deployedMonsters: { Beast },
	inventoryMonsters: { Beast },
	lastAction: string?,
	actionOk: boolean?,
	actionReason: string?,
	actionChanged: boolean?,
}

type TextArgs = { [string]: string | number }

local player = Players.LocalPlayer
if player == nil then
	return
end

Localization.preloadAsync()

local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
if remotes == nil then
	warn("[PenRoster] Remotes folder missing")
	return
end
local actionInstance = remotes:WaitForChild(RemoteNames.IdleAction, 30)
local stateInstance = remotes:WaitForChild(RemoteNames.IdleStateSync, 30)
if
	actionInstance == nil
	or not actionInstance:IsA("RemoteEvent")
	or stateInstance == nil
	or not stateInstance:IsA("RemoteEvent")
then
	warn("[PenRoster] Idle remotes missing")
	return
end
local actionRemote = actionInstance :: RemoteEvent
local stateRemote = stateInstance :: RemoteEvent

local playerGui = player:WaitForChild("PlayerGui")
local canvas = ResponsiveCanvas.create(playerGui, "WildHunterPenRosterHud", {
	displayOrder = 25,
	resetOnSpawn = false,
	replaceExisting = true,
})
local root = canvas.root
local hud = ResponsiveUiRules.PEN_ROSTER_HUD

local textPrimary = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
local textMuted = UITheme.color(UIThemeTokens.COLORS.TextMuted)
local accentEmerald = UITheme.color(UIThemeTokens.COLORS.AccentEmerald)
local accentCrimson = UITheme.color(UIThemeTokens.COLORS.AccentCrimson)
local accentAmber = UITheme.color(UIThemeTokens.COLORS.AccentAmber)
local accentGold = UITheme.color(UIThemeTokens.COLORS.AccentGold)
local strokeColor = UITheme.color(UIThemeTokens.COLORS.StrokeDark)
local insetColor = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)

local monsterNameKeys: { [number]: string } = {}
local gradeNameKeys: { [number]: string } = {}

local function sheetNumber(row: { [string]: string }, key: string): number?
	local parsed = tonumber(row[key])
	if parsed == nil or parsed ~= parsed or parsed >= math.huge or parsed <= -math.huge then
		return nil
	end
	return parsed
end

local function sheetId(row: { [string]: string }, key: string): number?
	local parsed = sheetNumber(row, key)
	if parsed == nil or parsed ~= math.floor(parsed) or parsed <= 0 then
		return nil
	end
	return parsed
end

local function rememberName(map: { [number]: string }, row: { [string]: string }, id: number?)
	if id ~= nil and type(row.NameKey) == "string" and row.NameKey ~= "" then
		map[id] = row.NameKey
	end
end

local function buildPenConfig(): PenIdleRules.PenConfig
	local grades: { [number]: { penGoldMult: number, defaultRollWeight: number } } = {}
	local monsters: { [number]: { penGoldPerSec: number } } = {}
	local penLevels: {
		[number]: {
			upgradeGoldCost: number,
			penSlots: number,
			penGoldMult: number,
			penHatchSpeedMult: number,
		},
	} =
		{}

	for _, row in TableData.rows("GradeDataSheet") do
		local id = sheetId(row, "Id")
		local mult = if id ~= nil then sheetNumber(row, "PenGoldMult") else nil
		rememberName(gradeNameKeys, row, id)
		if id ~= nil and mult ~= nil then
			local weight = sheetNumber(row, "DefaultRollWeight")
			grades[id] = {
				penGoldMult = mult,
				defaultRollWeight = if weight ~= nil then weight else 0,
			}
		end
	end

	for _, row in TableData.rows("MonsterDataSheet") do
		local id = sheetId(row, "Id")
		local rate = if id ~= nil then sheetNumber(row, "PenGoldPerSec") else nil
		rememberName(monsterNameKeys, row, id)
		if id ~= nil and rate ~= nil then
			monsters[id] = {
				penGoldPerSec = rate,
			}
		end
	end

	for _, row in TableData.rows("FacilityUpgradeDataSheet") do
		if row.FacilityType == "Pen" then
			local level = sheetId(row, "Level")
			local cost = if level ~= nil then sheetNumber(row, "UpgradeGoldCost") else nil
			local slots = if level ~= nil then sheetNumber(row, "PenSlots") else nil
			local goldMult = if level ~= nil then sheetNumber(row, "PenGoldMult") else nil
			local hatchMult = if level ~= nil then sheetNumber(row, "PenHatchSpeedMult") else nil
			if level ~= nil and cost ~= nil and slots ~= nil and goldMult ~= nil and hatchMult ~= nil then
				penLevels[level] = {
					upgradeGoldCost = cost,
					penSlots = slots,
					penGoldMult = goldMult,
					penHatchSpeedMult = hatchMult,
				}
			end
		end
	end

	return {
		maxEggQueue = 0,
		offlineCapSeconds = 0,
		grades = grades,
		monsters = monsters,
		eggs = {},
		penLevels = penLevels,
	}
end

local penConfig = buildPenConfig()

local latest: PenSnapshot? = nil
local builtSignature = ""
local cleaned = false
local swapDeployedUid: string? = nil
local confirmReleaseUid: string? = nil
local confirmToken = 0
local toastToken = 0
local connections: { RBXScriptConnection } = {}
local cardButtons: { PopButton.PopButtonHandle } = {}
local cardHandles: { GradeCard.GradeCardHandle } = {}
local cardHosts: { Frame } = {}
local stopLocale: (() -> ())? = nil
local render: () -> ()

local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local function tr(key: string, args: TextArgs?): string
	return Localization.getText(key, player, args)
end

local function readFinite(value: unknown): number?
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return nil
end

local function readInt(value: unknown): number?
	local parsed = readFinite(value)
	if parsed == nil or parsed ~= math.floor(parsed) then
		return nil
	end
	return parsed
end

local function readBeast(value: unknown): Beast?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	local uid = row.uid
	local monsterId = readInt(row.monsterId)
	local gradeId = readInt(row.gradeId)
	if type(uid) ~= "string" or uid == "" or monsterId == nil or gradeId == nil then
		return nil
	end
	return {
		uid = uid,
		monsterId = monsterId,
		gradeId = gradeId,
	}
end

local function readBeasts(value: unknown): { Beast }
	local list: { Beast } = {}
	if type(value) ~= "table" then
		return list
	end
	for _, entry in value :: { any } do
		local beast = readBeast(entry)
		if beast ~= nil then
			table.insert(list, beast)
		end
	end
	return list
end

local function readSnapshot(value: unknown): PenSnapshot?
	if type(value) ~= "table" then
		return nil
	end
	local row = value :: { [string]: any }
	local penLevel = readFinite(row.penLevel)
	local penSlotsMax = readFinite(row.penSlotsMax)
	local goldPerSec = readFinite(row.goldPerSec)
	if penLevel == nil or penSlotsMax == nil or goldPerSec == nil then
		return nil
	end
	return {
		penLevel = math.floor(penLevel),
		penSlotsMax = math.max(0, math.floor(penSlotsMax)),
		goldPerSec = goldPerSec,
		deployedMonsters = readBeasts(row.deployedMonsters),
		inventoryMonsters = readBeasts(row.inventoryMonsters),
		lastAction = if type(row.lastAction) == "string" then row.lastAction else nil,
		actionOk = if type(row.actionOk) == "boolean" then row.actionOk else nil,
		actionReason = if type(row.actionReason) == "string" then row.actionReason else nil,
		actionChanged = if type(row.actionChanged) == "boolean" then row.actionChanged else nil,
	}
end

local function hasUid(list: { Beast }, uid: string): boolean
	for _, beast in list do
		if beast.uid == uid then
			return true
		end
	end
	return false
end

local function findBeast(list: { Beast }, uid: string): Beast?
	for _, beast in list do
		if beast.uid == uid then
			return beast
		end
	end
	return nil
end

local function monsterTitle(beast: Beast): string
	local key = monsterNameKeys[beast.monsterId]
	if key == nil then
		return ""
	end
	return tr(key)
end

local function gradeTitle(gradeId: number): string
	local key = gradeNameKeys[gradeId]
	if key == nil then
		return ""
	end
	return tr(key)
end

local function goldLabel(beast: Beast, penLevel: number): string
	local rate = PenIdleRules.getMonsterGoldPerSec(beast, penConfig, penLevel)
	return tr(LocalizationKeys.Hud_GoldPerSec, {
		amount = BigNumberRules.format(rate),
	})
end

local function sortedInventory(list: { Beast }, penLevel: number): { Beast }
	local copy: { Beast } = table.create(#list)
	for index, beast in list do
		copy[index] = beast
	end
	table.sort(copy, function(a: Beast, b: Beast): boolean
		local goldA = PenIdleRules.getMonsterGoldPerSec(a, penConfig, penLevel)
		local goldB = PenIdleRules.getMonsterGoldPerSec(b, penConfig, penLevel)
		if goldA ~= goldB then
			return goldA > goldB
		end
		if a.gradeId ~= b.gradeId then
			return a.gradeId > b.gradeId
		end
		if a.monsterId ~= b.monsterId then
			return a.monsterId > b.monsterId
		end
		return a.uid < b.uid
	end)
	return copy
end

local function rosterSignature(snapshot: PenSnapshot): string
	local parts = {
		tostring(snapshot.penLevel),
		tostring(snapshot.penSlotsMax),
		Localization.currentLocale(),
		if swapDeployedUid ~= nil then swapDeployedUid else "",
		if confirmReleaseUid ~= nil then confirmReleaseUid else "",
	}
	for _, beast in snapshot.deployedMonsters do
		table.insert(parts, "D:" .. beast.uid .. ":" .. tostring(beast.monsterId) .. ":" .. tostring(beast.gradeId))
	end
	for _, beast in snapshot.inventoryMonsters do
		table.insert(parts, "I:" .. beast.uid .. ":" .. tostring(beast.monsterId) .. ":" .. tostring(beast.gradeId))
	end
	return table.concat(parts, "|")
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
	label.TextColor3 = textPrimary
	label.ZIndex = 4
	ResponsiveCanvas.fitText(label, maxSize, 20)
	UITheme.applyStroke(label, strokeColor, UIThemeTokens.STROKES.text, 0)
	label.Parent = parent
	return label
end

local function makeScroll(parent: Instance, name: string): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = name
	scroll.BackgroundColor3 = insetColor
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(0, 40)
	scroll.Size = UDim2.new(1, 0, 1, -40)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = 8
	scroll.ScrollBarImageColor3 = UITheme.color(UIThemeTokens.COLORS.StrokeRim)
	scroll.ZIndex = 3
	UITheme.applyCorner(scroll, UIThemeTokens.CORNERS.inset)
	scroll.Parent = parent

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.FillDirection = Enum.FillDirection.Horizontal
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Left
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = scroll
	return scroll
end

local function makeSection(parent: Instance, name: string): (Frame, TextLabel, TextLabel, ScrollingFrame)
	local section = Instance.new("Frame")
	section.Name = name
	section.BackgroundTransparency = 1
	section.BorderSizePixel = 0
	section.ClipsDescendants = true
	section.ZIndex = 2
	section.Parent = parent

	local header = makeLabel(
		section,
		"Header",
		UDim2.fromOffset(0, 0),
		UDim2.new(1, 0, 0, 34),
		Enum.Font.GothamBlack,
		26,
		Enum.TextXAlignment.Left
	)
	local empty = makeLabel(
		section,
		"Empty",
		UDim2.fromOffset(8, 48),
		UDim2.new(1, -16, 1, -56),
		Enum.Font.GothamBold,
		22,
		Enum.TextXAlignment.Center
	)
	empty.TextColor3 = textMuted
	empty.TextWrapped = true
	empty.Visible = false
	empty.ZIndex = 6

	local scroll = makeScroll(section, "Cards")
	return section, header, empty, scroll
end

local modal: ModalShell.ModalShellHandle
local menuButton = PopButton.create({
	name = "BeastsMenu",
	parent = root,
	anchorPoint = Vector2.new(1, 0.5),
	position = UDim2.new(1, -hud.edgeMargin, hud.anchorScaleY, 0),
	size = UDim2.fromOffset(hud.buttonSize, hud.buttonSize),
	variant = "Reward",
	text = "",
	maxTextSize = 28,
	minTextSize = 20,
	cornerRadius = UIThemeTokens.CORNERS.button,
	onActivated = function()
		if modal:isOpen() then
			modal:close()
		else
			modal:open()
			SoundManager.playCue("UiOpen")
		end
	end,
})
menuButton.root.ZIndex = 6
menuButton.button.TextTransparency = 1
menuButton.button.AutoLocalize = false

local pawPadding = menuButton.button:FindFirstChildOfClass("UIPadding")
if pawPadding ~= nil and pawPadding:IsA("UIPadding") then
	pawPadding.PaddingTop = UDim.new(0, 10)
	pawPadding.PaddingBottom = UDim.new(0, 10)
	pawPadding.PaddingLeft = UDim.new(0, 10)
	pawPadding.PaddingRight = UDim.new(0, 10)
end

local pawEmblem = Instance.new("Frame")
pawEmblem.Name = "PawEmblem"
pawEmblem.BackgroundTransparency = 1
pawEmblem.BorderSizePixel = 0
pawEmblem.Size = UDim2.fromScale(1, 1)
pawEmblem.Active = false
pawEmblem.ZIndex = 4
pawEmblem.Parent = menuButton.button

local pawInk = Color3.fromRGB(62, 36, 16)
local function addPawPad(name: string, position: UDim2, size: UDim2)
	local pad = Instance.new("Frame")
	pad.Name = name
	pad.AnchorPoint = Vector2.new(0.5, 0.5)
	pad.Position = position
	pad.Size = size
	pad.BackgroundColor3 = pawInk
	pad.BorderSizePixel = 0
	pad.Active = false
	pad.ZIndex = 5
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = pad
	pad.Parent = pawEmblem
end

addPawPad("ToeLeft", UDim2.fromScale(0.24, 0.32), UDim2.fromScale(0.22, 0.22))
addPawPad("ToeMidLeft", UDim2.fromScale(0.42, 0.18), UDim2.fromScale(0.22, 0.22))
addPawPad("ToeMidRight", UDim2.fromScale(0.62, 0.18), UDim2.fromScale(0.22, 0.22))
addPawPad("ToeRight", UDim2.fromScale(0.80, 0.32), UDim2.fromScale(0.22, 0.22))
addPawPad("Palm", UDim2.fromScale(0.50, 0.64), UDim2.fromScale(0.48, 0.40))

local beastsHost = menuButton.button.Parent
if beastsHost == nil then
	beastsHost = menuButton.button
end
local beastsIcon = Instance.new("ImageLabel")
beastsIcon.Name = "BeastsIcon"
beastsIcon.AnchorPoint = Vector2.new(0.5, 0.5)
beastsIcon.Position = UDim2.fromScale(0.5, 0.5)
beastsIcon.Size = UDim2.fromOffset(64, 64)
beastsIcon.BackgroundTransparency = 1
beastsIcon.BorderSizePixel = 0
beastsIcon.ScaleType = Enum.ScaleType.Fit
beastsIcon.Active = false
beastsIcon.ZIndex = 6
beastsIcon.Parent = beastsHost
local beastsAtlas = HudIconUtil.applyIcon(beastsIcon, HudIconUtil.Ids.Beasts)
beastsIcon.Visible = beastsAtlas
pawEmblem.Visible = not beastsAtlas

modal = ModalShell.create({
	name = "PenBeastRoster",
	parent = root,
	width = hud.modalWidth,
	height = hud.modalHeight,
	title = "",
	badgeText = "",
	onClose = function()
		SoundManager.playCue("UiClose")
		if cleaned or (swapDeployedUid == nil and confirmReleaseUid == nil) then
			return
		end
		swapDeployedUid = nil
		confirmReleaseUid = nil
		confirmToken += 1
		render()
	end,
})
local modalContent = modal.content

local summary = Instance.new("Frame")
summary.Name = "Summary"
summary.BackgroundTransparency = 1
summary.BorderSizePixel = 0
summary.Size = UDim2.new(1, 0, 0, SUMMARY_HEIGHT)
summary.ZIndex = 5
summary.Parent = modalContent

local incomeLabel = makeLabel(
	summary,
	"Income",
	UDim2.fromOffset(0, 0),
	UDim2.fromOffset(400, SUMMARY_HEIGHT),
	Enum.Font.GothamBold,
	28,
	Enum.TextXAlignment.Left
)

local toastPill = Instance.new("Frame")
toastPill.Name = "Toast"
toastPill.AnchorPoint = Vector2.new(0.5, 0.5)
toastPill.Position = UDim2.fromScale(0.5, 0.5)
toastPill.Size = UDim2.fromOffset(360, 40)
toastPill.BackgroundColor3 = insetColor
toastPill.BorderSizePixel = 0
toastPill.Visible = false
toastPill.ZIndex = 6
UITheme.applyCorner(toastPill, UIThemeTokens.CORNERS.badge)
UITheme.applyStroke(toastPill, strokeColor, UIThemeTokens.STROKES.rim, 0)
toastPill.Parent = summary

local toastLabel = makeLabel(
	toastPill,
	"ToastLabel",
	UDim2.fromOffset(8, 0),
	UDim2.new(1, -16, 1, 0),
	Enum.Font.GothamBold,
	22,
	Enum.TextXAlignment.Center
)
toastLabel.ZIndex = 7

local autoButton = PopButton.create({
	name = "AutoBest",
	parent = summary,
	anchorPoint = Vector2.new(1, 0.5),
	position = UDim2.new(1, 0, 0.5, 0),
	size = UDim2.fromOffset(220, 52),
	variant = "Action",
	maxTextSize = 26,
	minTextSize = 20,
	onActivated = function()
		SoundManager.playCue("UiClick")
		actionRemote:FireServer("AutoDeployBest")
	end,
})
autoButton.root.ZIndex = 6

local swapBanner = Instance.new("Frame")
swapBanner.Name = "SwapBanner"
swapBanner.BackgroundColor3 = insetColor
swapBanner.BorderSizePixel = 0
swapBanner.Visible = false
swapBanner.ZIndex = 4
UITheme.applyCorner(swapBanner, UIThemeTokens.CORNERS.inset)
UITheme.applyStroke(swapBanner, strokeColor, UIThemeTokens.STROKES.rim, 0)
swapBanner.Parent = modalContent

local swapLabel = makeLabel(
	swapBanner,
	"SwapLabel",
	UDim2.fromOffset(12, 0),
	UDim2.new(1, -236, 1, 0),
	Enum.Font.GothamBold,
	22,
	Enum.TextXAlignment.Left
)

local cancelSwapButton = PopButton.create({
	name = "CancelSwap",
	parent = swapBanner,
	anchorPoint = Vector2.new(1, 0.5),
	position = UDim2.new(1, -6, 0.5, 0),
	size = UDim2.fromOffset(210, 40),
	variant = "Neutral",
	maxTextSize = 22,
	minTextSize = 20,
	onActivated = function()
		SoundManager.playCue("UiClick")
		if swapDeployedUid == nil then
			return
		end
		swapDeployedUid = nil
		render()
	end,
})
cancelSwapButton.root.ZIndex = 5

local deployedSection, deployedHeader, deployedEmpty, deployedScroll = makeSection(modalContent, "Deployed")
local inventorySection, inventoryHeader, inventoryEmpty, inventoryScroll = makeSection(modalContent, "Inventory")
local layoutBanner: boolean? = nil

local function applyLayout(showBanner: boolean)
	swapBanner.Visible = showBanner
	if layoutBanner == showBanner then
		return
	end
	layoutBanner = showBanner
	swapBanner.Position = UDim2.fromOffset(0, SUMMARY_HEIGHT + SECTION_GAP)
	swapBanner.Size = UDim2.new(1, 0, 0, BANNER_HEIGHT)
	local bannerSpace = if showBanner then BANNER_HEIGHT + SECTION_GAP else 0
	local top = SUMMARY_HEIGHT + SECTION_GAP + bannerSpace
	local gap = SECTION_GAP
	deployedSection.Position = UDim2.fromOffset(0, top)
	deployedSection.Size = UDim2.new(1, 0, 0.42, -0.42 * (top + gap))
	inventorySection.Position = UDim2.new(0, 0, 0.42, 0.58 * top + 0.58 * gap)
	inventorySection.Size = UDim2.new(1, 0, 0.58, -0.58 * (top + gap))
end

local function showToast(message: string, color: Color3)
	toastToken += 1
	local token = toastToken
	toastLabel.Text = message
	toastLabel.TextColor3 = color
	toastPill.Visible = true
	task.delay(TOAST_SECONDS, function()
		if token ~= toastToken or cleaned then
			return
		end
		toastPill.Visible = false
	end)
end

local function presentToast(snapshot: PenSnapshot)
	local action = snapshot.lastAction
	if type(action) == "string" and snapshot.actionOk ~= true then
		SoundManager.playCue("UiError")
	end
	if type(action) ~= "string" then
		return
	end
	local ok = snapshot.actionOk == true
	local message: string? = nil
	local color = textPrimary
	if action == "DeployMonster" and ok then
		message = tr(LocalizationKeys.Pen_Toast_Deployed)
		color = accentEmerald
	elseif action == "DeployMonster" and snapshot.actionReason == "PenFull" then
		message = tr(LocalizationKeys.Pen_Err_PenFull)
		color = accentCrimson
	elseif action == "RecallMonster" and ok then
		message = tr(LocalizationKeys.Pen_Toast_Recalled)
		color = accentEmerald
	elseif action == "SwapMonster" and ok then
		swapDeployedUid = nil
		message = tr(LocalizationKeys.Pen_Toast_Swapped)
		color = accentEmerald
	elseif action == "AutoDeployBest" and ok and snapshot.actionChanged == true then
		message = tr(LocalizationKeys.Pen_Toast_AutoBestApplied)
		color = accentEmerald
	elseif action == "AutoDeployBest" and ok then
		message = tr(LocalizationKeys.Pen_Toast_AutoBestNoChange)
		color = accentAmber
	elseif action == "ReleaseMonster" and ok then
		confirmReleaseUid = nil
		confirmToken += 1
		message = tr(LocalizationKeys.Pen_Toast_Released)
		color = accentEmerald
	elseif not ok then
		message = tr(LocalizationKeys.Pen_Err_ActionFailed)
		color = accentCrimson
	end
	if message ~= nil then
		showToast(message, color)
	end
end

local function clearStale(snapshot: PenSnapshot)
	if swapDeployedUid ~= nil and not hasUid(snapshot.deployedMonsters, swapDeployedUid) then
		swapDeployedUid = nil
	end
	if confirmReleaseUid ~= nil and not hasUid(snapshot.inventoryMonsters, confirmReleaseUid) then
		confirmReleaseUid = nil
		confirmToken += 1
	end
end

local function clearCards()
	for _, button in cardButtons do
		button:destroy()
	end
	table.clear(cardButtons)
	for _, card in cardHandles do
		card:destroy()
	end
	table.clear(cardHandles)
	for _, host in cardHosts do
		if host.Parent ~= nil then
			host:Destroy()
		end
	end
	table.clear(cardHosts)
end

local function deferRender()
	task.defer(function()
		if not cleaned then
			render()
		end
	end)
end

local function armRelease(uid: string)
	confirmReleaseUid = uid
	confirmToken += 1
	local token = confirmToken
	task.delay(RELEASE_CONFIRM_SECONDS, function()
		if cleaned or token ~= confirmToken or confirmReleaseUid ~= uid then
			return
		end
		confirmReleaseUid = nil
		render()
	end)
	deferRender()
end

local function rememberButton(button: PopButton.PopButtonHandle)
	button.root.ZIndex = 5
	table.insert(cardButtons, button)
end

local function makeActionButton(
	parent: Frame,
	name: string,
	slotIndex: number,
	slotCount: number,
	variant: UIThemeTokens.ButtonVariant,
	text: string,
	onActivated: () -> ()
)
	local width = if slotCount <= 1 then CARD_WIDTH else 96
	local x = if slotCount <= 1 then 0 else (slotIndex - 1) * (width + ACTION_GAP)
	local button = PopButton.create({
		name = name,
		parent = parent,
		position = UDim2.fromOffset(x, 0),
		size = UDim2.fromOffset(width, ACTION_HEIGHT),
		variant = variant,
		text = text,
		maxTextSize = 22,
		minTextSize = 20,
		onActivated = onActivated,
	})
	rememberButton(button)
end

local function addBeastCard(
	parent: ScrollingFrame,
	beast: Beast,
	snapshot: PenSnapshot,
	order: number,
	deployed: boolean
)
	local host = Instance.new("Frame")
	host.Name = "BeastCard"
	host.BackgroundTransparency = 1
	host.BorderSizePixel = 0
	host.Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
	host.LayoutOrder = order
	host.Parent = parent
	table.insert(cardHosts, host)

	local selected = deployed and swapDeployedUid == beast.uid
	if selected then
		UITheme.applyStroke(host, accentGold, UIThemeTokens.STROKES.gradeBorder, 0)
	end

	local card = GradeCard.create({
		name = "Card",
		parent = host,
		size = UDim2.fromOffset(CARD_WIDTH, GRADE_CARD_HEIGHT),
		gradeId = beast.gradeId,
		gradeLabel = gradeTitle(beast.gradeId),
		title = monsterTitle(beast),
		statText = goldLabel(beast, snapshot.penLevel),
	})
	MonsterIconUtil.apply(card.iconImage, beast.monsterId)
	table.insert(cardHandles, card)

	local actions = Instance.new("Frame")
	actions.Name = "Actions"
	actions.BackgroundTransparency = 1
	actions.BorderSizePixel = 0
	actions.Position = UDim2.fromOffset(0, GRADE_CARD_HEIGHT + 6)
	actions.Size = UDim2.fromOffset(CARD_WIDTH, ACTION_HEIGHT)
	actions.ZIndex = 5
	actions.Parent = host

	local monsterUid = beast.uid
	if deployed then
		local swappingThis = swapDeployedUid == monsterUid
		local showSwap = swappingThis or #snapshot.inventoryMonsters > 0
		local slotCount = if showSwap then 2 else 1
		makeActionButton(actions, "Recall", 1, slotCount, "Neutral", tr(LocalizationKeys.Pen_Btn_Recall), function()
			SoundManager.playCue("UiClick")
			actionRemote:FireServer("RecallMonster", {
				monsterUid = monsterUid,
			})
		end)
		if showSwap then
			local swapVariant: UIThemeTokens.ButtonVariant = if swappingThis then "Danger" else "Action"
			local swapText = if swappingThis
				then tr(LocalizationKeys.Pen_Btn_CancelSwap)
				else tr(LocalizationKeys.Pen_Btn_Swap)
			makeActionButton(actions, "Swap", 2, slotCount, swapVariant, swapText, function()
				SoundManager.playCue("UiClick")
				if swappingThis then
					swapDeployedUid = nil
				else
					swapDeployedUid = monsterUid
				end
				deferRender()
			end)
		end
		return
	end

	if swapDeployedUid ~= nil then
		local deployedUid = swapDeployedUid
		makeActionButton(actions, "Swap", 1, 1, "Primary", tr(LocalizationKeys.Pen_Btn_Swap), function()
			SoundManager.playCue("UiClick")
			actionRemote:FireServer("SwapMonster", {
				deployedUid = deployedUid,
				inventoryUid = monsterUid,
			})
		end)
		return
	end

	local penFull = #snapshot.deployedMonsters >= snapshot.penSlotsMax
	local deployVariant: UIThemeTokens.ButtonVariant = if penFull then "Neutral" else "Primary"
	local confirming = confirmReleaseUid == monsterUid
	makeActionButton(actions, "Deploy", 1, 2, deployVariant, tr(LocalizationKeys.Pen_Btn_Deploy), function()
		SoundManager.playCue("UiClick")
		actionRemote:FireServer("DeployMonster", {
			monsterUid = monsterUid,
		})
	end)
	local releaseText = if confirming
		then tr(LocalizationKeys.Pen_Btn_ConfirmRelease)
		else tr(LocalizationKeys.Pen_Btn_Release)
	local releaseSent = false
	makeActionButton(actions, "Release", 2, 2, "Danger", releaseText, function()
		SoundManager.playCue("UiClick")
		if confirming then
			if releaseSent then
				return
			end
			releaseSent = true
			confirmReleaseUid = nil
			confirmToken += 1
			actionRemote:FireServer("ReleaseMonster", {
				monsterUid = monsterUid,
			})
		else
			armRelease(monsterUid)
		end
	end)
end

local function buildCards(snapshot: PenSnapshot)
	for index, beast in snapshot.deployedMonsters do
		addBeastCard(deployedScroll, beast, snapshot, index, true)
	end
	local stored = sortedInventory(snapshot.inventoryMonsters, snapshot.penLevel)
	for index, beast in stored do
		addBeastCard(inventoryScroll, beast, snapshot, index, false)
	end
end

local function paintChrome(deployedCount: number, slotMax: number, bagCount: number, goldPerSec: number)
	autoButton:setText(tr(LocalizationKeys.Pen_Btn_AutoBest))
	cancelSwapButton:setText(tr(LocalizationKeys.Pen_Btn_CancelSwap))
	modal:setTitle(tr(LocalizationKeys.Pen_Modal_Title))
	modal:setBadge(tr(LocalizationKeys.Pen_Modal_Badge, {
		deployed = deployedCount,
		max = slotMax,
		bag = bagCount,
	}))
	incomeLabel.Text = tr(LocalizationKeys.Pen_Summary_GoldRate, {
		amount = BigNumberRules.format(goldPerSec),
	})
	deployedHeader.Text = tr(LocalizationKeys.Pen_Section_Deployed, {
		count = deployedCount,
		max = slotMax,
	})
	inventoryHeader.Text = tr(LocalizationKeys.Pen_Section_Inventory, {
		count = bagCount,
	})
	deployedEmpty.Text = tr(LocalizationKeys.Pen_Empty_Deployed)
	inventoryEmpty.Text = tr(LocalizationKeys.Pen_Empty_Inventory)
	deployedEmpty.Visible = deployedCount == 0
	inventoryEmpty.Visible = bagCount == 0
end

local function syncRosterChrome()
	local hidden = player:GetAttribute("FullSafeModalOpen") == true
	menuButton.root.Visible = not hidden
end

render = function()
	if cleaned then
		return
	end
	local snapshot = latest
	if snapshot == nil then
		if swapDeployedUid ~= nil or confirmReleaseUid ~= nil then
			swapDeployedUid = nil
			confirmReleaseUid = nil
			confirmToken += 1
		end
		applyLayout(false)
		paintChrome(0, 0, 0, 0)
		if builtSignature ~= "empty" then
			builtSignature = "empty"
			clearCards()
		end
		syncRosterChrome()
		return
	end

	clearStale(snapshot)
	local showBanner = swapDeployedUid ~= nil
	applyLayout(showBanner)
	if showBanner and swapDeployedUid ~= nil then
		local selected = findBeast(snapshot.deployedMonsters, swapDeployedUid)
		local name = if selected ~= nil then monsterTitle(selected) else ""
		swapLabel.Text = tr(LocalizationKeys.Pen_SwapBanner_Label, {
			name = name,
		})
	end
	paintChrome(#snapshot.deployedMonsters, snapshot.penSlotsMax, #snapshot.inventoryMonsters, snapshot.goldPerSec)

	local signature = rosterSignature(snapshot)
	if signature == builtSignature then
		syncRosterChrome()
		return
	end
	builtSignature = signature
	clearCards()
	buildCards(snapshot)
	syncRosterChrome()
end

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	toastToken += 1
	confirmToken += 1
	local stop = stopLocale
	stopLocale = nil
	if stop ~= nil then
		stop()
	end
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	clearCards()
	menuButton:destroy()
	autoButton:destroy()
	cancelSwapButton:destroy()
	modal:destroy()
	canvas.destroy()
end

track(stateRemote.OnClientEvent:Connect(function(payload: unknown)
	local snapshot = readSnapshot(payload)
	if snapshot == nil or cleaned then
		return
	end
	latest = snapshot
	presentToast(snapshot)
	render()
end))
stopLocale = Localization.onChanged(function()
	render()
end)
track(script.Destroying:Connect(cleanup))
track(player:GetAttributeChangedSignal("FullSafeModalOpen"):Connect(function()
	if player:GetAttribute("FullSafeModalOpen") == true and modal:isOpen() then
		modal:close()
	end
	render()
end))

applyLayout(false)
render()
