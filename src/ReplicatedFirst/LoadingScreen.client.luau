--!strict
-- First-entry loading overlay. Preloads SFX through SoundPreloader so this script never waits on PlayerScripts.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local localPlayer = Players.LocalPlayer
if localPlayer == nil then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	localPlayer = Players.LocalPlayer
end
localPlayer:SetAttribute("ClientAssetsLoaded", false)

local playerGui = localPlayer:WaitForChild("PlayerGui", 10)
if playerGui == nil or not playerGui:IsA("PlayerGui") then
	localPlayer:SetAttribute("ClientAssetsLoaded", true)
	return
end

local FALLBACK_TITLE = "HUNT & TAME: Wild Beasts"
local FALLBACK_SUBTITLE = "Preparing the hunting grounds..."
local FALLBACK_STAGE_INIT = "Loading game data..."
local WAIT_CHILD_SEC = 10

local function hexColor(hex: string, fallback: Color3): Color3
	local body = hex
	if string.sub(body, 1, 1) == "#" then
		body = string.sub(body, 2)
	end
	if string.match(body, "^%x%x%x%x%x%x$") == nil then
		return fallback
	end
	local r = tonumber(string.sub(body, 1, 2), 16)
	local g = tonumber(string.sub(body, 3, 4), 16)
	local b = tonumber(string.sub(body, 5, 6), 16)
	if r == nil or g == nil or b == nil then
		return fallback
	end
	return Color3.fromRGB(r, g, b)
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "WildHunterLoadingScreen"
screenGui.DisplayOrder = 1000
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.ScreenInsets = Enum.ScreenInsets.None
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

local overlay = Instance.new("CanvasGroup")
overlay.Name = "Overlay"
overlay.BackgroundTransparency = 1
overlay.BorderSizePixel = 0
overlay.Size = UDim2.fromScale(1, 1)
overlay.GroupTransparency = 0
overlay.Parent = screenGui

local backdrop = Instance.new("Frame")
backdrop.Name = "Backdrop"
backdrop.BackgroundColor3 = hexColor("#0B1020", Color3.fromRGB(11, 16, 32))
backdrop.BorderSizePixel = 0
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.Parent = overlay

local backdropGradient = Instance.new("UIGradient")
backdropGradient.Rotation = 90
backdropGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, hexColor("#0B1020", Color3.fromRGB(11, 16, 32))),
	ColorSequenceKeypoint.new(1, hexColor("#162038", Color3.fromRGB(22, 32, 56))),
})
backdropGradient.Parent = backdrop

local backgroundImage = Instance.new("ImageLabel")
backgroundImage.Name = "BackgroundImage"
backgroundImage.BackgroundTransparency = 1
backgroundImage.Size = UDim2.fromScale(1, 1)
backgroundImage.ScaleType = Enum.ScaleType.Crop
backgroundImage.Visible = false
backgroundImage.Parent = overlay

local safeRoot = Instance.new("Frame")
safeRoot.Name = "SafeRoot"
safeRoot.BackgroundTransparency = 1
safeRoot.BorderSizePixel = 0
safeRoot.AnchorPoint = Vector2.new(0.5, 0.5)
safeRoot.Position = UDim2.fromScale(0.5, 0.5)
safeRoot.Size = UDim2.fromScale(1, 1)
safeRoot.Parent = overlay

local canvasScale = Instance.new("UIScale")
canvasScale.Name = "CanvasScale"
canvasScale.Scale = 1
canvasScale.Parent = safeRoot

local panel = Instance.new("Frame")
panel.Name = "ProgressPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromScale(0.72, 0.36)
panel.BackgroundColor3 = hexColor("#141B2D", Color3.fromRGB(20, 27, 45))
panel.BorderSizePixel = 0
panel.Parent = safeRoot

local panelConstraint = Instance.new("UISizeConstraint")
panelConstraint.MaxSize = Vector2.new(960, 360)
panelConstraint.MinSize = Vector2.new(280, 180)
panelConstraint.Parent = panel

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 22)
panelCorner.Parent = panel

local panelStroke = Instance.new("UIStroke")
panelStroke.Color = hexColor("#090D16", Color3.fromRGB(9, 13, 22))
panelStroke.Thickness = 3
panelStroke.Parent = panel

local panelGradient = Instance.new("UIGradient")
panelGradient.Rotation = 90
panelGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, hexColor("#1D2842", Color3.fromRGB(29, 40, 66))),
	ColorSequenceKeypoint.new(1, hexColor("#141B2D", Color3.fromRGB(20, 27, 45))),
})
panelGradient.Parent = panel

