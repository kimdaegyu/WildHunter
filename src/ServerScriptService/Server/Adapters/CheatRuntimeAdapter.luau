--!strict
-- Studio-only developer cheats. Every request is re-validated here with the pure CheatRules; nothing is trusted from the client.
-- Zero-damage flags live in per-player memory only (never saved) and are queried by the combat / dungeon adapters.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DataConfig = require(script.Parent.Parent.Core.DataConfig)
local TableData = require(ReplicatedStorage.Core.TableData)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local DungeonTableLoader = require(ReplicatedStorage.Shared.Config.DungeonTableLoader)
local CheatRules = require(ReplicatedStorage.Shared.Rules.CheatRules)
local IdleSessionDomain = require(script.Parent.Parent.Domain.IdleSessionDomain)
local RequestGate = require(script.Parent.Parent.Domain.RequestGate)
local IdleLoopAdapter = require(script.Parent.IdleLoopAdapter)
local EquipmentRuntimeAdapter = require(script.Parent.EquipmentRuntimeAdapter)

local CheatRuntimeAdapter = {}

export type CheatResult = {
	cheatId: string,
	ok: boolean,
	code: string,
	deal: number?,
	take: number?,
	gold: number?,
	floor: number?,
	eggId: number?,
	level: number?,
	mult: number?,
	enabled: number?,
	timing: number?,
	patternId: string?,
}

local started = false
local boundClose = false
local requestGate: RequestGate.RequestGate<number>? = nil
local resultEvent: RemoteEvent? = nil
local actionConnection: RBXScriptConnection? = nil
local removingConnection: RBXScriptConnection? = nil
local zeroStates: { [number]: CheatRules.ZeroDamageState } = {}
local damageMults: { [number]: number } = {}
local bossCageSources: {
	floors: { [number]: CheatRules.BossCageFloor },
	monsters: { [number]: CheatRules.BossCageMonster },
}? =
	nil
local gymComedyTriggerHandler: ((number, string) -> (boolean, string))? = nil

