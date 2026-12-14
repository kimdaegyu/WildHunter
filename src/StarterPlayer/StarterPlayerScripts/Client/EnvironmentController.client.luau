--!strict
-- Client Lighting/Atmosphere presets keyed by DungeonStateSync.activeFloor.
-- Tweens biome changes and disables SunRays when Reduced VFX is on.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local EnvironmentRules = require(ReplicatedStorage.Shared.Rules.EnvironmentRules)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)

local TWEEN_INFO = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ATMOSPHERE_NAME = "WildHunterAtmosphere"
local SUN_RAYS_NAME = "WildHunterSunRays"

local connections: { RBXScriptConnection } = {}
local activeTweens: { Tween } = {}
local cleaned = false
local currentBiomeId: EnvironmentRules.BiomeId? = nil
local atmosphere: Atmosphere
local sunRays: SunRaysEffect

local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local function rgb(color: EnvironmentRules.ColorRgb): Color3
	return Color3.fromRGB(color.r, color.g, color.b)
end

local function ensureAtmosphere(): Atmosphere
	local existing = Lighting:FindFirstChild(ATMOSPHERE_NAME)
	if existing ~= nil and existing:IsA("Atmosphere") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local created = Instance.new("Atmosphere")
	created.Name = ATMOSPHERE_NAME
	created.Parent = Lighting
	return created
end

local function ensureSunRays(): SunRaysEffect
	local existing = Lighting:FindFirstChild(SUN_RAYS_NAME)
	if existing ~= nil and existing:IsA("SunRaysEffect") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local created = Instance.new("SunRaysEffect")
	created.Name = SUN_RAYS_NAME
	created.Parent = Lighting
	return created
end

atmosphere = ensureAtmosphere()
sunRays = ensureSunRays()

local function cancelTweens()
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)
end

local function playTween(instance: Instance, goals: { [string]: any })
	local tween = TweenService:Create(instance, TWEEN_INFO, goals)
	table.insert(activeTweens, tween)
	tween:Play()
end

local function applySunRaysEnabled()
	sunRays.Enabled = not ClientSettingsStore.get().reducedVfx
end

local function applyPreset(activeFloor: number?, animate: boolean)
	local preset = EnvironmentRules.getAtmospherePreset(activeFloor)
	if currentBiomeId == preset.biomeId and animate then
		applySunRaysEnabled()
		return
	end
	currentBiomeId = preset.biomeId
	cancelTweens()
	local lightingGoals = {
		ClockTime = preset.clockTime,
		Brightness = preset.brightness,
		Ambient = rgb(preset.ambient),
		OutdoorAmbient = rgb(preset.outdoorAmbient),
	}
	local atmosphereGoals = {
		Density = preset.density,
		Offset = preset.offset,
		Color = rgb(preset.color),
		Decay = rgb(preset.decay),
		Glare = preset.glare,
		Haze = preset.haze,
	}
	local sunGoals = {
		Intensity = preset.sunRaysIntensity,
		Spread = preset.sunRaysSpread,
	}
	if animate then
		playTween(Lighting, lightingGoals)
		playTween(atmosphere, atmosphereGoals)
		playTween(sunRays, sunGoals)
	else
		Lighting.ClockTime = preset.clockTime
		Lighting.Brightness = preset.brightness
		Lighting.Ambient = rgb(preset.ambient)
		Lighting.OutdoorAmbient = rgb(preset.outdoorAmbient)
		atmosphere.Density = preset.density
		atmosphere.Offset = preset.offset
		atmosphere.Color = rgb(preset.color)
		atmosphere.Decay = rgb(preset.decay)
		atmosphere.Glare = preset.glare
		atmosphere.Haze = preset.haze
		sunRays.Intensity = preset.sunRaysIntensity
		sunRays.Spread = preset.sunRaysSpread
	end
	applySunRaysEnabled()
end

local function onDungeonSync(payload: any)
	local activeFloor: number? = nil
	if type(payload) == "table" and type(payload.activeFloor) == "number" then
		activeFloor = payload.activeFloor
	end
	applyPreset(activeFloor, true)
end

local stopSettings: (() -> ())? = nil

local function cleanup()
	if cleaned then
		return
	end
	cleaned = true
	cancelTweens()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if stopSettings ~= nil then
		stopSettings()
	end
end

stopSettings = ClientSettingsStore.onChanged(function()
	applySunRaysEnabled()
end)

applyPreset(nil, true)

local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
if remotes ~= nil then
	local syncInstance = remotes:WaitForChild(RemoteNames.DungeonStateSync, 30)
	if syncInstance ~= nil and syncInstance:IsA("RemoteEvent") then
		track(syncInstance.OnClientEvent:Connect(onDungeonSync))
	end
end

track(script.Destroying:Connect(cleanup))
