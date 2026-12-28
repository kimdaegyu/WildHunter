--!strict
-- High-impact Hunter Level-Up presentation:
-- 1) Non-blocking fullscreen golden edge vignette flash (Active = false; ReducedVfx-aware)
-- 2) 3D golden light-pillar + rising sparkles attached to HumanoidRootPart (explicitly cleaned up)
-- 3) Top-center animated banner with rapid multi-level coalescing (1.8s)
-- 4) Celebration popup for milestones (Lv.5/10/15/30/50/75/99) and new equipment slot unlocks,
--    safely deferred during Boss combat until Boss combat ends or return to 1F Lobby.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local LevelUpFeedbackRules = require(ReplicatedStorage.Shared.Rules.LevelUpFeedbackRules)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local SoundManager = require(script.Parent.Systems.SoundManager)
local UITheme = require(script.Parent.UI.UITheme)
local PopButton = require(script.Parent.UI.Components.PopButton)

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
local dungeonSyncInstance = remotes:FindFirstChild(RemoteNames.DungeonStateSync)
	or remotes:WaitForChild(RemoteNames.DungeonStateSync, 5)
local dungeonSyncRemote: RemoteEvent? = if dungeonSyncInstance ~= nil and dungeonSyncInstance:IsA("RemoteEvent")
	then dungeonSyncInstance
	else nil

local SLOT_KEYS: { [string]: string } = {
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
	displayOrder = 80,
	resetOnSpawn = false,
	replaceExisting = true,
})
local root = canvas.root

local connections: { RBXScriptConnection } = {}
local activeTweens: { Tween } = {}
local activeVfxInstances: { Instance } = {}
local inBossCombat = false
local bannerActiveUntil = 0
local bannerStartLevel = 1
local bannerToken = 0
local pendingMilestone: LevelUpFeedbackRules.FeedbackAction? = nil
local activePopupAction: LevelUpFeedbackRules.FeedbackAction? = nil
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

-- 2. Non-blocking Top-Center Animated Banner + sunburst rays
local bannerHost = Instance.new("Frame")
bannerHost.Name = "LevelUpBanner"
bannerHost.AnchorPoint = Vector2.new(0.5, 0)
bannerHost.Position = UDim2.new(0.5, 0, 0, 88)
bannerHost.Size = UDim2.fromOffset(560, 96)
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
sunburst.Size = UDim2.fromOffset(640, 132)
sunburst.BackgroundColor3 = COLOR.gold
sunburst.BackgroundTransparency = 0.78
sunburst.BorderSizePixel = 0
sunburst.Active = false
sunburst.ZIndex = 19
UITheme.applyCorner(sunburst, 32)
sunburst.Parent = bannerHost

local bannerCard = Instance.new("Frame")
bannerCard.Name = "Card"
bannerCard.Size = UDim2.fromScale(1, 1)
bannerCard.BorderSizePixel = 0
bannerCard.Active = false
bannerCard.ZIndex = 21
local rewardGrad = UIThemeTokens.BUTTONS.Reward
UITheme.applyVerticalGradient(bannerCard, rewardGrad.top, rewardGrad.mid, rewardGrad.bottom)
UITheme.applyCorner(bannerCard, UIThemeTokens.CORNERS.panel)
UITheme.applyStroke(bannerCard, COLOR.stroke, UIThemeTokens.STROKES.outer, 0)
bannerCard.Parent = bannerHost

local bannerTitle = Instance.new("TextLabel")
bannerTitle.Name = "Title"
bannerTitle.BackgroundTransparency = 1
bannerTitle.Position = UDim2.fromOffset(16, 6)
bannerTitle.Size = UDim2.new(1, -32, 0, 44)
bannerTitle.Font = Enum.Font.GothamBlack
bannerTitle.TextColor3 = COLOR.text
bannerTitle.Text = ""
bannerTitle.AutoLocalize = false
bannerTitle.Active = false
bannerTitle.ZIndex = 22
ResponsiveCanvas.fitText(bannerTitle, 38, 20)
UITheme.applyStroke(bannerTitle, COLOR.stroke, UIThemeTokens.STROKES.text, 0)
bannerTitle.Parent = bannerCard

