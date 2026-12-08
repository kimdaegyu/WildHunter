--!strict
-- Player persistence schema & validation for WildHunter (DocumentService v1.2.2).
-- Do NOT change storeName / scope / keyPrefix after live launch.
-- Gold and weapon mastery are 8-byte finite numbers in 0..1e250, including fractional values.

local CURRENCY_MAX = 1e250

export type ProfileMonster = {
	uid: string,
	monsterId: number,
	gradeId: number,
}

export type ProfileEgg = {
	uid: string,
	eggId: number,
	placedAt: number,
	hatchReadyAt: number,
}

export type WeaponMastery = {
	Greatsword: number,
	Hammer: number,
	DualBlades: number,
	Staff: number,
}

export type PlayerProfile = {
	schemaVersion: number,
	gold: number,
	gems: number,
	hunterLevel: number,
	hunterExp: number,
	unlockedZoneId: number,
	highestBossId: number,
	penLevel: number,
	dummyLevel: number,
	weaponMastery: WeaponMastery,
	penEggs: { ProfileEgg },
	penMonsters: { ProfileMonster },
	monsterInventory: { ProfileMonster },
	lastActiveUnix: number,
}

local WEAPON_TYPES = { "Greatsword", "Hammer", "DualBlades", "Staff" }

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isNonNegativeInt(value: any): boolean
	return isFiniteNumber(value) and value >= 0 and value % 1 == 0
end

local function isPositiveInt(value: any): boolean
	return isNonNegativeInt(value) and value >= 1
end

local function isCurrency(value: any): boolean
	return isFiniteNumber(value) and value >= 0 and value <= CURRENCY_MAX
end

local function isTimestamp(value: any): boolean
	return isFiniteNumber(value) and value >= 0
end

local function isArray(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	local count = 0
	for _ in pairs(value) do
		count += 1
	end
	return count == #value
end

local function isMonsterEntry(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	return type(value.uid) == "string"
		and isPositiveInt(value.monsterId)
		and isPositiveInt(value.gradeId)
		and value.gradeId <= 5
end

local function isEggEntry(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	return type(value.uid) == "string"
		and isPositiveInt(value.eggId)
		and isTimestamp(value.placedAt)
		and isTimestamp(value.hatchReadyAt)
end

local function isEntryList(value: any, checkEntry: (any) -> boolean): boolean
	if not isArray(value) then
		return false
	end
	for _, entry in ipairs(value) do
		if not checkEntry(entry) then
			return false
		end
	end
	return true
end

local function isWeaponMastery(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	for _, weaponType in ipairs(WEAPON_TYPES) do
		if not isCurrency(value[weaponType]) then
			return false
		end
	end
	return true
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
		hunterLevel = 1,
		hunterExp = 0,
		unlockedZoneId = 1,
		highestBossId = 0,
		penLevel = 1,
		dummyLevel = 1,
		weaponMastery = {
			Greatsword = 0,
			Hammer = 0,
			DualBlades = 0,
			Staff = 0,
		},
		penEggs = {},
		penMonsters = {},
		monsterInventory = {},
		lastActiveUnix = 0,
	} :: PlayerProfile,
	check = function(value: any): (boolean, any)
		if type(value) ~= "table" then
			return false, value
		end
		local valid = isNonNegativeInt(value.schemaVersion)
			and isCurrency(value.gold)
			and isNonNegativeInt(value.gems)
			and isPositiveInt(value.hunterLevel)
			and isNonNegativeInt(value.hunterExp)
			and isPositiveInt(value.unlockedZoneId)
			and isNonNegativeInt(value.highestBossId)
			and isPositiveInt(value.penLevel)
			and isPositiveInt(value.dummyLevel)
			and isWeaponMastery(value.weaponMastery)
			and isEntryList(value.penEggs, isEggEntry)
			and isEntryList(value.penMonsters, isMonsterEntry)
			and isEntryList(value.monsterInventory, isMonsterEntry)
			and isNonNegativeInt(value.lastActiveUnix)
		return valid, value
	end,
	migrations = {},
}

return DataConfig
