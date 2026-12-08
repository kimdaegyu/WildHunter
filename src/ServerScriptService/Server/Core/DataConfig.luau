--!strict
-- Player persistence schema & validation for WildHunter (DocumentService v1.2.2).
-- Do NOT change storeName / scope / keyPrefix after live launch.

export type PlayerProfile = {
	schemaVersion: number,
	gold: number,
	gems: number,
	unlockedZoneId: number,
	highestBossId: number,
}

local function isNonNegativeInt(value: any): boolean
	return type(value) == "number" and value >= 0 and value < math.huge and value % 1 == 0
end

local DataConfig = {
	storeName = "WildHunter_Player_v1",
	studioScope = "studio",
	liveScope = "live",
	keyPrefix = "Player_",
	default = {
		schemaVersion = 1,
		gold = 0,
		gems = 0,
		unlockedZoneId = 1,
		highestBossId = 0,
	} :: PlayerProfile,
	check = function(value: any): (boolean, any)
		if type(value) ~= "table" then
			return false, value
		end
		local valid = isNonNegativeInt(value.schemaVersion)
			and isNonNegativeInt(value.gold)
			and isNonNegativeInt(value.gems)
			and isNonNegativeInt(value.unlockedZoneId)
			and isNonNegativeInt(value.highestBossId)
		return valid, value
	end,
	migrations = {},
}

return DataConfig
