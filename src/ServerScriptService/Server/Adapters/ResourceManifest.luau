--!strict
-- Send typed IDs only. Never replicate the prefab library or read the audit snapshot.
local RS = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Materials = game:GetService("MaterialService")
local Rules = require(RS.Shared.Rules.ResourceManifestRules)
local Environment = require(RS.Shared.Rules.EnvironmentRules)
local Terrain = require(RS.Shared.Rules.LegoTerrainRules)
local Data = require(RS.Core.TableData)
local Sounds = require(RS.Shared.Config.SoundTableLoader)
local Telegraph = require(RS.Core.TelegraphVfxAssets)
local Loader = require(RS.Shared.Config.DungeonTableLoader)
local Config = require(script.Parent.Parent.Core.DataConfig)
local Maps = require(script.Parent.ResourceMaps)
local Manifest = {}
type Entries = { Rules.Entry }
local commonKeys: { [string]: boolean }? = nil

local function add(rows: Entries, scope: string, kind: string, id: string, priority: number)
	if id == "" then
		return
	end
	local numeric = id:match("[?&]id=(%d+)")
	table.insert(rows, { asset = { kind = kind, id = numeric or id, priority = priority }, scopes = { scope } })
end

local function collect(rows: Entries, scope: string, root: Instance?, priority: number)
	if not root then
		return
	end
	local seenMaps: { [string]: boolean } = {}
	local function visit(item: Instance)
		if item:IsA("MeshPart") then
			add(rows, scope, "Mesh", item.MeshId, priority)
			add(rows, scope, "Image", item.TextureID, priority)
		elseif item:IsA("SpecialMesh") then
			add(rows, scope, "Mesh", item.MeshId, priority)
			add(rows, scope, "Image", item.TextureId, priority)
		elseif item:IsA("SurfaceAppearance") or item:IsA("MaterialVariant") then
			local ok, ids = pcall(function()
				return { item.ColorMap, item.NormalMap, item.RoughnessMap, item.MetalnessMap }
			end)
			if not ok then
				local ancestor: Instance? = item
				while ancestor do
					local path = ancestor:GetFullName()
					if Maps[path] then
						if seenMaps[path] then
							return
						end
						seenMaps[path] = true
						ids = Maps[path]
						break
					end
					ancestor = ancestor.Parent
				end
				if not ancestor then
					return
				end
			end
			for _, id in ids do
				add(rows, scope, "Image", id, priority)
			end
		elseif item:IsA("Decal") or item:IsA("ParticleEmitter") or item:IsA("Beam") or item:IsA("Trail") then
			add(rows, scope, "Image", item.Texture, priority)
		elseif item:IsA("Animation") then
			add(rows, scope, "Animation", item.AnimationId, priority)
		elseif item:IsA("Sound") then
			add(rows, scope, "Sound", item.SoundId, 1)
		elseif item:IsA("ImageLabel") or item:IsA("ImageButton") then
			add(rows, scope, "Image", item.Image, priority)
		end
	end
	visit(root)
	for _, item in root:GetDescendants() do
		visit(item)
	end
end

-- Compute the intersection once, without retaining any model references.
local function sharedModels(prefabs: Instance, data: Loader.LoadedDungeonData): { [string]: boolean }
	if commonKeys then
		return commonKeys
	end
	local shared: { [string]: boolean } = {}
	for i, cfg in data.floorList do
		local rows: Entries = {}
		collect(rows, "Stage", prefabs:FindFirstChild("Stage" .. cfg.floor), 0)
		local assets = Rules.select(rows, { "Stage" })
		if i == 1 then
			for key in assets do
				shared[key] = true
			end
		else
			for key in shared do
				if not assets[key] then
					shared[key] = nil
				end
			end
		end
	end
	commonKeys = shared
	return shared
end

local function soundScope(key: string, category: string): string
	local monster = key:match("^BossRoar_(%d+)$")
	if monster then
		return "Roar" .. monster
	end
	for i, prefix in { "Protein", "Mirror", "Barbell", "Kettlebell", "PushUp", "Treadmill", "CheatDay", "FlexBattle" } do
		if key:find("^Boss" .. prefix) then
			return "G0" .. i
		end
	end
	if key:find("^BossSquat") then
		return "G03"
	end
	if key:find("^Cage") or key == "BgmLobby" or key == "DummyHit" then
		return "Lobby"
	end
	if
		category == "UI"
		or key == "Common"
		or key:find("^LevelUp")
		or key:find("^Hit")
		or key:find("^Swing")
		or key == "ChargeTick"
		or key == "Footstep"
		or key == "Dodge"
		or key == "Evade"
	then
		return "Global"
	end
	return "DungeonCommon"
