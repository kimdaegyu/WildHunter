--!strict
-- High-impact, strictly non-blocking Hunter Level-Up presentation:
-- 1) Fullscreen golden edge vignette flash (Active = false; ReducedVfx-aware)
-- 2) 3D golden light-pillar + rising sparkles attached to HumanoidRootPart (explicitly cleaned up)
-- 3) Top-center auto-dismiss toast banner (Active = false; zero Confirm button / zero combat interruption):
--    - Shows level progression (Lv.X -> Lv.Y)
--    - Shows increased base stats (ATK +N, HP +N) and gained Skill Points (SP +N) with HUD icons
--    - Shows unlocked Skills / Equipment Slots / Skill Hubs as compact icon badges

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local TableData = require(ReplicatedStorage.Core.TableData)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local BigNumberRules = require(ReplicatedStorage.Shared.Rules.BigNumberRules)
local HunterLevelRules = require(ReplicatedStorage.Shared.Rules.HunterLevelRules)
local LevelUpFeedbackRules = require(ReplicatedStorage.Shared.Rules.LevelUpFeedbackRules)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local SoundManager = require(script.Parent.Systems.SoundManager)
local UITheme = require(script.Parent.UI.UITheme)

local player = Players.LocalPlayer
if player == nil then
	return
end
local playerGui = player:WaitForChild("PlayerGui")

Localization.preloadAsync()

local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
if remotes == nil then
	warn("[LevelUpFeedback] Remotes folder missing")
	return
end
local levelUpInstance = remotes:WaitForChild(RemoteNames.HunterLevelUp, 30)
if levelUpInstance == nil or not levelUpInstance:IsA("RemoteEvent") then
	warn("[LevelUpFeedback] HunterLevelUp remote missing")
	return
end
local levelUpRemote = levelUpInstance

local function loadHunterLevels(): { [number]: HunterLevelRules.HunterLevelConfig }
	local byLevel: { [number]: HunterLevelRules.HunterLevelConfig } = {}
	local ok, rows = pcall(function()
		return TableData.rows("HunterLevelDataSheet")
	end)
	if not ok or type(rows) ~= "table" then
		return byLevel
	end
	for _, row in rows do
		if type(row) == "table" then
			local level = tonumber(row.Level)
			local requiredExp = tonumber(row.RequiredExp)
			local baseHP = tonumber(row.BaseHP)
			local baseDamage = tonumber(row.BaseDamage)
			local sp = tonumber(row.SkillPointsReward)
			if level ~= nil and requiredExp ~= nil and baseHP ~= nil and baseDamage ~= nil and sp ~= nil then
				byLevel[math.floor(level)] = {
					level = math.floor(level),
					requiredExp = requiredExp,
					baseHP = baseHP,
					baseDamage = baseDamage,
					skillPointsReward = sp,
				}
			end
		end
	end
	return byLevel
end

local hunterLevelsById = loadHunterLevels()

local function loadSkillNamesByUnlockLevel(): { [number]: { string } }
	local byLevel: { [number]: { string } } = {}
	local ok, rows = pcall(function()
		return TableData.rows("SkillTreeDataSheet")
	end)
	if not ok or type(rows) ~= "table" then
		return byLevel
	end
	for _, row in rows do
		if type(row) == "table" then
			local lv = tonumber(row.UnlockHunterLv)
			local nameKey = row.NameKey
			if lv ~= nil and type(nameKey) == "string" and nameKey ~= "" then
				local whole = math.floor(lv)
				local bucket = byLevel[whole]
				if bucket == nil then
					bucket = {}
					byLevel[whole] = bucket
				end
				table.insert(bucket, nameKey)
			end
		end
	end
	return byLevel
end

local skillNameKeysByUnlockLv = loadSkillNamesByUnlockLevel()

local SLOT_NAME_KEYS: { [string]: string } = {
	Head = LocalizationKeys.Slot_Head,
	Torso = LocalizationKeys.Slot_Torso,
	Shoulder = LocalizationKeys.Slot_Shoulder,
	Hands = LocalizationKeys.Slot_Hands,
	Bracers = LocalizationKeys.Slot_Bracers,
	Belt = LocalizationKeys.Slot_Belt,
	Legs = LocalizationKeys.Slot_Legs,
	Feet = LocalizationKeys.Slot_Feet,
	RingL = LocalizationKeys.Slot_RingL,
	RingR = LocalizationKeys.Slot_RingR,
	Ring = LocalizationKeys.Equip_Slot_Ring,
	Earring = LocalizationKeys.Slot_Earring,
	Necklace = LocalizationKeys.Slot_Necklace,
	Charm = LocalizationKeys.Slot_Charm,
}

