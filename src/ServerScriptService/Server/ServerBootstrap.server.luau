--!strict
-- Server entry. Builds the 1F lobby, then starts idle, equipment, combat, and dungeon runtimes.
-- Plot ownership lives in IdleLoopAdapter so join and leave stay single-sourced.

local LobbyWhiteboxAdapter = require(script.Parent.Adapters.LobbyWhiteboxAdapter)
local IdleLoopAdapter = require(script.Parent.Adapters.IdleLoopAdapter)
local EquipmentRuntimeAdapter = require(script.Parent.Adapters.EquipmentRuntimeAdapter)
local CombatRuntimeAdapter = require(script.Parent.Adapters.CombatRuntimeAdapter)
local DungeonRuntimeAdapter = require(script.Parent.Adapters.DungeonRuntimeAdapter)

local boot = LobbyWhiteboxAdapter.init()
IdleLoopAdapter.init(boot)
EquipmentRuntimeAdapter.init()
CombatRuntimeAdapter.init()
DungeonRuntimeAdapter.init(boot)
