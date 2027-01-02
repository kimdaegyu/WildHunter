--!strict
-- Client audio adapter. Cue definitions come from SoundDataSheet via SoundTableLoader.
-- Empty asset ids and disabled rows stay silent: no Sound, no warning.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local TableData = require(ReplicatedStorage.Core.TableData)
local SoundPreloader = require(ReplicatedStorage.Core.SoundPreloader)
local CombatFeelRules = require(ReplicatedStorage.Shared.Rules.CombatFeelRules)
local SoundTableLoader = require(ReplicatedStorage.Shared.Config.SoundTableLoader)
local SoundVoiceBudget = require(ReplicatedStorage.Shared.Util.SoundVoiceBudget)
local ClientSettingsStore = require(script.Parent.ClientSettingsStore)

local SoundManager = {}

export type PlayOptions = {
	volumeMult: number?,
	position: Vector3?,
	playbackSpeed: number?,
}

type ActiveVoice = {
	sound: Sound,
	emitter: BasePart?,
	tween: Tween?,
	cutoffThread: thread?,
	generation: number,
	captured: number,
	rowId: number,
	priority: number,
	startedAt: number,
}

type BgmSlot = {
	sound: Sound,
	tween: Tween?,
	rowId: number?,
	fadeOut: number,
}

type GroupMap = { [string]: SoundGroup }

local activeVoices: { ActiveVoice } = {}
local failedAssets: { [string]: boolean } = {}
local lastPlayedAt: { [number]: number } = {}
local groupByCategory: GroupMap = {}
local masterGroup: SoundGroup? = nil
local bgmSlots: { BgmSlot } = {}
local activeBgmSlot = 0
local activeBgmRowId: number? = nil
local bgmTransition = 0
local nextGeneration = 0
local catalog: SoundTableLoader.LoadedSoundCatalog? = nil
local stopSettingsWatch: (() -> ())? = nil
local warnedLoadFailures: { [string]: boolean } = {}

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function ensureFolder(parent: Instance, name: string): Folder?
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		if existing:IsA("Folder") then
			return existing
		end
		return nil
	end
	local created = Instance.new("Folder")
	created.Name = name
	created.Parent = parent
	return created
end

local function ensureGroup(parent: Instance, name: string): SoundGroup
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("SoundGroup") then
		return existing
	end
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Parent = parent
	return group
end

local function ensureGroups()
	if masterGroup ~= nil and groupByCategory.BGM ~= nil then
		return
	end
	local master = ensureGroup(SoundService, "WildHunterMaster")
	master.Volume = 1
	masterGroup = master
	groupByCategory.BGM = ensureGroup(master, "BGM")
	groupByCategory.UI = ensureGroup(master, "UI")
	groupByCategory.Combat = ensureGroup(master, "Combat")
	groupByCategory.System = ensureGroup(master, "System")
end

local function scheduleStudioLoadCheck(sound: Sound, soundKey: string, assetId: string)
	if not RunService:IsStudio() or assetId == "" then
		return
	end
	task.delay(3, function()
		if sound.Parent == nil then
			return
		end
		if not sound.IsLoaded and sound.TimeLength <= 0 and warnedLoadFailures[assetId] ~= true then
			warnedLoadFailures[assetId] = true
			warn("[SoundManager] Audio failed to load:", soundKey, assetId)
		end
	end)
end

local function applyGroupVolumes(settings: { bgmVolume: number, sfxVolume: number })
	ensureGroups()
	if masterGroup ~= nil then
		masterGroup.Volume = 1
	end
	local bgm = groupByCategory.BGM
	local ui = groupByCategory.UI
	local combat = groupByCategory.Combat
	local systemGroup = groupByCategory.System
	if bgm ~= nil then
		bgm.Volume = settings.bgmVolume
	end
	if ui ~= nil then
		ui.Volume = settings.sfxVolume
	end
	if combat ~= nil then
		combat.Volume = settings.sfxVolume
	end
	if systemGroup ~= nil then
		systemGroup.Volume = settings.sfxVolume
	end
end

local function watchSettings()
	if stopSettingsWatch ~= nil then
		return
	end
	applyGroupVolumes(ClientSettingsStore.get())
	stopSettingsWatch = ClientSettingsStore.onChanged(function(nextSettings)
		applyGroupVolumes(nextSettings)
	end)
end

local function ensureCatalog(): SoundTableLoader.LoadedSoundCatalog
	local loaded = catalog
	if loaded == nil then
		loaded = SoundTableLoader.build(TableData.rows("SoundDataSheet"))
		catalog = loaded
	end
	return loaded
end

local function destroySound(sound: Sound)
	pcall(function()
		sound:Stop()
	end)
	pcall(function()
		sound:Destroy()
	end)
end

