--!strict
-- Builds dungeon floor, monster, and boss-pattern configs from parsed sheet rows.
-- Pure Luau: callers pass rows. Missing consts fall back to the M5 defaults.

local loadModule = require :: any
local rulesFolder = if script then (script.Parent.Parent :: any).Rules else nil
local BossCombatFSM = if rulesFolder then require(rulesFolder.BossCombatFSM) else loadModule("../Rules/BossCombatFSM")
local DungeonLayoutRules = if rulesFolder
	then require(rulesFolder.DungeonLayoutRules)
	else loadModule("../Rules/DungeonLayoutRules")
local DungeonSessionRules = if rulesFolder
	then require(rulesFolder.DungeonSessionRules)
	else loadModule("../Rules/DungeonSessionRules")
local LegoTerrainRules = if rulesFolder
	then require(rulesFolder.LegoTerrainRules)
	else loadModule("../Rules/LegoTerrainRules")
local BossGymComedyRules = if rulesFolder
	then require(rulesFolder.BossGymComedyRules)
	else loadModule("../Rules/BossGymComedyRules")

local DungeonTableLoader = {}

export type DungeonTablesInput = {
	consts: { { [string]: string } },
	dungeons: { { [string]: string } },
	monsters: { { [string]: string } },
	bossParts: { { [string]: string } },
	bossPatterns: { { [string]: string } },
	mobWeapons: { { [string]: string } }?,
}

export type MobAttackMode = "Melee" | "Projectile" | "Lob"

export type MobWeaponConfig = {
	id: number,
	code: string,
	prefabName: string,
	attackMode: MobAttackMode,
	attackRange: number,
	attackCooldownSec: number,
	attackDurationSec: number,
	hitTimingSec: number,
	hitRadius: number,
	hitAngleDeg: number,
	projectileSpeed: number,
	projectileMaxRange: number,
	projectilePrefabName: string,
	projectileColorHex: string,
	attackAnimClip: string,
	gripOffsetPos: string,
	gripOffsetRotDeg: string,
}

export type MobCombatProfile = {
	weaponId: number,
	weaponPrefabName: string,
	attackMode: MobAttackMode,
	attackRange: number,
	attackCooldownSec: number,
	attackDurationSec: number,
	hitTimingSec: number,
	hitRadius: number,
	hitAngleDeg: number,
	projectileSpeed: number,
	projectileMaxRange: number,
	projectilePrefabName: string,
	projectileColorHex: string,
	moveSpeed: number,
	aggroRadius: number,
	idleAnimClip: string,
	moveAnimClip: string,
	attackAnimClip: string,
}

export type MobSpawnEntry = {
	monsterId: number,
	count: number,
}

export type PackLane = "Center" | "Left" | "Right"

export type LanePackSpec = {
	lane: PackLane,
	order: number,
	pathT: number?,
	spawns: { MobSpawnEntry },
}

export type SideFeatureSpec = {
	lane: PackLane,
	kind: string,
	pathT: number,
}

export type MatDropEntry = {
	itemId: number,
	minCount: number,
	maxCount: number,
	chance: number,
}

export type DungeonEntryMode = "Solo" | "Party"

export type FloorConfig = {
	floor: number,
	nameKey: string,
	unlockHunterLv: number,
	recommendedHunterLv: number,
	floorMaxItemLv: number,
	unlockEquipSlot: string,
	originY: number,
	entryMode: DungeonEntryMode,
	bossArenaDiameter: number,
	portalToBossDist: number,
	maxPlayers: number,
	mobPool: { MobSpawnEntry },
	lanePacks: { LanePackSpec },
	sideFeatures: { SideFeatureSpec },
	mobRespawnSec: number,
	bossMonsterId: number,
	bossComedyPool: { BossGymComedyRules.ComedyPatternId }?,
	bossRespawnSec: number,
	hpMults: DungeonSessionRules.HpMultipliers,
	floorColorHex: string,
	pathAccentColorHex: string,
	wallColorHex: string,
	waterColorHex: string,
	mountainColorHex: string,
	layoutVariant: string,
	arenaShape: DungeonLayoutRules.ArenaShapeId,
	bridgeStyle: string,
	lightingTier: number,
	floorMatVariant: string,
}

export type MonsterConfig = {
	id: number,
	nameKey: string,
	isBoss: boolean,
	isElite: boolean,
	baseHp: number,
	baseDamage: number,
	hunterExp: number,
	goldDrop: number,
	stunThreshold: number,
	knockdownThreshold: number,
	eggDropId: number?,
	eggDropChance: number,
	matDrops: { MatDropEntry },
	prefabName: string,
	stunDurationSec: number,
	knockdownDurationSec: number,
	enrageHpRatio: number,
	enrageSpeedMult: number,
	enrageDamageMult: number,
	headHitHeightStuds: number,
	mobWeaponId: number?,
	moveSpeed: number?,
	attackSpeedMult: number?,
	patternCastSpeedMult: number,
	chargeWidthMult: number,
	chargeSpeedMult: number,
	attackIntervalMult: number,
	recoveryMult: number,
	minComboCount: number,
	maxComboCount: number,
	comboContinueChance: number,
	comboRecoverySec: number?,
	aggroRadius: number?,
	idleAnimClip: string?,
	moveAnimClip: string?,
	attackAnimClip: string?,
}

export type LoadedDungeonData = {
	scaleDownDelaySec: number,
	dungeonSizeStuds: number,
	floorsByNumber: { [number]: FloorConfig },
	floorList: { FloorConfig },
	monstersById: { [number]: MonsterConfig },
	bossPartsByMonsterId: { [number]: { BossCombatFSM.BossPartConfig } },
	bossPatternsByMonsterId: { [number]: { BossCombatFSM.BossPatternConfig } },
	mobWeaponsById: { [number]: MobWeaponConfig },
	useTempCombatPrefabs: boolean,
	tempSwarmTestCount: number,
	packTriggerRadiusStuds: number,
	packSleepRadiusStuds: number,
	bossClearReturnDelaySec: number,
	eliteEquipDropCount: number,
	buffShrineDurationSec: number,
	buffShrineAtkBonus: number,
	buffShrineMoveSpeedBonus: number,
	bossReviveCooldownSec: number?,
	bossFreeReviveMaxCount: number?,
	bossReviveInvulnSec: number?,
	bossReviveDecisionTimeoutSec: number?,
	bossTimeLimitSec: number?,
	bossTimeWarnThresholdSec: number?,
	bossComedyConfig: BossGymComedyRules.ComedyConfig?,
}