local COLOR = {
	gold = UITheme.color(UIThemeTokens.COLORS.AccentGold),
	amber = UITheme.color(UIThemeTokens.COLORS.AccentAmber),
	emerald = UITheme.color(UIThemeTokens.COLORS.AccentEmerald),
	text = UITheme.color(UIThemeTokens.COLORS.TextPrimary),
	muted = UITheme.color(UIThemeTokens.COLORS.TextMuted),
	stroke = UITheme.color(UIThemeTokens.COLORS.StrokeDark),
	inset = UITheme.color(UIThemeTokens.COLORS.SurfaceInset),
	card = UITheme.color(UIThemeTokens.COLORS.SurfaceCard),
}

local canvas = ResponsiveCanvas.create(playerGui, "WildHunterLevelUpFeedback", {
	displayOrder = 85,
	resetOnSpawn = false,
	replaceExisting = true,
})
local root = canvas.root

local connections: { RBXScriptConnection } = {}
local activeTweens: { Tween } = {}
local activeVfxInstances: { Instance } = {}
local bannerActiveUntil = 0
local bannerToken = 0
local activeBannerAction: LevelUpFeedbackRules.FeedbackAction? = nil
local cleaned = false

local function track(conn: RBXScriptConnection)
	table.insert(connections, conn)
end

local function isReducedVfx(): boolean
	local settings = ClientSettingsStore.get()
	return settings ~= nil and settings.reducedVfx == true
end

local function cancelTweens()
	for _, tween in ipairs(activeTweens) do
		pcall(function()
			tween:Cancel()
		end)
	end
	table.clear(activeTweens)
end

local function playTween(target: Instance, info: TweenInfo, props: { [string]: any }): Tween
	local tween = TweenService:Create(target, info, props)
	table.insert(activeTweens, tween)
	tween:Play()
	return tween
end

local function clearVfxInstances()
	for _, inst in ipairs(activeVfxInstances) do
		if inst.Parent ~= nil then
			inst:Destroy()
		end
	end
	table.clear(activeVfxInstances)
end

local function formatDelta(value: number): string
	if value >= 1000 then
		return BigNumberRules.format(value)
	end
	return tostring(math.floor(value + 0.5))
end

-- 1. Non-blocking fullscreen golden edge vignette flash (Active = false so combat input NEVER blocks)
local flashRoot = Instance.new("Frame")
flashRoot.Name = "LevelUpFlash"
flashRoot.Size = UDim2.fromScale(1, 1)
flashRoot.BackgroundTransparency = 1
flashRoot.BorderSizePixel = 0
flashRoot.Active = false
flashRoot.Visible = false
flashRoot.ZIndex = 10
flashRoot.Parent = root

local edgeFrames: { Frame } = {}
local function makeEdge(name: string, pos: UDim2, size: UDim2, rotation: number)
	local edge = Instance.new("Frame")
	edge.Name = name
	edge.Position = pos
	edge.Size = size
	edge.BackgroundColor3 = COLOR.gold
	edge.BackgroundTransparency = 1
	edge.BorderSizePixel = 0
	edge.Active = false
	edge.ZIndex = 10
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = edge
	edge.Parent = flashRoot
	table.insert(edgeFrames, edge)
end

makeEdge("TopEdge", UDim2.fromScale(0, 0), UDim2.new(1, 0, 0.22, 0), 90)
makeEdge("BottomEdge", UDim2.fromScale(0, 0.78), UDim2.new(1, 0, 0.22, 0), 270)
makeEdge("LeftEdge", UDim2.fromScale(0, 0), UDim2.new(0.14, 0, 1, 0), 0)
makeEdge("RightEdge", UDim2.fromScale(0.86, 0), UDim2.new(0.14, 0, 1, 0), 180)

-- 2. Non-blocking Upper-Mid Auto-Dismiss Toast Banner (level + large stat deltas + readable unlock cards)
-- Anchored at top (Y = 0.20) so it stays below boss-clear cutscene top letterbox (0..0.10)
-- and above the player character in the center of the screen.
local BANNER_WIDTH = 780
local HEADER_TOP = 14
local HEADER_RIBBON_HEIGHT = 58
local STAT_ROW_HEIGHT = 64
local UNLOCK_CARD_HEIGHT = 104
local UNLOCK_CARD_GAP = 10
local ROW_GAP = 14
local BOTTOM_PAD = 18
local BANNER_TARGET_POS = UDim2.fromScale(0.5, 0.20)
local BANNER_ENTRY_POS = UDim2.fromScale(0.5, 0.16)

local bannerHost = Instance.new("Frame")
bannerHost.Name = "LevelUpBanner"
bannerHost.AnchorPoint = Vector2.new(0.5, 0)
bannerHost.Position = BANNER_TARGET_POS
bannerHost.Size = UDim2.fromOffset(BANNER_WIDTH, HEADER_TOP + HEADER_RIBBON_HEIGHT + BOTTOM_PAD)
bannerHost.BackgroundTransparency = 1
bannerHost.BorderSizePixel = 0
bannerHost.Active = false
bannerHost.Visible = false
bannerHost.ZIndex = 20
bannerHost.Parent = root

