--!strict
-- Client Lighting/Atmosphere presets keyed by DungeonStateSync.activeFloor.
-- Tweens biome changes and disables SunRays and Bloom when Reduced VFX is on.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local DungeonLayoutRules = require(ReplicatedStorage.Shared.Rules.DungeonLayoutRules)
local EnvironmentRules = require(ReplicatedStorage.Shared.Rules.EnvironmentRules)
local ClientSettingsStore = require(script.Parent.Systems.ClientSettingsStore)
local WaterFlowController = require(script.Parent.WaterFlowController)

local TWEEN_INFO = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ATMOSPHERE_NAME = "WildHunterAtmosphere"
local SUN_RAYS_NAME = "WildHunterSunRays"

local connections: { RBXScriptConnection } = {}
local activeTweens: { Tween } = {}
local cleaned = false
local currentPresetKey: string? = nil

local function track(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local function rgb(color: EnvironmentRules.ColorRgb): Color3
	return Color3.fromRGB(color.r, color.g, color.b)
end

local function ensureEffect(name: string, className: string): Instance
	local existing = Lighting:FindFirstChild(name)
	if existing ~= nil and existing:IsA(className) then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local created = Instance.new(className)
	created.Name = name
	created.Parent = Lighting
	return created
end

local atmosphere = ensureEffect(ATMOSPHERE_NAME, "Atmosphere") :: Atmosphere
local sunRays = ensureEffect(SUN_RAYS_NAME, "SunRaysEffect") :: SunRaysEffect
local bloom = ensureEffect("WildHunterBloom", "BloomEffect") :: BloomEffect
local defaultShadows = Lighting.GlobalShadows
bloom.Size = 18
bloom.Threshold = 1.15
local correction = ensureEffect("WildHunterColorCorrection", "ColorCorrectionEffect") :: ColorCorrectionEffect
correction.Enabled = true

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

local function applyEffectSettings()
	local enabled = not ClientSettingsStore.get().reducedVfx
	sunRays.Enabled = enabled
	bloom.Enabled = enabled
end

local function applyPreset(activeFloor: number?, animate: boolean)
	local tier = EnvironmentRules.resolveLightingTier(activeFloor)
	local preset = EnvironmentRules.applyLightingTier(EnvironmentRules.getAtmospherePreset(activeFloor), tier)
	local key = preset.biomeId .. ":" .. tostring(tier)
	if currentPresetKey == key and animate then
		applyEffectSettings()
		return
	end
	currentPresetKey = key
	cancelTweens()
	local lobby = preset.biomeId == "Lobby"
	Lighting.GlobalShadows = lobby or defaultShadows
	bloom.Intensity = if lobby then 0.055 else 0.32
	correction.Saturation = if lobby then -0.06 else 0.14
	correction.Contrast = if lobby then 0.025 else 0.06
	correction.Brightness = if lobby then 0 else 0.02
	correction.TintColor = if lobby then Color3.fromRGB(255, 249, 238) else Color3.new(1, 1, 1)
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
	applyEffectSettings()
end

-- Slots stack vertically. An adjacent 2200-stud water plane otherwise fills the sky.
-- Filter static scenery only; never move server floors or change gameplay collision.
local ENVIRONMENT_TAG = "WildHunterEnvironment"
local halfStride = math.abs(assert(DungeonLayoutRules.originYForSlot(1))) / 2
local hidden: { [Instance]: RBXScriptConnection } = {}
local inDungeon = false
local stopWater: (() -> ())? = nil

local function resolveWaterBiome(root: Instance): string
	local originY = root:GetAttribute("EnvironmentOriginY")
	if type(originY) == "number" and originY == 0 then
		return "Lobby"
	end
	if root:GetAttribute("EnvironmentTutorial") == true then
		return "Tutorial"
	end
	local biome = root:GetAttribute("EnvironmentBiome")
	if type(biome) == "string" then
		return biome
	end
	return ""
end

local function syncWater(visibleRoot: Instance?)
	local biome = if visibleRoot ~= nil then resolveWaterBiome(visibleRoot) else ""
	stopWater = WaterFlowController.bind(visibleRoot, biome, ClientSettingsStore.get().reducedVfx)
end

-- Restore only lights this client switched off. Streamed-out lights must not be retained.
local mutedLights: { [Instance]: boolean } = setmetatable({}, { __mode = "k" })

local function setSceneryHidden(item: Instance, hide: boolean)
	if item:IsA("BasePart") or item:IsA("Texture") then
		item.LocalTransparencyModifier = if hide then 1 else 0
	elseif item:IsA("PointLight") then
		if hide and item.Enabled then
			mutedLights[item] = true
			item.Enabled = false
		elseif not hide and mutedLights[item] then
			mutedLights[item] = nil
			item.Enabled = true
		end
	end
end

local function showScenery(root: Instance)
	local connection = hidden[root]
	if connection then
		connection:Disconnect()
		hidden[root] = nil
		for _, item in root:GetDescendants() do
			setSceneryHidden(item, false)
		end
	end
end

local function syncScenery()
	local character = Players.LocalPlayer.Character
	local playerY = if inDungeon and character then character:GetPivot().Y else 0
	local visibleRoot: Instance? = nil
	for _, root in CollectionService:GetTagged(ENVIRONMENT_TAG) do
		local originY = root:GetAttribute("EnvironmentOriginY")
		if type(originY) == "number" and math.abs(playerY - originY) > halfStride then
			if not hidden[root] then
				hidden[root] = root.DescendantAdded:Connect(function(item)
					setSceneryHidden(item, true)
				end)
				for _, item in root:GetDescendants() do
					setSceneryHidden(item, true)
				end
			end
		else
			showScenery(root)
			if visibleRoot == nil then
				visibleRoot = root
			end
		end
	end
	syncWater(visibleRoot)
end

local function onDungeonSync(payload: any)
	local activeFloor: number? = nil
	if type(payload) == "table" and type(payload.activeFloor) == "number" then
		activeFloor = payload.activeFloor
	end
	inDungeon = activeFloor ~= nil and activeFloor > 0
	syncScenery()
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
	for root in hidden do
		showScenery(root)
	end
	if stopWater ~= nil then
		stopWater()
		stopWater = nil
	end
	if stopSettings ~= nil then
		stopSettings()
	end
end

local function onSettingsChanged()
	applyEffectSettings()
	syncScenery()
end

stopSettings = ClientSettingsStore.onChanged(onSettingsChanged)
track(CollectionService:GetInstanceAddedSignal(ENVIRONMENT_TAG):Connect(syncScenery))
track(CollectionService:GetInstanceRemovedSignal(ENVIRONMENT_TAG):Connect(function(root)
	showScenery(root)
	syncScenery()
end))
track(Players.LocalPlayer.CharacterAdded:Connect(syncScenery))
track(Players.LocalPlayer.CharacterRemoving:Connect(function()
	syncWater(nil)
end))
syncScenery()

applyPreset(nil, true)

local remotes = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
if remotes ~= nil then
	local syncInstance = remotes:WaitForChild(RemoteNames.DungeonStateSync, 30)
	if syncInstance ~= nil and syncInstance:IsA("RemoteEvent") then
		track(syncInstance.OnClientEvent:Connect(onDungeonSync))
	end
end

track(script.Destroying:Connect(cleanup))