local DEFAULT_CONSTS: { [string]: number } = {
	HpScaleDownDelaySec = 10,
	DungeonSizeStuds = 500,
	TempSwarmTestCount = 0,
	MobPackTriggerRadiusStuds = 95,
	MobPackSleepRadiusStuds = 165,
	BossClearReturnDelaySec = 10,
	EliteEquipDropCount = 1,
	BuffShrineDurationSec = 60,
	BuffShrineAtkBonus = 0.25,
	BuffShrineMoveSpeedBonus = 0.20,
	BossReviveCooldownSec = 10,
	BossFreeReviveMaxCount = 2,
	BossReviveInvulnSec = 3,
	BossReviveDecisionTimeoutSec = 30,
	BossTimeLimitSec = 180,
	BossTimeWarnThresholdSec = 10,
	BossComedyMinElapsedSec = 12,
	BossComedyHpGateRatio = 0.65,
	BossComedyFallbackElapsedSec = 35,
	BossComedyMinHpRatio = 0.15,
	BossComedyCooldownSec = 40,
	BossComedyMaxPerEncounter = 3,
	BossG02MirrorHpRatio = 0.04,
	BossG02FlexDurationSec = 7.5,
	BossG02ShatterDownSec = 5.5,
	BossG02TailBreakMult = 3,
	BossG03TotalReps = 5,
	BossG03LegKnockdownMult = 3,
	BossG03ToppleThresholdRatio = 0.75,
	BossG03ToppleDownSec = 5,
	BossG03ExhaustedSec = 2.5,
	BossG03ShockwaveDamageMult = 0.85,
	BossG01TargetClearSec = 55,
	BossG01InterruptDpsSec = 3,
	BossG01DrinkDurationSec = 5,
	BossG01InterruptDownSec = 5,
	BossG01RageDurationSec = 8,
	BossG01RageDamageMult = 1.4,
	BossG01RageSpeedMult = 1.3,
	BossG01RageExhaustedSec = 2,
	BossG04TotalSwings = 3,
	BossG04FlightSpeed = 184,
	BossG04FlightDamageMult = 1.15,
	BossG04BounceDamageMult = 0.95,
	BossG04BounceDurationSec = 0.6,
	BossG04OffBalanceSec = 3.8,
	BossG04CounterDpsSec = 1.6,
	BossG04ToppleDownSec = 5,
	BossG06RunDurationSec = 10,
	BossG06ButtonCooldownSec = 0.45,
	BossG06OverdriveWindupSec = 0.45,
	BossG06LaunchDurationSec = 0.7,
	BossG06WallCrashFallSec = 1.15,
	BossG06WallCrashDownSec = 5,
	BossG06LaunchApexHeight = 10,
	BossG05TotalReps = 5,
	BossG05ShockwaveDamageMult = 0.85,
	BossG05FinisherDamageMult = 1.1,
	BossG05LaneHalfWidth = 5.5,
	BossG05LaneLength = 68,
	BossG05CrushDpsSec = 2.6,
	BossG05CrushDownSec = 5,
	BossG05ExhaustedSec = 2,
	BossG07RaceTimeoutSec = 14,
	BossG07PickupRadius = 7,
	BossG07BellySlamRadius = 24,
	BossG07BellySlamDamageMult = 1.15,
	BossG07PlayerHealRatio = 0.25,
	BossG07PlayerAtkBonusPerStack = 0.25,
	BossG07PlayerBuffDurationSec = 10,
	BossG07TantrumDownSec = 5,
	BossG08WinsRequired = 2,
	BossG08TelegraphBaseSec = 1.15,
	BossG08WindowBaseSec = 0.65,
	BossG08EarlyLockoutSec = 0.4,
	BossG08RoundShockwaveRadius = 22,
	BossG08ChampionShockwaveRadius = 26,
	BossG08ChampionShockwaveDamageMult = 1.25,
	BossG08CollapseDownSec = 5.5,
}

local MOB_ATTACK_MODES: { string } = { "Melee", "Projectile", "Lob" }
local DEFAULT_MOVE_SPEED = 11
local DEFAULT_AGGRO_RADIUS = 55
local DEFAULT_GRIP_CSV = "0,0,0"
local FALLBACK_ATTACK_RANGE = 5.5
local FALLBACK_COOLDOWN_SEC = 1.4
local FALLBACK_DURATION_SEC = 0.6
local FALLBACK_HIT_RADIUS = 2.5
local FALLBACK_HIT_ANGLE_DEG = 120
local FALLBACK_PROJECTILE_COLOR = "#F59E0B"
local FOREST_FLOOR_COLOR = "#49BA4E"
local FOREST_PATH_COLOR = "#C79B68"
local FOREST_WALL_COLOR = "#A9B4C2"
local FOREST_WATER_COLOR = "#38C6F4"
local FOREST_MOUNTAIN_COLOR = "#3EA654"

local function readNumber(row: { [string]: string }, key: string): number?
	local raw = row[key]
	if type(raw) ~= "string" then
		return nil
	end
	local value = tonumber(raw)
	if value == nil or value ~= value or value >= math.huge or value <= -math.huge then
		return nil
	end
	return value
end

local function readText(row: { [string]: string }, key: string): string?
	local value = row[key]
	if type(value) ~= "string" or value == "" then
		return nil
	end
	return value
end

local function trimmedText(row: { [string]: string }, key: string, fallback: string): string
	local value = readText(row, key)
	return if value then string.match(value, "^%s*(%S.-)%s*$") or fallback else fallback
end

local function constValue(rows: { { [string]: string } }, key: string): number
	local fallback = DEFAULT_CONSTS[key]
	for _, row in rows do
		if row.Key == key then
			local value = readNumber(row, "Value")
			if value ~= nil then
				return value
			end
		end
	end
	return fallback
end

local function constBool(rows: { { [string]: string } }, key: string, fallback: boolean): boolean
	for _, row in rows do
		if row.Key == key then
			local value = row.Value
			if type(value) == "string" then
				local upper = string.upper(value)
				if upper == "TRUE" or upper == "1" or upper == "YES" then
					return true
				end
				if upper == "FALSE" or upper == "0" or upper == "NO" then
					return false
				end
			end
		end
	end
	return fallback
end

local function readHexColor(row: { [string]: string }, key: string, fallback: string): string
	local value = readText(row, key)
	if value == nil then
		return fallback
	end
	local trimmed = string.match(value, "^%s*(.-)%s*$") or ""
	local body = trimmed
	if string.sub(body, 1, 1) == "#" then
		body = string.sub(body, 2)
	end
	if #body == 6 and string.match(body, "^[0-9A-Fa-f]+$") ~= nil then
		if string.sub(trimmed, 1, 1) == "#" then
			return trimmed
		end
		return "#" .. body
	end
	return fallback
end

local function readRaw(row: { [string]: string }, key: string, fallback: string): string
	local value = row[key]
	if type(value) ~= "string" or value == "" then
		return fallback
	end
	return value
end

