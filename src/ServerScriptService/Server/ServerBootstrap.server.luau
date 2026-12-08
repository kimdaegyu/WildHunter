--!strict
-- Server entry. Builds the 1F lobby, then starts the idle loop and combat runtime.
-- Plot ownership lives in IdleLoopAdapter so join and leave stay single-sourced.

local LobbyWhiteboxAdapter = require(script.Parent.Adapters.LobbyWhiteboxAdapter)
local IdleLoopAdapter = require(script.Parent.Adapters.IdleLoopAdapter)
local CombatRuntimeAdapter = require(script.Parent.Adapters.CombatRuntimeAdapter)
local DungeonRuntimeAdapter = require(script.Parent.Adapters.DungeonRuntimeAdapter)

local boot = LobbyWhiteboxAdapter.init()
IdleLoopAdapter.init(boot)
CombatRuntimeAdapter.init()
DungeonRuntimeAdapter.init(boot)