end

local function catalog(rows: Entries)
	for _, cue in Sounds.build(Data.rows("SoundDataSheet")).orderedRows do
		if cue.Enabled then
			add(rows, soundScope(cue.SoundKey, cue.Category), "Sound", cue.AssetId, 1)
		end
	end
	for _, clip in RS.Animations:GetDescendants() do
		if not clip:IsA("Animation") then
			continue
		end
		local name = clip.Name
		if name:find("^Player_") then
			add(rows, "Global", "Animation", clip.AnimationId, 0)
		elseif name:find("^Boss_Pen_") then
			add(rows, "Lobby", "Animation", clip.AnimationId, 1)
		elseif name == "Boss_Gym_Comedy_ProteinDrink" then
			for _, scope in { "G01", "G07" } do
				add(rows, scope, "Animation", clip.AnimationId, 0)
			end
		else
			local exercise = name:find("^Boss_Gym_Exercise")
				or name:find("^Boss_Gym_PullUp")
				or name:find("^Boss_Gym_Idle")
			if exercise then
				add(rows, "Lobby", "Animation", clip.AnimationId, 1)
			end
			add(rows, "DungeonCommon", "Animation", clip.AnimationId, if exercise then 1 else 0)
		end
	end
end

local function lobby(rows: Entries, prefabs: Instance, data: Loader.LoadedDungeonData, profile: Config.PlayerProfile)
	for _, name in
		{
			"UserWeapon",
			"Prop_GymDumbbell",
			"Prop_GymBenchPress",
			"PlayerPlotTemplate",
			"TrainingDummy_Lv" .. profile.dummyLevel,
			"PenFence_Lv" .. profile.penLevel,
		}
	do
		collect(rows, "Lobby", prefabs:FindFirstChild(name), 1)
	end
	for grade = 1, 5 do
		collect(rows, "Lobby", prefabs:FindFirstChild("CaptureCage_G" .. grade), 1)
	end
	local seen: { [string]: boolean } = {}
	for _, pet in profile.penMonsters do
		local cfg = data.monstersById[pet.monsterId]
		if cfg and not seen[cfg.prefabName] then
			seen[cfg.prefabName] = true
			local root: Instance? = prefabs
			for segment in cfg.prefabName:gmatch("[^/]+") do
				root = if root then root:FindFirstChild(segment) else nil
			end
			collect(rows, "Lobby", root, 1)
		end
	end
	for _, item in Materials:GetChildren() do
		if item.Name:find("^WH_Lobby") or item.Name:find("^WildHunter") then
			collect(rows, "Lobby", item, 2)
		end
	end
	collect(rows, "Lobby", workspace:FindFirstChild("WildHunterLobbyMap"), 2)
	local env = prefabs:FindFirstChild("Environment")
	if env then
		for _, item in env:GetChildren() do
			if
				item.Name:find("^Env_Lobby")
				or item.Name == "Env_PortalAltar"
				or item.Name:find("^Env_PineTree")
				or item.Name:find("^Env_Boulder")
				or item.Name == "Env_GymBannerPost"
				or item.Name == "Env_BrazierPillar"
			then
				collect(rows, "Lobby", item, 2)
			end
		end
	end
end

local clusters: { [string]: string } =
	{ MossyMire = "Mire", SunlitCanyon = "Canyon", VolcanicDepths = "Volcanic", FrostAbyss = "Frost" }
