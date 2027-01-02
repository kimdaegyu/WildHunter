--!strict
-- Post-boot dungeon admission HUD. Observes ResourceController attributes only.
-- Lobby shows a centered progress panel; an active dungeon keeps a compact
-- nonblocking strip so combat telegraphs and movement stay available.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local UITheme = require(script.Parent.UI.UITheme)

local player = Players.LocalPlayer
if player == nil then
	return
end
local playerGui = player:WaitForChild("PlayerGui")
if playerGui == nil or not playerGui:IsA("PlayerGui") then
	return
end

Localization.preloadAsync()

local FLOOR_NAME_KEYS: { [number]: string } = {
	[1] = LocalizationKeys.Dungeon_Floor1_Name,
	[2] = LocalizationKeys.Dungeon_Floor2_Name,
	[3] = LocalizationKeys.Dungeon_Floor3_Name,
	[4] = LocalizationKeys.Dungeon_Floor4_Name,
	[5] = LocalizationKeys.Dungeon_Floor5_Name,
	[6] = LocalizationKeys.Dungeon_Floor6_Name,
	[7] = LocalizationKeys.Dungeon_Floor7_Name,
	[8] = LocalizationKeys.Dungeon_Floor8_Name,
	[9] = LocalizationKeys.Dungeon_Floor9_Name,
	[10] = LocalizationKeys.Dungeon_Floor10_Name,
	[11] = LocalizationKeys.Dungeon_Floor11_Name,
	[12] = LocalizationKeys.Dungeon_Floor12_Name,
	[13] = LocalizationKeys.Dungeon_Floor13_Name,
	[14] = LocalizationKeys.Dungeon_Floor14_Name,
	[15] = LocalizationKeys.Dungeon_Floor15_Name,
}

local FAILURE_HOLD_SEC = 3.2
local INDETERMINATE_INFO = TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

local canvas = ResponsiveCanvas.create(playerGui, "DungeonLoadingGui", {
	displayOrder = 45,
})
canvas.root.Active = false

local panel = Instance.new("Frame")
panel.Name = "LoadingPanel"
panel.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfacePanel)
panel.BorderSizePixel = 0
panel.Active = false
panel.Visible = false
panel.Parent = canvas.root
UITheme.applyPanelStyle(panel, {
	corner = UIThemeTokens.CORNERS.panel,
	rimColor = UITheme.color(UIThemeTokens.COLORS.StrokeRim),
})

local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "Title"
titleLabel.BackgroundTransparency = 1
titleLabel.Position = UDim2.fromOffset(20, 12)
titleLabel.Size = UDim2.new(1, -40, 0, 36)
titleLabel.Font = UITheme.resolveFont("headline")
titleLabel.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextPrimary)
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.TextYAlignment = Enum.TextYAlignment.Center
titleLabel.AutoLocalize = false
titleLabel.Active = false
titleLabel.Parent = panel
ResponsiveCanvas.fitText(titleLabel, 28, 8)
UITheme.applyStroke(titleLabel, UITheme.color(UIThemeTokens.COLORS.StrokeDark), 2, 0)

local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "Status"
statusLabel.BackgroundTransparency = 1
statusLabel.Position = UDim2.fromOffset(20, 50)
statusLabel.Size = UDim2.new(1, -120, 0, 28)
statusLabel.Font = UITheme.resolveFont("body")
statusLabel.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextMuted)
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextYAlignment = Enum.TextYAlignment.Center
statusLabel.AutoLocalize = false
statusLabel.Active = false
statusLabel.Parent = panel
ResponsiveCanvas.fitText(statusLabel, 22, 8)

local percentLabel = Instance.new("TextLabel")
percentLabel.Name = "Percent"
percentLabel.BackgroundTransparency = 1
percentLabel.AnchorPoint = Vector2.new(1, 0)
percentLabel.Position = UDim2.new(1, -20, 0, 50)
percentLabel.Size = UDim2.fromOffset(88, 28)
percentLabel.Font = UITheme.resolveFont("headline")
percentLabel.TextColor3 = UITheme.color(UIThemeTokens.COLORS.AccentGold)
percentLabel.TextXAlignment = Enum.TextXAlignment.Right
percentLabel.TextYAlignment = Enum.TextYAlignment.Center
percentLabel.AutoLocalize = false
percentLabel.Active = false
percentLabel.Parent = panel
ResponsiveCanvas.fitText(percentLabel, 22, 8)

local track = Instance.new("Frame")
track.Name = "ProgressTrack"
track.Position = UDim2.fromOffset(20, 86)
track.Size = UDim2.new(1, -40, 0, 16)
track.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfaceInset)
track.BorderSizePixel = 0
track.Active = false
track.Parent = panel
UITheme.applyCorner(track, 8)