local function finiteOr(value: number?, fallback: number): number
	if value == nil or value ~= value or value >= math.huge or value <= -math.huge then
		return fallback
	end
	return value
end

local function positiveOr(value: number?, fallback: number): number
	if value ~= nil and value == value and value > 0 and value < math.huge then
		return value
	end
	return fallback
end

local function parseFiniteNumber(raw: any): number?
	local value: number? = nil
	if type(raw) == "number" then
		value = raw
	elseif type(raw) == "string" and raw ~= "" then
		value = tonumber(raw)
	end
	if value == nil or value ~= value or value >= math.huge or value <= -math.huge then
		return nil
	end
	return value
end

local function positiveFiniteOr(raw: any, fallback: number): number
	local value = parseFiniteNumber(raw)
	if value ~= nil and value > 0 then
		return value
	end
	return fallback
end

local function positiveIntOr(raw: any, fallback: number): number
	local value = parseFiniteNumber(raw)
	if value ~= nil and value >= 1 and value == math.floor(value) then
		return value
	end
	return fallback
end

local function clampChanceOr(raw: any, fallback: number): number
	local value = parseFiniteNumber(raw)
	if value == nil then
		return fallback
	end
	return math.clamp(value, 0, 1)
end

local function optionalPositiveFinite(raw: any): number?
	local value = parseFiniteNumber(raw)
	if value ~= nil and value > 0 then
		return value
	end
	return nil
end

local function blankToEmpty(value: string?): string
	if type(value) == "string" then
		return value
	end
	return ""
end

local function readOr(row: { [string]: string }, key: string, fallback: number): number
	local value = readNumber(row, key)
	if value == nil then
		return fallback
	end
	return value
end

local function readNonNegOr(row: { [string]: string }, key: string, fallback: number): number
	local value = readNumber(row, key)
	if value == nil or value < 0 then
		return fallback
	end
	return value
end

local function readOptionalNumber(row: { [string]: string }, key: string): number?
	local raw = row[key]
	if type(raw) ~= "string" or raw == "" then
		return nil
	end
	return readNumber(row, key)
end

local function readEnum(row: { [string]: string }, key: string, allowed: { string }, fallback: string): string
	local raw = row[key]
	if type(raw) == "string" then
		for _, name in allowed do
			if name == raw then
				return raw
			end
		end
	end
	return fallback
end

local BREAK_FX_STYLES: { string } = { "HeadCrown", "BackChains", "TailShackle", "None" }
local PATTERN_CATEGORIES: { string } = { "Melee", "Charge", "LeapSlam", "AoE", "Roar", "Combo" }
local TELEGRAPH_SHAPES: { [string]: boolean } = {
	Circle = true,
	Cone = true,
	Rect = true,
	Line = true,
	Donut = true,
	Cross = true,
	Star = true,
	Pizza = true,
	ExpandingJumpRing = true,
	Ring = true,
}
local DAMAGE_STATES: { [string]: BossCombatFSM.BossDamageState } = {
	Vulnerable = "Vulnerable",
	HyperArmor = "HyperArmor",
	SuperArmorHard = "SuperArmorHard",
	Invulnerable = "Invulnerable",
	Reflect = "Reflect",
	GroggyExpose = "GroggyExpose",
}
local TARGET_RULES: { [string]: boolean } = {
	MainAggro = true,
	Farthest = true,
	RandomSubTarget = true,
	AllInArena = true,
}
local IMPACT_TYPES: { string } = { "Flinch", "Knockback", "Launch", "Knockdown", "RoarStun" }
local SHAKE_PRESETS: { string } = { "None", "Light", "Medium", "Heavy", "Ultra" }

local ENTRY_MODES: { [string]: DungeonEntryMode } = {
	Solo = "Solo",
	Party = "Party",
	["개인용"] = "Solo",
	["파티용"] = "Party",
}

local function readEntryMode(row: { [string]: string }): DungeonEntryMode
	local raw = row.EntryMode
	if type(raw) == "string" then
		local mode = ENTRY_MODES[raw]
		if mode ~= nil then
			return mode
		end
	end
	return "Party"
end

local function readDamageState(row: { [string]: string }, key: string): BossCombatFSM.BossDamageState?
	local value = readText(row, key)
	return if value ~= nil then DAMAGE_STATES[value] else nil
end

local function readTargetRule(row: { [string]: string }): string?
	local value = readText(row, "TargetRule")
	return if value ~= nil and TARGET_RULES[value] == true then value else nil
end

local function readBool(row: { [string]: string }, key: string): boolean
	local value = row[key]
	if type(value) ~= "string" then
		return false
	end
	local upper = string.upper(value)
	return upper == "TRUE" or upper == "1" or upper == "YES"
end

local function parseHitZone(value: string): BossCombatFSM.HitZone?
	if value == "Weak" or value == "Normal" or value == "Armored" then
		return value :: BossCombatFSM.HitZone
	end
	return nil
end

local function clampChance(value: number): number
	if value < 0 then
		return 0
	end
	if value > 1 then
		return 1
	end
	return value
end

local function parseMatDrops(raw: string?): { MatDropEntry }
	local entries: { MatDropEntry } = {}
	if type(raw) ~= "string" or raw == "" then
		return entries
	end
	for segment in string.gmatch(raw, "[^;]+") do
		local trimmed = string.match(segment, "^%s*(.-)%s*$")
		if trimmed ~= nil and trimmed ~= "" then
			local idText, minText, maxText, chanceText = string.match(trimmed, "^(%d+):(%d+)%-(%d+):(%-?%d*%.?%d+)$")
			if idText ~= nil and minText ~= nil and maxText ~= nil and chanceText ~= nil then
				local itemId = tonumber(idText)
				local minCount = tonumber(minText)
				local maxCount = tonumber(maxText)
				local chance = tonumber(chanceText)
				if
					itemId ~= nil
					and minCount ~= nil
					and maxCount ~= nil
					and chance ~= nil
					and itemId > 0
					and minCount >= 1
					and maxCount >= minCount
					and chance == chance
					and chance < math.huge
					and chance > -math.huge
				then
					table.insert(entries, {
						itemId = itemId,
						minCount = minCount,
						maxCount = maxCount,
						chance = clampChance(chance),
					})
				end
			end
		end
	end
	return entries
end

local function parseMobPool(raw: string?): { MobSpawnEntry }
	local entries: { MobSpawnEntry } = {}
	if type(raw) ~= "string" or raw == "" then
		return entries
	end
	for segment in string.gmatch(raw, "[^;]+") do
		local trimmed = string.match(segment, "^%s*(.-)%s*$")
		if trimmed ~= nil and trimmed ~= "" then
			local idText, countText = string.match(trimmed, "^(%d+):(%d+)$")
			if idText ~= nil and countText ~= nil then
				local monsterId = tonumber(idText)
				local count = tonumber(countText)
				if monsterId ~= nil and count ~= nil and monsterId > 0 and count > 0 then
					table.insert(entries, {
						monsterId = monsterId,
						count = count,
					})
				end
			end
		end
	end
	return entries