local function dungeon(
	rows: Entries,
	prefabs: Instance,
	data: Loader.LoadedDungeonData,
	cfg: Loader.FloorConfig,
	tutorial: boolean
): { string }
	local stage = if tutorial then "Tutorial" else "Stage" .. cfg.floor
	local scopes = { stage, if tutorial then "Roar100" else "Roar" .. cfg.bossMonsterId }
	local root = prefabs:FindFirstChild(stage)
	assert(root and root:FindFirstChild("Boss"), "Missing boss for " .. stage)
	local models: Entries = {}
	collect(models, stage, root, 0)
	local shared = sharedModels(prefabs, data)
	for _, entry in models do
		local key = Rules.key(entry.asset)
		if key and shared[key] then
			entry.scopes = { "DungeonCommon" }
		end
		table.insert(rows, entry)
	end
	for _, texture in Telegraph.Textures do
		add(rows, "DungeonCommon", "Image", texture.image, 0)
	end
	for _, mesh in Telegraph.Meshes do
		add(rows, "DungeonCommon", "Mesh", mesh.meshId, 0)
	end
	for _, id in require(RS.Core.Atlases.BossEmotesPages) do
		add(rows, "DungeonCommon", "Image", id, 1)
	end
	for _, name in { "MonsterWeapon", "Prop_BossEntranceGate", "Prop_GymDumbbell" } do
		collect(rows, "DungeonCommon", prefabs:FindFirstChild(name), 1)
	end
	local env = prefabs:FindFirstChild("Environment")
	if env then
		for _, name in
			{
				"Env_DungeonWarpGate",
				"Env_GymRack_Props",
				"Env_GymBannerPost",
				"Env_BrazierPillar",
				"Env_LegoLanternPost",
				"Env_BuffShrine_Protein",
				"Env_EliteTotem_Dumbbell",
				"Env_BoulderCluster_A",
				"Env_BoulderCluster_B",
				"Env_PineTree_A",
				"Env_PineTree_B",
			}
		do
			collect(rows, "DungeonCommon", env:FindFirstChild(name), 2)
		end
		collect(
			rows,
			stage,
			env:FindFirstChild(if tutorial then "LowPoly_MountainRing_200" else "LowPoly_MountainRing_500"),
			2
		)
	end
	if tutorial then
		return scopes
	end
	for _, code in cfg.bossComedyPool or {} do
		table.insert(scopes, code)
	end
	local props = prefabs:FindFirstChild("GymProps")
	if props then
		for _, prop in props:GetChildren() do
			if table.find(scopes, prop.Name:sub(1, 3)) then
				collect(rows, stage, prop, 1)
			end
		end
	end
	local helmets = prefabs:FindFirstChild("StageHelmet")
	if helmets then
		collect(rows, stage, helmets:FindFirstChild("stage" .. cfg.floor .. "helmet"), 1)
	end
	local biome = Environment.resolveBiomeId(cfg.floor)
	local rune = Terrain.arenaRune(biome, 0, 1)
	if rune then
		add(rows, stage, "Image", rune.texture, 1)
	end
	collect(rows, stage, Materials:FindFirstChild(cfg.floorMatVariant), 1)
	if env then
		collect(rows, stage, env:FindFirstChild(Terrain.resolveBridgePrefabName(biome, cfg.bridgeStyle)), 1)
		collect(rows, stage, env:FindFirstChild(Terrain.resolveBossGatePrefabName(biome)), 1)
		if clusters[biome] then
			collect(rows, stage, env:FindFirstChild("Env_" .. clusters[biome] .. "_Props"), 2)
		end
		if cfg.floor == 15 then
			collect(rows, stage, env:FindFirstChild("Env_B15_PomeranianCrownMonument"), 2)
		end
	end
	return scopes
end

function Manifest.build(
	data: Loader.LoadedDungeonData,
	profile: Config.PlayerProfile?,
	floor: number,
	tutorial: boolean
)
	local prefabs = ServerStorage:FindFirstChild("Prefabs")
	assert(prefabs, "Missing Prefabs")
	local rows: Entries = {}
	local groups: { [string]: Rules.Assets } = {}
	catalog(rows)
	if profile then
		lobby(rows, prefabs, data, profile)
		for _, row in Data.rows("ConstDataSheet") do
			if row.Key == "LegoStudTextureId" or row.Key == "CartoonWaterTextureId" then
				add(rows, "Global", "Image", row.Value, 1)
			end
		end
		groups.Global = Rules.select(rows, { "Global" })
		groups.Lobby = Rules.select(rows, { "Lobby" })
	end
	if floor > 0 then
		local scopes = dungeon(rows, prefabs, data, data.floorsByNumber[floor], tutorial)
		groups.DungeonCommon = Rules.select(rows, { "DungeonCommon" })
		groups.PendingStage = Rules.select(rows, scopes)
	end
	return groups
end
return Manifest
