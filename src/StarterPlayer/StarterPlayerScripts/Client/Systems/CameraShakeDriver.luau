--!strict
-- Single owner of Humanoid.CameraOffset. Combat hits and boss feedback share one damped shake.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatFeelRules = require(ReplicatedStorage.Shared.Rules.CombatFeelRules)
local ClientSettingsStore = require(script.Parent.ClientSettingsStore)

local CameraShakeDriver = {}

local activeShake: CombatFeelRules.ActiveShake? = nil
local lastHumanoid: Humanoid? = nil
local wasShaking = false
local stopSettingsWatch: (() -> ())? = nil

local function clearOffset(humanoid: Humanoid?)
	if humanoid ~= nil and humanoid.Parent ~= nil then
		humanoid.CameraOffset = Vector3.zero
	end
end

function CameraShakeDriver.trigger(event: CombatFeelRules.FeedbackEvent)
	local settings = ClientSettingsStore.get()
	local impulse = CombatFeelRules.getShakeImpulse(event, settings.cameraShake, settings.reducedVfx)
	activeShake = CombatFeelRules.mergeShake(activeShake, impulse)
end

-- Data-driven preset (e.g. per-move CameraShakePreset). Respects cameraShake and reducedVfx.
function CameraShakeDriver.triggerPreset(preset: CombatFeelRules.CameraShakePreset | string?)
	local settings = ClientSettingsStore.get()
	local impulse = CombatFeelRules.getShakeForPreset(preset, settings.cameraShake, settings.reducedVfx)
	activeShake = CombatFeelRules.mergeShake(activeShake, impulse)
end

function CameraShakeDriver.step(dt: number, humanoid: Humanoid?)
	if humanoid ~= nil and humanoid ~= lastHumanoid then
		if wasShaking then
			clearOffset(lastHumanoid)
		end
		lastHumanoid = humanoid
	end
	local nextShake, offset = CombatFeelRules.stepShake(activeShake, dt)
	activeShake = nextShake
	if humanoid ~= nil then
		if activeShake ~= nil then
			if humanoid.Parent ~= nil then
				humanoid.CameraOffset = Vector3.new(offset, offset * 0.45, 0)
			end
			wasShaking = true
		elseif wasShaking then
			clearOffset(humanoid)
			wasShaking = false
		end
	end
end

function CameraShakeDriver.reset(humanoid: Humanoid?)
	activeShake = nil
	clearOffset(lastHumanoid)
	if humanoid ~= lastHumanoid then
		clearOffset(humanoid)
	end
	wasShaking = false
end

function CameraShakeDriver.cleanup()
	if stopSettingsWatch ~= nil then
		stopSettingsWatch()
		stopSettingsWatch = nil
	end
	CameraShakeDriver.reset(nil)
	lastHumanoid = nil
end

stopSettingsWatch = ClientSettingsStore.onChanged(function(nextSettings)
	if nextSettings.cameraShake == false then
		CameraShakeDriver.reset(lastHumanoid)
	end
end)

return CameraShakeDriver
