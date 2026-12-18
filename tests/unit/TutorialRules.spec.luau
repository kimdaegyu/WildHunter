--!strict

local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local TutorialRules = require("../../src/ReplicatedStorage/Shared/Rules/TutorialRules")

local function insideSquare(x: number, z: number, half: number): boolean
	return math.abs(x) <= half and math.abs(z) <= half
end

return function(t: any)
	local assert = t.assert

	t.test("200 walkable square contains the spawn, the boss, and the arena", function()
		local layout = TutorialRules.computeLayout(-500)
		local half = layout.walkableSizeStuds * 0.5
		assert.equal(layout.walkableSizeStuds, 200)
		assert.equal(half, 100)
		assert.equal(layout.originY, -500)
		assert.equal(layout.bossArenaRadius, 62)
		assert.truthy(insideSquare(layout.playerSpawn.x, layout.playerSpawn.z, half))
		assert.truthy(insideSquare(layout.bossSpawn.x, layout.bossSpawn.z, half))
		assert.truthy(insideSquare(layout.bossArenaCenter.x - layout.bossArenaRadius, layout.bossArenaCenter.z, half))
		assert.truthy(insideSquare(layout.bossArenaCenter.x + layout.bossArenaRadius, layout.bossArenaCenter.z, half))
		assert.truthy(insideSquare(layout.bossArenaCenter.x, layout.bossArenaCenter.z - layout.bossArenaRadius, half))
		assert.truthy(insideSquare(layout.bossArenaCenter.x, layout.bossArenaCenter.z + layout.bossArenaRadius, half))
		assert.equal(layout.playerSpawn.x, 0)
		assert.equal(layout.playerSpawn.y, -496)
		assert.equal(layout.playerSpawn.z, 54)
		assert.equal(layout.bossSpawn.z, -36)
		assert.equal(layout.bossArenaCenter.z, -24)
		assert.equal(layout.guaranteedCageEggId, 503)
		assert.equal(layout.bossHpMult, 0.35)
		assert.equal(layout.bossDamageMult, 0.45)
	end)

	t.test("player spawn stands in front of the south gate and outside the arena", function()
		local floorLayout = TutorialRules.toFloorLayout(0)
		local tutorial = TutorialRules.computeLayout(0)
		assert.equal(#floorLayout.bossDoorways, 1)
		assert.equal(floorLayout.bossDoorways[1].id, "South")
		assert.near(floorLayout.bossDoorways[1].angleRad, math.pi * 0.5, 1e-9)
		assert.equal(floorLayout.bossDoorways[1].widthStuds, 20)
		assert.equal(floorLayout.floor, 1)
		assert.equal(floorLayout.sizeStuds, 200)
		assert.equal(floorLayout.dungeonEntrance.z, 54)
		assert.equal(floorLayout.bossEntrance.z, 50)
		assert.equal(floorLayout.bossGatePos.z, 38)
		assert.equal(floorLayout.bossSpawn.z, -36)
		assert.truthy(tutorial.playerSpawn.z > tutorial.bossGatePos.z)
		assert.falsy(DungeonLayoutRules.isInsideBossArena(tutorial.playerSpawn.x, tutorial.playerSpawn.z, floorLayout))
		local gateDistance = tutorial.playerSpawn.z - tutorial.bossGatePos.z
		assert.equal(gateDistance, 16)
	end)

	t.test("new profiles enter, completed profiles skip, and progressed legacy saves skip", function()
		assert.equal(TutorialRules.shouldEnterTutorial(false, 0, 0, 0, false), true)
		assert.equal(TutorialRules.shouldEnterTutorial(false, 4, 2, 1, true), true)
		assert.equal(TutorialRules.shouldEnterTutorial(true, 0, 0, 0, false), false)
		assert.equal(TutorialRules.shouldEnterTutorial(nil, 0, 0, 0, false), true)
		assert.equal(TutorialRules.shouldEnterTutorial(nil, 1, 0, 0, false), false)
		assert.equal(TutorialRules.shouldEnterTutorial(nil, 0, 1, 0, false), false)
		assert.equal(TutorialRules.shouldEnterTutorial(nil, 0, 0, 1, false), false)
		assert.equal(TutorialRules.shouldEnterTutorial(nil, 0, 0, 0, true), false)
	end)
end