local sunburst = Instance.new("Frame")
sunburst.Name = "Sunburst"
sunburst.AnchorPoint = Vector2.new(0.5, 0.5)
sunburst.Position = UDim2.fromScale(0.5, 0.5)
sunburst.Size = UDim2.new(1, 64, 1, 36)
sunburst.BackgroundColor3 = COLOR.gold
sunburst.BackgroundTransparency = 0.80
sunburst.BorderSizePixel = 0
sunburst.Active = false
sunburst.ZIndex = 19
UITheme.applyCorner(sunburst, 28)
sunburst.Parent = bannerHost

local bannerCard = UITheme.createPanel("Modal", "Card", bannerHost)
bannerCard.Size = UDim2.fromScale(1, 1)
bannerCard.Active = false
bannerCard.ZIndex = 21

local headerRibbon = Instance.new("Frame")
headerRibbon.Name = "HeaderRibbon"
headerRibbon.Position = UDim2.fromOffset(14, HEADER_TOP)
headerRibbon.Size = UDim2.new(1, -28, 0, HEADER_RIBBON_HEIGHT)
headerRibbon.BorderSizePixel = 0
headerRibbon.Active = false
headerRibbon.ZIndex = 22
local rewardGrad = UIThemeTokens.BUTTONS.Reward
UITheme.applyVerticalGradient(headerRibbon, rewardGrad.top, rewardGrad.mid, rewardGrad.bottom)
UITheme.applyCorner(headerRibbon, 14)
UITheme.applyStroke(headerRibbon, COLOR.stroke, 2.5, 0)
headerRibbon.Parent = bannerCard

local bannerTitle = Instance.new("TextLabel")
bannerTitle.Name = "Title"
bannerTitle.BackgroundTransparency = 1
bannerTitle.Position = UDim2.fromOffset(18, 0)
bannerTitle.Size = UDim2.new(0.58, -18, 1, 0)
bannerTitle.Font = Enum.Font.GothamBlack
bannerTitle.TextColor3 = COLOR.text
bannerTitle.TextXAlignment = Enum.TextXAlignment.Left
bannerTitle.Text = ""
bannerTitle.AutoLocalize = false
bannerTitle.Active = false
bannerTitle.ZIndex = 23
ResponsiveCanvas.fitText(bannerTitle, 34, 20)
UITheme.applyStroke(bannerTitle, COLOR.stroke, UIThemeTokens.STROKES.text, 0)
bannerTitle.Parent = headerRibbon

local bannerBody = Instance.new("TextLabel")
bannerBody.Name = "Body"
bannerBody.BackgroundTransparency = 1
bannerBody.Position = UDim2.new(0.58, 0, 0, 0)
bannerBody.Size = UDim2.new(0.42, -18, 1, 0)
bannerBody.Font = Enum.Font.GothamBlack
bannerBody.TextColor3 = COLOR.text
bannerBody.TextXAlignment = Enum.TextXAlignment.Right
bannerBody.Text = ""
bannerBody.AutoLocalize = false
bannerBody.Active = false
bannerBody.ZIndex = 23
ResponsiveCanvas.fitText(bannerBody, 28, 18)
UITheme.applyStroke(bannerBody, COLOR.stroke, UIThemeTokens.STROKES.text, 0)
bannerBody.Parent = headerRibbon

local statRow = Instance.new("Frame")
statRow.Name = "StatRow"
statRow.BackgroundTransparency = 1
statRow.BorderSizePixel = 0
statRow.Position = UDim2.fromOffset(14, HEADER_TOP + HEADER_RIBBON_HEIGHT + ROW_GAP)
statRow.Size = UDim2.new(1, -28, 0, STAT_ROW_HEIGHT)
statRow.Active = false
statRow.Visible = false
statRow.ZIndex = 22
statRow.Parent = bannerCard

local statLayout = Instance.new("UIListLayout")
statLayout.FillDirection = Enum.FillDirection.Horizontal
statLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
statLayout.VerticalAlignment = Enum.VerticalAlignment.Center
statLayout.Padding = UDim.new(0, 18)
statLayout.SortOrder = Enum.SortOrder.LayoutOrder
statLayout.Parent = statRow

local iconRow = Instance.new("Frame")
iconRow.Name = "UnlockIconRow"
iconRow.BackgroundTransparency = 1
iconRow.BorderSizePixel = 0
iconRow.Position = UDim2.fromOffset(18, 134)
iconRow.Size = UDim2.new(1, -36, 0, UNLOCK_CARD_HEIGHT)
iconRow.Active = false
iconRow.Visible = false
iconRow.ZIndex = 22
iconRow.Parent = bannerCard

