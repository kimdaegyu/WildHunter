--!strict
-- Only the server chooses the destination, assets and commit callback.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config.LoadingScreenConfig)
local Manifest = require(script.Parent.ResourceManifest)
local Idle = require(script.Parent.IdleLoopAdapter)
local Loader = require(RS.Shared.Config.DungeonTableLoader)
local Registry = require(script.Parent.Parent.Core.PrefabRegistry)
local Admission = {}
type Request = { id: number, deadline: number, boot: boolean, paths: { [string]: boolean }, commit: () -> boolean }
local pending: { [Player]: Request } = {}
local connected: { [Player]: boolean } = {}
local initialized: { [Player]: boolean } = {}
local lastHello: { [Player]: number } = {}
local serial = 0
local remote = Instance.new("RemoteEvent")
remote.Name = "ResourceAdmission"
local connection: RBXScriptConnection? = nil

local function finish(player: Player, request: Request)
	if pending[player] ~= request then
		return
	end
	pending[player] = nil
	Registry.setMirrors("Pending/" .. player.UserId, {})
	if player.Parent == Players then
		remote:FireClient(player, "Finish", request.id, false)
	end
end

function Admission.cancel(player: Player)
	local request = pending[player]
	if request then
		finish(player, request)
	end
end

function Admission.left(player: Player)
	Registry.setMirrors("Active/" .. player.UserId, {})
	Admission.cancel(player)
	if initialized[player] and player.Parent == Players then
		remote:FireClient(player, "Leave")
	end
end

function Admission.forget(player: Player)
	Registry.setMirrors("Active/" .. player.UserId, {})
	Registry.setMirrors("Pending/" .. player.UserId, {})
	pending[player] = nil
	initialized[player] = nil
	connected[player] = nil
	lastHello[player] = nil
end

function Admission.step(now: number)
	for player, request in pending do
		if now >= request.deadline then
			finish(player, request)
		end
	end
end

local function requestLoad(
	player: Player,
	data: Loader.LoadedDungeonData,
	floor: number,
	boot: boolean,
	commit: () -> boolean
)
	Admission.cancel(player)
	serial += 1
	local request: Request =
		{ id = serial, deadline = os.clock() + Config.ADMISSION_TIMEOUT_SEC, boot = boot, paths = {}, commit = commit }
	pending[player] = request
	local profile = if boot then Idle.getProfile(player.UserId) else nil
	local ok, groups = pcall(Manifest.build, data, profile, floor, boot and floor == 1)
	if pending[player] ~= request then
		return
	end
	if not ok then
		warn("[Resources] Manifest failed", groups)
		finish(player, request)
		return
	end
	if not boot and not data.useTempCombatPrefabs then
		local cfg = data.floorsByNumber[floor]
		local paths: { [string]: boolean } = {}
		local function add(spawns: { Loader.MobSpawnEntry })
			for _, entry in spawns do
				local monster = data.monstersById[entry.monsterId]
				if monster then
					paths[monster.prefabName] = true
				end
			end
		end
		add(cfg.mobPool)
		for _, pack in cfg.lanePacks do
			add(pack.spawns)
		end
		request.paths = Registry.setMirrors("Pending/" .. player.UserId, paths)
	end
	remote:FireClient(player, "Prepare", request.id, floor, boot, groups, request.paths)
end

function Admission.stage(player: Player, data: Loader.LoadedDungeonData, floor: number, commit: () -> boolean)
	if initialized[player] then
		requestLoad(player, data, floor, false, commit)
	end
end

function Admission.start(data: Loader.LoadedDungeonData, tutorial: (Player) -> ()): (Player) -> ()
	local function boot(player: Player)
		if not connected[player] or initialized[player] or pending[player] or not Idle.getProfile(player.UserId) then
			return
		end
		local first = Idle.needsTutorial(player.UserId)
		requestLoad(player, data, if first then 1 else 0, true, function()
			if not Idle.getProfile(player.UserId) then
				return false
			end
			if first then
				tutorial(player)
				return player:GetAttribute("ActiveDungeonFloor") == 1
			end
			return true
		end)
	end
	connection = remote.OnServerEvent:Connect(function(player: Player, id: unknown, success: unknown)
		if
			player.Parent ~= Players
			or type(id) ~= "number"
			or id ~= id
			or id < 0
			or id >= math.huge
			or id % 1 ~= 0
			or type(success) ~= "boolean"
		then
			return
		end
		local now = os.clock()
		if id == 0 then
			if now - (lastHello[player] or -math.huge) < 2 then
				return
			end
			lastHello[player] = now
			connected[player] = true
			boot(player)
			return
		end
		local request = pending[player]
		-- At most one valid reply per rate-limited request, including a warm-cache reply.
		if not request or request.id ~= id then
			return
		end
		if not success or now >= request.deadline then
			finish(player, request)
			return
		end
		-- Consume before any game code runs. Duplicate replies cannot execute the commit.
		pending[player] = nil
		local ok, accepted = pcall(request.commit)
		if not ok then
			warn("[Resources] Admission failed", accepted)
		end
		if player.Parent ~= Players then
			return
		end
		if ok and accepted then
			if request.boot then
				initialized[player] = true
			end
			Registry.setMirrors("Active/" .. player.UserId, request.paths)
		end
		Registry.setMirrors("Pending/" .. player.UserId, {})
		remote:FireClient(player, "Finish", id, ok and accepted == true)
	end)
	remote.Parent = RS
	return boot
end

function Admission.cleanup()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	remote:Destroy()
	for player in connected do
		Admission.forget(player)
	end
end
return Admission