local function cancelTween(tween: Tween?)
	if tween == nil then
		return
	end
	pcall(function()
		tween:Cancel()
	end)
end

local function tweenVolume(sound: Sound, duration: number, target: number, onDone: (() -> ())?): Tween?
	if duration <= 0 then
		sound.Volume = target
		if onDone ~= nil then
			onDone()
		end
		return nil
	end

	local tween = TweenService:Create(sound, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
		Volume = target,
	})
	tween.Completed:Connect(function(state: Enum.PlaybackState)
		if state == Enum.PlaybackState.Completed and onDone ~= nil then
			onDone()
		end
	end)
	tween:Play()
	return tween
end

local function finishVoice(voice: ActiveVoice)
	if not SoundVoiceBudget.isCurrentGeneration(voice.generation, voice.captured) then
		return
	end
	voice.generation += 1
	local cutoff = voice.cutoffThread
	voice.cutoffThread = nil
	if cutoff ~= nil then
		pcall(task.cancel, cutoff)
	end
	cancelTween(voice.tween)
	voice.tween = nil
	local index = table.find(activeVoices, voice)
	if index ~= nil then
		table.remove(activeVoices, index)
	end
	local emitter = voice.emitter
	voice.emitter = nil
	destroySound(voice.sound)
	if emitter ~= nil then
		pcall(function()
			emitter:Destroy()
		end)
	end
end

local function scheduleCutoff(voice: ActiveVoice, playable: SoundTableLoader.SoundRow)
	if playable.MaxDuration <= 0 then
		return
	end
	local fadeLength = math.min(playable.FadeOut, playable.MaxDuration)
	local fadeStart = math.max(0, playable.MaxDuration - fadeLength)
	local generation = voice.captured
	voice.cutoffThread = task.delay(fadeStart, function()
		voice.cutoffThread = nil
		if not SoundVoiceBudget.isCurrentGeneration(voice.generation, generation) then
			return
		end
		if fadeLength <= 0 then
			finishVoice(voice)
			return
		end
		cancelTween(voice.tween)
		voice.tween = tweenVolume(voice.sound, fadeLength, 0, function()
			finishVoice(voice)
		end)
	end)
end

local function coerceOptions(volumeMultOrOptions: (number | PlayOptions)?): PlayOptions
	if type(volumeMultOrOptions) == "number" then
		return {
			volumeMult = volumeMultOrOptions,
		}
	end
	if type(volumeMultOrOptions) == "table" then
		return volumeMultOrOptions
	end
	return {}
end

local function multiplierOf(volumeMult: number?): number
	if type(volumeMult) ~= "number" or not isFinite(volumeMult) then
		return 1
	end
	return math.clamp(volumeMult, 0, 2)
end

local function playbackSpeedOf(row: SoundTableLoader.SoundRow, override: number?): number
	if type(override) == "number" and isFinite(override) and override > 0 then
		return override
	end
	return SoundTableLoader.pickPlaybackSpeed(row, function()
		return math.random()
	end)
end

local function voiceRefs(): { SoundVoiceBudget.VoiceRef }
	local refs: { SoundVoiceBudget.VoiceRef } = {}
	for index, voice in activeVoices do
		refs[index] = {
			RowId = voice.rowId,
			Priority = voice.priority,
			StartedAt = voice.startedAt,
		}
	end
	return refs
end