local iconLayout = Instance.new("UIListLayout")
iconLayout.FillDirection = Enum.FillDirection.Vertical
iconLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
iconLayout.VerticalAlignment = Enum.VerticalAlignment.Top
iconLayout.Padding = UDim.new(0, UNLOCK_CARD_GAP)
iconLayout.SortOrder = Enum.SortOrder.LayoutOrder
iconLayout.Parent = iconRow

local function clearChildren(container: Instance)
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function makeStatChip(order: number, iconId: number, text: string, textColor: Color3)
	local chip = Instance.new("Frame")
	chip.Name = "StatChip_" .. tostring(order)
	chip.LayoutOrder = order
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.Size = UDim2.fromOffset(0, 58)
	chip.BackgroundColor3 = COLOR.inset
	chip.BorderSizePixel = 0
	chip.Active = false
	chip.ZIndex = 23
	UITheme.applyCorner(chip, 14)
	UITheme.applyStroke(chip, COLOR.stroke, 2.5, 0)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 18)
	pad.PaddingRight = UDim.new(0, 20)
	pad.Parent = chip

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = chip

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.LayoutOrder = 1
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.fromOffset(36, 36)
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Active = false
	icon.ZIndex = 24
	HudIconUtil.applyIcon(icon, iconId)
	icon.Parent = chip

	local label = Instance.new("TextLabel")
	label.Name = "Value"
	label.LayoutOrder = 2
	label.BackgroundTransparency = 1
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 42)
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 32
	label.TextColor3 = textColor
	label.Text = text
	label.AutoLocalize = false
	label.Active = false
	label.ZIndex = 24
	UITheme.applyStroke(label, COLOR.stroke, 2.4, 0)
	label.Parent = chip

	chip.Parent = statRow
end

local function formatSkillNodesForLevel(level: number): string
	local keys = skillNameKeysByUnlockLv[level]
	if keys == nil or #keys == 0 then
		return ""
	end
	local names: { string } = {}
	for _, key in ipairs(keys) do
		local localized = Localization.getText(key, player)
		if localized ~= "" then
			table.insert(names, localized)
		end
	end
	return table.concat(names, "  ·  ")
end

local function resolveHighlightDetails(
	item: LevelUpFeedbackRules.PopupHighlight
): (number, string?, Color3, string, string)
	if item.kind == "SkillUnlock" then
		local slotNum = tonumber(item.value) or 1
		local keyTag = if slotNum == 2 then "R" else "E"
		local iconId = if slotNum == 2 then HudIconUtil.Ids.Skill2 else HudIconUtil.Ids.Skill1
		local title = Localization.getText(LocalizationKeys.LevelUp_Milestone_SkillUnlock, player, {
			slot = slotNum,
		}) .. " [" .. keyTag .. "]"
		local unlockLv = if slotNum == 2 then 10 else 5
		return iconId, keyTag, COLOR.gold, title, formatSkillNodesForLevel(unlockLv)
	elseif item.kind == "SlotUnlock" then
		local slotId = tostring(item.value)
		local iconId = HudIconUtil.EmptySlotBySlot[slotId] or HudIconUtil.Ids.Equipment
		local slotNameKey = SLOT_NAME_KEYS[slotId]
		local slotLabel = if slotNameKey ~= nil then Localization.getText(slotNameKey, player) else slotId
		local title = Localization.getText(LocalizationKeys.LevelUp_Milestone_SlotUnlock, player, {
			slot = slotLabel,
		})
		return iconId, nil, COLOR.emerald, title, ""
	elseif item.kind == "HubUnlock" then
		local lv = tonumber(item.value) or 15
		local title = Localization.getText(LocalizationKeys.LevelUp_Milestone_HubUnlock, player, {
			level = lv,
		})
		return HudIconUtil.Ids.Skills, "Lv." .. tostring(lv), COLOR.gold, title, formatSkillNodesForLevel(lv)
	elseif item.kind == "MaxLevel" then
		local title = Localization.getText(LocalizationKeys.LevelUp_Milestone_MaxLevel, player)
		return HudIconUtil.Ids.Mastery, "MAX", COLOR.gold, title, ""
	end
	return HudIconUtil.Ids.Skills, nil, COLOR.gold, "", ""
end