local fill = Instance.new("Frame")
fill.Name = "ProgressFill"
fill.BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.AccentGold)
fill.BorderSizePixel = 0
fill.Size = UDim2.fromScale(0, 1)
fill.Active = false
fill.Parent = track
UITheme.applyCorner(fill, 8)
UITheme.applyVerticalGradient(fill, UIThemeTokens.COLORS.AccentGold, nil, UIThemeTokens.COLORS.AccentCyan)

local hintLabel = Instance.new("TextLabel")
hintLabel.Name = "CombatHint"
hintLabel.BackgroundTransparency = 1
hintLabel.Position = UDim2.fromOffset(20, 110)
hintLabel.Size = UDim2.new(1, -40, 0, 24)
hintLabel.Font = UITheme.resolveFont("body")
hintLabel.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextMuted)
hintLabel.TextXAlignment = Enum.TextXAlignment.Left
hintLabel.TextYAlignment = Enum.TextYAlignment.Center
hintLabel.AutoLocalize = false
hintLabel.Active = false
hintLabel.Visible = false
hintLabel.Parent = panel
ResponsiveCanvas.fitText(hintLabel, 20, 8)

local connections: { RBXScriptConnection } = {}
local stopped = false
local queued = false
local failureVisible = false
local failureHandled = false
local failureToken = 0
local failureThread: thread? = nil
local indeterminateTween: Tween? = nil
local stopResize: (() -> ())? = nil
local stopLocale: (() -> ())? = nil

local function finiteNumber(value: any): number?
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return nil
end

local function readBool(name: string): boolean
	return player:GetAttribute(name) == true
end

local function readNumber(name: string): number
	local value = finiteNumber(player:GetAttribute(name))
	if value == nil then
		return 0
	end
	return value
end

local function activeFloor(): number
	local floor = finiteNumber(player:GetAttribute("ActiveDungeonFloor"))
	if floor == nil or floor <= 0 then
		return 0
	end
	return floor
end

local function destinationName(floor: number): string
	if floor == 1 and player:GetAttribute("TutorialActive") == true then
		return Localization.getText(LocalizationKeys.Dungeon_Loading_TutorialName, player)
	end
	local key = FLOOR_NAME_KEYS[math.floor(floor)]
	if key ~= nil then
		return Localization.getText(key, player)
	end
	return Localization.getText(LocalizationKeys.Dungeon_Loading_UnknownFloor, player, {
		floor = math.floor(floor),
	})
end

local function stopIndeterminate()
	if indeterminateTween ~= nil then
		indeterminateTween:Cancel()
		indeterminateTween = nil
	end
end

local function startIndeterminate()
	if indeterminateTween ~= nil then
		return
	end
	fill.Size = UDim2.fromScale(0.28, 1)
	indeterminateTween = TweenService:Create(fill, INDETERMINATE_INFO, {
		Size = UDim2.fromScale(0.72, 1),
	})
	indeterminateTween:Play()
end

local function cancelFailureTimer()
	failureToken += 1
	if failureThread ~= nil then
		task.cancel(failureThread)
		failureThread = nil
	end
end

local function hidePanel()
	stopIndeterminate()
	panel.Visible = false
end

local function applyRect(rect: ResponsiveUiRules.Rect)
	panel.AnchorPoint = Vector2.new(0, 0)
	panel.Position = UDim2.fromOffset(rect.x, rect.y)
	panel.Size = UDim2.fromOffset(rect.w, rect.h)
end

local function layoutInner(compact: boolean, failed: boolean)
	if failed then
		titleLabel.Position = UDim2.fromOffset(20, 10)
		titleLabel.Size = UDim2.new(1, -40, 0, 28)
		statusLabel.Position = UDim2.fromOffset(20, 40)
		statusLabel.Size = UDim2.new(1, -40, 0, 28)
		percentLabel.Visible = false
		track.Visible = false
		hintLabel.Visible = false
		return
	end
	if compact then
		titleLabel.Position = UDim2.fromOffset(16, 6)
		titleLabel.Size = UDim2.new(1, -120, 0, 26)
		statusLabel.Position = UDim2.fromOffset(16, 32)
		statusLabel.Size = UDim2.new(1, -120, 0, 22)
		percentLabel.Position = UDim2.new(1, -16, 0, 8)
		percentLabel.Size = UDim2.fromOffset(88, 24)
		track.Position = UDim2.fromOffset(16, 56)
		track.Size = UDim2.new(1, -32, 0, 10)
		hintLabel.Position = UDim2.fromOffset(16, 68)
		hintLabel.Size = UDim2.new(1, -32, 0, 20)
		hintLabel.Visible = true
		percentLabel.Visible = true
		track.Visible = true
		return
	end
	titleLabel.Position = UDim2.fromOffset(24, 28)
	titleLabel.Size = UDim2.new(1, -48, 0, 44)
	statusLabel.Position = UDim2.fromOffset(24, 86)
	statusLabel.Size = UDim2.new(1, -160, 0, 32)
	percentLabel.Position = UDim2.new(1, -24, 0, 86)
	percentLabel.Size = UDim2.fromOffset(112, 32)
	track.Position = UDim2.fromOffset(24, 140)
	track.Size = UDim2.new(1, -48, 0, 22)
	hintLabel.Visible = false
	percentLabel.Visible = true
	track.Visible = true