local bannerBody = Instance.new("TextLabel")
bannerBody.Name = "Body"
bannerBody.BackgroundTransparency = 1
bannerBody.Position = UDim2.fromOffset(16, 50)
bannerBody.Size = UDim2.new(1, -32, 0, 36)
bannerBody.Font = Enum.Font.GothamBold
bannerBody.TextColor3 = COLOR.text
bannerBody.Text = ""
bannerBody.AutoLocalize = false
bannerBody.Active = false
bannerBody.ZIndex = 22
ResponsiveCanvas.fitText(bannerBody, 28, 18)
UITheme.applyStroke(bannerBody, COLOR.stroke, UIThemeTokens.STROKES.text, 0)
bannerBody.Parent = bannerCard

-- 3. Milestone Celebration Popup (Deep Slate Action Pop card)
local popupBackdrop = Instance.new("Frame")
popupBackdrop.Name = "MilestonePopupBackdrop"
popupBackdrop.Size = UDim2.fromScale(1, 1)
popupBackdrop.BackgroundColor3 = Color3.new(0, 0, 0)
popupBackdrop.BackgroundTransparency = 0.45
popupBackdrop.BorderSizePixel = 0
popupBackdrop.Active = true
popupBackdrop.Visible = false
popupBackdrop.ZIndex = 50
popupBackdrop.Parent = root

local popupCard = UITheme.createPanel("Modal", "MilestoneCard", popupBackdrop)
popupCard.AnchorPoint = Vector2.new(0.5, 0.5)
popupCard.Position = UDim2.fromScale(0.5, 0.5)
popupCard.Size = UDim2.fromOffset(620, 460)
popupCard.Active = true
popupCard.ZIndex = 51

local ribbon = Instance.new("Frame")
ribbon.Name = "GoldenRibbon"
ribbon.Position = UDim2.fromOffset(18, 16)
ribbon.Size = UDim2.new(1, -36, 0, 62)
ribbon.BorderSizePixel = 0
ribbon.Active = false
ribbon.ZIndex = 52
UITheme.applyVerticalGradient(ribbon, rewardGrad.top, rewardGrad.mid, rewardGrad.bottom)
UITheme.applyCorner(ribbon, 14)
UITheme.applyStroke(ribbon, COLOR.stroke, 3, 0)
ribbon.Parent = popupCard

local popupTitle = Instance.new("TextLabel")
popupTitle.Name = "Title"
popupTitle.BackgroundTransparency = 1
popupTitle.Size = UDim2.fromScale(1, 1)
popupTitle.Font = Enum.Font.GothamBlack
popupTitle.TextColor3 = COLOR.text
popupTitle.Text = ""
popupTitle.AutoLocalize = false
popupTitle.Active = false
popupTitle.ZIndex = 53
ResponsiveCanvas.fitText(popupTitle, 36, 20)
UITheme.applyStroke(popupTitle, COLOR.stroke, UIThemeTokens.STROKES.text, 0)
popupTitle.Parent = ribbon

local crest = Instance.new("TextLabel")
crest.Name = "LevelCrest"
crest.BackgroundTransparency = 1
crest.Position = UDim2.fromOffset(24, 92)
crest.Size = UDim2.new(1, -48, 0, 68)
crest.Font = Enum.Font.GothamBlack
crest.TextColor3 = COLOR.gold
crest.Text = ""
crest.AutoLocalize = false
crest.Active = false
crest.ZIndex = 52
ResponsiveCanvas.fitText(crest, 48, 24)
UITheme.applyStroke(crest, COLOR.stroke, UIThemeTokens.STROKES.text, 0)
crest.Parent = popupCard

local pillsHost = Instance.new("ScrollingFrame")
pillsHost.Name = "Highlights"
pillsHost.BackgroundTransparency = 1
pillsHost.BorderSizePixel = 0
pillsHost.Position = UDim2.fromOffset(32, 168)
pillsHost.Size = UDim2.new(1, -64, 0, 192)
pillsHost.CanvasSize = UDim2.fromOffset(0, 0)
pillsHost.AutomaticCanvasSize = Enum.AutomaticSize.Y
pillsHost.ScrollBarThickness = 0
pillsHost.ScrollBarImageTransparency = 1
pillsHost.ScrollingDirection = Enum.ScrollingDirection.Y
pillsHost.Active = false
pillsHost.ZIndex = 52
pillsHost.Parent = popupCard

