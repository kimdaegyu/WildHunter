--!strict
-- Server entry. Builds the 12-plot lobby, then assigns and releases slots as players join and leave.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LobbyLayoutRules = require(ReplicatedStorage.Shared.Rules.LobbyLayoutRules)
local LobbyWhiteboxAdapter = require(script.Parent.Adapters.LobbyWhiteboxAdapter)

local boot = LobbyWhiteboxAdapter.init()
local slotState = LobbyLayoutRules.createState(boot.maxPlayers)

local function ownerLabel(player: Player): string
	if player.DisplayName ~= "" then
		return player.DisplayName
	end
	return player.Name
end

local function assignPlayer(player: Player)
	local ok, nextState, slotIndex = LobbyLayoutRules.assignSlot(slotState, player.UserId)
	if not ok or slotIndex == nil or type(nextState) ~= "table" then
		return
	end
	slotState = nextState :: LobbyLayoutRules.LobbySlotState
	LobbyWhiteboxAdapter.setPlotOwner(slotIndex, player.UserId, ownerLabel(player))
end

local function releasePlayer(player: Player)
	local slotIndex = slotState.slotByUser[player.UserId]
	slotState = LobbyLayoutRules.releaseSlot(slotState, player.UserId)
	if slotIndex ~= nil then
		LobbyWhiteboxAdapter.setPlotOwner(slotIndex, nil, nil)
	end
end

local addedConnection = Players.PlayerAdded:Connect(assignPlayer)
local removingConnection = Players.PlayerRemoving:Connect(releasePlayer)
for _, player in Players:GetPlayers() do
	assignPlayer(player)
end

game:BindToClose(function()
	addedConnection:Disconnect()
	removingConnection:Disconnect()
end)