local logoImage = Instance.new("ImageLabel")
logoImage.Name = "LogoImage"
logoImage.BackgroundTransparency = 1
logoImage.AnchorPoint = Vector2.new(0.5, 0)
logoImage.Position = UDim2.new(0.5, 0, 0.06, 0)
logoImage.Size = UDim2.fromScale(0.42, 0.22)
logoImage.ScaleType = Enum.ScaleType.Fit
logoImage.Visible = false
logoImage.Parent = panel

local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "Title"
titleLabel.BackgroundTransparency = 1
titleLabel.AnchorPoint = Vector2.new(0.5, 0)
titleLabel.Position = UDim2.new(0.5, 0, 0.08, 0)
titleLabel.Size = UDim2.fromScale(0.9, 0.18)
titleLabel.Font = Enum.Font.GothamBold
titleLabel.Text = FALLBACK_TITLE
titleLabel.TextColor3 = hexColor("#F8FAFC", Color3.fromRGB(248, 250, 252))
titleLabel.TextScaled = true
titleLabel.AutoLocalize = false
titleLabel.Parent = panel

local titleConstraint = Instance.new("UITextSizeConstraint")
titleConstraint.MinTextSize = 18
titleConstraint.MaxTextSize = 40
titleConstraint.Parent = titleLabel

local subtitleLabel = Instance.new("TextLabel")
subtitleLabel.Name = "Subtitle"
subtitleLabel.BackgroundTransparency = 1
subtitleLabel.AnchorPoint = Vector2.new(0.5, 0)
subtitleLabel.Position = UDim2.new(0.5, 0, 0.28, 0)
subtitleLabel.Size = UDim2.fromScale(0.88, 0.12)
subtitleLabel.Font = Enum.Font.Gotham
subtitleLabel.Text = FALLBACK_SUBTITLE
subtitleLabel.TextColor3 = hexColor("#94A3B8", Color3.fromRGB(148, 163, 184))
subtitleLabel.TextScaled = true
subtitleLabel.AutoLocalize = false
subtitleLabel.Parent = panel

local subtitleConstraint = Instance.new("UITextSizeConstraint")
subtitleConstraint.MinTextSize = 14
subtitleConstraint.MaxTextSize = 24
subtitleConstraint.Parent = subtitleLabel

local track = Instance.new("Frame")
track.Name = "ProgressTrack"
track.AnchorPoint = Vector2.new(0.5, 0.5)
track.Position = UDim2.fromScale(0.5, 0.58)
track.Size = UDim2.fromScale(0.84, 0.1)
track.BackgroundColor3 = hexColor("#0F172A", Color3.fromRGB(15, 23, 42))
track.BorderSizePixel = 0
track.Parent = panel

local trackCorner = Instance.new("UICorner")
trackCorner.CornerRadius = UDim.new(1, 0)
trackCorner.Parent = track

local fill = Instance.new("Frame")
fill.Name = "ProgressFill"
fill.BackgroundColor3 = hexColor("#FFB800", Color3.fromRGB(255, 184, 0))
fill.BorderSizePixel = 0
fill.Size = UDim2.fromScale(0, 1)
fill.Parent = track

local fillCorner = Instance.new("UICorner")
fillCorner.CornerRadius = UDim.new(1, 0)
fillCorner.Parent = fill

local fillGradient = Instance.new("UIGradient")
fillGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, hexColor("#FFB800", Color3.fromRGB(255, 184, 0))),
	ColorSequenceKeypoint.new(1, hexColor("#06B6D4", Color3.fromRGB(6, 182, 212))),
})
fillGradient.Parent = fill

local progressPct = Instance.new("TextLabel")
progressPct.Name = "ProgressPct"
progressPct.BackgroundTransparency = 1
progressPct.AnchorPoint = Vector2.new(0.5, 0)
progressPct.Position = UDim2.new(0.5, 0, 0.68, 0)
progressPct.Size = UDim2.fromScale(0.4, 0.12)
progressPct.Font = Enum.Font.GothamBold
progressPct.Text = "0%"
progressPct.TextColor3 = hexColor("#F8FAFC", Color3.fromRGB(248, 250, 252))
progressPct.TextScaled = true
progressPct.AutoLocalize = false
progressPct.Parent = panel

local pctConstraint = Instance.new("UITextSizeConstraint")
pctConstraint.MinTextSize = 14
pctConstraint.MaxTextSize = 28
pctConstraint.Parent = progressPct

