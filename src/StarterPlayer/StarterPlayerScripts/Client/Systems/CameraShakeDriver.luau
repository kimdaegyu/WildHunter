--!strict
-- Single owner of Humanoid.CameraOffset and momentary impact FOV punch.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CombatFeelRules = require(ReplicatedStorage.Shared.Rules.CombatFeelRules)
local ClientSettingsStore = require(script.Parent.ClientSettingsStore)

local CameraShakeDriver = {}

local activeShake: CombatFeelRules.ActiveShake? = nil
local activeFovPunch: CombatFeelRules.ActiveFovPunch? = nil
local appliedFovDelta = 0
local lastCamera: Camera? = nil
local lastHumanoid: Humanoid? = nil
local wasShaking = false
local stopSettingsWatch: (() -> ())? = nil

local function clearOffset(humanoid: Humanoid?)
	if humanoid ~= nil and humanoid.Parent ~= nil then
		humanoid.CameraOffset = Vector3.zero
	end
end

local function clearFovPunch()
	local camera = lastCamera or Workspace.CurrentCamera
	if camera ~= nil and math.abs(appliedFovDelta) > 1e-4 then
		camera.FieldOfView = math.clamp(camera.FieldOfView - appliedFovDelta, 50, 90)
	end
	appliedFovDelta = 0
	activeFovPunch = nil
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

-- Momentary FOV zoom-in punch on heavy impacts. Respects cameraShake and reducedVfx.
function CameraShakeDriver.triggerFovPunch(preset: CombatFeelRules.CameraShakePreset | string?)
	local settings = ClientSettingsStore.get()
	local impulse = CombatFeelRules.getFovPunchForPreset(preset, settings.cameraShake, settings.reducedVfx)
	activeFovPunch = CombatFeelRules.mergeFovPunch(activeFovPunch, impulse)
end

-- Custom momentary FOV zoom pulse (e.g. full-charge focus burst). Respects cameraShake and reducedVfx.
function CameraShakeDriver.triggerFovImpulse(deltaDeg: number, durationSec: number)
	local settings = ClientSettingsStore.get()
	local impulse =
		CombatFeelRules.makeFovPunchImpulse(deltaDeg, durationSec, settings.cameraShake, settings.reducedVfx)
	activeFovPunch = CombatFeelRules.mergeFovPunch(activeFovPunch, impulse)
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

	local camera = Workspace.CurrentCamera
	if camera ~= lastCamera then
		appliedFovDelta = 0
		lastCamera = camera
	end
	local nextPunch, fovDelta = CombatFeelRules.stepFovPunch(activeFovPunch, dt)
	activeFovPunch = nextPunch
	if camera ~= nil and (activeFovPunch ~= nil or math.abs(appliedFovDelta) > 1e-4) then
		local baseFov = camera.FieldOfView - appliedFovDelta
		camera.FieldOfView = math.clamp(baseFov + fovDelta, 50, 90)
		appliedFovDelta = fovDelta
	end
end

function CameraShakeDriver.reset(humanoid: Humanoid?)
	activeShake = nil
	clearFovPunch()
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
	lastCamera = nil
end

stopSettingsWatch = ClientSettingsStore.onChanged(function(nextSettings)
	if nextSettings.cameraShake == false then
		CameraShakeDriver.reset(lastHumanoid)
	end
end)

return CameraShakeDriver
