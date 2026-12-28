--!strict
-- Shared animation adapter (Server + Client). Resolves clips from ReplicatedStorage/Animations, plays them on a
-- model's Animator, and forwards standard Keyframe Markers as parsed events. Whitebox-safe: missing clips or
-- unrigged models make playClip return false without warnings so legacy whitebox behavior stays untouched.

local ContentProvider = game:GetService("ContentProvider")
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnimationContractRules = require(ReplicatedStorage.Shared.Rules.AnimationContractRules)
local RigRetargetRules = require(ReplicatedStorage.Shared.Rules.RigRetargetRules)

local AnimationDriver = {}

export type PlayOptions = {
	looped: boolean?,
	priority: Enum.AnimationPriority?,
	fadeTime: number?,
	speed: number?,
	targetDurationSec: number?,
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
local LOCAL_KFS_FOLDERS = { "LocalMonsterKFS", "LocalGreatswordKFS" }
local DEFAULT_FADE_SEC = 0.1
local ASSET_ID_PREFIX = "rbxassetid://"

local states: { [Model]: ModelState } = {}
local directAnimations: { [string]: Animation } = {}
local localKfsAnimations: { [string]: Animation } = {}
local retargetedKfsAnimations: { [string]: Animation } = {}

local function registerLocalKfs(kfs: KeyframeSequence): Animation?
	local cached = localKfsAnimations[kfs.Name]
	if cached ~= nil then
		return cached
	end
	local ok, hashId = pcall(function()
		return KeyframeSequenceProvider:RegisterKeyframeSequence(kfs)
	end)
	if not ok or type(hashId) ~= "string" or hashId == "" then
		return nil
	end
	local animation = Instance.new("Animation")
	animation.Name = kfs.Name
	animation.AnimationId = hashId
	localKfsAnimations[kfs.Name] = animation
	return animation
end

local function prewarmLocalKfs()
	if not RunService:IsStudio() then
		return
	end
	for _, folderName in ipairs(LOCAL_KFS_FOLDERS) do
		local folder = ReplicatedStorage:FindFirstChild(folderName)
		if folder ~= nil then
			for _, desc in ipairs(folder:GetDescendants()) do
				if desc:IsA("KeyframeSequence") then
					registerLocalKfs(desc)
				end
			end
		end
	end
end

prewarmLocalKfs()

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

local function findLocalKeyframeSequence(clipName: string): KeyframeSequence?
	if not RunService:IsStudio() then
		return nil
	end
	for _, folderName in ipairs(LOCAL_KFS_FOLDERS) do
		local localFolder = ReplicatedStorage:FindFirstChild(folderName)
		if localFolder ~= nil then
			local kfs = localFolder:FindFirstChild(clipName, true)
			if kfs ~= nil and kfs:IsA("KeyframeSequence") then
				return kfs
			end
		end
	end
	return nil
end

local function firstBoneMeshPart(model: Model): MeshPart?
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("MeshPart") then
			for _, child in descendant:GetDescendants() do
				if child:IsA("Bone") then
					return descendant
				end
			end
		end
	end
	return nil
end

local function collectBoneNames(model: Model): { [string]: boolean }
	local names: { [string]: boolean } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Bone") then
			names[descendant.Name] = true
		end
	end
	return names
end

local function collectPoseNames(kfs: KeyframeSequence): { string }
	local names: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, descendant in kfs:GetDescendants() do
		if descendant:IsA("Pose") and not seen[descendant.Name] then
			seen[descendant.Name] = true
			table.insert(names, descendant.Name)
		end
	end
	return names
end

local function rotationFromCFrame(cf: CFrame): RigRetargetRules.Mat3
	local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return {
		r00 = r00,
		r01 = r01,
		r02 = r02,
		r10 = r10,
		r11 = r11,
		r12 = r12,
		r20 = r20,
		r21 = r21,
		r22 = r22,
	}
end

local function boneFromJoint(model: Model, rigDesc: Instance, poseName: string): Bone?
	local candidates = RigRetargetRules.resolveHrdJointCandidates(poseName)
	if #candidates == 0 then
		return nil
	end
	local ok, joint = pcall(function()
		return (rigDesc :: any):GetJointFromName(poseName)
	end)
	if ok and typeof(joint) == "Instance" and joint:IsA("Bone") and joint:IsDescendantOf(model) then
		return joint
	end
	for _, propName in candidates do
		local value = (rigDesc :: any)[propName]
		if typeof(value) == "Instance" and value:IsA("Bone") and value:IsDescendantOf(model) then
			return value
		end
	end
	return nil
end

local function resolveRootPart(model: Model): BasePart?
	if model.PrimaryPart ~= nil then
		return model.PrimaryPart
	end
	local root = model:FindFirstChild("HumanoidRootPart", true)
	if root ~= nil and root:IsA("BasePart") then
		return root
	end
	return model:FindFirstChildWhichIsA("BasePart", true)
end

local function buildRetargetedKfs(model: Model, clipName: string, sourceKfs: KeyframeSequence): KeyframeSequence?
	local rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")
	local skinned = firstBoneMeshPart(model)
	local rootPart = resolveRootPart(model)
	if rigDesc == nil or skinned == nil or rootPart == nil then
		return nil
	end

	local mapped: { [string]: Bone } = {}
	local mappedCount = 0
	for _, poseName in collectPoseNames(sourceKfs) do
		local bone = boneFromJoint(model, rigDesc, poseName)
		if bone ~= nil then
			mapped[poseName] = bone
			mappedCount += 1
		end
	end
	if mappedCount == 0 then
		return nil
	end

	local restRotByBone: { [Bone]: RigRetargetRules.Mat3 } = {}
	for _, bone in mapped do
		if restRotByBone[bone] == nil then
			local relRest = rootPart.CFrame:ToObjectSpace(bone.WorldCFrame)
			restRotByBone[bone] = rotationFromCFrame(relRest)
		end
	end

	local retargeted = Instance.new("KeyframeSequence")
	retargeted.Name = clipName
	retargeted.Loop = sourceKfs.Loop
	retargeted.Priority = sourceKfs.Priority

	for _, kf in sourceKfs:GetKeyframes() do
		local nextKf = Instance.new("Keyframe")
		nextKf.Time = kf.Time
		for _, marker in kf:GetMarkers() do
			local cloned = marker:Clone()
			cloned.Parent = nextKf
		end

		local rootPose = Instance.new("Pose")
		rootPose.Name = skinned.Name
		rootPose.Weight = 0
		rootPose.Parent = nextKf

		local posesByBone: { [Bone]: Pose } = {}
		local function ensureBonePose(bone: Bone): Pose
			local existing = posesByBone[bone]
			if existing ~= nil then
				return existing
			end
			local parentPose = rootPose
			local parent = bone.Parent
			if parent ~= nil and parent:IsA("Bone") then
				parentPose = ensureBonePose(parent)
			end
			local pose = Instance.new("Pose")
			pose.Name = bone.Name
			pose.CFrame = CFrame.identity
			pose.Weight = 0
			pose.Parent = parentPose
			posesByBone[bone] = pose
			return pose
		end

		local sourcePoses: { [string]: Pose } = {}
		for _, descendant in kf:GetDescendants() do
			if descendant:IsA("Pose") then
				sourcePoses[descendant.Name] = descendant
			end
		end
		for poseName, bone in mapped do
			local sourcePose = sourcePoses[poseName]
			local restRot = restRotByBone[bone]
			if sourcePose ~= nil and restRot ~= nil then
				local bonePose = ensureBonePose(bone)
				if RigRetargetRules.shouldNeutralizeRootRotation(clipName, poseName) then
					bonePose.CFrame = CFrame.identity
				else
					local boneRot, translation = RigRetargetRules.computeBoneDeltaTransform(
						restRot,
						rotationFromCFrame(sourcePose.CFrame),
						nil,
						false
					)
					bonePose.CFrame = CFrame.new(
						translation.x,
						translation.y,
						translation.z,
						boneRot.r00,
						boneRot.r01,
						boneRot.r02,
						boneRot.r10,
						boneRot.r11,
						boneRot.r12,
						boneRot.r20,
						boneRot.r21,
						boneRot.r22
					)
				end
				bonePose.EasingStyle = sourcePose.EasingStyle
				bonePose.EasingDirection = sourcePose.EasingDirection
				bonePose.Weight = sourcePose.Weight
			end
		end
		nextKf.Parent = retargeted
	end
	return retargeted
end

local function resolveRetargetedAnimation(model: Model, clipName: string): Animation?
	if not RunService:IsStudio() then
		return nil
	end
	local sourceKfs = findLocalKeyframeSequence(clipName)
	if sourceKfs == nil then
		return nil
	end
	-- Clips authored with AnimationRigData already carry full R15 retarget metadata for Roblox's native
	-- HumanoidRigDescription (+ *TposeAdjustment) pipeline; let Animator:LoadAnimation retarget them directly.
	if sourceKfs:FindFirstChildOfClass("AnimationRigData") ~= nil then
		return nil
	end
	local rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")
	if rigDesc == nil or firstBoneMeshPart(model) == nil then
		return nil
	end
	local boneNames = collectBoneNames(model)
	if not RigRetargetRules.shouldRetargetPoseNames(collectPoseNames(sourceKfs), boneNames) then
		return nil
	end

	local rootPart = resolveRootPart(model)
	local hipsBone = boneFromJoint(model, rigDesc, "LowerTorso")
	local mappedCount = 0
	for _, poseName in collectPoseNames(sourceKfs) do
		if boneFromJoint(model, rigDesc, poseName) ~= nil then
			mappedCount += 1
		end
	end
	local signature = (if rootPart ~= nil then rootPart.Name else "")
		.. ":"
		.. (if hipsBone ~= nil then hipsBone.Name else "")
		.. ":"
		.. tostring(mappedCount)
	local cacheKey = signature .. "::" .. clipName
	local cached = retargetedKfsAnimations[cacheKey]
	if cached ~= nil then
		return cached
	end

	local ok, retargeted = pcall(buildRetargetedKfs, model, clipName, sourceKfs)
	if not ok or retargeted == nil then
		return nil
	end
	local registered, hashId = pcall(function()
		return KeyframeSequenceProvider:RegisterKeyframeSequence(retargeted)
	end)
	if not registered or type(hashId) ~= "string" or hashId == "" then
		return nil
	end
	local animation = Instance.new("Animation")
	animation.Name = clipName
	animation.AnimationId = hashId
	retargetedKfsAnimations[cacheKey] = animation
	return animation
end

function AnimationDriver.resolveAnimation(clipName: string): Animation?
	if type(clipName) ~= "string" or clipName == "" then
		return nil
	end
	if RunService:IsStudio() then
		local cachedLocal = localKfsAnimations[clipName]
		if cachedLocal ~= nil then
			return cachedLocal
		end
		for _, folderName in ipairs(LOCAL_KFS_FOLDERS) do
			local localFolder = ReplicatedStorage:FindFirstChild(folderName)
			if localFolder ~= nil then
				local kfs = localFolder:FindFirstChild(clipName, true)
				if kfs ~= nil and kfs:IsA("KeyframeSequence") then
					local reg = registerLocalKfs(kfs)
					if reg ~= nil then
						return reg
					end
				end
			end
		end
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
	local retargeted = resolveRetargetedAnimation(model, clipName)
	if retargeted ~= nil then
		animation = retargeted
	end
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
	local baseSpeed = math.max(0, finiteOr(opts.speed, 1))
	local targetDuration = opts.targetDurationSec
	local initialSpeed = if targetDuration ~= nil and targetDuration > 0
		then AnimationContractRules.computePlaybackSpeed(track.Length, targetDuration, baseSpeed)
		else baseSpeed
	track:Play(fadeTime, 1, initialSpeed)
	if targetDuration ~= nil and targetDuration > 0 and track.Length <= 0 then
		task.spawn(function()
			local deadline = os.clock() + 0.5
			while current.track == track and track.IsPlaying and track.Length <= 0 and os.clock() < deadline do
				task.wait()
			end
			if current.track == track and track.IsPlaying and track.Length > 0 then
				track:AdjustSpeed(AnimationContractRules.computePlaybackSpeed(track.Length, targetDuration, baseSpeed))
			end
		end)
	end
	return true
end

-- Correct late joins and drift without restarting the loop every frame.
function AnimationDriver.syncLoop(model: Model, phase: number)
	local state = getState(model)
	local track = state and state.track
	if track and track.IsPlaying and track.Length > 0 then
		local delta = math.abs(track.TimePosition / track.Length - phase)
		if math.min(delta, 1 - delta) > 0.05 then
			track.TimePosition = phase * track.Length
		end
	end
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

function AnimationDriver.isPlayingNonLooped(model: Model): boolean
	local state = getState(model)
	if state == nil or state.track == nil or state.looped == true then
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

-- True when the model has already been asked to play `clipName` (including a finished one-shot), so callers
-- know not to fall back to Idle after a death or one-shot clip finishes.
function AnimationDriver.hasClipState(model: Model, clipName: string): boolean
	local state = getState(model)
	return state ~= nil and state.clipName == clipName and state.track ~= nil
end

-- Warms Roblox's animation cache and the model's Animator for the given clips in the background so the first
-- playback has track.Length > 0 immediately (no first-run miss on freeze/speed checks).
function AnimationDriver.preloadClipsAsync(clipNames: { string }, model: Model?)
	local animations: { Animation } = {}
	local seen: { [Animation]: boolean } = {}
	for _, clipName in clipNames do
		local anim = AnimationDriver.resolveAnimation(clipName)
		if model ~= nil then
			local retargeted = resolveRetargetedAnimation(model, clipName)
			if retargeted ~= nil then
				anim = retargeted
			end
		end
		if anim ~= nil and not seen[anim] then
			seen[anim] = true
			table.insert(animations, anim)
		end
	end
	if #animations == 0 then
		return
	end
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(animations)
		end)
		if model == nil or not model:IsDescendantOf(Workspace) then
			return
		end
		local animator = AnimationDriver.ensureAnimator(model)
		if animator == nil then
			return
		end
		for _, anim in animations do
			pcall(function()
				animator:LoadAnimation(anim)
			end)
		end
	end)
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
