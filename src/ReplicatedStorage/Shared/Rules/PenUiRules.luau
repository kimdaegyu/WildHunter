--!strict
-- Pen modal HUD badge, tab choice, sorting, dismantle preview, and column split.
-- 100% pure Luau: no Roblox globals. Clock and config are arguments.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")
local CageCarryRules = if script then require((script.Parent :: any).CageCarryRules) else loadModule("./CageCarryRules")
local PenIdleRules = if script then require((script.Parent :: any).PenIdleRules) else loadModule("./PenIdleRules")
local WeightedRollRules = if script
	then require((script.Parent :: any).WeightedRollRules)
	else loadModule("./WeightedRollRules")

local PenUiRules = {}

export type PenTabId = "Beasts" | "Cages"
export type BeastSortMode = "GoldDesc" | "GradeDesc"
export type CageSortMode = "GradeDesc" | "NewestDesc"
export type HudBadgeKind = "None" | "CageCount" | "CageFull" | "ReadyDot"

export type HudBadgeState = {
	visible: boolean,
	kind: HudBadgeKind,
	count: number,
}

export type PossibleBeastEntry = {
	monsterId: number,
	probabilityPct: number,
}

export type PenModalColumns = {
	leftWidth: number,
	rightWidth: number,
	gap: number,
	beastTileSize: number,
	beastColumns: number,
	cageTileSize: number,
	cageColumns: number,
	incubatingSlotSize: number,
}

local BODY_PAD = 14
-- 10*2 card inset + 8*2 scroll padding + 4 slack so UIGridLayout never wraps to columns-1.
local INSET_INNER_PAD = 40
local TILE_GAP = 8
local INCUBATING_SLOTS = 8

local function countOf(value: number): number
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge then
		return 0
	end
	return math.floor(value)
end

local function finiteNonNegative(value: number): number
	if type(value) ~= "number" or value ~= value or value <= -math.huge or value >= math.huge then
		return 0
	end
	return math.max(0, value)
end

local function roundTenth(value: number): number
	return math.floor(value * 10 + 0.5) / 10
end

function PenUiRules.computeHudBadge(
	storedCageCount: number,
	cageMaxSlots: number,
	readyPenCageCount: number
): HudBadgeState
	local stored = countOf(storedCageCount)
	local cap = countOf(cageMaxSlots)
	local ready = countOf(readyPenCageCount)
	if stored > 0 then
		if cap > 0 and stored >= cap then
			return {
				visible = true,
				kind = "CageFull",
				count = stored,
			}
		end
		return {
			visible = true,
			kind = "CageCount",
			count = stored,
		}
	end
	if ready > 0 then
		return {
			visible = true,
			kind = "ReadyDot",
			count = ready,
		}
	end
	return {
		visible = false,
		kind = "None",
		count = 0,
	}
end

function PenUiRules.resolveDefaultTab(deployedCount: number, storageCount: number, storedCageCount: number): PenTabId
	if countOf(deployedCount) == 0 and countOf(storageCount) == 0 and countOf(storedCageCount) > 0 then
		return "Cages"
	end
	return "Beasts"
end

function PenUiRules.computeModalColumns(modalWidth: number, modalHeight: number, isCompact: boolean): PenModalColumns
	local width = finiteNonNegative(modalWidth)
	local height = finiteNonNegative(modalHeight)
	local gap = if isCompact == true then 10 else 14
	local inner = math.max(0, width - BODY_PAD * 2)
	local content = math.max(0, inner - gap)
	local leftWidth = math.floor(content * 0.66)
	local rightWidth = content - leftWidth
	local available = math.max(0, leftWidth - INSET_INNER_PAD)

	local bodyHeight = math.max(0, height - 104)
	local maxTileByHeight = if bodyHeight > 0 then math.clamp(math.floor(bodyHeight * 0.21), 112, 168) else 168
	local maxTile = if isCompact == true then math.min(maxTileByHeight, 176) else maxTileByHeight

	local beastColumns = 1
	local beastTileSize = 1
	if available > 0 then
		local minCols = math.ceil((available + TILE_GAP) / (maxTile + TILE_GAP))
		local colCap = if isCompact == true then 8 else 7
		beastColumns = math.clamp(minCols, 4, colCap)
		local beastSpan = math.max(0, available - (beastColumns - 1) * TILE_GAP)
		beastTileSize = math.max(1, math.min(maxTile, math.floor(beastSpan / beastColumns)))
	end

	local cageColumns = beastColumns
	local cageTileSize = beastTileSize

	local incubatingSpan = math.max(0, available - (INCUBATING_SLOTS - 1) * TILE_GAP)
	local maxIncubating = if bodyHeight > 0 then math.clamp(math.floor(bodyHeight * 0.16), 72, 132) else 132
	local incubatingSlotSize = if available > 0
		then math.max(1, math.min(maxIncubating, math.floor(incubatingSpan / INCUBATING_SLOTS)))
		else 1

	return {
		leftWidth = leftWidth,
		rightWidth = rightWidth,
		gap = gap,
		beastTileSize = beastTileSize,
		beastColumns = beastColumns,
		cageTileSize = cageTileSize,
		cageColumns = cageColumns,
		incubatingSlotSize = incubatingSlotSize,
	}