local function ensureRemote(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("RemoteEvent") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function ensureRemotes(): (RemoteEvent, RemoteEvent)
	local existing = ReplicatedStorage:FindFirstChild(RemoteNames.Folder)
	local folder: Folder
	if existing ~= nil and existing:IsA("Folder") then
		folder = existing
	else
		if existing ~= nil then
			existing:Destroy()
		end
		folder = Instance.new("Folder")
		folder.Name = RemoteNames.Folder
		folder.Parent = ReplicatedStorage
	end
	return ensureRemote(folder, RemoteNames.CheatAction), ensureRemote(folder, RemoteNames.CheatResult)
end

local function isAllowed(_player: Player): boolean
	return RunService:IsStudio()
end

local function reply(player: Player, result: CheatResult)
	local remote = resultEvent
	if remote ~= nil and player.Parent ~= nil then
		remote:FireClient(player, result)
	end
end

local function zeroStateFor(userId: number): CheatRules.ZeroDamageState
	local state = zeroStates[userId]
	if state == nil then
		state = CheatRules.createZeroDamageState()
		zeroStates[userId] = state
	end
	return state
end

local function zeroResult(cheatId: string, state: CheatRules.ZeroDamageState): CheatResult
	return {
		cheatId = cheatId,
		ok = true,
		code = "ZeroState",
		deal = if state.dealZero then 1 else 0,
		take = if state.takeZero then 1 else 0,
	}
end

local function runResetAccountData(player: Player, param1: unknown, param2: unknown): CheatResult
	local valid, reason, spec = CheatRules.parseResetAccountData(param1, param2)
	if not valid or spec == nil then
		return { cheatId = "ResetAccountData", ok = false, code = reason or "InvalidParam" }
	end
	local fresh = IdleSessionDomain.cloneProfile(DataConfig.default)
	if IdleLoopAdapter.updateProfile(player.UserId, fresh, true) ~= true then
		return { cheatId = "ResetAccountData", ok = false, code = "Failed" }
	end
	if spec.startingGold > 0 then
		IdleLoopAdapter.grantGold(player.UserId, spec.startingGold)
	end
	EquipmentRuntimeAdapter.pushState(player.UserId)
	return { cheatId = "ResetAccountData", ok = true, code = "ResetDone" }
end

local function runSetGold(player: Player, param1: unknown, param2: unknown): CheatResult
	local valid, reason, spec = CheatRules.parseSetGold(param1, param2)
	if not valid or spec == nil then
		return { cheatId = "SetGold", ok = false, code = reason or "InvalidParam" }
	end
	local applied = if spec.mode == "Add"
		then IdleLoopAdapter.grantGold(player.UserId, spec.amount)
		else IdleLoopAdapter.setGold(player.UserId, spec.amount)
	if applied ~= true then
		return { cheatId = "SetGold", ok = false, code = "Failed" }
	end
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		return { cheatId = "SetGold", ok = false, code = "Failed" }
	end
	return { cheatId = "SetGold", ok = true, code = "GoldSet", gold = profile.gold }
end

local function loadBossCageSources(): {
	floors: { [number]: CheatRules.BossCageFloor },
	monsters: { [number]: CheatRules.BossCageMonster },
}
	local cached = bossCageSources
	if cached ~= nil then
		return cached
	end
	local data = DungeonTableLoader.build({
		consts = TableData.rows("ConstDataSheet"),
		dungeons = TableData.rows("DungeonDataSheet"),
		monsters = TableData.rows("MonsterDataSheet"),
		bossParts = TableData.rows("BossPartDataSheet"),
		bossPatterns = TableData.rows("BossPatternDataSheet"),
		mobWeapons = TableData.rows("MobWeaponDataSheet"),
	})
	local floors: { [number]: CheatRules.BossCageFloor } = {}
	for floor, cfg in data.floorsByNumber do
		floors[floor] = { bossMonsterId = cfg.bossMonsterId }
	end
	local monsters: { [number]: CheatRules.BossCageMonster } = {}
	for monsterId, monster in data.monstersById do
		monsters[monsterId] = {
			eggDropId = monster.eggDropId,
			eggDropChance = monster.eggDropChance,
		}
	end
	local loaded = { floors = floors, monsters = monsters }
	bossCageSources = loaded
	return loaded
end

local function runGrantBossCage(player: Player, param1: unknown, param2: unknown): CheatResult
	local valid, reason, spec = CheatRules.parseGrantBossCage(param1, param2)
	if not valid or spec == nil then
		return { cheatId = "GrantBossCage", ok = false, code = reason or "InvalidParam" }
	end
	local sources = loadBossCageSources()
	local grantOk, grantReason, grant = CheatRules.resolveBossCageGrant(spec.floor, sources.floors, sources.monsters)
	if not grantOk or grant == nil then
		return { cheatId = "GrantBossCage", ok = false, code = grantReason or "Failed" }
	end
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		return { cheatId = "GrantBossCage", ok = false, code = "Failed" }
	end
	if profile.carryingCage ~= nil then
		return { cheatId = "GrantBossCage", ok = false, code = "AlreadyCarrying" }
	end
	if IdleLoopAdapter.startCarryCage(player.UserId, grant.eggId, grant.sourceFloor) ~= true then
		return { cheatId = "GrantBossCage", ok = false, code = "Failed" }
	end
	return {
		cheatId = "GrantBossCage",
		ok = true,
		code = "CageGranted",
		floor = grant.sourceFloor,
		eggId = grant.eggId,
	}
end

local function runSetHunterLevel(player: Player, param1: unknown, param2: unknown): CheatResult
	local valid, reason, spec = CheatRules.parseSetHunterLevel(param1, param2)
	if not valid or spec == nil then
		return { cheatId = "SetHunterLevel", ok = false, code = reason or "InvalidParam" }
	end
	local applied, code, level = EquipmentRuntimeAdapter.setHunterLevel(player.UserId, spec.level)
	if not applied or level == nil then
		return { cheatId = "SetHunterLevel", ok = false, code = code }
	end
	return { cheatId = "SetHunterLevel", ok = true, code = "HunterLevelSet", level = level }
end

local function runDamageMult(player: Player, param1: unknown, param2: unknown): CheatResult
	local valid, reason, spec = CheatRules.parseDamageMult(param1, param2)
	if not valid or spec == nil then
		return { cheatId = "DamageMult", ok = false, code = reason or "InvalidParam" }
	end
	if spec.mult == 1 then
		damageMults[player.UserId] = nil
	else
		damageMults[player.UserId] = spec.mult
	end
	return { cheatId = "DamageMult", ok = true, code = "DamageMultSet", mult = spec.mult }
end

local function clearDebugTelegraphAttributes(player: Player)
	player:SetAttribute("CheatBossDebugTelegraph", nil)
	player:SetAttribute("CheatBossDebugTiming", nil)
end

local function runBossDebugTelegraph(player: Player, param1: unknown, param2: unknown): CheatResult
	local valid, reason, spec = CheatRules.parseBossDebugTelegraph(param1, param2)
	if not valid or spec == nil then
		return { cheatId = "BossDebugTelegraph", ok = false, code = reason or "InvalidParam" }
	end
	player:SetAttribute("CheatBossDebugTelegraph", spec.enabled)
	player:SetAttribute("CheatBossDebugTiming", spec.enabled and spec.showTiming)
	return {
		cheatId = "BossDebugTelegraph",
		ok = true,
		code = "DebugTelegraphSet",
		enabled = if spec.enabled then 1 else 0,
		timing = if spec.enabled and spec.showTiming then 1 else 0,
	}
end

local function runTriggerGymComedy(player: Player, param1: unknown, param2: unknown): CheatResult
	local valid, reason, spec = CheatRules.parseTriggerGymComedy(param1, param2)
	if not valid or spec == nil then
		return { cheatId = "TriggerGymComedy", ok = false, code = reason or "InvalidParam" }
	end
	local handler = gymComedyTriggerHandler
	if handler == nil then
		return { cheatId = "TriggerGymComedy", ok = false, code = "Failed" }
	end
	local ok, code = handler(player.UserId, spec.patternId)
	return { cheatId = "TriggerGymComedy", ok = ok, code = code, patternId = spec.patternId }
end

local function runZeroDamage(player: Player, param1: unknown, param2: unknown): CheatResult
	local valid, reason, spec = CheatRules.parseZeroDamage(param1, param2)
	if not valid or spec == nil then
		return { cheatId = "ZeroDamage", ok = false, code = reason or "InvalidParam" }
	end
	local nextState = CheatRules.applyZeroDamage(zeroStateFor(player.UserId), spec)
	zeroStates[player.UserId] = nextState
	return zeroResult("ZeroDamage", nextState)
end

local function onCheatAction(player: Player, cheatId: unknown, param1: unknown, param2: unknown)
	if player.Parent == nil or type(cheatId) ~= "string" or requestGate == nil then
		return
	end
	local def = CheatRules.find(cheatId)
	if def == nil then
		return
	end
	if not isAllowed(player) then
		reply(player, { cheatId = cheatId, ok = false, code = "NotAllowed" })
		return
	end
	if requestGate:check(player.UserId, cheatId) ~= true then
		reply(player, { cheatId = cheatId, ok = false, code = "Busy" })
		return
	end
	local ok, result = pcall(function(): CheatResult
		if def.id == "ResetAccountData" then
			return runResetAccountData(player, param1, param2)
		elseif def.id == "SetGold" then
			return runSetGold(player, param1, param2)
		elseif def.id == "GrantBossCage" then
			return runGrantBossCage(player, param1, param2)
		elseif def.id == "SetHunterLevel" then
			return runSetHunterLevel(player, param1, param2)
		elseif def.id == "DamageMult" then
			return runDamageMult(player, param1, param2)
		elseif def.id == "ZeroDamage" then
			return runZeroDamage(player, param1, param2)
		elseif def.id == "BossDebugTelegraph" then
			return runBossDebugTelegraph(player, param1, param2)
		elseif def.id == "TriggerGymComedy" then
			return runTriggerGymComedy(player, param1, param2)
		end
		return { cheatId = def.id, ok = false, code = "Failed" }
	end)
	if ok then
		reply(player, result)
	else
		warn("[Cheat] " .. cheatId .. " failed: " .. tostring(result))
		reply(player, { cheatId = cheatId, ok = false, code = "Failed" })
	end
end

-- Damage the player deals (boss hits, field mob cleaves). Returns 0 while "Damage Fixed to 0" targets the deal channel.
function CheatRuntimeAdapter.resolveDealtDamage(userId: number, amount: number): number
	local scaled = CheatRules.applyDamageMult(amount, damageMults[userId])
	return CheatRules.resolveDamage(zeroStates[userId], "Deal", scaled)
end

-- Damage the player receives (boss patterns, field mob attacks). Returns 0 while the take channel is pinned.
function CheatRuntimeAdapter.resolveTakenDamage(userId: number, amount: number): number
	return CheatRules.resolveDamage(zeroStates[userId], "Take", amount)
end

-- True while incoming damage AND crowd-control (knockback/launch/knockdown/stun) are suppressed for this player.
function CheatRuntimeAdapter.isTakeZero(userId: number): boolean
	return CheatRules.isTakeZero(zeroStates[userId])
end

function CheatRuntimeAdapter.registerGymComedyTrigger(handler: ((number, string) -> (boolean, string))?)
	gymComedyTriggerHandler = handler
end

function CheatRuntimeAdapter.stop()
	if actionConnection ~= nil then
		actionConnection:Disconnect()
		actionConnection = nil
	end
	if removingConnection ~= nil then
		removingConnection:Disconnect()
		removingConnection = nil
	end
	table.clear(zeroStates)
	table.clear(damageMults)
	bossCageSources = nil
	gymComedyTriggerHandler = nil
	for _, player in Players:GetPlayers() do
		clearDebugTelegraphAttributes(player)
	end
	started = false
end

function CheatRuntimeAdapter.init()
	if started then
		return
	end
	started = true
	local action: RemoteEvent
	action, resultEvent = ensureRemotes()
	requestGate = RequestGate.new({
		Actions = {
			ResetAccountData = 1.0,
			ZeroDamage = 0.15,
			SetGold = 0.25,
			GrantBossCage = 0.4,
			SetHunterLevel = 0.25,
			DamageMult = 0.25,
			BossDebugTelegraph = 0.15,
			TriggerGymComedy = 0.25,
		},
		Capacity = 6,
		RefillPerSecond = 3,
		MaxActionLength = 32,
		Clock = os.clock,
	})
	actionConnection = action.OnServerEvent:Connect(onCheatAction)
	removingConnection = Players.PlayerRemoving:Connect(function(player: Player)
		zeroStates[player.UserId] = nil
		damageMults[player.UserId] = nil
		clearDebugTelegraphAttributes(player)
		if requestGate ~= nil then
			requestGate:forget(player.UserId)
		end
	end)
	if not boundClose then
		boundClose = true
		game:BindToClose(function()
			CheatRuntimeAdapter.stop()
		end)
	end
end

return CheatRuntimeAdapter