local stageLabel = Instance.new("TextLabel")
stageLabel.Name = "StageLabel"
stageLabel.BackgroundTransparency = 1
stageLabel.AnchorPoint = Vector2.new(0.5, 1)
stageLabel.Position = UDim2.new(0.5, 0, 0.94, 0)
stageLabel.Size = UDim2.fromScale(0.88, 0.12)
stageLabel.Font = Enum.Font.Gotham
stageLabel.Text = FALLBACK_STAGE_INIT
stageLabel.TextColor3 = hexColor("#94A3B8", Color3.fromRGB(148, 163, 184))
stageLabel.TextScaled = true
stageLabel.AutoLocalize = false
stageLabel.Parent = panel

local stageConstraint = Instance.new("UITextSizeConstraint")
stageConstraint.MinTextSize = 12
stageConstraint.MaxTextSize = 22
stageConstraint.Parent = stageLabel

local startedAt = os.clock()
local timeoutSec = 12
local minDisplaySec = 0.6
local fadeOutSec = 0.4
local batchSize = 6
local audioDone = 0
local audioTotal = 0
local animDone = 0
local animTotal = 0
local uiDone = 0
local uiTotal = 0

local Localization: any = nil
local LocalizationKeys: any = nil
local LoadingScreenConfig: any = nil
local PreloadRules: any = nil
local SoundPreloader: any = nil
local UiAssetPreloader: any = nil
local ResponsiveUiRules: any = nil
local AnimationContractRules: any = nil

local function remainingSec(): number
	return timeoutSec - (os.clock() - startedAt)
end

local function isTimedOut(): boolean
	if PreloadRules ~= nil then
		return PreloadRules.isTimedOut(os.clock() - startedAt, timeoutSec)
	end
	return remainingSec() <= 0
end

local function waitForChild(parent: Instance, name: string): Instance?
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		return existing
	end
	local left = remainingSec()
	if left <= 0 then
		return parent:FindFirstChild(name)
	end
	return parent:WaitForChild(name, math.min(WAIT_CHILD_SEC, left))
end

local function localized(key: string?, fallback: string, args: { [string]: string | number }?): string
	if Localization ~= nil and type(key) == "string" then
		local ok, text = pcall(function()
			return Localization.getText(key, nil, args)
		end)
		if ok and type(text) == "string" and text ~= "" and text ~= key then
			return text
		end
	end
	if args ~= nil then
		local replaced = fallback
		for name, value in args do
			replaced = string.gsub(replaced, "{" .. name .. "}", tostring(value))
		end
		return replaced
	end
	return fallback
end

local function applyProgress()
	local snapshot
	if PreloadRules ~= nil then
		snapshot = PreloadRules.computeProgress(audioDone, audioTotal, animDone, animTotal, uiDone, uiTotal)
	else
		snapshot = {
			ratio = 0,
			percent = 0,
			stage = "Init",
		}
	end
	fill.Size = UDim2.fromScale(snapshot.ratio, 1)
	local pctKey = if LocalizationKeys ~= nil then LocalizationKeys.Loading_ProgressPct else nil
	progressPct.Text = localized(pctKey, "{pct}%", { pct = snapshot.percent })

	local stageText = FALLBACK_STAGE_INIT
	if snapshot.stage == "Audio" then
		local key = if LocalizationKeys ~= nil then LocalizationKeys.Loading_Stage_Audio else nil
		stageText = localized(key, "Loading sound effects ({done}/{total})...", {
			done = audioDone,
			total = audioTotal,
		})
	elseif snapshot.stage == "Ui" then
		local key = if LocalizationKeys ~= nil then LocalizationKeys.Loading_Stage_Ui else nil
		stageText = localized(key, "Loading UI assets ({done}/{total})...", {
			done = uiDone,
			total = uiTotal,
		})
	elseif snapshot.stage == "Animations" then
		local key = if LocalizationKeys ~= nil then LocalizationKeys.Loading_Stage_Animations else nil
		stageText = localized(key, "Loading combat animations ({done}/{total})...", {
			done = animDone,
			total = animTotal,
		})
	elseif snapshot.stage == "Ready" then
		local key = if LocalizationKeys ~= nil then LocalizationKeys.Loading_Stage_Ready else nil
		stageText = localized(key, "Entering the hunting grounds!")
	else
		local key = if LocalizationKeys ~= nil then LocalizationKeys.Loading_Stage_Init else nil
		stageText = localized(key, FALLBACK_STAGE_INIT)
	end
	stageLabel.Text = stageText
end