end

local function beastGold(beast: PenIdleRules.MonsterInstance, config: PenIdleRules.PenConfig, penLevel: number): number
	if type(config) ~= "table" or type(config.monsters) ~= "table" or type(config.grades) ~= "table" then
		return 0
	end
	if type(beast) ~= "table" then
		return 0
	end
	return PenIdleRules.getMonsterGoldPerSec(beast, config, penLevel)
end

local function copyBeasts(beasts: { PenIdleRules.MonsterInstance }): { PenIdleRules.MonsterInstance }
	local copy: { PenIdleRules.MonsterInstance } = {}
	if type(beasts) ~= "table" then
		return copy
	end
	for _, beast in beasts do
		if type(beast) == "table" then
			table.insert(copy, beast)
		end
	end
	return copy
end

function PenUiRules.sortBeasts(
	beasts: { PenIdleRules.MonsterInstance },
	config: PenIdleRules.PenConfig,
	penLevel: number,
	sortMode: BeastSortMode
): { PenIdleRules.MonsterInstance }
	local copy = copyBeasts(beasts)
	local mode: BeastSortMode = if sortMode == "GradeDesc" then "GradeDesc" else "GoldDesc"
	local level = if type(penLevel) == "number" then penLevel else 1
	table.sort(copy, function(a: PenIdleRules.MonsterInstance, b: PenIdleRules.MonsterInstance): boolean
		local goldA = beastGold(a, config, level)
		local goldB = beastGold(b, config, level)
		if mode == "GradeDesc" then
			if a.gradeId ~= b.gradeId then
				return a.gradeId > b.gradeId
			end
			if goldA ~= goldB then
				return goldA > goldB
			end
		else
			if goldA ~= goldB then
				return goldA > goldB
			end
			if a.gradeId ~= b.gradeId then
				return a.gradeId > b.gradeId
			end
		end
		if a.monsterId ~= b.monsterId then
			return a.monsterId > b.monsterId
		end
		return a.uid < b.uid
	end)
	return copy
end

local function cageGrade(cage: CageCarryRules.StoredCage, fallbackGradesByEggId: { [number]: number }): number
	local fallback = if type(fallbackGradesByEggId) == "table" then fallbackGradesByEggId[cage.eggId] else nil
	return CageCarryRules.resolveCageVisualGrade(cage.rolledGradeId, fallback)
end

local function cageTime(cage: CageCarryRules.StoredCage): number
	if type(cage.acquiredAt) ~= "number" or cage.acquiredAt ~= cage.acquiredAt or cage.acquiredAt >= math.huge then
		return 0
	end
	return cage.acquiredAt
end

function PenUiRules.sortStoredCages(
	cages: { CageCarryRules.StoredCage },
	fallbackGradesByEggId: { [number]: number },
	sortMode: CageSortMode
): { CageCarryRules.StoredCage }
	local copy: { CageCarryRules.StoredCage } = {}
	if type(cages) == "table" then
		for _, cage in cages do
			if type(cage) == "table" then
				table.insert(copy, cage)
			end
		end
	end
	local newest = sortMode == "NewestDesc"
	table.sort(copy, function(a: CageCarryRules.StoredCage, b: CageCarryRules.StoredCage): boolean
		local gradeA = cageGrade(a, fallbackGradesByEggId)
		local gradeB = cageGrade(b, fallbackGradesByEggId)
		local timeA = cageTime(a)
		local timeB = cageTime(b)
		if newest then
			if timeA ~= timeB then
				return timeA > timeB
			end
			if gradeA ~= gradeB then
				return gradeA > gradeB
			end
		else
			if gradeA ~= gradeB then
				return gradeA > gradeB
			end
			if timeA ~= timeB then
				return timeA > timeB
			end
		end
		return a.uid < b.uid
	end)
	return copy
end

function PenUiRules.computeEffectiveTameSeconds(baseHatchSeconds: number, penHatchSpeedMult: number): number
	if
		type(baseHatchSeconds) ~= "number"
		or baseHatchSeconds ~= baseHatchSeconds
		or baseHatchSeconds <= 0
		or baseHatchSeconds >= math.huge
	then
		return 0
	end
	local speed = 0.1
	if
		type(penHatchSpeedMult) == "number"
		and penHatchSpeedMult == penHatchSpeedMult
		and penHatchSpeedMult > 0
		and penHatchSpeedMult < math.huge
	then
		speed = math.max(0.1, penHatchSpeedMult)
	end
	return baseHatchSeconds / speed
end

