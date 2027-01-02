--!strict
-- Run the real client and server adapters against deterministic transports.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local Config = require("../../src/ReplicatedStorage/Shared/Config/LoadingScreenConfig")
local Life = require("../../src/ReplicatedStorage/Shared/Rules/ResourceLifecycleRules")
local Rules = require("../../src/ReplicatedStorage/Shared/Rules/ResourceManifestRules")

local function load(path: string, env: any)
	env.require = function(value)
		return value
	end
	return luau.load(fs.readFile("src/" .. path .. ".luau"), { environment = env, injectGlobals = true })()
end

local function client()
	local queue = {}
	local calls: { [string]: number } = {}
	local live = 0
	local services: any = {
		ReplicatedStorage = {
			Shared = {
				Config = { LoadingScreenConfig = Config },
				Rules = { ResourceLifecycleRules = Life, ResourceManifestRules = Rules },
			},
		},
		ContentProvider = {
			PreloadAsync = function(_, probes, cb)
				local p = probes[1]
				local id = p.MeshId or p.Image or p.AnimationId or p.SoundId
				calls[id] = (calls[id] or 0) + 1
				if id == "rbxassetid://12" then
					error("transport")
				end
				cb(id, if id == "rbxassetid://11" then "Failure" else "Success")
			end,
		},
	}
	local manager = load("ReplicatedStorage/Core/ResourceManager", {
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		Instance = {
			new = function(class)
				live += 1
				return {
					ClassName = class,
					Destroy = function()
						live -= 1
					end,
				}
			end,
		},
		Enum = { MeshType = { FileMesh = "File" }, AssetFetchStatus = { Success = "Success" } },
		os = {
			clock = function()
				return 1
			end,
		},
		task = {
			defer = function(fn)
				local thread = coroutine.create(fn)
				table.insert(queue, thread)
				return thread
			end,
			cancel = function(thread)
				coroutine.close(thread)
			end,
			wait = function()
				local current = queue
				queue = {}
				for _, thread in current do
					if coroutine.status(thread) == "suspended" then
						assert(coroutine.resume(thread))
					end
				end
			end,
		},
	})
	return manager, calls, function()
		return live
	end
end

local function asset(kind: string, id: number, priority: number?)
	return { [kind .. "/" .. id] = { kind = kind, id = tostring(id), priority = priority or 0 } }
end