local function applyLocalizedChrome()
	local titleKey = if LocalizationKeys ~= nil then LocalizationKeys.Loading_Title else nil
	local subtitleKey = if LocalizationKeys ~= nil then LocalizationKeys.Loading_Subtitle else nil
	titleLabel.Text = localized(titleKey, FALLBACK_TITLE)
	subtitleLabel.Text = localized(subtitleKey, FALLBACK_SUBTITLE)
	applyProgress()
end

local function applyCanvasScale()
	if ResponsiveUiRules == nil then
		return
	end
	local width = screenGui.AbsoluteSize.X
	local height = screenGui.AbsoluteSize.Y
	if width <= 0 or height <= 0 then
		local camera = Workspace.CurrentCamera
		if camera ~= nil then
			width = camera.ViewportSize.X
			height = camera.ViewportSize.Y
		end
	end
	local metrics = ResponsiveUiRules.computeCanvas(width, height)
	canvasScale.Scale = metrics.scale
	safeRoot.Size = UDim2.fromOffset(metrics.virtualWidth, metrics.virtualHeight)
	panel.Size =
		UDim2.fromOffset(math.min(960, metrics.virtualWidth * 0.72), math.min(360, metrics.virtualHeight * 0.36))
end

local function waitUntilLoaded()
	if game:IsLoaded() then
		return
	end
	local loaded = false
	local connection = game.Loaded:Connect(function()
		loaded = true
	end)
	while not loaded and not game:IsLoaded() and not isTimedOut() do
		task.wait(0.05)
	end
	connection:Disconnect()
end

local function collectAnimations(): { Animation }
	local found: { Animation } = {}
	local folder = ReplicatedStorage:FindFirstChild("Animations")
	if folder == nil then
		folder = waitForChild(ReplicatedStorage, "Animations")
	end
	if folder == nil then
		return found
	end
	for _, descendant in folder:GetDescendants() do
		if descendant:IsA("Animation") then
			local animationId = descendant.AnimationId
			local valid = animationId ~= "" and animationId ~= "0"
			if AnimationContractRules ~= nil then
				valid = AnimationContractRules.isValidAnimationId(animationId)
			end
			if valid then
				table.insert(found, descendant)
			end
		end
	end
	return found
end

