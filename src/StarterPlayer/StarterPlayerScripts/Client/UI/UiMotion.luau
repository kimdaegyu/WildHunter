--!strict
-- Client UI motion adapter: modal blur, elastic pop-in, scale punches, and sheen sweeps.
-- Pure timing/refcount decisions live in UiMotionRules. This module owns Roblox tweens.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local UiMotionRules = require(ReplicatedStorage.Shared.Rules.UiMotionRules)
local ClientSettingsStore = require(script.Parent.Parent.Systems.ClientSettingsStore)
local SoundManager = require(script.Parent.Parent.Systems.SoundManager)

local UiMotion = {}

export type SheenHandle = {
	trigger: (self: SheenHandle) -> (),
	destroy: (self: SheenHandle) -> (),
}

local BLUR_NAME = "WildHunterModalBlur"
local MOTION_SCALE_NAME = "MotionScale"
local REDUCED_OPEN_SEC = 0.12

local ledger = UiMotionRules.createBlurLedger()
local blurEffect: BlurEffect? = nil
local blurTween: Tween? = nil
local blurCompleted: RBXScriptConnection? = nil
local settingsWatchStarted = false
local hoverSfxAt: number? = nil
local openTokens: { [GuiObject]: number } = {}
local windowDestroyConns: { [GuiObject]: RBXScriptConnection } = {}
local modalTweens: { [UIScale]: Tween } = {}

local function reducedVfx(): boolean
	return ClientSettingsStore.get().reducedVfx == true
end

local function ensureBlur(): BlurEffect
	local existing = blurEffect
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local found = Lighting:FindFirstChild(BLUR_NAME)
	if found ~= nil and found:IsA("BlurEffect") then
		blurEffect = found
		return found
	end
	local created = Instance.new("BlurEffect")
	created.Name = BLUR_NAME
	created.Enabled = false
	created.Size = 0
	created.Parent = Lighting
	blurEffect = created
	return created
end

local function cancelBlurTween()
	local completed = blurCompleted
	local tween = blurTween
	blurCompleted = nil
	blurTween = nil
	if completed ~= nil then
		completed:Disconnect()
	end
	if tween ~= nil then
		tween:Cancel()
	end
end

local function applyBlurTarget()
	local blur = ensureBlur()
	local target = UiMotionRules.computeBlurTarget(ledger, reducedVfx())
	cancelBlurTween()
	if target > 0 then
		blur.Enabled = true
		local tween = TweenService:Create(
			blur,
			TweenInfo.new(UIThemeTokens.MOTION.blurInSec, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = target }
		)
		blurTween = tween
		blurCompleted = tween.Completed:Connect(function()
			if blurTween ~= tween then
				return
			end
			blurTween = nil
			if blurCompleted ~= nil then
				blurCompleted:Disconnect()
				blurCompleted = nil
			end
		end)
		tween:Play()
		return
	end

	local tween = TweenService:Create(
		blur,
		TweenInfo.new(UIThemeTokens.MOTION.blurOutSec, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Size = 0 }
	)
	blurTween = tween
	blurCompleted = tween.Completed:Connect(function(playbackState: Enum.PlaybackState)
		if blurTween ~= tween then
			return
		end
		blurTween = nil
		if blurCompleted ~= nil then
			blurCompleted:Disconnect()
			blurCompleted = nil
		end
		if playbackState == Enum.PlaybackState.Completed then
			blur.Size = 0
			blur.Enabled = false
		end
	end)
	tween:Play()
end

local function ensureSettingsWatch()
	if settingsWatchStarted then
		return
	end
	settingsWatchStarted = true
	ClientSettingsStore.onChanged(function()
		applyBlurTarget()
	end)
end

local function bumpToken(window: GuiObject): number
	local nextToken = (openTokens[window] or 0) + 1
	openTokens[window] = nextToken
	if windowDestroyConns[window] == nil then
		windowDestroyConns[window] = window.Destroying:Connect(function()
			openTokens[window] = nil
			local conn = windowDestroyConns[window]
			windowDestroyConns[window] = nil
			if conn ~= nil then
				conn:Disconnect()
			end
		end)
	end
	return nextToken
end

local function cancelModalTween(scale: UIScale)
	local tween = modalTweens[scale]
	modalTweens[scale] = nil
	if tween ~= nil then
		tween:Cancel()
	end
end

local function ensureMotionScale(window: GuiObject, scaleNode: UIScale?): UIScale
	if scaleNode ~= nil and scaleNode.Parent ~= nil then
		return scaleNode
	end
	local existing = window:FindFirstChild(MOTION_SCALE_NAME)
	if existing ~= nil and existing:IsA("UIScale") then
		return existing
	end
	local created = Instance.new("UIScale")
	created.Name = MOTION_SCALE_NAME
	created.Scale = 1
	created.Parent = window
	return created
end

function UiMotion.setBlurOwner(ownerId: string, active: boolean): ()
	ensureSettingsWatch()
	UiMotionRules.setBlurOwner(ledger, ownerId, active)
	applyBlurTarget()