local function makeUnlockIconBadge(order: number, item: LevelUpFeedbackRules.PopupHighlight)
	local iconId, cornerTag, borderColor, headline, subline = resolveHighlightDetails(item)

	local row = Instance.new("Frame")
	row.Name = "UnlockCard_" .. tostring(order)
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, UNLOCK_CARD_HEIGHT)
	row.BackgroundColor3 = COLOR.inset
	row.BorderSizePixel = 0
	row.Active = false
	row.ZIndex = 23
	UITheme.applyCorner(row, 16)
	UITheme.applyStroke(row, borderColor, 3, 0)

	local badge = Instance.new("Frame")
	badge.Name = "IconFrame"
	badge.AnchorPoint = Vector2.new(0, 0.5)
	badge.Position = UDim2.new(0, 12, 0.5, 0)
	badge.Size = UDim2.fromOffset(82, 82)
	badge.BackgroundColor3 = COLOR.card
	badge.BorderSizePixel = 0
	badge.Active = false
	badge.ZIndex = 24
	UITheme.applyCorner(badge, 14)
	UITheme.applyStroke(badge, borderColor, 2.5, 0)
	badge.Parent = row

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromOffset(66, 66)
	icon.BackgroundTransparency = 1
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Active = false
	icon.ZIndex = 25
	HudIconUtil.applyIcon(icon, iconId)
	icon.Parent = badge

	local newBadge = Instance.new("Frame")
	newBadge.Name = "NewBadge"
	newBadge.AnchorPoint = Vector2.new(0.5, 0)
	newBadge.Position = UDim2.new(0.5, 0, 0, -12)
	newBadge.Size = UDim2.fromOffset(62, 24)
	newBadge.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
	newBadge.BorderSizePixel = 0
	newBadge.Active = false
	newBadge.ZIndex = 27
	UITheme.applyCorner(newBadge, 8)
	local newBadgeStroke = UITheme.applyStroke(newBadge, COLOR.stroke, 2, 0)
	newBadgeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	newBadge.Parent = badge

	local newTag = Instance.new("TextLabel")
	newTag.Name = "NewTag"
	newTag.Size = UDim2.fromScale(1, 1)
	newTag.BackgroundTransparency = 1
	newTag.BorderSizePixel = 0
	newTag.Font = Enum.Font.GothamBlack
	newTag.TextColor3 = COLOR.text
	newTag.Text = Localization.getText(LocalizationKeys.LevelUp_Badge_New, player)
	newTag.AutoLocalize = false
	newTag.Active = false
	newTag.ZIndex = 28
	ResponsiveCanvas.fitText(newTag, 16, 11)
	local newTextStroke = UITheme.applyStroke(newTag, COLOR.stroke, 1.8, 0)
	newTextStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	newTag.Parent = newBadge

	if cornerTag ~= nil and cornerTag ~= "" then
		local keyPill = Instance.new("TextLabel")
		keyPill.Name = "CornerTag"
		keyPill.AnchorPoint = Vector2.new(1, 1)
		keyPill.Position = UDim2.new(1, -3, 1, -3)
		keyPill.Size = UDim2.fromOffset(if #cornerTag > 2 then 48 else 26, 22)
		keyPill.BackgroundColor3 = COLOR.stroke
		keyPill.BackgroundTransparency = 0.12
		keyPill.BorderSizePixel = 0
		keyPill.Font = Enum.Font.GothamBlack
		keyPill.TextColor3 = COLOR.text
		keyPill.Text = cornerTag
		keyPill.AutoLocalize = false
		keyPill.Active = false
		keyPill.ZIndex = 26
		ResponsiveCanvas.fitText(keyPill, 15, 10)
		UITheme.applyCorner(keyPill, 6)
		keyPill.Parent = badge
	end

	local hasSubline = subline ~= ""
	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Headline"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromOffset(108, if hasSubline then 12 else 0)
	titleLabel.Size = UDim2.new(1, -124, 0, if hasSubline then 38 else UNLOCK_CARD_HEIGHT)
	titleLabel.Font = Enum.Font.GothamBlack
	titleLabel.TextColor3 = COLOR.text
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextYAlignment = Enum.TextYAlignment.Center
	titleLabel.Text = headline
	titleLabel.AutoLocalize = false
	titleLabel.Active = false
	titleLabel.ZIndex = 25
	ResponsiveCanvas.fitText(titleLabel, 30, 18)
	UITheme.applyStroke(titleLabel, COLOR.stroke, 2.2, 0)
	titleLabel.Parent = row

	if hasSubline then
		local subLabel = Instance.new("TextLabel")
		subLabel.Name = "Details"
		subLabel.BackgroundTransparency = 1
		subLabel.Position = UDim2.fromOffset(108, 52)
		subLabel.Size = UDim2.new(1, -124, 0, 44)
		subLabel.Font = Enum.Font.GothamBold
		subLabel.TextColor3 = borderColor
		subLabel.TextXAlignment = Enum.TextXAlignment.Left
		subLabel.TextYAlignment = Enum.TextYAlignment.Center
		subLabel.TextWrapped = true
		subLabel.Text = subline
		subLabel.AutoLocalize = false
		subLabel.Active = false
		subLabel.ZIndex = 25
		ResponsiveCanvas.fitText(subLabel, 21, 14)
		UITheme.applyStroke(subLabel, COLOR.stroke, 1.8, 0)
		subLabel.Parent = row
	end

	row.Parent = iconRow
end

local function renderBannerContents(action: LevelUpFeedbackRules.FeedbackAction)
	local titleKey = if action.soundCue == "LevelUpMilestone"
		then LocalizationKeys.LevelUp_Milestone_Title
		else LocalizationKeys.LevelUp_Banner_Title
	bannerTitle.Text = Localization.getText(titleKey, player)

	if action.oldLevel < action.newLevel then
		bannerBody.Text = Localization.getText(LocalizationKeys.LevelUp_Banner_Body, player, {
			oldLevel = action.oldLevel,
			newLevel = action.newLevel,
		})
	else
		bannerBody.Text = Localization.getText(LocalizationKeys.Hud_HunterLevel, player, {
			level = action.newLevel,
		})
	end

	clearChildren(statRow)
	local hpDelta = action.baseHpDelta
	local dmgDelta = action.baseDamageDelta
	if (hpDelta <= 0 or dmgDelta <= 0) and action.newLevel > action.oldLevel then
		local fallbackHp, fallbackDmg =
			HunterLevelRules.getBaseStatDelta(action.oldLevel, action.newLevel, hunterLevelsById)
		if hpDelta <= 0 then
			hpDelta = fallbackHp
		end
		if dmgDelta <= 0 then
			dmgDelta = fallbackDmg
		end
	end

	local statCount = 0
	if dmgDelta > 0 then
		statCount += 1
		makeStatChip(
			statCount,
			HudIconUtil.Ids.StatAttackPower,
			Localization.getText(LocalizationKeys.LevelUp_Stat_Damage, player, {
				amount = formatDelta(dmgDelta),
			}),
			COLOR.emerald
		)
	end
	if hpDelta > 0 then
		statCount += 1
		makeStatChip(
			statCount,
			HudIconUtil.Ids.StatMaxHP,
			Localization.getText(LocalizationKeys.LevelUp_Stat_HP, player, {
				amount = formatDelta(hpDelta),
			}),
			COLOR.emerald
		)
	end
	if action.skillPointsGained > 0 then
		statCount += 1
		makeStatChip(
			statCount,
			HudIconUtil.Ids.Skills,
			Localization.getText(LocalizationKeys.LevelUp_Stat_SkillPoints, player, {
				points = action.skillPointsGained,
			}),
			COLOR.gold
		)
	end

	clearChildren(iconRow)
	local iconCount = 0
	for _, highlight in ipairs(action.popupHighlights) do
		iconCount += 1
		makeUnlockIconBadge(iconCount, highlight)
	end

	local cursorY = HEADER_TOP + HEADER_RIBBON_HEIGHT + ROW_GAP
	if statCount > 0 then
		statRow.Position = UDim2.fromOffset(14, cursorY)
		statRow.Visible = true
		cursorY += STAT_ROW_HEIGHT + ROW_GAP
	else
		statRow.Visible = false
	end

	if iconCount > 0 then
		local listHeight = iconCount * UNLOCK_CARD_HEIGHT + math.max(0, iconCount - 1) * UNLOCK_CARD_GAP
		iconRow.Position = UDim2.fromOffset(18, cursorY)
		iconRow.Size = UDim2.new(1, -36, 0, listHeight)
		iconRow.Visible = true
		cursorY += listHeight + ROW_GAP
	else
		iconRow.Visible = false
	end

	local totalHeight = math.max(HEADER_TOP + HEADER_RIBBON_HEIGHT + BOTTOM_PAD, cursorY + BOTTOM_PAD - ROW_GAP)
	bannerHost.Size = UDim2.fromOffset(BANNER_WIDTH, totalHeight)
end

local function triggerFlashVfx(strong: boolean)
	local reduced = isReducedVfx()
	local peakAlpha = if reduced then 0.18 elseif strong then 0.42 else 0.34
	local peakTransparency = 1 - peakAlpha
	flashRoot.Visible = true
	for _, edge in ipairs(edgeFrames) do
		edge.BackgroundTransparency = 1
		playTween(edge, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = peakTransparency,
		})
	end
	task.delay(0.12, function()
		if cleaned then
			return
		end
		for _, edge in ipairs(edgeFrames) do
			playTween(edge, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				BackgroundTransparency = 1,
			})
		end
	end)
	task.delay(0.80, function()
		if not cleaned then
			flashRoot.Visible = false
		end
	end)