end

local PACK_LANES: { [string]: PackLane } = {
	Center = "Center",
	Left = "Left",
	Right = "Right",
}

local function parseSpawnList(raw: string): { MobSpawnEntry }
	local entries: { MobSpawnEntry } = {}
	for piece in string.gmatch(raw, "[^,]+") do
		local trimmed = string.match(piece, "^%s*(.-)%s*$")
		if trimmed ~= nil and trimmed ~= "" then
			local idText, countText = string.match(trimmed, "^(%d+):(%d+)$")
			if idText ~= nil and countText ~= nil then
				local monsterId = tonumber(idText)
				local count = tonumber(countText)
				if monsterId ~= nil and count ~= nil and monsterId > 0 and count > 0 then
					table.insert(entries, {
						monsterId = monsterId,
						count = count,
					})
				end
			end
		end
	end
	return entries
end

local function parseLanePacks(raw: string?, lane: PackLane): { LanePackSpec }
	local specs: { LanePackSpec } = {}
	if type(raw) ~= "string" or raw == "" then
		return specs
	end
	for segment in string.gmatch(raw, "[^;]+") do
		local trimmed = string.match(segment, "^%s*(.-)%s*$")
		if trimmed ~= nil and trimmed ~= "" then
			local body = trimmed
			local pathT: number? = nil
			if string.find(trimmed, "@", 1, true) ~= nil then
				local spawnText, tText = string.match(trimmed, "^(.-)@(%-?%d*%.?%d+)$")
				local parsedT = if tText ~= nil then tonumber(tText) else nil
				if
					spawnText == nil
					or parsedT == nil
					or parsedT ~= parsedT
					or parsedT >= math.huge
					or parsedT <= -math.huge
				then
					continue
				end
				body = spawnText
				pathT = math.clamp(parsedT, 0.05, 0.95)
			end
			local spawns = parseSpawnList(body)
			if #spawns > 0 then
				table.insert(specs, {
					lane = lane,
					order = #specs + 1,
					pathT = pathT,
					spawns = spawns,
				})
			end
		end
	end
	return specs
end

local function parseSideFeatures(raw: string?): { SideFeatureSpec }
	local specs: { SideFeatureSpec } = {}
	if type(raw) ~= "string" or raw == "" then
		return specs
	end
	for segment in string.gmatch(raw, "[^;]+") do
		local trimmed = string.match(segment, "^%s*(.-)%s*$")
		if trimmed ~= nil and trimmed ~= "" then
			local laneText, kind, tText = string.match(trimmed, "^(%a+):([%w_]+)@(%-?%d*%.?%d+)$")
			if laneText == nil then
				laneText, kind = string.match(trimmed, "^(%a+):([%w_]+)$")
				tText = nil
			end
			local lane = if laneText ~= nil then PACK_LANES[laneText] else nil
			if lane ~= nil and kind ~= nil and kind ~= "" then
				local pathT = 0.5
				local accepted = true
				if tText ~= nil then
					local parsed = tonumber(tText)
					if parsed == nil or parsed ~= parsed or parsed >= math.huge or parsed <= -math.huge then
						accepted = false
					else
						pathT = math.clamp(parsed, 0, 1)
					end
				end
				if accepted then
					table.insert(specs, {
						lane = lane,
						kind = kind,
						pathT = pathT,
					})
				end
			end
		end
	end
	return specs
end

local function appendLanePacks(packs: { LanePackSpec }, raw: string?, lane: PackLane)
	for _, spec in parseLanePacks(raw, lane) do
		table.insert(packs, spec)
	end
end

local function appendList(groups: { [number]: { any } }, monsterId: number): { any }
	local list = groups[monsterId]
	if list == nil then
		list = {}
		groups[monsterId] = list
	end
	return list
end

function DungeonTableLoader.resolveMobCombatProfile(
	monster: MonsterConfig?,
	mobWeaponsById: { [number]: MobWeaponConfig }?
): MobCombatProfile
	local speedMult = 1
	if monster ~= nil then
		speedMult = math.clamp(finiteOr(monster.attackSpeedMult, 1), 0.25, 4)
	end

	local weapon: MobWeaponConfig? = nil
	local weaponId = 0
	if monster ~= nil and monster.mobWeaponId ~= nil and monster.mobWeaponId ~= 0 and mobWeaponsById ~= nil then
		weapon = mobWeaponsById[monster.mobWeaponId]
		if weapon ~= nil then
			weaponId = weapon.id
		end
	end

	local attackMode: MobAttackMode = "Melee"
	local weaponPrefabName = ""
	local attackRange = FALLBACK_ATTACK_RANGE
	local attackCooldownSec = FALLBACK_COOLDOWN_SEC / speedMult
	local attackDurationSec = FALLBACK_DURATION_SEC / speedMult
	local hitTimingSec = 0
	local hitRadius = FALLBACK_HIT_RADIUS
	local hitAngleDeg = FALLBACK_HIT_ANGLE_DEG
	local projectileSpeed = 0
	local projectileMaxRange = 0
	local projectilePrefabName = ""
	local projectileColorHex = FALLBACK_PROJECTILE_COLOR
	local weaponAttackClip = ""

	if weapon ~= nil then
		attackMode = weapon.attackMode
		weaponPrefabName = weapon.prefabName
		attackRange = weapon.attackRange
		attackCooldownSec = math.max(0.25, weapon.attackCooldownSec / speedMult)
		attackDurationSec = math.clamp(weapon.attackDurationSec / speedMult, 0.15, attackCooldownSec)
		hitTimingSec = math.clamp(weapon.hitTimingSec / speedMult, 0, attackDurationSec)
		hitRadius = weapon.hitRadius
		hitAngleDeg = weapon.hitAngleDeg
		projectileSpeed = weapon.projectileSpeed
		projectileMaxRange = weapon.projectileMaxRange
		projectilePrefabName = weapon.projectilePrefabName
		projectileColorHex = weapon.projectileColorHex
		weaponAttackClip = weapon.attackAnimClip
	end

	local idleAnimClip = ""
	local moveAnimClip = ""
	local attackAnimClip = weaponAttackClip
	local moveSpeed = DEFAULT_MOVE_SPEED
	local aggroRadius = DEFAULT_AGGRO_RADIUS
	if monster ~= nil then
		idleAnimClip = blankToEmpty(monster.idleAnimClip)
		moveAnimClip = blankToEmpty(monster.moveAnimClip)
		if monster.attackAnimClip ~= nil and monster.attackAnimClip ~= "" then
			attackAnimClip = monster.attackAnimClip
		end
		moveSpeed = positiveOr(monster.moveSpeed, DEFAULT_MOVE_SPEED)
		aggroRadius = positiveOr(monster.aggroRadius, DEFAULT_AGGRO_RADIUS)
	end

	return {
		weaponId = weaponId,
		weaponPrefabName = weaponPrefabName,
		attackMode = attackMode,
		attackRange = attackRange,
		attackCooldownSec = attackCooldownSec,
		attackDurationSec = attackDurationSec,
		hitTimingSec = hitTimingSec,
		hitRadius = hitRadius,
		hitAngleDeg = hitAngleDeg,
		projectileSpeed = projectileSpeed,
		projectileMaxRange = projectileMaxRange,
		projectilePrefabName = projectilePrefabName,
		projectileColorHex = projectileColorHex,
		moveSpeed = moveSpeed,
		aggroRadius = aggroRadius,
		idleAnimClip = idleAnimClip,
		moveAnimClip = moveAnimClip,
		attackAnimClip = attackAnimClip,
	}