end

function UiMotion.clearAllBlur(): ()
	ensureSettingsWatch()
	UiMotionRules.clearBlurLedger(ledger)
	applyBlurTarget()
end

function UiMotion.tweenScale(target: UIScale, goalScale: number, duration: number, easing: Enum.EasingStyle?): Tween
	local style = if easing ~= nil then easing else Enum.EasingStyle.Quad
	local tween = TweenService:Create(target, TweenInfo.new(duration, style, Enum.EasingDirection.Out), {
		Scale = goalScale,
	})
	tween:Play()
	return tween
end

function UiMotion.playModalOpen(window: GuiObject, scaleNode: UIScale?): UIScale
	local scale = ensureMotionScale(window, scaleNode)
	bumpToken(window)
	cancelModalTween(scale)
	local reduced = reducedVfx()
	scale.Scale = UIThemeTokens.MOTION.modalOpenScale
	local duration = if reduced then REDUCED_OPEN_SEC else UIThemeTokens.MOTION.modalOpenSec
	local style = if reduced then Enum.EasingStyle.Quad else Enum.EasingStyle.Back
	modalTweens[scale] = UiMotion.tweenScale(scale, 1, duration, style)
	return scale
end

function UiMotion.playModalClose(window: GuiObject, scaleNode: UIScale?, onComplete: (() -> ())?): UIScale
	local scale = ensureMotionScale(window, scaleNode)
	local token = bumpToken(window)
	cancelModalTween(scale)
	local tween = TweenService:Create(
		scale,
		TweenInfo.new(UIThemeTokens.MOTION.modalCloseSec, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Scale = UIThemeTokens.MOTION.modalCloseScale }
	)
	local completed: RBXScriptConnection? = nil
	completed = tween.Completed:Connect(function()
		if completed ~= nil then
			completed:Disconnect()
			completed = nil
		end
		if modalTweens[scale] == tween then
			modalTweens[scale] = nil
		end
		if openTokens[window] ~= token then
			return
		end
		if onComplete ~= nil then
			onComplete()
		end
	end)
	modalTweens[scale] = tween
	tween:Play()
	return scale
end

function UiMotion.createSheenOverlay(parent: GuiObject, cornerRadius: number?): SheenHandle
	local host = Instance.new("Frame")
	host.Name = "SheenHost"
	host.BackgroundTransparency = 1
	host.BorderSizePixel = 0
	host.Size = UDim2.fromScale(1, 1)
	host.Active = false
	host.Selectable = false
	host.ClipsDescendants = true
	host.ZIndex = parent.ZIndex
	host.Parent = parent
	if cornerRadius ~= nil and cornerRadius == cornerRadius and cornerRadius > 0 then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, cornerRadius)
		corner.Parent = host
	end

	local bar = Instance.new("Frame")
	bar.Name = "SheenBar"
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.BackgroundColor3 = Color3.new(1, 1, 1)
	bar.BackgroundTransparency = 0.35
	bar.BorderSizePixel = 0
	bar.Size = UDim2.new(0.22, 0, 1.8, 0)
	bar.Position = UDim2.fromScale(-0.4, 0.5)
	bar.Rotation = 25
	bar.Active = false
	bar.Selectable = false
	bar.ZIndex = host.ZIndex
	bar.Parent = host

	local fade = Instance.new("UIGradient")
	fade.Name = "SheenGradient"
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.45, 0.15),
		NumberSequenceKeypoint.new(0.55, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = bar

	local lastTriggeredAt: number? = nil
	local sheenTween: Tween? = nil
	local destroyed = false

	local handle: SheenHandle
	handle = {
		trigger = function(_self: SheenHandle)
			if destroyed or reducedVfx() then
				return
			end
			local nowSec = os.clock()
			if not UiMotionRules.canTriggerCooldown(lastTriggeredAt, nowSec, UIThemeTokens.MOTION.sheenCooldownSec) then
				return
			end
			lastTriggeredAt = nowSec
			if sheenTween ~= nil then
				sheenTween:Cancel()
				sheenTween = nil
			end
			bar.Position = UDim2.fromScale(-0.4, 0.5)
			local tween = TweenService:Create(
				bar,
				TweenInfo.new(UIThemeTokens.MOTION.sheenDurationSec, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Position = UDim2.fromScale(1.4, 0.5) }
			)
			sheenTween = tween
			tween:Play()
		end,
		destroy = function(_self: SheenHandle)
			if destroyed then
				return
			end
			destroyed = true
			if sheenTween ~= nil then
				sheenTween:Cancel()
				sheenTween = nil
			end
			if host.Parent ~= nil then
				host:Destroy()
			end
		end,
	}
	return handle
end

function UiMotion.tryPlayHoverSfx(): ()
	local nowSec = os.clock()
	if not UiMotionRules.canTriggerCooldown(hoverSfxAt, nowSec, UIThemeTokens.MOTION.hoverSfxCooldownSec) then
		return
	end
	hoverSfxAt = nowSec
	SoundManager.playCue("UiHover")
end

return UiMotion