end

local function spawnCharacterLightPillar(strong: boolean)
	local character = player.Character
	if character == nil then
		return
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if hrp == nil or not hrp:IsA("BasePart") then
		return
	end
	local reduced = isReducedVfx()

	local pillar = Instance.new("Part")
	pillar.Name = "LevelUpLightPillar"
	pillar.Shape = Enum.PartType.Cylinder
	pillar.Material = Enum.Material.Neon
	pillar.Color = COLOR.gold
	pillar.Transparency = if reduced then 0.72 elseif strong then 0.35 else 0.48
	pillar.Size = Vector3.new(18, if strong then 6.5 else 4.8, if strong then 6.5 else 4.8)
	pillar.Anchored = false
	pillar.CanCollide = false
	pillar.CanTouch = false
	pillar.CanQuery = false
	pillar.CastShadow = false
	pillar.Massless = true
	pillar.CFrame = hrp.CFrame * CFrame.new(0, 6.5, 0) * CFrame.Angles(0, 0, math.rad(90))

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hrp
	weld.Part1 = pillar
	weld.Parent = pillar

	if not reduced then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "LevelUpSparkles"
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.LightEmission = 0.9
		emitter.Rate = if strong then 42 else 24
		emitter.Lifetime = NumberRange.new(0.6, 1.1)
		emitter.Speed = NumberRange.new(4, 10)
		emitter.SpreadAngle = Vector2.new(35, 35)
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.Color = ColorSequence.new(COLOR.gold, Color3.new(1, 1, 1))
		emitter.Size = NumberSequence.new(0.35, 0)
		emitter.Transparency = NumberSequence.new(0.1, 1)
		emitter.Parent = pillar
	end

	pillar.Parent = character
	table.insert(activeVfxInstances, pillar)

	playTween(pillar, TweenInfo.new(1.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Transparency = 1,
		Size = Vector3.new(24, 1.2, 1.2),
	})

	task.delay(1.2, function()
		local idx = table.find(activeVfxInstances, pillar)
		if idx ~= nil then
			table.remove(activeVfxInstances, idx)
		end
		if pillar.Parent ~= nil then
			pillar:Destroy()
		end
	end)
