--!strict
-- Shared animation adapter (Server + Client). Resolves clips from ReplicatedStorage/Animations, plays them on a
-- model's Animator, and forwards standard Keyframe Markers as parsed events. Whitebox-safe: missing clips or
-- unrigged models make playClip return false without warnings so legacy whitebox behavior stays untouched.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AnimationContractRules = require(ReplicatedStorage.Shared.Rules.AnimationContractRules)

local AnimationDriver = {}

export type PlayOptions = {
	looped: boolean?,
	priority: Enum.AnimationPriority?,
	fadeTime: number?,
	speed: number?,
	restart: boolean?,
	markers: { string }?,
	onMarker: ((event: AnimationContractRules.MarkerEvent) -> ())?,
}

type ModelState = {
	track: AnimationTrack?,
	clipName: string?,
	looped: boolean,
	markerConnections: { RBXScriptConnection },
	destroyingConnection: RBXScriptConnection?,
}

local FOLDER_NAME = "Animations"
local DEFAULT_FADE_SEC = 0.1
local ASSET_ID_PREFIX = "rbxassetid://"

local states: { [Model]: ModelState } = {}
local directAnimations: { [string]: Animation } = {}

local function finiteOr(value: number?, fallback: number): number
	if value ~= nil and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return fallback
end

local function disconnectMarkers(state: ModelState)
	for _, connection in state.markerConnections do
		connection:Disconnect()
	end
	table.clear(state.markerConnections)
end

local function stopState(state: ModelState, fadeTime: number)
	disconnectMarkers(state)
	local track = state.track
	state.track = nil
	state.clipName = nil
	if track ~= nil then
		pcall(function()
			track:Stop(fadeTime)
		end)
	end
end

local function getState(model: Model): ModelState?
	return states[model]
end

local function ensureState(model: Model): ModelState
	local existing = states[model]
	if existing ~= nil then
		return existing
	end
	local state: ModelState = {
		track = nil,
		clipName = nil,
		looped = false,
		markerConnections = {},
		destroyingConnection = nil,
	}
	state.destroyingConnection = model.Destroying:Connect(function()
		AnimationDriver.cleanup(model)
	end)
	states[model] = state
	return state
end

function AnimationDriver.ensureFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = ReplicatedStorage
	return folder
end

local function directAssetId(clipName: string): string?
	if not AnimationContractRules.isValidAnimationId(clipName) then
		return nil
	end
	local digits = if string.sub(clipName, 1, #ASSET_ID_PREFIX) == ASSET_ID_PREFIX
		then string.sub(clipName, #ASSET_ID_PREFIX + 1)
		else clipName
	local numeric = tonumber(digits)
	if numeric == nil then
		return nil
	end
	return ASSET_ID_PREFIX .. string.format("%d", numeric)
end

function AnimationDriver.resolveAnimation(clipName: string): Animation?
	if type(clipName) ~= "string" or clipName == "" then
		return nil
	end
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if folder ~= nil then
		local found = folder:FindFirstChild(clipName, true)
		if found ~= nil and found:IsA("Animation") and AnimationContractRules.isValidAnimationId(found.AnimationId) then
			return found
		end
	end
	local assetId = directAssetId(clipName)
	if assetId == nil then
		return nil
	end
	local cached = directAnimations[assetId]
	if cached ~= nil then
		return cached
	end
	local animation = Instance.new("Animation")
	animation.Name = assetId
	animation.AnimationId = assetId
	directAnimations[assetId] = animation
	return animation
end

local function findController(model: Model): Instance?
	local humanoid = model:FindFirstChildWhichIsA("Humanoid")
	if humanoid ~= nil then
		return humanoid
	end
	return model:FindFirstChildWhichIsA("AnimationController")
end

function AnimationDriver.ensureAnimator(model: Model): Animator?
	local controller = findController(model)
	if controller == nil then
		return nil
	end
	local found = controller:FindFirstChildWhichIsA("Animator")
	if found ~= nil then
		return found
	end
	local created = Instance.new("Animator")
	created.Parent = controller
	return created
end

function AnimationDriver.playClip(model: Model, clipName: string, options: PlayOptions?): boolean
	local opts: PlayOptions = options or {}
	local state = getState(model)
	if state ~= nil and state.clipName == clipName and opts.restart ~= true then
		local track = state.track
		if track ~= nil and (track.IsPlaying or not state.looped) then
			-- Same clip already requested: never restart a running loop or re-fire a finished one-shot.
			return track.IsPlaying
		end
	end

	-- Failure never touches a track that is already playing: callers pick a fallback clip or call stop().
	if not model:IsDescendantOf(Workspace) then
		return false
	end
	if findController(model) == nil then
		return false
	end
	local animation = AnimationDriver.resolveAnimation(clipName)
	if animation == nil then
		return false
	end
	local animator = AnimationDriver.ensureAnimator(model)
	if animator == nil then
		return false
	end
	local ok, loaded = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok or loaded == nil then
		return false
	end
	local fadeTime = math.max(0, finiteOr(opts.fadeTime, DEFAULT_FADE_SEC))
	local track = loaded :: AnimationTrack

	local current = ensureState(model)
	stopState(current, fadeTime)
	if opts.looped ~= nil then
		track.Looped = opts.looped
	end
	if opts.priority ~= nil then
		track.Priority = opts.priority
	end

	local onMarker = opts.onMarker
	if onMarker ~= nil then
		local markerNames: { string } = opts.markers or AnimationContractRules.STANDARD_MARKERS
		for _, markerName in markerNames do
			if AnimationContractRules.isStandardMarker(markerName) then
				local connection = track:GetMarkerReachedSignal(markerName):Connect(function(param: string?)
					local event = AnimationContractRules.parseMarkerEvent(markerName, param)
					if event ~= nil then
						onMarker(event)
					end
				end)
				table.insert(current.markerConnections, connection)
			end
		end
	end

	current.track = track
	current.clipName = clipName
	current.looped = track.Looped
	track:Play(fadeTime, 1, math.max(0, finiteOr(opts.speed, 1)))
	return true
end

function AnimationDriver.setSpeed(model: Model, speed: number)
	local state = getState(model)
	if state == nil or state.track == nil then
		return
	end
	local track = state.track :: AnimationTrack
	track:AdjustSpeed(math.max(0, finiteOr(speed, 1)))
end

function AnimationDriver.stop(model: Model, fadeTime: number?)
	local state = getState(model)
	if state == nil then
		return
	end
	stopState(state, math.max(0, finiteOr(fadeTime, DEFAULT_FADE_SEC)))
end

function AnimationDriver.isPlaying(model: Model): boolean
	local state = getState(model)
	if state == nil or state.track == nil then
		return false
	end
	return (state.track :: AnimationTrack).IsPlaying
end

function AnimationDriver.getActiveClip(model: Model): string?
	if not AnimationDriver.isPlaying(model) then
		return nil
	end
	local state = getState(model)
	return if state ~= nil then state.clipName else nil
end

function AnimationDriver.cleanup(model: Model)
	local state = states[model]
	if state == nil then
		return
	end
	states[model] = nil
	local destroying = state.destroyingConnection
	state.destroyingConnection = nil
	if destroying ~= nil then
		destroying:Disconnect()
	end
	stopState(state, 0)
end

return AnimationDriver
