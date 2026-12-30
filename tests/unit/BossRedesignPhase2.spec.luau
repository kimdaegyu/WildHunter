--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local SoundTableLoader = require("../../src/ReplicatedStorage/Shared/Config/SoundTableLoader")
local BossGimmickRules = require("../../src/ReplicatedStorage/Shared/Rules/BossGimmickRules")
local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")

local SOUND_PATH = "src/ReplicatedStorage/Shared/Table/SoundDataSheet.txt"

local function ctx(overrides: { [string]: any }?): any
	local value = {
		resetSeq = 1,
		castId = 11,
		originX = 0,
		originZ = 0,
		dirX = 0,
		dirZ = 1,
		floorY = 0,
		startServerTime = 10,
		baseDamage = 100,
		arenaRadius = 75,
		arenaCenterX = 0,
		arenaCenterZ = 0,
	}
	if overrides ~= nil then
		for key, child in overrides do
			value[key] = child
		end
	end
	return value
end

local function mustPlan(patternCode: string, overrides: { [string]: any }?): any
	local plan, err = BossMultiStageRules.buildCastPlan(patternCode, ctx(overrides))
	if plan == nil then
		error("expected plan, got " .. tostring(err), 2)
	end
	return plan
end

local EXPECTED_SFX = {
	{ id = 54, key = "BossFlashCue", spatial = "Global2D" },
	{ id = 55, key = "BossTailWhistle", spatial = "World3D" },
	{ id = 56, key = "BossChargeScrape", spatial = "World3D" },
	{ id = 57, key = "BossBackstepWhoosh", spatial = "World3D" },
	{ id = 58, key = "BossLeapWhoosh", spatial = "World3D" },
	{ id = 59, key = "BossStumbleSlide", spatial = "World3D" },
	{ id = 60, key = "BossExhaustedPant", spatial = "World3D" },
	{ id = 61, key = "BossReflectActivate", spatial = "Global2D" },
	{ id = 62, key = "BossReflectClang", spatial = "Global2D" },
	{ id = 63, key = "BossReflectBreak", spatial = "Global2D" },
	{ id = 64, key = "BossWeakenBreak", spatial = "Global2D" },
	{ id = 65, key = "BossPillarCrash", spatial = "World3D" },
	{ id = 66, key = "BossDumbbellSpin", spatial = "World3D" },
	{ id = 67, key = "BossBoomerangClash", spatial = "World3D" },
	{ id = 68, key = "BossPrisonTrap", spatial = "World3D" },
	{ id = 69, key = "BossPrisonShatter", spatial = "Global2D" },
	{ id = 70, key = "BossChainLink", spatial = "World3D" },
	{ id = 71, key = "BossChainSnap", spatial = "Global2D" },
	{ id = 72, key = "BossSpearHit", spatial = "World3D" },
	{ id = 73, key = "BossDomeOpen", spatial = "Global2D" },
	{ id = 74, key = "BossHazardLoop", spatial = "World3D" },
	{ id = 75, key = "BossBreathCharge", spatial = "World3D" },
	{ id = 76, key = "BossRoar_100", spatial = "World3D", pitch = 1.65 },
	{ id = 77, key = "BossRoar_101", spatial = "World3D", pitch = 1.45 },
	{ id = 78, key = "BossRoar_102", spatial = "World3D", pitch = 1.25 },
	{ id = 79, key = "BossRoar_103", spatial = "World3D", pitch = 1.05 },
	{ id = 80, key = "BossRoar_104", spatial = "World3D", pitch = 0.85 },
	{ id = 81, key = "BossRoar_105", spatial = "World3D", pitch = 0.75 },
	{ id = 82, key = "BossRoar_106", spatial = "World3D", pitch = 0.72 },
	{ id = 83, key = "BossRoar_107", spatial = "World3D", pitch = 0.70 },
	{ id = 84, key = "BossRoar_108", spatial = "World3D", pitch = 0.95 },
	{ id = 85, key = "BossRoar_109", spatial = "World3D", pitch = 0.88 },
	{ id = 86, key = "BossRoar_110", spatial = "World3D", pitch = 0.66 },
	{ id = 87, key = "BossRoar_111", spatial = "World3D", pitch = 0.68 },
	{ id = 88, key = "BossRoar_112", spatial = "World3D", pitch = 0.58 },
	{ id = 89, key = "BossRoar_113", spatial = "World3D", pitch = 0.64 },
	{ id = 90, key = "BossRoar_114", spatial = "World3D", pitch = 0.52 },
	{ id = 91, key = "BossRoar_115", spatial = "World3D", pitch = 1.75 },
}

