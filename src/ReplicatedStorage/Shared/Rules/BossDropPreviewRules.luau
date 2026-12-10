--!strict
-- Pure Boss Entrance drop preview. Callers pass floor, monster, part, and label rows.
-- The result is a new table. Inputs are never mutated and no engine globals are touched.

local loadModule = require :: any
local rulesFolder = if script then script.Parent else nil
local configFolder = if script then (script.Parent.Parent :: any).Config else nil
local BossCombatFSM = if rulesFolder then require((rulesFolder :: any).BossCombatFSM) else loadModule("./BossCombatFSM")
local DungeonTableLoader = if configFolder
	then require(configFolder.DungeonTableLoader)
	else loadModule("../Config/DungeonTableLoader")

local BossDropPreviewRules = {}

export type DropLabel = {
	nameKey: string,
	gradeId: number,
}

export type AccessoryRowInput = {
	id: number,
	slot: string,
	nameKey: string,
	sourceBossId: number,
	dropWeight: number,
}

export type CagePreview = {
	eggId: number,
	nameKey: string,
	gradeId: number,
	chancePct: number,
}

export type MaterialPreview = {
	itemId: number,
	nameKey: string,
	gradeId: number,
	minCount: number,
	maxCount: number,
	chancePct: number,
}

export type PartBreakPreview = {
	partId: string,
	itemId: number,
	nameKey: string,
	count: number,
}

export type AccessoryPreview = {
	accessoryId: number,
	nameKey: string,
	slot: string,
	dropSharePct: number,
}

export type BossEntrancePreview = {
	floor: number,
	floorNameKey: string,
	unlockHunterLv: number,
	bossMonsterId: number,
	bossNameKey: string,
	baseHp: number,
	goldDrop: number,
	hunterExp: number,
	bossRespawnSec: number,
	captureCage: CagePreview?,
	materials: { MaterialPreview },
	partBreakRewards: { PartBreakPreview },
	accessories: { AccessoryPreview },
}

export type BuildPreviewInput = {
	floorCfg: DungeonTableLoader.FloorConfig,
	bossMonster: DungeonTableLoader.MonsterConfig,
	bossParts: { BossCombatFSM.BossPartConfig },
	accessories: { AccessoryRowInput },
	eggLabels: { [number]: DropLabel },
	itemLabels: { [number]: DropLabel },
}

local CAGE_FALLBACK_KEY = "Carry.Cage.Name"

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function finiteOr(value: number?, fallback: number): number
	if value ~= nil and isFinite(value) then
		return value
	end
	return fallback
end

-- Clamps a 0..1 chance to a 1-decimal percent in [0, 100].
local function chancePct(chance: number?): number
	if chance == nil or not isFinite(chance) then
		return 0
	end
	local clamped = math.clamp(chance, 0, 1)
	return math.floor(clamped * 1000 + 0.5) / 10
end

local function labelFor(labels: { [number]: DropLabel }, id: number): (string, number)
	local label = labels[id]
	if label == nil or type(label.nameKey) ~= "string" then
		return "", 1
	end
	local grade = label.gradeId
	if not isFinite(grade) then
		grade = 1
	end
	return label.nameKey, grade
end

function BossDropPreviewRules.build(input: BuildPreviewInput): BossEntrancePreview
	local floorCfg = input.floorCfg
	local monster = input.bossMonster
	local eggLabels = if input.eggLabels ~= nil then input.eggLabels else {}
	local itemLabels = if input.itemLabels ~= nil then input.itemLabels else {}

	local captureCage: CagePreview? = nil
	local eggChance = monster.eggDropChance
	if monster.eggDropId ~= nil and isFinite(eggChance) and eggChance > 0 then
		local eggId = monster.eggDropId
		local nameKey, gradeId = labelFor(eggLabels, eggId)
		if nameKey == "" then
			nameKey = CAGE_FALLBACK_KEY
			gradeId = 1
		end
		captureCage = {
			eggId = eggId,
			nameKey = nameKey,
			gradeId = gradeId,
			chancePct = chancePct(eggChance),
		}
	end

	local materials: { MaterialPreview } = {}
	local matDrops = monster.matDrops
	if matDrops ~= nil then
		for _, entry in matDrops do
			local maxCount = entry.maxCount
			local chance = entry.chance
			if isFinite(chance) and chance > 0 and isFinite(maxCount) and maxCount > 0 and isFinite(entry.itemId) then
				local nameKey, gradeId = labelFor(itemLabels, entry.itemId)
				table.insert(materials, {
					itemId = entry.itemId,
					nameKey = nameKey,
					gradeId = gradeId,
					minCount = finiteOr(entry.minCount, 0),
					maxCount = maxCount,
					chancePct = chancePct(chance),
				})
			end
		end
	end
	table.sort(materials, function(left: MaterialPreview, right: MaterialPreview): boolean
		return left.itemId < right.itemId
	end)

	local partBreakRewards: { PartBreakPreview } = {}
	local parts = if input.bossParts ~= nil then input.bossParts else {}
	for _, part in parts do
		local itemId = part.breakRewardItemId
		local count = part.breakRewardCount
		if isFinite(itemId) and itemId > 0 and isFinite(count) and count > 0 then
			local nameKey, _gradeId = labelFor(itemLabels, itemId)
			table.insert(partBreakRewards, {
				partId = part.breakPartId,
				itemId = itemId,
				nameKey = nameKey,
				count = count,
			})
		end
	end

	local weighted: { AccessoryRowInput } = {}
	local totalWeight = 0
	local accessoryRows = if input.accessories ~= nil then input.accessories else {}
	for _, row in accessoryRows do
		local weight = row.dropWeight
		if row.sourceBossId == monster.id and isFinite(weight) and weight > 0 and isFinite(row.id) then
			table.insert(weighted, row)
			totalWeight += weight
		end
	end
	table.sort(weighted, function(left: AccessoryRowInput, right: AccessoryRowInput): boolean
		return left.id < right.id
	end)
	local accessories: { AccessoryPreview } = {}
	if totalWeight > 0 then
		for _, row in weighted do
			table.insert(accessories, {
				accessoryId = row.id,
				nameKey = if type(row.nameKey) == "string" then row.nameKey else "",
				slot = if type(row.slot) == "string" then row.slot else "",
				dropSharePct = math.floor((row.dropWeight / totalWeight) * 1000 + 0.5) / 10,
			})
		end
	end

	return {
		floor = finiteOr(floorCfg.floor, 0),
		floorNameKey = if type(floorCfg.nameKey) == "string" then floorCfg.nameKey else "",
		unlockHunterLv = finiteOr(floorCfg.unlockHunterLv, 0),
		bossMonsterId = finiteOr(monster.id, 0),
		bossNameKey = if type(monster.nameKey) == "string" then monster.nameKey else "",
		baseHp = finiteOr(monster.baseHp, 0),
		goldDrop = finiteOr(monster.goldDrop, 0),
		hunterExp = finiteOr(monster.hunterExp, 0),
		bossRespawnSec = finiteOr(floorCfg.bossRespawnSec, 0),
		captureCage = captureCage,
		materials = materials,
		partBreakRewards = partBreakRewards,
		accessories = accessories,
	}
end

return BossDropPreviewRules
