--!strict
-- Server entry. Builds the 1F lobby, then starts idle, settings, equipment, combat, and dungeon runtimes.
-- Plot ownership lives in IdleLoopAdapter so join and leave stay single-sourced.

-- Prefabs are validated and mirrored to clients first so no adapter builds a world before they are ready.
local PrefabRegistry = require(script.Parent.Core.PrefabRegistry)
PrefabRegistry.init()

local LobbyWhiteboxAdapter = require(script.Parent.Adapters.LobbyWhiteboxAdapter)
local IdleLoopAdapter = require(script.Parent.Adapters.IdleLoopAdapter)
local SettingsRuntimeAdapter = require(script.Parent.Adapters.SettingsRuntimeAdapter)
local EquipmentRuntimeAdapter = require(script.Parent.Adapters.EquipmentRuntimeAdapter)
local CombatRuntimeAdapter = require(script.Parent.Adapters.CombatRuntimeAdapter)
local DungeonRuntimeAdapter = require(script.Parent.Adapters.DungeonRuntimeAdapter)

local boot = LobbyWhiteboxAdapter.init()
IdleLoopAdapter.init(boot)
SettingsRuntimeAdapter.init()
EquipmentRuntimeAdapter.init()
CombatRuntimeAdapter.init()
DungeonRuntimeAdapter.init(boot)