return function(t: any)
	local assert = t.assert

	t.test("P046 reserves a 3.0s facing-locked reflect plus 4.5s exhausted recovery", function()
		local plan = mustPlan("P046")
		assert.equal(plan.activeDamageState, "Reflect")
		assert.equal(plan.recoveryDamageState, "GroggyExpose")
		assert.near(plan.stages[1].stage.hitStartServerTime, 10.95, 1e-9)
		assert.near(plan.stages[1].stage.hitEndServerTime, 13.95, 1e-9)
		assert.near(plan.recoveryEndServerTime, 18.45, 1e-9)
		assert.near(plan.reflectWindowEndServerTime - plan.reflectWindowStartServerTime, 3.0, 1e-9)
		assert.equal(BossGimmickRules.P046_EXHAUSTED_DURATION_SEC, 4.5)
		local adapter = fs.readFile("src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau") :: string
		assert.truthy(string.find(adapter, "clearP046Reflect", 1, true) ~= nil)
		assert.truthy(string.find(adapter, "reflectCancelled", 1, true) ~= nil)
		assert.truthy(string.find(adapter, 'bp.stage.patternCode ~= "P046"', 1, true) ~= nil)
	end)

	t.test("P058/P031 weaken multipliers stay split and stacked bonuses take the max", function()
		assert.equal(BossGimmickRules.P058_WEAKEN_DAMAGE_MULT, 1.50)
		assert.equal(BossGimmickRules.P031_WEAKEN_DAMAGE_MULT, 1.20)
		assert.equal(BossGimmickRules.P058_DUMBBELL_MAX_HP_RATIO, 0.28)
		assert.equal(BossGimmickRules.resolveBossWeakenMult(20, 19), 1.50)
		assert.equal(BossGimmickRules.resolveBossWeakenMult(20, 19, 1.20), 1.20)
		assert.equal(BossGimmickRules.resolveCombinedVulnerabilityMult(1.375, 1.50), 1.50)
		assert.equal(BossGimmickRules.resolveCombinedVulnerabilityMult(2.0625, 1.20), 2.0625)
		assert.equal(BossGimmickRules.resolveCombinedVulnerabilityMult(1.0, 1.0), 1.0)
	end)

	t.test("P025 is a frost-shrink activator with a 22-stud safe floor and no instant donut", function()
		local plan = mustPlan("P025")
		assert.equal(plan.stages[1].stage.geometry.shape, "Circle")
		assert.equal(plan.stages[1].stage.geometry.radius, 22)
		assert.equal(plan.stages[1].damage, 0)
		assert.near(plan.frostShrinkStartServerTime, 11.40, 1e-9)
		assert.equal(BossGimmickRules.P025_MIN_SAFE_RADIUS, 22.0)
		local outside, safe = BossGimmickRules.evaluateFrostShrink(75, 11.40, 11.40, 30, 0, 0, 0)
		assert.falsy(outside)
		assert.near(safe, 75, 1e-9)
		local hitOuter = BossGimmickRules.evaluateFrostShrink(75, 11.40, 20.40, 30, 0, 0, 0)
		assert.truthy(hitOuter)
		local insideSafe = BossGimmickRules.evaluateFrostShrink(75, 11.40, 20.40, 10, 0, 0, 0)
		assert.falsy(insideSafe)
	end)

	t.test("P035 grants 0.80s beam escape and ends the beam before the 0.35 jump wave", function()
		local plan = mustPlan("P035")
		assert.truthy(plan.stages[1].stage.hitStartServerTime - plan.stages[1].stage.lockAtServerTime >= 0.80 - 1e-9)
		assert.truthy(plan.stages[1].stage.hitEndServerTime <= plan.stages[2].stage.hitStartServerTime - 0.15 + 1e-9)
		assert.equal(plan.stages[2].damageRatio, 0.35)
		local enraged = mustPlan("P035", { speedMult = 1.5 })
		assert.truthy(
			enraged.stages[1].stage.hitStartServerTime - enraged.stages[1].stage.lockAtServerTime >= 0.80 - 1e-9
		)
		assert.truthy(
			enraged.stages[1].stage.hitEndServerTime <= enraged.stages[2].stage.hitStartServerTime - 0.15 + 1e-9
		)
	end)

	t.test("P047 waves 2-3 keep a 0.90s telegraph even at speedMult 1.15", function()
		local plan = mustPlan("P047", { p047Threshold = 35, waveCount = 3, speedMult = 1.15 })
		assert.equal(#plan.stages, 3)
		assert.truthy(plan.stages[2].stage.hitStartServerTime - plan.stages[2].stage.startServerTime >= 0.90 - 1e-9)
		assert.truthy(plan.stages[3].stage.hitStartServerTime - plan.stages[3].stage.startServerTime >= 0.90 - 1e-9)
	end)

	t.test("P015 defaults to 2 bursts and caps at 3 when enraged", function()
		local normal = mustPlan("P015", { targetPositions = { { userId = 1, x = 0, z = 4 } } })
		assert.equal(#normal.stages, 2)
		local enraged = mustPlan("P015", {
			isEnraged = true,
			targetPositions = { { userId = 1, x = 0, z = 4 } },
		})
		assert.equal(#enraged.stages, 3)
		local capped = mustPlan("P015", {
			burstCount = 9,
			targetPositions = { { userId = 1, x = 0, z = 4 } },
		})
		assert.equal(#capped.stages, 3)
	end)

	t.test("P042 separates 2.0s bait from 1.5s escape and keeps poison until encounter end", function()
		local plan = mustPlan("P042", { targetPositions = { { userId = 1, x = 4, z = 5 } } })
		assert.near(plan.stages[1].stage.lockAtServerTime - plan.stages[1].stage.startServerTime, 2.0, 1e-9)
		assert.near(plan.stages[1].stage.hitStartServerTime - plan.stages[1].stage.lockAtServerTime, 1.5, 1e-9)
		assert.near(plan.stages[1].spawnsHazardSpec.expiresAt, 610, 1e-9)
		assert.equal(BossGimmickRules.P042_POISON_POOL_CAP, 6)
		local pools = {}
		for i = 1, 7 do
			table.insert(pools, {
				hazardId = i,
				x = 20,
				z = 0,
				radius = 8,
				spawnedAt = i,
			})
		end
		local evict = BossGimmickRules.selectPoisonPoolsToEvict(pools, nil, 0, 0, 0, -60)
		assert.equal(#evict, 1)
		assert.equal(evict[1], 1)
		local blocking = {
			{ hazardId = 1, x = 30, z = 0, radius = 8, spawnedAt = 1 },
			{ hazardId = 2, x = 32, z = 0, radius = 8, spawnedAt = 2 },
		}
		local blockEvict =
			BossGimmickRules.selectPoisonPoolsToEvict(blocking, { x = 0, z = 0, radius = 24 }, 0, 0, 0, -60)
		assert.equal(blockEvict[1], 1)
	end)

	t.test("P056/P014 spawn cover and dome at charge start with tiered failure cost", function()
		local cover = mustPlan("P056", { targetPositions = { { userId = 1, x = 0, z = 70 } } })
		assert.equal(#cover.coverRocks, 4)
		assert.equal(cover.stages[1].damageMode, "MaxHpRatio")
		assert.equal(cover.stages[1].damageRatio, 0.28)
		assert.truthy(cover.stages[1].stage.hitStartServerTime - 10 >= 4.5 - 1e-9)
		local dome = mustPlan("P014", {
			targetPositions = { { userId = 1, x = 70, z = 0 } },
		})
		assert.equal(dome.stages[1].damageMode, "LethalCurrentHp")
		assert.truthy(dome.safeDomeSpawn ~= nil)
		local walk = BossGimmickRules.PLAYER_BASE_WALK_SPEED
		local dist = math.sqrt((70 - dome.safeDomeSpawn.x) ^ 2 + (0 - dome.safeDomeSpawn.z) ^ 2)
		local need = math.max(0, dist - dome.safeDomeSpawn.radius)
		local charge = dome.stages[1].stage.hitStartServerTime - 10
		assert.truthy(need <= math.max(0, charge - 0.30) * walk + 1e-6 or charge > 4.5)
		local adapter = fs.readFile("src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau") :: string
		assert.truthy(string.find(adapter, "Present.spawnCoverRocks", 1, true) ~= nil)
		assert.truthy(string.find(adapter, "Present.spawnSafeDome", 1, true) ~= nil)
	end)

	t.test("P054 uses a 3.5s charge and score-4 wall with weapon-fair hit scores", function()
		local plan = mustPlan("P054", {
			mainTargetUserId = 1,
			targetPositions = { { userId = 1, x = 24, z = 0 } },
		})
		assert.near(plan.prisonSpawn.detonateAt, 13.5, 1e-9)
		assert.equal(plan.prisonSpawn.wallHp, 4)
		assert.equal(BossGimmickRules.computePrisonWallHitScore("Normal1"), 1)
		assert.equal(BossGimmickRules.computePrisonWallHitScore("Charge1"), 2)
		assert.equal(BossGimmickRules.computePrisonWallHitScore("Skill1"), 2)
		assert.equal(BossGimmickRules.computePrisonWallHitScore("Charge2"), 3)
		assert.equal(BossGimmickRules.computePrisonWallHitScore("Charge3"), 4)
		assert.equal(BossGimmickRules.computePrisonWallHitScore("Special"), 4)
		local prison = BossGimmickRules.createStonePrison(1, 1, 0, 0, 1, 0, 4, 13.5)
		local afterNormal = BossGimmickRules.damagePrisonWall(prison, 1, 11)
		assert.falsy(afterNormal.escapedNow)
		local afterCharge3 = BossGimmickRules.damagePrisonWall(afterNormal.nextPrison, 4, 11.4)
		assert.truthy(afterCharge3.escapedNow)
	end)

	t.test("P028 knockback grace and P032 recall 0.30 keep chained players from instant ticks", function()
		assert.equal(BossGimmickRules.P028_KNOCKBACK_GRACE_SEC, 1.6)
		assert.equal(BossGimmickRules.P032_RECALL_DAMAGE_RATIO, 0.30)
		local boom = mustPlan("P032")
		assert.equal(boom.stages[4].damageRatio, 0.30)
		local tether = BossGimmickRules.createChainTether(1, { 1 }, 30)
		local players = { [1] = { x = 20, z = 0, alive = true } }
		local ticked = BossGimmickRules.stepChainTether(tether, 0, 0, players, 1.0)
		assert.equal(#ticked.tickPenaltyUserIds, 1)
		local granted = BossGimmickRules.grantChainKnockbackGrace(tether, 1.0)
		local grace = BossGimmickRules.stepChainTether(granted, 0, 0, players, 1.2)
		assert.equal(#grace.tickPenaltyUserIds, 0)
		local after = BossGimmickRules.stepChainTether(grace.nextTether, 0, 0, players, 2.7)
		assert.equal(#after.tickPenaltyUserIds, 1)
	end)

	t.test("P034 hitsRequired drops with alive survivors and never rises mid-cast", function()
		assert.equal(BossGimmickRules.resolveSpearHitsRequired(3), 18)
		assert.equal(BossGimmickRules.resolveSpearHitsRequired(2, 18), 12)
		assert.equal(BossGimmickRules.resolveSpearHitsRequired(1, 12), 6)
		assert.equal(BossGimmickRules.resolveSpearHitsRequired(3, 12), 12)
		assert.equal(BossGimmickRules.resolveSpearHitsRequired(0, 12), 6)
	end)

	t.test("P022 chill is 6.5/s and P031 uses elapsed-since-launch body collision", function()
		assert.equal(BossGimmickRules.P022_CHILL_RATE_PER_SEC, 6.5)
		assert.equal(BossGimmickRules.P031_MAX_DURATION_SEC, 28.0)
		assert.equal(BossGimmickRules.P031_DURATION_SEC, 16.0)
		local chill = BossGimmickRules.stepFrostbite({ [1] = 0 }, {
			{ brazierId = 1, x = 40, z = 0, radius = 12, lit = true },
		}, {
			{ userId = 1, x = 0, z = 0, alive = true },
		}, 1.0, 1.0, nil)
		assert.equal(chill.nextChillByUser[1], 6.5)

		local solo = BossGimmickRules.createCrossBoomerangs(1, { 1 }, 0, 0, 0, 90, 16, 0)
		assert.equal(solo[1].launchTime, 0)
		assert.truthy(solo[1].bodyCollisionMode)
		local tooSoon = BossGimmickRules.stepCrossBoomerangs(solo, 0, 0, true, {
			{ userId = 1, x = 30, z = 0, alive = true },
		}, 0, 0.2)
		assert.falsy(tooSoon.shatteredByCrossOrBoss)

		local party = BossGimmickRules.createCrossBoomerangs(1, { 1, 2 }, 0, 0, 0, 90, 16, 0)
		assert.equal(#party, 2)
		local converted = BossGimmickRules.stepCrossBoomerangs(party, 0, 0, false, {
			{ userId = 1, x = 40, z = 0, alive = true },
			{ userId = 2, x = -40, z = 0, alive = false },
		}, 0.1, 0.1)
		assert.truthy(converted.nextBoomerangs[1].bodyCollisionMode or converted.nextBoomerangs[2].bodyCollisionMode)
	end)

	t.test("once-per-cue guard keys playback by castId, stageId, and cueKey", function()
		local played: { [string]: boolean } = {}
		assert.truthy(BossGimmickRules.shouldPlayBossCue(played, 4, 0, "BossReflectActivate"))
		assert.falsy(BossGimmickRules.shouldPlayBossCue(played, 4, 0, "BossReflectActivate"))
		assert.truthy(BossGimmickRules.shouldPlayBossCue(played, 4, 1, "BossReflectActivate"))
		assert.truthy(BossGimmickRules.shouldPlayBossCue(played, 5, 0, "BossReflectActivate"))
		assert.falsy(BossGimmickRules.shouldPlayBossCue(played, 4, 0, ""))
	end)

	t.test("SoundDataSheet contains all 38 Boss SFX keys Id 54..91 with valid spatial mode and pitch", function()
		assert.equal(#EXPECTED_SFX, 38)
		local catalog = SoundTableLoader.build(CsvParser.parseRows(fs.readFile(SOUND_PATH) :: string))
		for _, expected in EXPECTED_SFX do
			local row = SoundTableLoader.resolve(catalog, expected.key)
			if row == nil then
				error("missing sound key " .. expected.key)
			end
			assert.equal(row.Id, expected.id)
			assert.equal(row.SoundKey, expected.key)
			assert.equal(row.SpatialMode, expected.spatial)
			assert.equal(row.Category, "Combat")
			assert.truthy(string.match(row.AssetId, "^rbxassetid://%d+$") ~= nil)
			assert.truthy(row.PlaybackSpeedMin > 0)
			assert.truthy(row.PlaybackSpeedMin <= row.PlaybackSpeedMax)
			if expected.pitch ~= nil then
				assert.near(row.PlaybackSpeedMin, expected.pitch, 1e-9)
				assert.near(row.PlaybackSpeedMax, expected.pitch, 1e-9)
			end
			assert.equal(row.Enabled, true)
		end
		local adapter = fs.readFile("src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau") :: string
		for _, cue in
			{
				"BossReflectActivate",
				"BossReflectClang",
				"BossReflectBreak",
				"BossWeakenBreak",
				"BossPillarCrash",
				"BossBoomerangClash",
				"BossPrisonTrap",
				"BossPrisonShatter",
				"BossChainLink",
				"BossChainSnap",
				"BossSpearHit",
				"BossDomeOpen",
				"BossExhaustedPant",
				"BossRoar_",
			}
		do
			assert.truthy(string.find(adapter, cue, 1, true) ~= nil, cue)
		end
		assert.truthy(string.find(adapter, "shouldPlayBossCue", 1, true) ~= nil)
		assert.truthy(string.find(adapter, 'kind = "BossSfx"', 1, true) ~= nil)
	end)
end