local pillsLayout = Instance.new("UIListLayout")
pillsLayout.Padding = UDim.new(0, 10)
pillsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
pillsLayout.SortOrder = Enum.SortOrder.LayoutOrder
pillsLayout.Parent = pillsHost

local function closePopup()
	popupBackdrop.Visible = false
	activePopupAction = nil
end

local confirmButton = PopButton.create({
	name = "ConfirmMilestone",
	parent = popupCard,
	anchorPoint = Vector2.new(0.5, 1),
	position = UDim2.new(0.5, 0, 1, -22),
	size = UDim2.fromOffset(240, 58),
	variant = "Primary",
	maxTextSize = 26,
	minTextSize = 16,
	onActivated = function()
		SoundManager.playCue("UiClick")
		closePopup()
	end,
})
confirmButton.button.AutoLocalize = false
confirmButton.root.ZIndex = 53

local function formatHighlight(item: LevelUpFeedbackRules.PopupHighlight): string
	if item.kind == "SkillPoints" then
		return Localization.getText(LocalizationKeys.LevelUp_Milestone_SkillPoints, player, {
			points = tonumber(item.value) or 0,
		})
	elseif item.kind == "SkillUnlock" then
		return Localization.getText(LocalizationKeys.LevelUp_Milestone_SkillUnlock, player, {
			slot = tostring(item.value),
		})
	elseif item.kind == "HubUnlock" then
		return Localization.getText(LocalizationKeys.LevelUp_Milestone_HubUnlock, player, {
			level = tonumber(item.value) or 1,
		})
	elseif item.kind == "MaxLevel" then
		return Localization.getText(LocalizationKeys.LevelUp_Milestone_MaxLevel, player)
	elseif item.kind == "SlotUnlock" then
		local slotKey = SLOT_KEYS[tostring(item.value)]
		local slotName = if slotKey ~= nil then Localization.getText(slotKey, player) else tostring(item.value)
		return Localization.getText(LocalizationKeys.LevelUp_Milestone_SlotUnlock, player, {
			slot = slotName,
		})
	end
	return tostring(item.value)
end

local function showMilestonePopup(action: LevelUpFeedbackRules.FeedbackAction)
	activePopupAction = action
	popupTitle.Text = Localization.getText(LocalizationKeys.LevelUp_Milestone_Title, player)
	crest.Text = Localization.getText(LocalizationKeys.Hud_HunterLevel, player, { level = action.newLevel })
	confirmButton:setText(Localization.getText(LocalizationKeys.LevelUp_Popup_Confirm, player))

	for _, child in ipairs(pillsHost:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for index, highlight in ipairs(action.popupHighlights) do
		local pill = Instance.new("Frame")
		pill.Name = "Highlight_" .. tostring(index)
		pill.LayoutOrder = index
		pill.Size = UDim2.new(1, -12, 0, 48)
		pill.BackgroundColor3 = COLOR.inset
		pill.BorderSizePixel = 0
		pill.Active = false
		pill.ZIndex = 53
		UITheme.applyCorner(pill, 12)
		UITheme.applyStroke(pill, COLOR.gold, 2, 0)

		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(14, 0)
		label.Size = UDim2.new(1, -28, 1, 0)
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = if highlight.kind == "SlotUnlock" then COLOR.emerald else COLOR.text
		label.Text = formatHighlight(highlight)
		label.AutoLocalize = false
		label.Active = false
		label.ZIndex = 54
		ResponsiveCanvas.fitText(label, 24, 14)
		label.Parent = pill

		pill.Parent = pillsHost
	end

	popupBackdrop.Visible = true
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
	local wasActive = now < bannerActiveUntil
	local coalesced = LevelUpFeedbackRules.coalesceRapidBanner(bannerActiveUntil, now, action.newLevel)
	if not wasActive then
		bannerStartLevel = action.oldLevel
	else
		bannerStartLevel = math.min(bannerStartLevel, action.oldLevel)
	end
	bannerActiveUntil = coalesced.extendUntilSec
	bannerToken += 1
	local myToken = bannerToken

	local titleKey = if action.soundCue == "LevelUpMilestone"
		then LocalizationKeys.LevelUp_Milestone_Title
		else LocalizationKeys.LevelUp_Banner_Title
	bannerTitle.Text = Localization.getText(titleKey, player)
	if bannerStartLevel < coalesced.displayLevel then
		bannerBody.Text = Localization.getText(LocalizationKeys.LevelUp_Banner_Body, player, {
			oldLevel = bannerStartLevel,
			newLevel = coalesced.displayLevel,
		})
	else
		bannerBody.Text = Localization.getText(LocalizationKeys.Hud_HunterLevel, player, {
			level = coalesced.displayLevel,
		})
	end

	sunburst.Visible = not isReducedVfx()
	bannerHost.Visible = true
	if not wasActive then
		bannerHost.Position = UDim2.new(0.5, 0, 0, 56)
		playTween(bannerHost, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, 0, 0, 88),
		})
	end

	local waitSec = math.max(0.1, bannerActiveUntil - now)
	task.delay(waitSec, function()
		if cleaned or bannerToken ~= myToken then
			return
		end
		bannerHost.Visible = false
		bannerActiveUntil = 0
	end)
