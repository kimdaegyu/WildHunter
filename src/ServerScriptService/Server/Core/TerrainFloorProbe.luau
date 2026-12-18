--!strict
-- Server probe for authored Lego lobby and dungeon floors.

local Workspace = game:GetService("Workspace")

local TerrainFloorProbe = {}

local LOBBY_MAP_NAME = "WildHunterLobbyMap"
local DUNGEON_FOLDER_NAME = "WildHunterDungeons"
local AUTHORED_FLOOR_ATTRIBUTE = "AuthoredLegoFloorY"

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function childHasAuthoredFloor(parent: Instance, originY: number): boolean
	for _, child in parent:GetChildren() do
		local attrY = child:GetAttribute(AUTHORED_FLOOR_ATTRIBUTE)
		if type(attrY) == "number" and isFinite(attrY) and math.abs(attrY - originY) <= 1 then
			return true
		end
	end
	return false
end

function TerrainFloorProbe.hasLegoLobbyMap(): boolean
	return Workspace:FindFirstChild(LOBBY_MAP_NAME) ~= nil
end

function TerrainFloorProbe.hasFloorAt(originY: number): boolean
	local safeOriginY = originY
	if type(originY) ~= "number" or not isFinite(originY) then
		safeOriginY = 0
	end
	if math.abs(safeOriginY) <= 1 and Workspace:FindFirstChild(LOBBY_MAP_NAME) ~= nil then
		return true
	end
	if childHasAuthoredFloor(Workspace, safeOriginY) then
		return true
	end
	local dungeons = Workspace:FindFirstChild(DUNGEON_FOLDER_NAME)
	if dungeons ~= nil and childHasAuthoredFloor(dungeons, safeOriginY) then
		return true
	end
	return false
end

return TerrainFloorProbe