end

local function render()
	if stopped then
		return
	end
	local bootFinished = readBool("ResourceBootFinished")
	local loading = readBool("ResourceLoading")
	local failed = readBool("ResourceFailed")
	local target = readNumber("ResourceTargetFloor")
	local done = readNumber("ResourceLoadedCount")
	local total = readNumber("ResourceTotalCount")
	local inCombat = activeFloor() > 0
	local layout = ResponsiveUiRules.computeDungeonLoadingLayout(canvas.getMetrics())

	if loading or not failed then
		failureHandled = false
		failureVisible = false
		cancelFailureTimer()
	end

	if bootFinished and loading and target > 0 then
		local dest = destinationName(target)
		local ratio = ResponsiveUiRules.loadingProgress(done, total)
		local indeterminate = total <= 0
		local waiting = (not indeterminate) and ratio >= 1
		applyRect(if inCombat then layout.combatStrip else layout.lobbyPanel)
		layoutInner(inCombat, false)
		titleLabel.Text = Localization.getText(LocalizationKeys.Dungeon_Loading_Title, player, {
			destination = dest,
		})
		if indeterminate then
			statusLabel.Text = Localization.getText(LocalizationKeys.Dungeon_Loading_Preparing, player)
			percentLabel.Text = Localization.getText(LocalizationKeys.Loading_ProgressPct, player, { pct = 0 })
			startIndeterminate()
		else
			stopIndeterminate()
			fill.Size = UDim2.fromScale(ratio, 1)
			local pct = if waiting then 100 else math.min(99, math.floor(ratio * 100 + 0.5))
			percentLabel.Text = Localization.getText(LocalizationKeys.Loading_ProgressPct, player, { pct = pct })
			if waiting then
				statusLabel.Text = Localization.getText(LocalizationKeys.Dungeon_Loading_Waiting, player)
			else
				statusLabel.Text = Localization.getText(LocalizationKeys.Dungeon_Loading_Progress, player, {
					done = math.max(0, math.floor(done)),
					total = math.max(0, math.floor(total)),
				})
			end
		end
		if inCombat then
			hintLabel.Text = Localization.getText(LocalizationKeys.Dungeon_Loading_CombatHint, player)
		end
		panel.Visible = true
		return
	end

	if bootFinished and failed and not loading then
		if not failureHandled then
			failureHandled = true
			failureVisible = true
			cancelFailureTimer()
			local token = failureToken
			failureThread = task.delay(FAILURE_HOLD_SEC, function()
				if stopped or token ~= failureToken then
					return
				end
				failureThread = nil
				failureVisible = false
				hidePanel()
			end)
		end
		if failureVisible then
			applyRect(if inCombat then layout.combatFailure else layout.lobbyFailure)
			layoutInner(inCombat, true)
			if target > 0 then
				titleLabel.Text = destinationName(target)
			else
				titleLabel.Text = Localization.getText(LocalizationKeys.Dungeon_Loading_Failed, player)
			end
			statusLabel.Text = Localization.getText(LocalizationKeys.Dungeon_Loading_Failed, player)
			stopIndeterminate()
			panel.Visible = true
			return
		end
	end

	failureVisible = false
	cancelFailureTimer()
	hidePanel()
end

local function scheduleRender()
	if stopped or queued then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		render()
	end)
end

local function watchAttribute(name: string)
	table.insert(connections, player:GetAttributeChangedSignal(name):Connect(scheduleRender))
end

watchAttribute("ResourceBootFinished")
watchAttribute("ResourceLoading")
watchAttribute("ResourceTargetFloor")
watchAttribute("ResourceLoadedCount")
watchAttribute("ResourceTotalCount")
watchAttribute("ResourceFailed")
watchAttribute("ActiveDungeonFloor")
watchAttribute("TutorialActive")

stopResize = canvas.onResized(function()
	scheduleRender()
end)
stopLocale = Localization.onChanged(function()
	scheduleRender()
end)

local function cleanup()
	if stopped then
		return
	end
	stopped = true
	cancelFailureTimer()
	stopIndeterminate()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if stopResize ~= nil then
		stopResize()
		stopResize = nil
	end
	if stopLocale ~= nil then
		stopLocale()
		stopLocale = nil
	end
	canvas.destroy()
end

table.insert(connections, script.Destroying:Connect(cleanup))
scheduleRender()
