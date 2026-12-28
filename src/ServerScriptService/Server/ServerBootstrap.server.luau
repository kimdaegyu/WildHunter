--!strict
-- Server entry. Builds the 1F lobby, then starts idle, settings, equipment, combat, and dungeon runtimes.
-- Plot ownership lives in IdleLoopAdapter so join and leave stay single-sourced.

-- Prefabs are validated and mirrored to clients first so no adapter builds a world before they are ready.
local PrefabRegistry = require(script.Parent.Core.PrefabRegistry)
PrefabRegistry.init()

-- Artists drop uploaded Animation clips here; it must exist for clients before any clip lookup.
local AnimationDriver = require(game:GetService("ReplicatedStorage").Core.AnimationDriver)
AnimationDriver.ensureFolder()

-- Artists drop VFX prefabs under ReplicatedStorage/Assets/VFX; clients fall back to whitebox bursts until then.
do
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if assets == nil then
		assets = Instance.new("Folder")
		assets.Name = "Assets"
		assets.Parent = ReplicatedStorage
	end
	if assets:FindFirstChild("VFX") == nil then
		local vfx = Instance.new("Folder")
		vfx.Name = "VFX"
		vfx.Parent = assets
	end
end

local LobbyWhiteboxAdapter = require(script.Parent.Adapters.LobbyWhiteboxAdapter)
local IdleLoopAdapter = require(script.Parent.Adapters.IdleLoopAdapter)
local MonetizationAdapter = require(script.Parent.Adapters.MonetizationAdapter)
local SettingsRuntimeAdapter = require(script.Parent.Adapters.SettingsRuntimeAdapter)
local EquipmentRuntimeAdapter = require(script.Parent.Adapters.EquipmentRuntimeAdapter)
local CombatRuntimeAdapter = require(script.Parent.Adapters.CombatRuntimeAdapter)
local DungeonRuntimeAdapter = require(script.Parent.Adapters.DungeonRuntimeAdapter)
local CheatRuntimeAdapter = require(script.Parent.Adapters.CheatRuntimeAdapter)

local boot = LobbyWhiteboxAdapter.init()
IdleLoopAdapter.init(boot)
MonetizationAdapter.init()
SettingsRuntimeAdapter.init()
EquipmentRuntimeAdapter.init()
CombatRuntimeAdapter.init()
DungeonRuntimeAdapter.init(boot)
CheatRuntimeAdapter.init()