function SoundManager.playCue(soundKey: string, volumeMultOrOptions: (number | PlayOptions)?): boolean
	watchSettings()
	local row = SoundTableLoader.resolve(ensureCatalog(), soundKey)
	if row == nil or row.Category == "BGM" then
		return false
	end

	local options = coerceOptions(volumeMultOrOptions)
	local settings = ClientSettingsStore.get()
	local effectiveVolume = SoundTableLoader.resolveEffectiveVolume(row, settings.sfxVolume, options.volumeMult)
	if effectiveVolume <= 0 then
		return false
	end

	local now = os.clock()
	if not SoundVoiceBudget.allowCooldown(lastPlayedAt[row.Id], now, row.Cooldown) then
		return false
	end

	local playable = SoundVoiceBudget.pickPlayable(row, ensureCatalog().commonRow, failedAssets)
	if playable == nil or playable.AssetId == "" then
		return false
	end

	local spatialPosition: Vector3? = nil
	if playable.SpatialMode == "World3D" and typeof(options.position) == "Vector3" then
		spatialPosition = options.position
	end
	if spatialPosition ~= nil then
		if ensureFolder(Workspace, "WildHunterClientSounds") == nil then
			return false
		end
	elseif ensureFolder(SoundService, "WildHunterSfx") == nil then
		return false
	end

	local decision = SoundVoiceBudget.admit(voiceRefs(), {
		RowId = playable.Id,
		Priority = playable.Priority,
		StartedAt = now,
	}, CombatFeelRules.MAX_ACTIVE_VOICES, playable.MaxConcurrent, true)
	if decision.Action == "drop" then
		return false
	end
	if decision.Action == "steal" then
		local victimIndex = decision.VictimIndex
		local victim = if victimIndex ~= nil then activeVoices[victimIndex] else nil
		if victim == nil then
			return false
		end
		finishVoice(victim)
	end

	local parentFolder = if spatialPosition ~= nil
		then ensureFolder(Workspace, "WildHunterClientSounds")
		else ensureFolder(SoundService, "WildHunterSfx")
	if parentFolder == nil then
		return false
	end

	local emitter: Part? = nil
	local parent: Instance = parentFolder
	if spatialPosition ~= nil then
		local createdPart = Instance.new("Part")
		createdPart.Name = "SoundEmitter"
		createdPart.Anchored = true
		createdPart.CanCollide = false
		createdPart.CanQuery = false
		createdPart.CanTouch = false
		createdPart.Transparency = 1
		createdPart.Size = Vector3.new(0.2, 0.2, 0.2)
		createdPart.Position = spatialPosition
		createdPart.Parent = parentFolder
		emitter = createdPart
		parent = createdPart
	end

	local createdOk, created = pcall(function()
		local template = SoundPreloader.getTemplate(playable.AssetId)
		local sound: Sound
		if template ~= nil then
			sound = template:Clone()
			sound.TimePosition = 0
			sound.Volume = 0
			sound.Looped = playable.Looped
		else
			sound = Instance.new("Sound")
		end
		sound.Name = playable.SoundKey
		sound.Parent = parent
		return sound
	end)
	if not createdOk or created == nil then
		if emitter ~= nil then
			emitter:Destroy()
		end
		return false
	end
	local sound = created :: Sound
	local group = groupByCategory[playable.Category]
	local clampedMult = multiplierOf(options.volumeMult)
	local targetVolume = playable.Volume * clampedMult

	local configuredOk = pcall(function()
		sound.SoundId = playable.AssetId
		sound.Looped = playable.Looped
		sound.PlaybackSpeed = playbackSpeedOf(playable, options.playbackSpeed)
		if group ~= nil then
			sound.SoundGroup = group
		end
		if playable.SpatialMode == "World3D" and emitter ~= nil then
			sound.RollOffMode = Enum.RollOffMode.InverseTapered
			sound.RollOffMinDistance = playable.RollOffMinDistance
			sound.RollOffMaxDistance = playable.RollOffMaxDistance
		end
	end)
	if not configuredOk then
		failedAssets[playable.AssetId] = true
		destroySound(sound)
		if emitter ~= nil then
			emitter:Destroy()
		end
		return false
	end

	nextGeneration += 1
	local captured = nextGeneration
	local voice: ActiveVoice = {
		sound = sound,
		emitter = emitter,
		tween = nil,
		cutoffThread = nil,
		generation = captured,
		captured = captured,
		rowId = playable.Id,
		priority = playable.Priority,
		startedAt = now,
	}
	table.insert(activeVoices, voice)

	if playable.FadeIn > 0 then
		sound.Volume = 0
		voice.tween = tweenVolume(sound, playable.FadeIn, targetVolume, nil)
	else
		sound.Volume = targetVolume
	end

	local function onEnded()
		finishVoice(voice)
	end
	sound.Ended:Connect(onEnded)
	sound.Stopped:Connect(onEnded)
	scheduleCutoff(voice, playable)

	local playedOk = pcall(function()
		sound:Play()
	end)
	if not playedOk then
		failedAssets[playable.AssetId] = true
		finishVoice(voice)
		return false
	end

	scheduleStudioLoadCheck(sound, playable.SoundKey, playable.AssetId)
	lastPlayedAt[row.Id] = now
	return true
end

local function cancelSlotTween(slot: BgmSlot)
	local tween = slot.tween
	slot.tween = nil
	cancelTween(tween)
end

local function fadeOutBgmSlot(slot: BgmSlot, duration: number, token: number)
	cancelSlotTween(slot)
	local sound = slot.sound
	local function finish()
		if bgmTransition ~= token then
			return
		end
		pcall(function()
			sound:Stop()
			sound.Volume = 0
		end)
	end
	if duration <= 0 then
		finish()
		return
	end
	slot.tween = tweenVolume(sound, duration, 0, finish)
end