end

local function showBanner(action: LevelUpFeedbackRules.FeedbackAction)
	local now = os.clock()
	local wasActive = now < bannerActiveUntil and activeBannerAction ~= nil
	local merged = if wasActive then LevelUpFeedbackRules.mergePendingMilestone(activeBannerAction, action) else action
	activeBannerAction = merged

	local coalesced =
		LevelUpFeedbackRules.coalesceRapidBanner(bannerActiveUntil, now, merged.newLevel, merged.bannerDurationSec)
	bannerActiveUntil = coalesced.extendUntilSec
	bannerToken += 1
	local myToken = bannerToken

	renderBannerContents(merged)

	sunburst.Visible = not isReducedVfx()
	bannerHost.Visible = true
	if not wasActive then
		bannerHost.Position = BANNER_ENTRY_POS
		playTween(bannerHost, TweenInfo.new(0.20, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = BANNER_TARGET_POS,
		})
	end

	local waitSec = math.max(0.1, bannerActiveUntil - now)
	task.delay(waitSec, function()
		if cleaned or bannerToken ~= myToken then
			return
		end
		bannerHost.Visible = false
		bannerActiveUntil = 0
		activeBannerAction = nil
	end)
end

local function presentFeedback(action: LevelUpFeedbackRules.FeedbackAction)
	local isMilestone = action.soundCue == "LevelUpMilestone"
	SoundManager.playCue(action.soundCue)
	triggerFlashVfx(isMilestone)
	spawnCharacterLightPillar(isMilestone)
	showBanner(action)
end

-- The server sends the level-up just before the dungeon sync that starts the Boss KO cutscene.
local KO_GRACE_SEC = 0.3
local KO_POLL_SEC = 0.05
local koStartedAt: number? = nil
local pendingAction: LevelUpFeedbackRules.FeedbackAction? = nil
local pendingSince = 0
local pendingFloor: any = nil
local pendingReplay = false
local deferTask: thread? = nil

local function isKoCutsceneActive(): boolean
	if player:GetAttribute("BossCutsceneActive") ~= true then
		return false
	end
	-- BossCutsceneActive covers both shots; only the defeat shot builds this banner.
	local overlay = playerGui:FindFirstChild("WildHunterBossCutscene")
	return overlay ~= nil and overlay:FindFirstChild("DefeatBanner", true) ~= nil
end

local function shouldHoldFeedback(now: number): boolean
	if isKoCutsceneActive() then
		local startedAt = koStartedAt or now
		koStartedAt = startedAt
		return LevelUpFeedbackRules.shouldDeferLevelUpBanner(true, now - startedAt)
	end
	koStartedAt = nil
	return false
end

local function flushPendingFeedback()
	local action = pendingAction
	pendingAction = nil
	deferTask = nil
	if cleaned or action == nil then
		return
	end
	if pendingReplay then
		showBanner(action)
	else
		presentFeedback(action)
	end
	pendingReplay = false