local function noop() end
return function(t: any)
	local check = t.assert
	t.test("real floor tables select only current dummy, room, comedy and typed telegraphs", function()
		local parser = require("../../src/ReplicatedStorage/Core/CsvParser")
		local loader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
		local function rows(name)
			return parser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/" .. name .. ".txt"))
		end
		local data = loader.build({
			consts = rows("ConstDataSheet"),
			dungeons = rows("DungeonDataSheet"),
			monsters = rows("MonsterDataSheet"),
			bossParts = rows("BossPartDataSheet"),
			bossPatterns = rows("BossPatternDataSheet"),
			mobWeapons = rows("MobWeaponDataSheet"),
		})
		local function node(class, children)
			return {
				IsA = function(_, other)
					return class == other
				end,
				GetChildren = function()
					return children or {}
				end,
				GetDescendants = function()
					return children or {}
				end,
				FindFirstChild = function(_, key)
					return (children or {})[key]
				end,
			}
		end
		local function mesh(id)
			local n = node("MeshPart")
			n.MeshId = "rbxassetid://" .. id
			n.TextureID = ""
			return n
		end
		local folders = {
			TrainingDummy_Lv1 = mesh(7101),
			TrainingDummy_Lv2 = mesh(7102),
			Tutorial = node("Folder", { Boss = mesh(7900) }),
		}
		for i = 1, 15 do
			folders["Stage" .. i] = node("Folder", { Boss = mesh(7900 + i), Normal1 = mesh(7800) })
		end
		local clip = node("Animation")
		clip.Name = "Boss_Gym_Comedy_ProteinDrink"
		clip.AnimationId = "rbxassetid://7890"
		local rs = {
			Shared = {
				Config = {
					DungeonTableLoader = loader,
					SoundTableLoader = require("../../src/ReplicatedStorage/Shared/Config/SoundTableLoader"),
				},
				Rules = {
					ResourceManifestRules = Rules,
					EnvironmentRules = require("../../src/ReplicatedStorage/Shared/Rules/EnvironmentRules"),
					LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules"),
				},
			},
			Core = {
				TableData = { rows = rows },
				TelegraphVfxAssets = require("../../src/ReplicatedStorage/Core/TelegraphVfxAssets"),
				Atlases = { BossEmotesPages = require("../../src/ReplicatedStorage/Core/Atlases/BossEmotesPages") },
			},
			Animations = node("Folder", { clip }),
		}
		local services = {
			ServerStorage = node("Folder", { Prefabs = node("Folder", folders) }),
			MaterialService = node("Folder"),
			ReplicatedStorage = rs,
		}
		local manifest = load("ServerScriptService/Server/Adapters/ResourceManifest", {
			game = {
				GetService = function(_, key)
					return services[key]
				end,
			},
			workspace = node("Folder"),
			script = { Parent = { Parent = { Core = { DataConfig = {} } }, ResourceMaps = {} } },
		})
		local profile = { penLevel = 1, dummyLevel = 2, penMonsters = {} }
		local boot = manifest.build(data, profile, 0, false)
		check.truthy(boot.Lobby["Mesh/7102"])
		check.equal(boot.Lobby["Mesh/7101"], nil)
		check.equal(boot.DungeonCommon, nil)
		local tutorial = manifest.build(data, profile, 1, true)
		check.truthy(tutorial.PendingStage["Mesh/7900"])
		check.equal(tutorial.PendingStage["Mesh/7901"], nil)
		for i = 1, 15 do
			local packet = manifest.build(data, nil, i, false)
			check.truthy(packet.PendingStage["Mesh/" .. (7900 + i)])
			check.equal(packet.PendingStage["Mesh/" .. (7900 + i % 15 + 1)], nil)
			check.truthy(packet.DungeonCommon["Mesh/7800"])
			for _, info in rs.Core.TelegraphVfxAssets.Meshes do
				check.equal(packet.DungeonCommon["Mesh/" .. info.assetId].priority, 0)
			end
			local pool = data.floorsByNumber[i].bossComedyPool
			check.equal(
				packet.PendingStage["Animation/7890"] ~= nil,
				(table.find(pool, "G01") or table.find(pool, "G07")) ~= nil
			)
		end
	end)
	t.test("stage mirrors are shared by pen and dungeon until last release and strip scripts", function()
		local roblox = require("@lune/roblox")
		local function make(parent, class, name)
			local node = roblox.Instance.new(class)
			node.Name = name
			node.Archivable = true
			node.Parent = parent
			return node
		end
		local server = make(nil, "Folder", "ServerStorage")
		local root = make(server, "Folder", "Prefabs")
		local stage = make(root, "Folder", "Stage1")
		local source = make(stage, "Model", "Normal1")
		make(source, "Script", "Hidden")
		local rs = make(nil, "Folder", "ReplicatedStorage")
		local shared = make(rs, "Folder", "Shared")
		local rules = make(shared, "Folder", "Rules")
		make(rules, "ModuleScript", "ResourceLifecycleRules")
		make(rules, "ModuleScript", "PrefabContractRules")
		local registry = luau.load(fs.readFile("src/ServerScriptService/Server/Core/PrefabRegistry.luau"), {
			injectGlobals = true,
			environment = {
				game = {
					GetService = function(_, name)
						return if name == "ReplicatedStorage" then rs else server
					end,
				},
				Instance = roblox.Instance,
				require = function(module)
					if module.Name == "ResourceLifecycleRules" then
						return Life
					end
					return require("../../src/ReplicatedStorage/Shared/Rules/PrefabContractRules")
				end,
			},
		})()
		registry.setMirrors("Pen/1", { ["Stage1/Normal1"] = true })
		registry.setMirrors("Active/2", { ["Stage1/Normal2"] = true })
		local mirrored = rs.Prefabs.Stage1
		check.equal(#mirrored:GetChildren(), 1)
		check.equal(#mirrored.Normal1:GetChildren(), 0)
		registry.setMirrors("Pen/1", {})
		check.equal(#mirrored:GetChildren(), 1)
		registry.setMirrors("Active/2", {})
		check.equal(#mirrored:GetChildren(), 0)
		check.equal(#source:GetChildren(), 1)
		rs:Destroy()
		server:Destroy()
	end)
	t.test("real cache merges typed ownership, aborts swaps and releases unique stage probes", function()
		local m, calls, live = client()
		local shared = asset("Sound", 1)
		check.equal(
			m.prepare(1, { Global = shared, DungeonCommon = shared, PendingStage = asset("Mesh", 1) }, 10, noop),
			true
		)
		m.commit(1)
		check.equal(live(), 2)
		check.equal(calls["rbxassetid://1"], 2)
		check.equal(m.get("Mesh", "1").ClassName, "SpecialMesh")
		check.equal(m.get("Sound", "1").ClassName, "Sound")
		for i = 2, 16 do
			check.equal(
				m.prepare(i, { DungeonCommon = shared, PendingStage = asset("Image", 100 + i) }, 10, noop),
				true
			)
			if i == 2 then
				m.cancel()
				check.equal(live(), 2)
				check.equal(m.get("Mesh", "1").ClassName, "SpecialMesh")
			else
				m.commit(i)
				check.equal(live(), 2)
				check.equal(m.get("Mesh", "1"), nil)
			end
		end
		check.equal(calls["rbxassetid://1"], 2)
		m.leave()
		check.equal(live(), 1)
		m.cleanup()
		check.equal(live(), 0)
	end)
	t.test("fetch failure, transport error and deadline never report mandatory success", function()
		local m, calls, live = client()
		for _, id in { 11, 12 } do
			local ok, missing = m.prepare(1, { PendingStage = asset("Animation", id) }, 10, noop)
			check.equal(ok, false)
			check.equal(missing, 1)
			check.equal(calls["rbxassetid://" .. id], 3)
			check.equal(m.get("Animation", tostring(id)), nil)
		end
		check.equal(m.prepare(1, { PendingStage = asset("Image", 4) }, 1, noop), false)
		check.equal(m.prepare(1, { PendingStage = asset("Sound", 11, 1) }, 10, noop), true)
		m.cancel()
		check.equal(live(), 0)
	end)
	t.test("admission handshake rejects stale, forged, expired and duplicate replies before commit", function()
		local now = 0
		local reply: any
		local last = 0
		local mirrors = {}
		local commits = 0
		local players = {}
		local player = { Parent = players, UserId = 7 }
		local remote = {
			OnServerEvent = {
				Connect = function(_, callback)
					reply = callback
					return { Disconnect = noop }
				end,
			},
			FireClient = function(_, _, action, id)
				if action == "Prepare" then
					last = id
				end
			end,
			Destroy = noop,
		}
		local adapter = load("ServerScriptService/Server/Adapters/ResourceAdmission", {
			game = {
				GetService = function(_, name)
					return if name == "Players"
						then players
						else { Shared = { Config = { DungeonTableLoader = {}, LoadingScreenConfig = Config } } }
				end,
			},
			Instance = {
				new = function()
					return remote
				end,
			},
			script = {
				Parent = {
					Parent = {
						Core = {
							PrefabRegistry = {
								setMirrors = function(slot, paths)
									mirrors[slot] = paths
									return paths
								end,
							},
						},
					},
					IdleLoopAdapter = {
						getProfile = function()
							return {}
						end,
						needsTutorial = function()
							return false
						end,
					},
					ResourceManifest = {
						build = function()
							return {}
						end,
					},
				},
			},
			os = {
				clock = function()
					return now
				end,
			},
		})
		local function enter()
			commits += 1
			return true
		end
		local boot = adapter.start({}, noop)
		boot(player)
		check.equal(last, 0)
		reply(player, 0, true)
		reply(player, last, true)
		now += 1
		adapter.stage(player, { useTempCombatPrefabs = true }, 1, enter)
		local stale = last
		adapter.stage(player, {
			floorsByNumber = {
				[2] = {
					mobPool = { { monsterId = 201 } },
					lanePacks = { { spawns = {
						{ monsterId = 202 },
					} } },
				},
			},
			monstersById = { [201] = { prefabName = "Stage2/Normal1" }, [202] = { prefabName = "Stage2/Normal2" } },
		}, 2, enter)
		check.truthy(mirrors["Pending/7"]["Stage2/Normal2"])
		reply(player, stale, true)
		reply(player, last, "yes")
		reply(player, 0 / 0, true)
		reply(player, math.huge, true)
		check.equal(commits, 0)
		reply(player, last, true)
		now += 1
		reply(player, last, true)
		check.equal(commits, 1)
		check.truthy(mirrors["Active/7"]["Stage2/Normal1"])
		check.equal(next(mirrors["Pending/7"]), nil)
		adapter.stage(player, { useTempCombatPrefabs = true }, 3, enter)
		now += 23
		adapter.step(now)
		reply(player, last, true)
		adapter.stage(player, { useTempCombatPrefabs = true }, 4, enter)
		adapter.left(player)
		check.equal(next(mirrors["Active/7"]), nil)
		reply(player, last, true)
		adapter.stage(player, { useTempCombatPrefabs = true }, 5, enter)
		adapter.forget(player)
		reply(player, last, true)
		check.equal(commits, 1)
		adapter.cleanup()
	end)
end
