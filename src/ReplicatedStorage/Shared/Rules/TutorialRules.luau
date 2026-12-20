--!strict
-- First-join 200×200 tutorial arena. Mountains sit outside the walkable square.
-- Zero Roblox engine globals.

local loadModule = require :: any
local DungeonLayoutRules = if script
	then require((script.Parent :: any).DungeonLayoutRules)
	else loadModule("./DungeonLayoutRules")

local TutorialRules = {}

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

export type TutorialLayout = {
	originY: number,
	walkableSizeStuds: number,
	playerSpawn: Vec3,
	bossArenaCenter: Vec3,
	bossArenaRadius: number,
	bossSpawn: Vec3,
	bossGatePos: Vec3,
	bossHpMult: number,
	bossDamageMult: number,
	guaranteedCageEggId: number,
}

TutorialRules.WALKABLE_SIZE_STUDS = 200
TutorialRules.BOSS_ARENA_RADIUS = 62
TutorialRules.BOSS_MONSTER_ID = 100
TutorialRules.BOSS_HP_MULT = 0.35
TutorialRules.BOSS_DAMAGE_MULT = 0.45
TutorialRules.GUARANTEED_CAGE_EGG_ID = 503

function TutorialRules.resolveBossMonsterId(
	isTutorial: boolean?,
	floorBossMonsterId: number,
	hasTutorialMonster: boolean?
): number
	if isTutorial == true and hasTutorialMonster ~= false then
		return TutorialRules.BOSS_MONSTER_ID
	end
	return floorBossMonsterId
end

local ARENA_CENTER_Z = -24
local PLAYER_SPAWN_Z = 54
local BOSS_SPAWN_Z = -36
local BOSS_GATE_Z = 38
local BOSS_ENTRANCE_Z = 50
local SOUTH_DOOR_WIDTH = 20

local function finiteOrigin(originY: number): number
	if type(originY) == "number" and originY == originY and originY > -math.huge and originY < math.huge then
		return originY
	end
	return 0
end

local function vec(x: number, y: number, z: number): Vec3
	return { x = x, y = y, z = z }
end

local function positiveCount(value: number): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

function TutorialRules.computeLayout(originY: number): TutorialLayout
	local deckY = finiteOrigin(originY)
	return {
		originY = deckY,
		walkableSizeStuds = TutorialRules.WALKABLE_SIZE_STUDS,
		playerSpawn = vec(0, deckY + 4, PLAYER_SPAWN_Z),
		bossArenaCenter = vec(0, deckY, ARENA_CENTER_Z),
		bossArenaRadius = TutorialRules.BOSS_ARENA_RADIUS,
		bossSpawn = vec(0, deckY + 4, BOSS_SPAWN_Z),
		bossGatePos = vec(0, deckY, BOSS_GATE_Z),
		bossHpMult = TutorialRules.BOSS_HP_MULT,
		bossDamageMult = TutorialRules.BOSS_DAMAGE_MULT,
		guaranteedCageEggId = TutorialRules.GUARANTEED_CAGE_EGG_ID,
	}
end

function TutorialRules.toFloorLayout(originY: number): DungeonLayoutRules.FloorLayout
	local deckY = finiteOrigin(originY)
	local radius = TutorialRules.BOSS_ARENA_RADIUS
	local south = math.pi * 0.5
	return {
		floor = 1,
		originY = deckY,
		sizeStuds = TutorialRules.WALKABLE_SIZE_STUDS,
		deckCenter = vec(0, deckY, 0),
		dungeonEntrance = vec(0, deckY + 4, PLAYER_SPAWN_Z),
		bossArenaCenter = vec(0, deckY, ARENA_CENTER_Z),
		bossArenaRadius = radius,
		bossEntrance = vec(0, deckY + 4, BOSS_ENTRANCE_Z),
		bossSpawn = vec(0, deckY + 4, BOSS_SPAWN_Z),
		warpSafeRadius = 8,
		fieldHuntZone = {
			minX = 0,
			maxX = -1,
			minZ = 0,
			maxZ = -1,
		},
		bossEntranceSafeRadius = 8,
		bossGatePos = vec(0, deckY, BOSS_GATE_Z),
		bossInfoSignPos = vec(-14, deckY, BOSS_GATE_Z + 8),
		guidePathStart = vec(0, deckY, PLAYER_SPAWN_Z),
		guidePathEnd = vec(0, deckY, BOSS_GATE_Z),
		bossDoorways = {
			{
				id = "South",
				lane = "Center",
				angleRad = south,
				widthStuds = SOUTH_DOOR_WIDTH,
				center = vec(0, deckY, ARENA_CENTER_Z + math.sin(south) * radius),
				outsidePos = vec(0, deckY + 4, BOSS_GATE_Z + 12),
			},
		},
		laneWaypoints = {
			Center = {
				vec(0, deckY, PLAYER_SPAWN_Z),
				vec(0, deckY, BOSS_GATE_Z),
			},
			Left = {
				vec(0, deckY, PLAYER_SPAWN_Z),
				vec(0, deckY, BOSS_GATE_Z),
			},
			Right = {
				vec(0, deckY, PLAYER_SPAWN_Z),
				vec(0, deckY, BOSS_GATE_Z),
			},
		},
		leftElitePos = vec(0, deckY, PLAYER_SPAWN_Z),
		rightShrinePos = vec(0, deckY, PLAYER_SPAWN_Z),
	}
end

function TutorialRules.shouldEnterTutorial(
	tutorialCompleted: boolean?,
	highestBossId: number,
	penMonsterCount: number,
	penEggCount: number,
	hasCarriedCage: boolean
): boolean
	if tutorialCompleted == true then
		return false
	end
	if tutorialCompleted == false then
		return true
	end
	if
		positiveCount(highestBossId)
		or positiveCount(penMonsterCount)
		or positiveCount(penEggCount)
		or hasCarriedCage == true
	then
		return false
	end
	return true
end

return TutorialRules