function PenUiRules.computePossibleBeasts(monsterWeights: { WeightedRollRules.WeightedEntry }): { PossibleBeastEntry }
	local result: { PossibleBeastEntry } = {}
	if type(monsterWeights) ~= "table" then
		return result
	end
	local total = 0
	for _, entry in monsterWeights do
		if
			type(entry) == "table"
			and type(entry.weight) == "number"
			and entry.weight == entry.weight
			and entry.weight > 0
			and entry.weight < math.huge
			and type(entry.id) == "number"
		then
			total += entry.weight
		end
	end
	if total <= 0 then
		return result
	end
	for _, entry in monsterWeights do
		if
			type(entry) == "table"
			and type(entry.weight) == "number"
			and entry.weight == entry.weight
			and entry.weight > 0
			and entry.weight < math.huge
			and type(entry.id) == "number"
		then
			table.insert(result, {
				monsterId = entry.id,
				probabilityPct = roundTenth(entry.weight / total * 100),
			})
		end
	end
	table.sort(result, function(a: PossibleBeastEntry, b: PossibleBeastEntry): boolean
		if a.probabilityPct ~= b.probabilityPct then
			return a.probabilityPct > b.probabilityPct
		end
		return a.monsterId < b.monsterId
	end)
	return result
end

local function isGradeCap(value: number): boolean
	return type(value) == "number" and value == value and value % 1 == 0 and value >= 1 and value <= 5
end

local function refundGold(
	beast: PenIdleRules.MonsterInstance,
	config: PenIdleRules.PenConfig,
	dismantleGoldSec: number
): number
	if
		type(dismantleGoldSec) ~= "number"
		or dismantleGoldSec ~= dismantleGoldSec
		or dismantleGoldSec < 0
		or dismantleGoldSec >= math.huge
	then
		return 0
	end
	if type(config) ~= "table" or type(config.monsters) ~= "table" or type(config.grades) ~= "table" then
		return 0
	end
	local monsterCfg = config.monsters[beast.monsterId]
	local gradeCfg = config.grades[beast.gradeId]
	if type(monsterCfg) ~= "table" or type(gradeCfg) ~= "table" then
		return 0
	end
	local rate = monsterCfg.penGoldPerSec
	local mult = gradeCfg.penGoldMult
	if
		type(rate) ~= "number"
		or rate ~= rate
		or rate < 0
		or rate >= math.huge
		or type(mult) ~= "number"
		or mult ~= mult
		or mult < 0
		or mult >= math.huge
	then
		return 0
	end
	return BigNumberRules.clamp(rate * mult * dismantleGoldSec)
end

function PenUiRules.computeDismantlePreview(
	beasts: { PenIdleRules.MonsterInstance },
	deployedUids: { [string]: boolean },
	maxGradeId: number,
	config: PenIdleRules.PenConfig,
	dismantleGoldSec: number
): (number, number)
	if not isGradeCap(maxGradeId) or type(beasts) ~= "table" then
		return 0, 0
	end
	local seen: { [string]: boolean } = {}
	local eligible = 0
	local gold = 0
	for _, beast in beasts do
		local uid = if type(beast) == "table" then beast.uid else nil
		local gradeId = if type(beast) == "table" then beast.gradeId else nil
		if type(uid) == "string" and uid ~= "" and seen[uid] ~= true and type(beast) == "table" then
			seen[uid] = true
			local gradeOk = type(gradeId) == "number"
				and gradeId == gradeId
				and gradeId % 1 == 0
				and gradeId >= 1
				and gradeId <= maxGradeId
			local locked = beast.locked == true
			local deployed = type(deployedUids) == "table" and deployedUids[uid] == true
			if gradeOk and not locked and not deployed then
				eligible += 1
				gold = BigNumberRules.add(gold, refundGold(beast, config, dismantleGoldSec))
			end
		end
	end
	return eligible, gold
end

function PenUiRules.findLowestDeployed(
	deployed: { PenIdleRules.MonsterInstance },
	config: PenIdleRules.PenConfig,
	penLevel: number
): PenIdleRules.MonsterInstance?
	if type(deployed) ~= "table" then
		return nil
	end
	local best: PenIdleRules.MonsterInstance? = nil
	local bestGold = 0
	local level = if type(penLevel) == "number" then penLevel else 1
	for _, beast in deployed do
		if type(beast) == "table" and type(beast.uid) == "string" then
			local gold = beastGold(beast, config, level)
			local take = best == nil
			if best ~= nil then
				local current = best :: PenIdleRules.MonsterInstance
				if gold ~= bestGold then
					take = gold < bestGold
				elseif beast.gradeId ~= current.gradeId then
					take = beast.gradeId < current.gradeId
				elseif beast.monsterId ~= current.monsterId then
					take = beast.monsterId < current.monsterId
				else
					take = beast.uid < current.uid
				end
			end
			if take then
				best = beast
				bestGold = gold
			end
		end
	end
	return best
end

return PenUiRules