end

local function flushDeferredMilestoneIfSafe()
	if inBossCombat or pendingMilestone == nil then
		return
	end
	local toShow = pendingMilestone
	pendingMilestone = nil
	showMilestonePopup(toShow)
end

local function onHunterLevelUp(rawPayload: unknown)
	if cleaned or type(rawPayload) ~= "table" then
		return
	end
	local body = rawPayload :: { [string]: any }
	local oldLevel = if type(body.oldLevel) == "number" then body.oldLevel else 1
	local newLevel = if type(body.newLevel) == "number" then body.newLevel else oldLevel
	local skillPointsGained = if type(body.skillPointsGained) == "number" then body.skillPointsGained else 0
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
		inBossCombat = inBossCombat,
	})

	local isMilestone = action.soundCue == "LevelUpMilestone"
	SoundManager.playCue(action.soundCue)
	triggerFlashVfx(isMilestone)
	spawnCharacterLightPillar(isMilestone)
	showBanner(action)

	if action.showMilestonePopupNow then
		if activePopupAction ~= nil then
			showMilestonePopup(LevelUpFeedbackRules.mergePendingMilestone(activePopupAction, action))
		else
			showMilestonePopup(action)
		end
	elseif action.deferMilestonePopup then
		pendingMilestone = LevelUpFeedbackRules.mergePendingMilestone(pendingMilestone, action)
	end
end

track(levelUpRemote.OnClientEvent:Connect(onHunterLevelUp))

if dungeonSyncRemote ~= nil then
	track(dungeonSyncRemote.OnClientEvent:Connect(function(raw: unknown)
		if type(raw) ~= "table" then
			return
		end
		local sync = raw :: { [string]: any }
		local boss = sync.boss
		local bossAlive = type(boss) == "table" and boss.phase ~= "Dead"
		local activeNow = sync.activeFloor ~= nil and sync.inBossZone == true and bossAlive
		if inBossCombat ~= activeNow then
			inBossCombat = activeNow
			if not inBossCombat then
				flushDeferredMilestoneIfSafe()
			end
		end
	end))
end

track(player:GetAttributeChangedSignal("ActiveDungeonFloor"):Connect(function()
	local floor = player:GetAttribute("ActiveDungeonFloor")
	if type(floor) ~= "number" or floor <= 0 then
		inBossCombat = false
		flushDeferredMilestoneIfSafe()
	end
end))

track(player.CharacterRemoving:Connect(function()
	clearVfxInstances()
end))

track(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
	if processed or not popupBackdrop.Visible then
		return
	end
	if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return then
		SoundManager.playCue("UiClick")
		closePopup()
	end
end))

local stopLocale = Localization.onChanged(function()
	if popupBackdrop.Visible and activePopupAction ~= nil then
		showMilestonePopup(activePopupAction)
	end
end)

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	stopLocale()
	cancelTweens()
	clearVfxInstances()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
	confirmButton:destroy()
	canvas.destroy()
end

script.Destroying:Connect(cleanup)
