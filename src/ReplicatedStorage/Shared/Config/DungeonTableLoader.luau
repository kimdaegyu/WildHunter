--!strict
-- Builds dungeon floor, monster, and boss-pattern configs from parsed sheet rows.
-- Pure Luau: callers pass rows. Missing consts fall back to the M5 defaults.

local loadModule = require :: any
local rulesFolder = if script then (script.Parent.Parent :: any).Rules else nil
local BossCombatFSM = if rulesFolder then require(rulesFolder.BossCombatFSM) else loadModule("../Rules/BossCombatFSM")
local DungeonSessionRules = if rulesFolder
	then require(rulesFolder.DungeonSessionRules)
	else loadModule("../Rules/DungeonSessionRules")

local DungeonTableLoader = {}

export type DungeonTablesInput = {
	consts: { { [string]: string } },
	dungeons: { { [string]: string } },
	monsters: { { [string]: string } },
	bossParts: { { [string]: string } },
	bossPatterns: { { [string]: string } },
}

export type MobSpawnEntry = {
	monsterId: number,
	count: number,
}

export type MatDropEntry = {
	itemId: number,
	minCount: number,
	maxCount: number,
	chance: number,
}

export type FloorConfig = {
	floor: number,
	nameKey: string,
	unlockHunterLv: number,
	originY: number,
	maxPlayers: number,
	mobPool: { MobSpawnEntry },
	mobRespawnSec: number,
	bossMonsterId: number,
	bossRespawnSec: number,
	hpMults: DungeonSessionRules.HpMultipliers,
}

export type MonsterConfig = {
	id: number,
	nameKey: string,
	isBoss: boolean,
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
}

export type LoadedDungeonData = {
	scaleDownDelaySec: number,
	dungeonSizeStuds: number,
	floorsByNumber: { [number]: FloorConfig },
	floorList: { FloorConfig },
	monstersById: { [number]: MonsterConfig },
	bossPartsByMonsterId: { [number]: { BossCombatFSM.BossPartConfig } },
	bossPatternsByMonsterId: { [number]: { BossCombatFSM.BossPatternConfig } },
}

local DEFAULT_CONSTS: { [string]: number } = {
	HpScaleDownDelaySec = 10,
	DungeonSizeStuds = 500,
}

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
local TELEGRAPH_SHAPES: { string } = { "Circle", "Cone", "Line", "Ring" }
local IMPACT_TYPES: { string } = { "Flinch", "Knockback", "Launch", "Knockdown", "RoarStun" }
local SHAKE_PRESETS: { string } = { "None", "Light", "Medium", "Heavy", "Ultra" }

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

local function appendList(groups: { [number]: { any } }, monsterId: number): { any }
	local list = groups[monsterId]
	if list == nil then
		list = {}
		groups[monsterId] = list
	end
	return list
end

function DungeonTableLoader.build(tables: DungeonTablesInput): LoadedDungeonData
	local scaleDownDelaySec = constValue(tables.consts, "HpScaleDownDelaySec")
	local dungeonSizeStuds = constValue(tables.consts, "DungeonSizeStuds")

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
			local originY = readNumber(row, "OriginY")
			local mobRespawnSec = readNumber(row, "MobRespawnSec")
			local bossRespawnSec = readNumber(row, "BossRespawnSec")
			local hp2 = readNumber(row, "HpMult2P")
			local hp3 = readNumber(row, "HpMult3P")
			local hp4 = readNumber(row, "HpMult4P")
			floorsByNumber[floor] = {
				floor = floor,
				nameKey = nameKey,
				unlockHunterLv = unlockHunterLv,
				originY = if originY ~= nil then originY else -dungeonSizeStuds * floor,
				maxPlayers = maxPlayers,
				mobPool = parseMobPool(row.MobPool),
				mobRespawnSec = if mobRespawnSec ~= nil then mobRespawnSec else 0,
				bossMonsterId = bossMonsterId,
				bossRespawnSec = if bossRespawnSec ~= nil then bossRespawnSec else 0,
				hpMults = {
					[1] = 1,
					[2] = if hp2 ~= nil then hp2 else 1,
					[3] = if hp3 ~= nil then hp3 else 1,
					[4] = if hp4 ~= nil then hp4 else 1,
				},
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
		if
			id ~= nil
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
				telegraphShape = readEnum(row, "TelegraphShape", TELEGRAPH_SHAPES, "Cone"),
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

	return {
		scaleDownDelaySec = scaleDownDelaySec,
		dungeonSizeStuds = dungeonSizeStuds,
		floorsByNumber = floorsByNumber,
		floorList = floorList,
		monstersById = monstersById,
		bossPartsByMonsterId = bossPartsByMonsterId :: { [number]: { BossCombatFSM.BossPartConfig } },
		bossPatternsByMonsterId = bossPatternsByMonsterId :: { [number]: { BossCombatFSM.BossPatternConfig } },
	}
end

return DungeonTableLoader