local function ensureBgmSlots(): boolean
	if #bgmSlots == 2 then
		local group = groupByCategory.BGM
		if group ~= nil then
			bgmSlots[1].sound.SoundGroup = group
			bgmSlots[2].sound.SoundGroup = group
		end
		return true
	end
	local folder = ensureFolder(SoundService, "WildHunterBgm")
	local group = groupByCategory.BGM
	if folder == nil or group == nil then
		return false
	end
	for index = 1, 2 do
		local sound = Instance.new("Sound")
		sound.Name = "BgmSlot" .. tostring(index)
		sound.Volume = 0
		sound.Looped = true
		sound.SoundGroup = group
		sound.Parent = folder
		bgmSlots[index] = {
			sound = sound,
			tween = nil,
			rowId = nil,
			fadeOut = 0,
		}
	end
	return #bgmSlots == 2
end

function SoundManager.playBgm(soundKey: string): boolean
	watchSettings()
	local row = SoundTableLoader.resolve(ensureCatalog(), soundKey)
	if row == nil or row.Category ~= "BGM" or row.AssetId == "" or failedAssets[row.AssetId] == true then
		return false
	end
	if not ensureBgmSlots() then
		return false
	end

	if activeBgmSlot ~= 0 and activeBgmRowId == row.Id then
		local current = bgmSlots[activeBgmSlot]
		if current.sound.IsPlaying then
			return true
		end
	end

	bgmTransition += 1
	local token = bgmTransition
	local nextIndex = if activeBgmSlot == 1 then 2 else 1
	local incoming = bgmSlots[nextIndex]
	local outgoing = if activeBgmSlot == 0 then nil else bgmSlots[activeBgmSlot]
	local group = groupByCategory.BGM
	cancelSlotTween(incoming)

	local speed = playbackSpeedOf(row, nil)
	local startedOk = pcall(function()
		incoming.sound.SoundId = row.AssetId
		incoming.sound.Looped = row.Looped
		incoming.sound.PlaybackSpeed = speed
		incoming.sound.TimePosition = 0
		incoming.sound.Volume = 0
		if group ~= nil then
			incoming.sound.SoundGroup = group
		end
		incoming.sound:Play()
	end)
	if not startedOk then
		failedAssets[row.AssetId] = true
		pcall(function()
			incoming.sound:Stop()
		end)
		return false
	end
	scheduleStudioLoadCheck(incoming.sound, row.SoundKey, row.AssetId)

	incoming.rowId = row.Id
	incoming.fadeOut = row.FadeOut
	if row.FadeIn > 0 then
		incoming.tween = tweenVolume(incoming.sound, row.FadeIn, row.Volume, nil)
	else
		incoming.sound.Volume = row.Volume
	end
	activeBgmSlot = nextIndex
	activeBgmRowId = row.Id
	if outgoing ~= nil and outgoing ~= incoming then
		fadeOutBgmSlot(outgoing, outgoing.fadeOut, token)
	end
	return true
end

function SoundManager.stopBgm(fadeOutSec: number?)
	if #bgmSlots == 0 then
		return
	end
	bgmTransition += 1
	local token = bgmTransition
	activeBgmRowId = nil
	for _, slot in bgmSlots do
		local duration = slot.fadeOut
		if type(fadeOutSec) == "number" and isFinite(fadeOutSec) and fadeOutSec >= 0 then
			duration = fadeOutSec
		end
		if slot.sound.IsPlaying then
			fadeOutBgmSlot(slot, duration, token)
		end
	end
end

function SoundManager.clearCombatVoices()
	local rows = ensureCatalog().rowsById
	for _, voice in table.clone(activeVoices) do
		local row = rows[voice.rowId]
		if row and (row.Category == "Combat" or row.SoundKey:find("^Boss")) then
			finishVoice(voice)
		end
	end
end

function SoundManager.isPreloaded(): boolean
	return SoundPreloader.isPreloaded()
end

function SoundManager.reload()
	TableData.clearCache("SoundDataSheet")
	catalog = nil
	catalog = ensureCatalog()
end

function SoundManager.cleanup()
	local stop = stopSettingsWatch
	stopSettingsWatch = nil
	if stop ~= nil then
		stop()
	end

	bgmTransition += 1
	activeBgmRowId = nil
	activeBgmSlot = 0
	local pendingVoices = table.clone(activeVoices)
	table.clear(activeVoices)
	for _, voice in pendingVoices do
		voice.generation += 1
		local cutoff = voice.cutoffThread
		voice.cutoffThread = nil
		if cutoff ~= nil then
			pcall(task.cancel, cutoff)
		end
		cancelTween(voice.tween)
		voice.tween = nil
		local emitter = voice.emitter
		voice.emitter = nil
		destroySound(voice.sound)
		if emitter ~= nil then
			pcall(function()
				emitter:Destroy()
			end)
		end
	end

	for _, slot in bgmSlots do
		cancelSlotTween(slot)
		destroySound(slot.sound)
	end
	table.clear(bgmSlots)
end

watchSettings()

return SoundManager