end

function DungeonTableLoader.build(tables: DungeonTablesInput): LoadedDungeonData
	local scaleDownDelaySec = constValue(tables.consts, "HpScaleDownDelaySec")
	local dungeonSizeStuds = constValue(tables.consts, "DungeonSizeStuds")
	local packTriggerRadiusStuds = constValue(tables.consts, "MobPackTriggerRadiusStuds")
	local packSleepRadiusStuds = constValue(tables.consts, "MobPackSleepRadiusStuds")
	local bossClearReturnDelaySec = constValue(tables.consts, "BossClearReturnDelaySec")
	local eliteEquipDropCount = constValue(tables.consts, "EliteEquipDropCount")
	local buffShrineDurationSec = constValue(tables.consts, "BuffShrineDurationSec")
	local buffShrineAtkBonus = constValue(tables.consts, "BuffShrineAtkBonus")
	local buffShrineMoveSpeedBonus = constValue(tables.consts, "BuffShrineMoveSpeedBonus")
	local bossReviveCooldownSec = constValue(tables.consts, "BossReviveCooldownSec")
	local bossFreeReviveMaxCount = constValue(tables.consts, "BossFreeReviveMaxCount")
	local bossReviveInvulnSec = constValue(tables.consts, "BossReviveInvulnSec")
	local bossReviveDecisionTimeoutSec = constValue(tables.consts, "BossReviveDecisionTimeoutSec")
	local bossTimeLimitSec = constValue(tables.consts, "BossTimeLimitSec")
	local bossTimeWarnThresholdSec = constValue(tables.consts, "BossTimeWarnThresholdSec")
	local bossComedyConfig = BossGymComedyRules.resolveConfig({
		minElapsedSec = constValue(tables.consts, "BossComedyMinElapsedSec"),
		hpGateRatio = constValue(tables.consts, "BossComedyHpGateRatio"),
		fallbackElapsedSec = constValue(tables.consts, "BossComedyFallbackElapsedSec"),
		minHpRatio = constValue(tables.consts, "BossComedyMinHpRatio"),
		cooldownSec = constValue(tables.consts, "BossComedyCooldownSec"),
		maxPerEncounter = constValue(tables.consts, "BossComedyMaxPerEncounter"),
		g02MirrorHpRatio = constValue(tables.consts, "BossG02MirrorHpRatio"),
		g02FlexDurationSec = constValue(tables.consts, "BossG02FlexDurationSec"),
		g02ShatterDownSec = constValue(tables.consts, "BossG02ShatterDownSec"),
		g02TailBreakMult = constValue(tables.consts, "BossG02TailBreakMult"),
		g03TotalReps = constValue(tables.consts, "BossG03TotalReps"),
		g03LegKnockdownMult = constValue(tables.consts, "BossG03LegKnockdownMult"),
		g03ToppleThresholdRatio = constValue(tables.consts, "BossG03ToppleThresholdRatio"),
		g03ToppleDownSec = constValue(tables.consts, "BossG03ToppleDownSec"),
		g03ExhaustedSec = constValue(tables.consts, "BossG03ExhaustedSec"),
		g03ShockwaveDamageMult = constValue(tables.consts, "BossG03ShockwaveDamageMult"),
		g01TargetClearSec = constValue(tables.consts, "BossG01TargetClearSec"),
		g01InterruptDpsSec = constValue(tables.consts, "BossG01InterruptDpsSec"),
		g01DrinkDurationSec = constValue(tables.consts, "BossG01DrinkDurationSec"),
		g01InterruptDownSec = constValue(tables.consts, "BossG01InterruptDownSec"),
		g01RageDurationSec = constValue(tables.consts, "BossG01RageDurationSec"),
		g01RageDamageMult = constValue(tables.consts, "BossG01RageDamageMult"),
		g01RageSpeedMult = constValue(tables.consts, "BossG01RageSpeedMult"),
		g01RageExhaustedSec = constValue(tables.consts, "BossG01RageExhaustedSec"),
		g04TotalSwings = constValue(tables.consts, "BossG04TotalSwings"),
		g04FlightSpeed = constValue(tables.consts, "BossG04FlightSpeed"),
		g04FlightDamageMult = constValue(tables.consts, "BossG04FlightDamageMult"),
		g04BounceDamageMult = constValue(tables.consts, "BossG04BounceDamageMult"),
		g04BounceDurationSec = constValue(tables.consts, "BossG04BounceDurationSec"),
		g04OffBalanceSec = constValue(tables.consts, "BossG04OffBalanceSec"),
		g04CounterDpsSec = constValue(tables.consts, "BossG04CounterDpsSec"),
		g04ToppleDownSec = constValue(tables.consts, "BossG04ToppleDownSec"),
		g06RunDurationSec = constValue(tables.consts, "BossG06RunDurationSec"),
		g06ButtonCooldownSec = constValue(tables.consts, "BossG06ButtonCooldownSec"),
		g06OverdriveWindupSec = constValue(tables.consts, "BossG06OverdriveWindupSec"),
		g06LaunchDurationSec = constValue(tables.consts, "BossG06LaunchDurationSec"),
		g06WallCrashFallSec = constValue(tables.consts, "BossG06WallCrashFallSec"),
		g06WallCrashDownSec = constValue(tables.consts, "BossG06WallCrashDownSec"),
		g06LaunchApexHeight = constValue(tables.consts, "BossG06LaunchApexHeight"),
		g05TotalReps = constValue(tables.consts, "BossG05TotalReps"),
		g05ShockwaveDamageMult = constValue(tables.consts, "BossG05ShockwaveDamageMult"),
		g05FinisherDamageMult = constValue(tables.consts, "BossG05FinisherDamageMult"),
		g05LaneHalfWidth = constValue(tables.consts, "BossG05LaneHalfWidth"),
		g05LaneLength = constValue(tables.consts, "BossG05LaneLength"),
		g05CrushDpsSec = constValue(tables.consts, "BossG05CrushDpsSec"),
		g05CrushDownSec = constValue(tables.consts, "BossG05CrushDownSec"),
		g05ExhaustedSec = constValue(tables.consts, "BossG05ExhaustedSec"),
		g07RaceTimeoutSec = constValue(tables.consts, "BossG07RaceTimeoutSec"),
		g07PickupRadius = constValue(tables.consts, "BossG07PickupRadius"),
		g07BellySlamRadius = constValue(tables.consts, "BossG07BellySlamRadius"),
		g07BellySlamDamageMult = constValue(tables.consts, "BossG07BellySlamDamageMult"),
		g07PlayerHealRatio = constValue(tables.consts, "BossG07PlayerHealRatio"),
		g07PlayerAtkBonusPerStack = constValue(tables.consts, "BossG07PlayerAtkBonusPerStack"),
		g07PlayerBuffDurationSec = constValue(tables.consts, "BossG07PlayerBuffDurationSec"),
		g07TantrumDownSec = constValue(tables.consts, "BossG07TantrumDownSec"),
		g08WinsRequired = constValue(tables.consts, "BossG08WinsRequired"),
		g08TelegraphBaseSec = constValue(tables.consts, "BossG08TelegraphBaseSec"),
		g08WindowBaseSec = constValue(tables.consts, "BossG08WindowBaseSec"),
		g08EarlyLockoutSec = constValue(tables.consts, "BossG08EarlyLockoutSec"),
		g08RoundShockwaveRadius = constValue(tables.consts, "BossG08RoundShockwaveRadius"),
		g08ChampionShockwaveRadius = constValue(tables.consts, "BossG08ChampionShockwaveRadius"),
		g08ChampionShockwaveDamageMult = constValue(tables.consts, "BossG08ChampionShockwaveDamageMult"),
		g08CollapseDownSec = constValue(tables.consts, "BossG08CollapseDownSec"),
	})
	local useTempCombatPrefabs = constBool(tables.consts, "UseTempCombatPrefabs", false)
	local tempSwarmTestCount = constValue(tables.consts, "TempSwarmTestCount")
	if tempSwarmTestCount < 0 then
		tempSwarmTestCount = 0
	end

	local monstersById: { [number]: MonsterConfig } = {}
	for _, row in tables.monsters do
		local id = readNumber(row, "Id")
		local nameKey = readText(row, "NameKey")
		local prefabName = readText(row, "PrefabName")
		local baseHp = readNumber(row, "BaseHP")
		local baseDamage = readNumber(row, "BaseDamage")
		local hunterExp = readNumber(row, "HunterExp")
		local rawGoldDrop = readNumber(row, "GoldDrop")
		local stunThreshold = readNumber(row, "StunThreshold")
		local knockdownThreshold = readNumber(row, "KnockdownThreshold")
		if
			id ~= nil
			and nameKey ~= nil
			and prefabName ~= nil
			and baseHp ~= nil
			and baseDamage ~= nil
			and hunterExp ~= nil
			and stunThreshold ~= nil
			and knockdownThreshold ~= nil
		then
			local eggDropChance = readNumber(row, "EggDropChance")
			monstersById[id] = {
				id = id,
				nameKey = nameKey,
				isBoss = readBool(row, "IsBoss"),
				isElite = readBool(row, "IsElite"),
				baseHp = baseHp,
				baseDamage = baseDamage,
				hunterExp = hunterExp,
				goldDrop = if rawGoldDrop ~= nil and rawGoldDrop > 0 then rawGoldDrop else 0,
				stunThreshold = stunThreshold,
				knockdownThreshold = knockdownThreshold,
				eggDropId = readNumber(row, "EggDropId"),
				eggDropChance = if eggDropChance ~= nil then eggDropChance else 0,
				matDrops = parseMatDrops(row.MatDrops),
				prefabName = prefabName,
				stunDurationSec = readNonNegOr(row, "StunDurationSec", 5.0),
				knockdownDurationSec = readNonNegOr(row, "KnockdownDurationSec", 6.5),
				enrageHpRatio = math.clamp(readOr(row, "EnrageHpRatio", 0), 0, 1),
				enrageSpeedMult = readNonNegOr(row, "EnrageSpeedMult", 1.0),
				enrageDamageMult = readNonNegOr(row, "EnrageDamageMult", 1.0),
				headHitHeightStuds = readNonNegOr(row, "HeadHitHeightStuds", 5.0),
				mobWeaponId = readOptionalNumber(row, "MobWeaponId"),
				moveSpeed = readOptionalNumber(row, "MoveSpeed"),
				attackSpeedMult = readOptionalNumber(row, "AttackSpeedMult"),
				patternCastSpeedMult = positiveFiniteOr(row.PatternCastSpeedMult, 1),
				chargeWidthMult = positiveFiniteOr(row.ChargeWidthMult, 1),
				chargeSpeedMult = positiveFiniteOr(row.ChargeSpeedMult, 1),
				attackIntervalMult = positiveFiniteOr(row.AttackIntervalMult, 1),
				recoveryMult = positiveFiniteOr(row.RecoveryMult, 1),
				minComboCount = positiveIntOr(row.MinComboCount, 1),
				maxComboCount = math.max(positiveIntOr(row.MinComboCount, 1), positiveIntOr(row.MaxComboCount, 1)),
				comboContinueChance = clampChanceOr(row.ComboContinueChance, 0),
				comboRecoverySec = optionalPositiveFinite(row.ComboRecoverySec),
				aggroRadius = readOptionalNumber(row, "AggroRadius"),
				idleAnimClip = readText(row, "IdleAnimClip"),
				moveAnimClip = readText(row, "MoveAnimClip"),
				attackAnimClip = readText(row, "AttackAnimClip"),
			}
		end
	end

	local floorsByNumber: { [number]: FloorConfig } = {}
	for _, row in tables.dungeons do
		local floor = readNumber(row, "Floor")
		local nameKey = readText(row, "NameKey")
		local unlockHunterLv = readNumber(row, "UnlockHunterLv")
		local maxPlayers = readNumber(row, "MaxPlayers")
		local bossMonsterId = readNumber(row, "BossMonsterId")
		if floor ~= nil and nameKey ~= nil and unlockHunterLv ~= nil and maxPlayers ~= nil and bossMonsterId ~= nil then
			local mobRespawnSec = readNumber(row, "MobRespawnSec")
			local bossRespawnSec = readNumber(row, "BossRespawnSec")
			local hp2 = readNumber(row, "HpMult2P")
			local hp3 = readNumber(row, "HpMult3P")
			local hp4 = readNumber(row, "HpMult4P")
			local diameter = readNumber(row, "BossArenaDiameter")
			local portalDist = readNumber(row, "PortalToBossDist")
			local lanePacks: { LanePackSpec } = {}
			appendLanePacks(lanePacks, row.CenterPacks, "Center")
			appendLanePacks(lanePacks, row.LeftPacks, "Left")
			appendLanePacks(lanePacks, row.RightPacks, "Right")
			local floorMaxItemLv = readNumber(row, "FloorMaxItemLv")
			local unlockEquipSlot = readText(row, "UnlockEquipSlot")
			local comedyPool = BossGymComedyRules.parsePool(row.BossComedyPool)
			floorsByNumber[floor] = {
				floor = floor,
				nameKey = nameKey,
				unlockHunterLv = unlockHunterLv,
				recommendedHunterLv = unlockHunterLv,
				floorMaxItemLv = if floorMaxItemLv ~= nil and floorMaxItemLv >= 1
					then math.floor(floorMaxItemLv)
					else 99,
				unlockEquipSlot = if unlockEquipSlot ~= nil then unlockEquipSlot else "",
				originY = 0,
				entryMode = readEntryMode(row),
				bossArenaDiameter = if diameter ~= nil and diameter > 0 then diameter else 200,
				portalToBossDist = if portalDist ~= nil and portalDist > 0 then portalDist else 180,
				maxPlayers = maxPlayers,
				mobPool = parseMobPool(row.MobPool),
				lanePacks = lanePacks,
				sideFeatures = parseSideFeatures(row.SideFeatures),
				mobRespawnSec = if mobRespawnSec ~= nil then mobRespawnSec else 0,
				bossMonsterId = bossMonsterId,
				bossComedyPool = if #comedyPool > 0 then comedyPool else nil,
				bossRespawnSec = if bossRespawnSec ~= nil then bossRespawnSec else 0,
				hpMults = {
					[1] = 1,
					[2] = if hp2 ~= nil then hp2 else 1,
					[3] = if hp3 ~= nil then hp3 else 1,
					[4] = if hp4 ~= nil then hp4 else 1,
				},
				floorColorHex = readHexColor(row, "FloorColorHex", FOREST_FLOOR_COLOR),
				pathAccentColorHex = readHexColor(row, "PathAccentColorHex", FOREST_PATH_COLOR),
				wallColorHex = readHexColor(row, "WallColorHex", FOREST_WALL_COLOR),
				waterColorHex = readHexColor(row, "WaterColorHex", FOREST_WATER_COLOR),
				mountainColorHex = readHexColor(row, "MountainColorHex", FOREST_MOUNTAIN_COLOR),
				arenaShape = DungeonLayoutRules.normalizeArenaShape(readText(row, "ArenaShape")),
				bridgeStyle = trimmedText(row, "BridgeStyle", "TimberBridge"),
				lightingTier = math.clamp(math.floor(readNumber(row, "LightingTier") or 1), 1, 3),
				floorMatVariant = trimmedText(row, "FloorMatVariant", LegoTerrainRules.LEGO_STUD_MATERIAL_VARIANT),
				layoutVariant = LegoTerrainRules.normalizeLayoutVariant(readText(row, "LayoutVariant")),
			}
		end
	end

	local floorList: { FloorConfig } = {}
	for _, floorCfg in floorsByNumber do
		table.insert(floorList, floorCfg)
	end
	table.sort(floorList, function(a: FloorConfig, b: FloorConfig): boolean
		return a.floor < b.floor
	end)

	local bossPartsByMonsterId: { [number]: { BossCombatFSM.BossPartConfig } } = {}
	for _, row in tables.bossParts do
		local monsterId = readNumber(row, "MonsterId")
		local breakPartId = readText(row, "BreakPartId")
		local hitZone = if type(row.HitZone) == "string" then parseHitZone(row.HitZone) else nil
		local hitZoneMult = readNumber(row, "HitZoneMult")
		local breakThresholdRatio = readNumber(row, "BreakThresholdRatio")
		local breakRewardItemId = readNumber(row, "BreakRewardItemId")
		local breakRewardCount = readNumber(row, "BreakRewardCount")
		if
			monsterId ~= nil
			and breakPartId ~= nil
			and hitZone ~= nil
			and hitZoneMult ~= nil
			and breakThresholdRatio ~= nil
			and breakRewardItemId ~= nil
			and breakRewardCount ~= nil
		then
			local list = appendList(bossPartsByMonsterId, monsterId)
			local brokenHitZoneMult = readOptionalNumber(row, "BrokenHitZoneMult")
			table.insert(list, {
				breakPartId = breakPartId,
				hitZone = hitZone,
				hitZoneMult = hitZoneMult,
				breakThresholdRatio = breakThresholdRatio,
				breakRewardItemId = breakRewardItemId,
				breakRewardCount = breakRewardCount,
				brokenHitZoneMult = if brokenHitZoneMult ~= nil then brokenHitZoneMult else hitZoneMult,
				stunMult = readOptionalNumber(row, "StunMult"),
				knockdownMult = readOptionalNumber(row, "KnockdownMult"),
				partBreakFlinchSec = readNonNegOr(row, "PartBreakFlinchSec", 0),
				breakFxStyle = readEnum(row, "BreakFxStyle", BREAK_FX_STYLES, "None"),
				breakRewardDrops = readText(row, "BreakRewardDrops") or "",
			})
		end
	end

	local bossPatternsByMonsterId: { [number]: { BossCombatFSM.BossPatternConfig } } = {}
	for _, row in tables.bossPatterns do
		local id = readNumber(row, "Id")
		local monsterId = readNumber(row, "MonsterId")
		local patternCode = readText(row, "PatternCode")
		local weight = readNumber(row, "Weight")
		local minRange = readNumber(row, "MinRange")
		local maxRange = readNumber(row, "MaxRange")
		local telegraphSec = readNumber(row, "TelegraphSec")
		local hitStartSec = readNumber(row, "HitStartSec")
		local hitEndSec = readNumber(row, "HitEndSec")
		local recoveryEndSec = readNumber(row, "RecoveryEndSec")
		local damageMult = readNumber(row, "DamageMult")
		local targetThreatWeight = readNumber(row, "TargetThreatWeight")
		local targetDistWeight = readNumber(row, "TargetDistWeight")
		local animClipName = row.AnimClipName
		-- A blank shape keeps the legacy "Cone" default; a misspelled one drops the row instead of guessing.
		local shapeText = readText(row, "TelegraphShape")
		if
			(shapeText == nil or TELEGRAPH_SHAPES[shapeText] == true)
			and id ~= nil
			and monsterId ~= nil
			and patternCode ~= nil
			and weight ~= nil
			and minRange ~= nil
			and maxRange ~= nil
			and telegraphSec ~= nil
			and hitStartSec ~= nil
			and hitEndSec ~= nil
			and recoveryEndSec ~= nil
			and damageMult ~= nil
			and targetThreatWeight ~= nil
			and targetDistWeight ~= nil
			and type(animClipName) == "string"
		then
			local list = appendList(bossPatternsByMonsterId, monsterId)
			table.insert(list, {
				id = id,
				patternCode = patternCode,
				weight = weight,
				minRange = minRange,
				maxRange = maxRange,
				telegraphSec = telegraphSec,
				hitStartSec = hitStartSec,
				hitEndSec = hitEndSec,
				recoveryEndSec = recoveryEndSec,
				damageMult = damageMult,
				targetThreatWeight = targetThreatWeight,
				targetDistWeight = targetDistWeight,
				animClipName = animClipName,
				patternCategory = readEnum(row, "PatternCategory", PATTERN_CATEGORIES, "Melee"),
				moveDist = readNonNegOr(row, "MoveDist", 0),
				moveStartSec = readNonNegOr(row, "MoveStartSec", hitStartSec),
				moveEndSec = readNonNegOr(row, "MoveEndSec", hitEndSec),
				trackStopSec = readNonNegOr(row, "TrackStopSec", telegraphSec),
				telegraphShape = (shapeText or "Cone") :: BossCombatFSM.TelegraphShape,
				castDamageState = readDamageState(row, "CastDamageState"),
				activeDamageState = readDamageState(row, "ActiveDamageState"),
				recoveryDamageState = readDamageState(row, "RecoveryDamageState"),
				targetRule = readTargetRule(row),
				hitboxRange = readNonNegOr(row, "HitboxRange", maxRange),
				hitboxWidth = readNonNegOr(row, "HitboxWidth", 10.0),
				impactType = readEnum(row, "ImpactType", IMPACT_TYPES, "Knockback"),
				knockbackDist = readNonNegOr(row, "KnockbackDist", 8.0),
				launchHeight = readNonNegOr(row, "LaunchHeight", 0),
				downDurationSec = readNonNegOr(row, "DownDurationSec", 0),
				hitstopSec = readNonNegOr(row, "HitstopSec", 0.04),
				cameraShakePreset = readEnum(row, "CameraShakePreset", SHAKE_PRESETS, "Medium"),
				cooldownSec = readNonNegOr(row, "CooldownSec", 0),
				minHpRatio = math.clamp(readOr(row, "MinHpRatio", 0), 0, 1),
				maxHpRatio = math.clamp(readOr(row, "MaxHpRatio", 1), 0, 1),
				enrageWeightMult = readNonNegOr(row, "EnrageWeightMult", 1.0),
				requiredUnbrokenPart = readText(row, "RequiredUnbrokenPart") or "",
				requiredBrokenPart = readText(row, "RequiredBrokenPart") or "",
				weakenedByBrokenPart = readText(row, "WeakenedByBrokenPart") or "",
				brokenDamageMult = readNonNegOr(row, "BrokenDamageMult", 1),
				brokenRangeMult = readNonNegOr(row, "BrokenRangeMult", 1),
			})
		end
	end

	local mobWeaponsById: { [number]: MobWeaponConfig } = {}
	local weaponRows = tables.mobWeapons
	if weaponRows == nil then
		weaponRows = {}
	end
	for _, row in weaponRows do
		local id = readNumber(row, "Id")
		local code = readText(row, "Code")
		if id ~= nil and id > 0 and code ~= nil then
			local attackMode = readEnum(row, "AttackMode", MOB_ATTACK_MODES, "Melee") :: MobAttackMode
			mobWeaponsById[id] = {
				id = id,
				code = code,
				prefabName = readRaw(row, "PrefabName", ""),
				attackMode = attackMode,
				attackRange = readNonNegOr(row, "AttackRange", FALLBACK_ATTACK_RANGE),
				attackCooldownSec = readNonNegOr(row, "AttackCooldownSec", FALLBACK_COOLDOWN_SEC),
				attackDurationSec = readNonNegOr(row, "AttackDurationSec", 0.75),
				hitTimingSec = readNonNegOr(row, "HitTimingSec", 0.3),
				hitRadius = readNonNegOr(row, "HitRadius", FALLBACK_HIT_RADIUS),
				hitAngleDeg = readNonNegOr(row, "HitAngleDeg", 110),
				projectileSpeed = readNonNegOr(row, "ProjectileSpeed", 36),
				projectileMaxRange = readNonNegOr(row, "ProjectileMaxRange", 32),
				projectilePrefabName = readRaw(row, "ProjectilePrefabName", ""),
				projectileColorHex = readRaw(row, "ProjectileColorHex", FALLBACK_PROJECTILE_COLOR),
				attackAnimClip = readRaw(row, "AttackAnimClip", ""),
				gripOffsetPos = readRaw(row, "GripOffsetPos", DEFAULT_GRIP_CSV),
				gripOffsetRotDeg = readRaw(row, "GripOffsetRotDeg", DEFAULT_GRIP_CSV),
			}
		end
	end

	return {
		scaleDownDelaySec = scaleDownDelaySec,
		dungeonSizeStuds = dungeonSizeStuds,
		floorsByNumber = floorsByNumber,
		floorList = floorList,
		monstersById = monstersById,
		bossPartsByMonsterId = bossPartsByMonsterId :: { [number]: { BossCombatFSM.BossPartConfig } },
		bossPatternsByMonsterId = bossPatternsByMonsterId :: { [number]: { BossCombatFSM.BossPatternConfig } },
		mobWeaponsById = mobWeaponsById,
		useTempCombatPrefabs = useTempCombatPrefabs,
		tempSwarmTestCount = tempSwarmTestCount,
		packTriggerRadiusStuds = packTriggerRadiusStuds,
		packSleepRadiusStuds = packSleepRadiusStuds,
		bossClearReturnDelaySec = bossClearReturnDelaySec,
		eliteEquipDropCount = eliteEquipDropCount,
		buffShrineDurationSec = buffShrineDurationSec,
		buffShrineAtkBonus = buffShrineAtkBonus,
		buffShrineMoveSpeedBonus = buffShrineMoveSpeedBonus,
		bossReviveCooldownSec = bossReviveCooldownSec,
		bossFreeReviveMaxCount = bossFreeReviveMaxCount,
		bossReviveInvulnSec = bossReviveInvulnSec,
		bossReviveDecisionTimeoutSec = bossReviveDecisionTimeoutSec,
		bossTimeLimitSec = bossTimeLimitSec,
		bossTimeWarnThresholdSec = bossTimeWarnThresholdSec,
		bossComedyConfig = bossComedyConfig,
	}
end

return DungeonTableLoader