local function preloadAnimations(animations: { Animation })
	animTotal = #animations
	animDone = 0
	applyProgress()
	if animTotal <= 0 then
		return
	end
	local ids: { string } = {}
	for index = 1, animTotal do
		ids[index] = tostring(index)
	end
	local batches = if PreloadRules ~= nil then PreloadRules.chunkIds(ids, batchSize) else { ids }
	local cursor = 1
	for _, batchIds in batches do
		if isTimedOut() then
			break
		end
		local instances: { Instance } = {}
		for _ = 1, #batchIds do
			local animation = animations[cursor]
			cursor += 1
			if animation ~= nil then
				table.insert(instances, animation)
			end
		end
		if #instances > 0 then
			local finished = false
			task.spawn(function()
				pcall(function()
					ContentProvider:PreloadAsync(instances)
				end)
				finished = true
			end)
			while not finished and not isTimedOut() do
				task.wait(0.05)
			end
		end
		animDone = math.min(animTotal, animDone + #batchIds)
		applyProgress()
	end
end

pcall(function()
	waitUntilLoaded()

	local core = waitForChild(ReplicatedStorage, "Core")
	local shared = waitForChild(ReplicatedStorage, "Shared")
	if core ~= nil then
		local localizationModule = waitForChild(core, "Localization")
		local keysModule = waitForChild(core, "LocalizationKeys")
		local preloaderModule = waitForChild(core, "SoundPreloader")
		local uiPreloaderModule = waitForChild(core, "UiAssetPreloader")
		if localizationModule ~= nil then
			local ok, loaded = pcall(require, localizationModule)
			if ok then
				Localization = loaded
			end
		end
		if keysModule ~= nil then
			local ok, loaded = pcall(require, keysModule)
			if ok then
				LocalizationKeys = loaded
			end
		end
		if preloaderModule ~= nil then
			local ok, loaded = pcall(require, preloaderModule)
			if ok then
				SoundPreloader = loaded
			end
		end
		if uiPreloaderModule ~= nil then
			local ok, loaded = pcall(require, uiPreloaderModule)
			if ok then
				UiAssetPreloader = loaded
			end
		end
	end
	if shared ~= nil then
		local configFolder = waitForChild(shared, "Config")
		local rulesFolder = waitForChild(shared, "Rules")
		if configFolder ~= nil then
			local configModule = waitForChild(configFolder, "LoadingScreenConfig")
			if configModule ~= nil then
				local ok, loaded = pcall(require, configModule)
				if ok and type(loaded) == "table" then
					LoadingScreenConfig = loaded
					if type(loaded.TIMEOUT_SEC) == "number" then
						timeoutSec = loaded.TIMEOUT_SEC
					end
					if type(loaded.MIN_DISPLAY_SEC) == "number" then
						minDisplaySec = loaded.MIN_DISPLAY_SEC
					end
					if type(loaded.FADE_OUT_SEC) == "number" then
						fadeOutSec = loaded.FADE_OUT_SEC
					end
					if type(loaded.BATCH_SIZE) == "number" then
						batchSize = loaded.BATCH_SIZE
					end
					if type(loaded.DISPLAY_ORDER) == "number" then
						screenGui.DisplayOrder = loaded.DISPLAY_ORDER
					end
					if type(loaded.BACKGROUND_IMAGE_ID) == "string" and loaded.BACKGROUND_IMAGE_ID ~= "" then
						backgroundImage.Image = loaded.BACKGROUND_IMAGE_ID
						backgroundImage.Visible = true
					end
					if type(loaded.LOGO_IMAGE_ID) == "string" and loaded.LOGO_IMAGE_ID ~= "" then
						logoImage.Image = loaded.LOGO_IMAGE_ID
						logoImage.Visible = true
						titleLabel.Visible = false
					end
				end
			end
		end
		if rulesFolder ~= nil then
			local preloadModule = waitForChild(rulesFolder, "PreloadRules")
			local responsiveModule = waitForChild(rulesFolder, "ResponsiveUiRules")
			local animationModule = waitForChild(rulesFolder, "AnimationContractRules")
			if preloadModule ~= nil then
				local ok, loaded = pcall(require, preloadModule)
				if ok then
					PreloadRules = loaded
				end
			end
			if responsiveModule ~= nil then
				local ok, loaded = pcall(require, responsiveModule)
				if ok then
					ResponsiveUiRules = loaded
					applyCanvasScale()
					screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyCanvasScale)
				end
			end
			if animationModule ~= nil then
				local ok, loaded = pcall(require, animationModule)
				if ok then
					AnimationContractRules = loaded
				end
			end
		end
	end

	applyLocalizedChrome()
	if Localization ~= nil and type(Localization.onChanged) == "function" then
		Localization.onChanged(applyLocalizedChrome)
	end

	if UiAssetPreloader ~= nil and type(UiAssetPreloader.collectAllAssetIds) == "function" then
		local ok, ids = pcall(UiAssetPreloader.collectAllAssetIds)
		if ok and type(ids) == "table" then
			uiTotal = #ids
		end
	end

	if SoundPreloader ~= nil then
		SoundPreloader.preloadAllAsync(function(done: number, total: number)
			audioDone = done
			audioTotal = total
			applyProgress()
		end, timeoutSec, batchSize)
	end

	if UiAssetPreloader ~= nil and not isTimedOut() then
		UiAssetPreloader.preloadAllAsync(function(done: number, total: number)
			uiDone = done
			uiTotal = total
			applyProgress()
		end, timeoutSec, batchSize)
	end

	local shouldPreloadAnims = true
	if LoadingScreenConfig ~= nil and LoadingScreenConfig.PRELOAD_ANIMATIONS == false then
		shouldPreloadAnims = false
	end
	if shouldPreloadAnims and not isTimedOut() then
		preloadAnimations(collectAnimations())
	end
end)

while os.clock() - startedAt < minDisplaySec and not isTimedOut() do
	task.wait(0.05)
end

audioDone = math.max(audioDone, audioTotal)
uiDone = math.max(uiDone, uiTotal)
animDone = math.max(animDone, animTotal)
applyProgress()
localPlayer:SetAttribute("ClientAssetsLoaded", true)

local fadeStartedAt = os.clock()
while true do
	local alpha = 0
	if PreloadRules ~= nil then
		alpha = PreloadRules.computeFadeAlpha(os.clock() - fadeStartedAt, fadeOutSec)
	else
		local elapsed = os.clock() - fadeStartedAt
		if fadeOutSec > 0 and elapsed < fadeOutSec then
			alpha = 1 - (elapsed / fadeOutSec)
		end
	end
	overlay.GroupTransparency = 1 - alpha
	if alpha <= 0 then
		break
	end
	RunService.RenderStepped:Wait()
end

screenGui:Destroy()