end

local function pollPendingFeedback()
	deferTask = nil
	if cleaned or pendingAction == nil then
		return
	end
	local now = os.clock()
	local waited = now - pendingSince
	local leftDungeon = player:GetAttribute("ActiveDungeonFloor") ~= pendingFloor
	if not leftDungeon and waited < LevelUpFeedbackRules.KO_MAX_DEFER_SEC then
		local awaitingKo = waited < KO_GRACE_SEC and not isKoCutsceneActive()
		if awaitingKo or shouldHoldFeedback(now) then
			deferTask = task.delay(KO_POLL_SEC, pollPendingFeedback)
			return
		end
	end
	flushPendingFeedback()
end

local function holdFeedback(action: LevelUpFeedbackRules.FeedbackAction, replay: boolean)
	if pendingAction == nil then
		pendingAction = action
		pendingSince = os.clock()
		pendingFloor = player:GetAttribute("ActiveDungeonFloor")
		pendingReplay = replay
	else
		pendingAction = LevelUpFeedbackRules.mergePendingMilestone(pendingAction, action)
		pendingReplay = pendingReplay and replay
	end
	if deferTask == nil then
		deferTask = task.delay(KO_POLL_SEC, pollPendingFeedback)
	end
end

local function queueFeedback(action: LevelUpFeedbackRules.FeedbackAction)
	if
		pendingAction ~= nil
		or shouldHoldFeedback(os.clock())
		or (player:GetAttribute("InBossZone") == true and not isKoCutsceneActive())
	then
		holdFeedback(action, false)
	else
		presentFeedback(action)
	end
end

track(player:GetAttributeChangedSignal("BossCutsceneActive"):Connect(function()
	koStartedAt = nil
	-- The defeat banner is built right after the attribute is set.
	task.defer(function()
		if cleaned or not shouldHoldFeedback(os.clock()) then
			return
		end
		local shown = activeBannerAction
		if shown ~= nil and bannerHost.Visible then
			bannerToken += 1
			bannerHost.Visible = false
			bannerActiveUntil = 0
			activeBannerAction = nil
			cancelTweens()
			flashRoot.Visible = false
			clearVfxInstances()
			holdFeedback(shown, true)
		end
	end)
end))

local function onHunterLevelUp(rawPayload: unknown)
	if cleaned or type(rawPayload) ~= "table" then
		return
	end
	local body = rawPayload :: { [string]: any }
	local oldLevel = if type(body.oldLevel) == "number" then body.oldLevel else 1
	local newLevel = if type(body.newLevel) == "number" then body.newLevel else oldLevel
	local skillPointsGained = if type(body.skillPointsGained) == "number" then body.skillPointsGained else 0
	local baseHpDelta = if type(body.baseHpDelta) == "number" then body.baseHpDelta else nil
	local baseDamageDelta = if type(body.baseDamageDelta) == "number" then body.baseDamageDelta else nil
	if (baseHpDelta == nil or baseDamageDelta == nil) and newLevel > oldLevel then
		local fallbackHp, fallbackDmg = HunterLevelRules.getBaseStatDelta(oldLevel, newLevel, hunterLevelsById)
		if baseHpDelta == nil then
			baseHpDelta = fallbackHp
		end
		if baseDamageDelta == nil then
			baseDamageDelta = fallbackDmg
		end
	end

	local milestones: { number } = {}
	if type(body.milestones) == "table" then
		for _, v in ipairs(body.milestones :: { any }) do
			if type(v) == "number" then
				table.insert(milestones, v)
			end
		end
	end
	local newlyUnlockedSlot = if type(body.newlyUnlockedSlot) == "string" then body.newlyUnlockedSlot else nil

	local action = LevelUpFeedbackRules.planFeedback({
		oldLevel = oldLevel,
		newLevel = newLevel,
		skillPointsGained = skillPointsGained,
		milestones = milestones,
		newlyUnlockedSlot = newlyUnlockedSlot,
		inBossCombat = false,
		baseHpDelta = baseHpDelta,
		baseDamageDelta = baseDamageDelta,
	})

	queueFeedback(action)
end

track(levelUpRemote.OnClientEvent:Connect(onHunterLevelUp))

track(player.CharacterRemoving:Connect(function()
	clearVfxInstances()
end))

local stopLocale = Localization.onChanged(function()
	if bannerHost.Visible and activeBannerAction ~= nil then
		renderBannerContents(activeBannerAction)
	end
end)

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	pendingAction = nil
	if deferTask ~= nil then
		task.cancel(deferTask)
		deferTask = nil
	end
	stopLocale()
	cancelTweens()
	clearVfxInstances()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
	canvas.destroy()
end

script.Destroying:Connect(cleanup)
