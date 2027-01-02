--!strict

local fs = require("@lune/fs")
local loadModule = require :: any
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local BossCombatFSM = require("../../src/ReplicatedStorage/Shared/Rules/BossCombatFSM")
local BossHazardRules = require("../../src/ReplicatedStorage/Shared/Rules/BossHazardRules")
local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossNeutralHabitRules = require("../../src/ReplicatedStorage/Shared/Rules/BossNeutralHabitRules")
local BossPoseRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPoseRules")
local BossSignatureBudgetRules = require("../../src/ReplicatedStorage/Shared/Rules/BossSignatureBudgetRules")
local BossPatternStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPatternStageRules")
local TelegraphVisualRules = require("../../src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules")
local DungeonRuntimeDomain = require("../../src/ServerScriptService/Server/Domain/DungeonRuntimeDomain")
local CombatCcRules = require("../../src/ReplicatedStorage/Shared/Rules/CombatCcRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	return CsvParser.parseRows(fs.readFile(TABLE_ROOT .. fileName) :: string)
end

local function seededRng(seed: number): () -> number
	local state = seed
	return function(): number
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
end

local function baseCtx(overrides: { [string]: any }?): BossMultiStageRules.CastPlanContext
	local ctx: { [string]: any } = {
		resetSeq = 1,
		castId = 1,
		originX = 0,
		originZ = 0,
		dirX = 0,
		dirZ = 1,
		floorY = 0,
		startServerTime = 10,
		baseDamage = 100,
		speedMult = 1.25,
		arenaShape = "Circle",
		arenaRadius = 75,
		arenaCenterX = 0,
		arenaCenterZ = 0,
	}
	if overrides ~= nil then
		for k, v in overrides do
			ctx[k] = v
		end
	end
	return ctx :: any
end

return function(t: any)
	local assert = t.assert

	t.test(
		"all 10 neutral patterns N01..N10 forbid face-tanking and preserve invariant windup/recovery floors",
		function()
			local codes = { "N01", "N02", "N03", "N04", "N05", "N06", "N07", "N08", "N09", "N10" }
			for _, code in codes do
				local plan, err =
					BossMultiStageRules.buildCastPlan(code, baseCtx({ speedMult = 1.25, isEnraged = true }))
				assert.equal(err, nil, code)
				assert.truthy(plan ~= nil, code)
				local p = plan :: BossMultiStageRules.CastPlan
				assert.truthy(#p.stages >= 1, code)
				for _, bp in p.stages do
					assert.equal(bp.damageOnly, false, code .. " stage " .. tostring(bp.stageId))
					assert.equal(bp.noInterrupt, false, code .. " stage " .. tostring(bp.stageId))
				end
				local firstWindup = p.stages[1].stage.hitStartServerTime - p.stages[1].stage.startServerTime
				assert.truthy(firstWindup >= 0.449, code .. " windup floor: " .. tostring(firstWindup))
				local lastEnd = p.stages[#p.stages].stage.hitEndServerTime
				if code == "N09" then
					-- N09 recovery is anchored to the stomp impact window, not wave travel end.
					assert.truthy(p.recoveryEndServerTime - (p.stages[1].stage.hitStartServerTime + 0.22) >= 1.74)
				else
					assert.truthy(p.recoveryEndServerTime - lastEnd >= 1.399, code .. " recovery floor")
				end
			end
		end
	)

	t.test("N02 finisher >=0.65s windup, N04 1st hit light flinch, N05 270deg -> tail-broken 10-stud shove", function()
		local n02 = BossMultiStageRules.buildCastPlan("N02", baseCtx()) :: BossMultiStageRules.CastPlan
		assert.equal(#n02.stages, 3)
		assert.truthy(n02.stages[3].stage.hitStartServerTime - n02.stages[2].stage.hitEndServerTime >= 0.649)
		assert.equal(n02.stages[1].knockbackDist, 0)
		assert.equal(n02.stages[3].impactType, "Knockdown")

		local n04 = BossMultiStageRules.buildCastPlan("N04", baseCtx()) :: BossMultiStageRules.CastPlan
		assert.equal(#n04.stages, 2)
		assert.equal(n04.stages[1].impactType, "Flinch")
		assert.equal(n04.stages[1].knockbackDist, 0)
		assert.equal(n04.stages[2].impactType, "Knockback")
		assert.equal(n04.stages[2].knockbackDist, 12)

		local n05Intact = BossMultiStageRules.buildCastPlan("N05", baseCtx()) :: BossMultiStageRules.CastPlan
		assert.equal(n05Intact.stages[1].stage.geometry.shape, "Cone")
		assert.equal(n05Intact.stages[1].stage.geometry.halfAngleDeg, 135) -- 270 deg open opposite shoulder

		local n05Broken =
			BossMultiStageRules.buildCastPlan("N05", baseCtx({ brokenParts = { Tail = true } })) :: BossMultiStageRules.CastPlan
		assert.equal(n05Broken.resolvedVariant, "N05_TailBrokenHipShove")
		assert.equal(n05Broken.stages[1].stage.geometry.shape, "Circle")
		assert.equal(n05Broken.stages[1].stage.geometry.radius, 13.5) -- shortened body/arm reach, zero phantom tail reach
	end)

	t.test(
		"N06 tail-broken stumble gives 2.20s GroggyExpose and N08 clamps backstep with >=0.65s pounce telegraph",
		function()
			local n06Broken =
				BossMultiStageRules.buildCastPlan("N06", baseCtx({ brokenParts = { Tail = true } })) :: BossMultiStageRules.CastPlan
			assert.equal(n06Broken.recoveryDamageState, "GroggyExpose")
			assert.truthy(
				math.abs((n06Broken.recoveryEndServerTime - n06Broken.stages[1].stage.hitEndServerTime) - 2.20) < 0.01
			)

			-- Near back wall (originZ = -65, dirZ = 1 -> backstep toward -Z clamps inside radius 75-8 = 67).
			local n08Wall =
				BossMultiStageRules.buildCastPlan("N08", baseCtx({ originZ = -65, dirZ = 1 })) :: BossMultiStageRules.CastPlan
			local s1 = n08Wall.stages[1].stage
			assert.truthy(s1.originZ >= -67.01, "backstep origin clamped inside arena")
			assert.truthy(
				s1.hitStartServerTime - s1.startServerTime >= 0.649,
				"pounce telegraph >= 0.65s after wall clamp"
			)
		end
	)

	t.test(
		"BossCombatFSM preserves timing floors when preserveTimingFloors=true and handles 2-segment N08 movement",
		function()
			local pattern: BossCombatFSM.BossPatternConfig = {
				id = 200,
				patternCode = "N08",
				weight = 30,
				minRange = 0,
				maxRange = 18,
				telegraphSec = 1.20,
				hitStartSec = 1.20,
				hitEndSec = 1.42,
				recoveryEndSec = 3.27,
				damageMult = 1.25,
				targetThreatWeight = 1.3,
				targetDistWeight = 1.3,
				animClipName = "Boss_102_P002_Charge",
				moveDist = -16,
				moveStartSec = 0,
				moveEndSec = 0.55,
				moveDist2 = 24,
				moveStartSec2 = 1.20,
				moveEndSec2 = 1.42,
				preserveTimingFloors = true,
			}
			local backDelta = BossCombatFSM.computePatternMoveDelta(pattern, 0, 0.55)
			local pounceDelta = BossCombatFSM.computePatternMoveDelta(pattern, 1.20, 1.42)
			assert.truthy(math.abs(backDelta - -16) < 0.01)
			assert.truthy(math.abs(pounceDelta - 24) < 0.01)

			local boss = BossCombatFSM.createInitial(5000, 300, 300, {}, {
				enrageHpRatio = 0.4,
				enrageSpeedMult = 1.25,
			})
			boss.isEnraged = true
			boss = BossCombatFSM.startPattern(boss, pattern)
			local stepped, _ = BossCombatFSM.step(boss, 1.0)
			assert.truthy(
				math.abs(stepped.phaseElapsed - 1.0) < 0.001,
				"enrage does not shrink preserved neutral timings"
			)
		end
	)

	t.test("B10F P002_Magma locks charge endpoint + small r=9 magma trail stopping before endpoint", function()
		local plan =
			BossMultiStageRules.buildCastPlan("P002_Magma", baseCtx({ originZ = 0, dirZ = 1 })) :: BossMultiStageRules.CastPlan
		assert.truthy(plan.lockedChargeEndZ ~= nil and (plan.lockedChargeEndZ :: number) > 40)
		assert.truthy(plan.magmaTrailDrops ~= nil and #(plan.magmaTrailDrops :: any) >= 3)
		for _, drop in plan.magmaTrailDrops :: any do
			assert.equal(drop.radius, 9.0)
			assert.truthy(drop.z <= (plan.lockedChargeEndZ :: number) - 9.9, "stops before endpoint punish area")
		end
	end)

	t.test("P002_Magma re-resolves endpoint and trail along the aim frozen at Lock", function()
		local plan =
			BossMultiStageRules.buildCastPlan("P002_Magma", baseCtx({ dirZ = 1 })) :: BossMultiStageRules.CastPlan
		local bp = plan.stages[1]
		local same = BossMultiStageRules.resolveMagmaChargeAtLock(bp, 0, 0, 75)
		assert.near(same.endZ, plan.lockedChargeEndZ :: number, 1e-9)
		assert.equal(same.hitsWall, plan.chargeHitsWall)
		assert.equal(#same.drops, #(plan.magmaTrailDrops :: any))
		assert.near(same.drops[1].damage, 35, 1e-9)

		bp.stage.dirX, bp.stage.dirZ = 1, 0
		local turned = BossMultiStageRules.resolveMagmaChargeAtLock(bp, 0, 0, 75)
		assert.near(turned.endX, 54, 1e-9)
		assert.near(turned.endZ, 0, 1e-9)
		for _, drop in turned.drops do
			assert.near(drop.z, 0, 1e-9)
			assert.truthy(drop.x > 0 and drop.x <= turned.endX - 9.9)
		end

		bp.stage.originX = 50
		local walled = BossMultiStageRules.resolveMagmaChargeAtLock(bp, 0, 0, 75)
		assert.truthy(walled.hitsWall)
		assert.near(walled.length, 15, 1e-9)
		assert.equal(#walled.drops, 0)
	end)

	t.test("P002_Magma trail pools enter the hazard world, tick once per player, and expire after 12s", function()
		local plan =
			BossMultiStageRules.buildCastPlan("P002_Magma", baseCtx({ floorY = 4 })) :: BossMultiStageRules.CastPlan
		local drops = plan.magmaTrailDrops :: { BossMultiStageRules.MagmaTrailDrop }
		local pools = BossMultiStageRules.buildMagmaTrailHazards(plan)
		assert.equal(#pools, #drops)
		local hitStart = plan.stages[1].stage.hitStartServerTime

		local world = BossHazardRules.createWorld(1)
		for index, pool in pools do
			local spec = pool.spawnsHazardSpec :: BossHazardRules.HazardSpec
			-- The adapter launches each hazard at its carrier stage origin.
			assert.equal(pool.stage.originX, drops[index].x)
			assert.equal(pool.stage.originZ, drops[index].z)
			assert.equal(spec.originZ, drops[index].z)
			assert.equal(spec.floorY, 4)
			assert.equal(spec.geometry.radius, 9.0)
			assert.equal(pool.launchHeight, 0)
			assert.equal(
				TelegraphVisualRules.resolveTelegraphVisualMode(pool.stage.patternCode, spec.geometry.shape),
				"ResidualPool3D"
			)
			local reserved, nextWorld = BossHazardRules.reserveGroup(world, { spec })
			assert.truthy(reserved)
			world = nextWorld
		end
		assert.equal(plan.stages[1].stage.originZ, 0, "charge stage keeps its origin")

		-- Midway between the first two drops both pools overlap.
		local z = (drops[1].z + drops[2].z) / 2
		local samples = { { userId = 7, prevX = 0, prevZ = z, x = 0, z = z, footY = 4 } }
		local hits
		world, hits = BossHazardRules.step(world, hitStart, 0.05, samples)
		assert.equal(#hits, 1)
		assert.near(hits[1].damage, 35, 1e-9)
		world, hits = BossHazardRules.step(world, hitStart + 0.25, 0.25, samples)
		assert.equal(#hits, 0)
		world, hits = BossHazardRules.step(world, hitStart + 0.5, 0.25, samples)
		assert.equal(#hits, 1)

		world = BossHazardRules.cancelUnfired(world, plan.stages[1].stage.castId)
		assert.equal(#world.hazards, #drops, "pools outlive a wall-crash cancel")
		world = BossHazardRules.step(world, hitStart + 12.1, 0.05, samples)
		assert.equal(#world.hazards, 0)

		local other = BossMultiStageRules.buildCastPlan("N01", baseCtx()) :: BossMultiStageRules.CastPlan
		assert.equal(#BossMultiStageRules.buildMagmaTrailHazards(other), 0)
	end)

	t.test("DungeonRuntimeAdapter only calls Present helpers and rule functions that exist", function()
		local adapter = fs.readFile("src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau") :: string
		local defined: { [string]: boolean } = {}
		for name in string.gmatch(adapter, "function Present%.([%w_]+)") do
			defined[name] = true
		end
		for name in string.gmatch(adapter, "Present%.([%w_]+)%s*=[^=]") do
			defined[name] = true
		end
		local missing: { string } = {}
		for name in string.gmatch(adapter, "Present%.([%w_]+)%(") do
			if not defined[name] then
				table.insert(missing, "Present." .. name)
			end
		end
		local checked = 0
		for alias, folder, moduleName in
			string.gmatch(adapter, "Present%.([%w_]+) = require%(ReplicatedStorage%.Shared%.(%w+)%.(%w+)%)")
		do
			local module = loadModule("../../src/ReplicatedStorage/Shared/" .. folder .. "/" .. moduleName)
			for name in string.gmatch(adapter, "Present%." .. alias .. "%.([%w_]+)%(") do
				checked += 1
				if type(module[name]) ~= "function" then
					table.insert(missing, moduleName .. "." .. name)
				end
			end
		end
		assert.truthy(checked > 0)
		assert.equal(table.concat(missing, ", "), "")
	end)

	t.test(
		"B15F P044_Hyper fires 3 dashes with >=1.30s gaps, reduces clones on tail break, and opens 2.5s Tired",
		function()
			local intact =
				BossMultiStageRules.buildCastPlan("P044_Hyper", baseCtx({ monsterId = 115 })) :: BossMultiStageRules.CastPlan
			assert.equal(#intact.stages, 3)
			assert.equal(intact.p044HyperCloneCount, 2)
			assert.equal(intact.exhaustedDurationSec, 2.50)
			assert.equal(intact.recoveryDamageState, "GroggyExpose")
			assert.truthy(intact.stages[2].stage.hitStartServerTime - intact.stages[1].stage.hitStartServerTime >= 1.30)
			assert.truthy(intact.stages[3].stage.hitStartServerTime - intact.stages[2].stage.hitStartServerTime >= 1.30)

			local broken = BossMultiStageRules.buildCastPlan(
				"P044_Hyper",
				baseCtx({ monsterId = 115, brokenParts = { Tail = true } })
			) :: BossMultiStageRules.CastPlan
			assert.equal(broken.p044HyperCloneCount, 1)
		end
	)

	t.test("pilot B2/B7/B10/B15 neutral timelines stay frozen for later differentiation diffs", function()
		local expected = {
			{
				102,
				"N01",
				"N01",
				2,
				0.45,
				0.96,
				2.36,
				"Cone",
				15,
			},
			{ 102, "N05", "N05", 1, 0.90, 1.15, 2.85, "Cone", 20 },
			{ 102, "N06", "N06", 1, 0.90, 1.45, 3.25, "Line", 32 },
			{ 102, "N08", "N08", 1, 1.20, 1.62, 4.32, "Line", 34 },
			{ 107, "N03", "N03", 1, 1.05, 1.27, 4.07, "Cone", 16 },
			{ 107, "N06", "N06", 1, 0.90, 1.45, 4.15, "Line", 32 },
			{ 107, "N09", "N09", 1, 0.90, 3.40, 2.87, "ExpandingJumpRing", 79 },
			{ 107, "N10", "N10", 1, 0.95, 1.23, 3.23, "Cone", 38 },
			{ 110, "N03", "N03", 1, 1.05, 1.27, 3.37, "Cone", 16 },
			{ 110, "N06", "N06", 1, 0.90, 1.45, 3.25, "Line", 32 },
			{ 110, "N09", "N09", 1, 0.90, 3.40, 2.87, "ExpandingJumpRing", 79 },
			{ 110, "N10", "N10", 1, 0.95, 1.23, 3.23, "Cone", 38 },
			{ 115, "N01", "N01_Quad", 2, 0.45, 0.96, 2.36, "Cone", 15 },
			{ 115, "N05", "N05", 1, 0.90, 1.15, 2.85, "Cone", 20 },
			{ 115, "N06", "N06_DropKick", 1, 0.90, 1.45, 3.25, "Line", 32 },
			{ 115, "N08", "N08", 1, 1.20, 1.62, 4.32, "Line", 34 },
		}
		for _, row in expected do
			local monsterId = row[1] :: number
			local code = row[2] :: string
			local plan = BossMultiStageRules.buildCastPlan(
				code,
				baseCtx({
					monsterId = monsterId,
					startServerTime = 10,
				})
			) :: BossMultiStageRules.CastPlan
			local first = plan.stages[1].stage
			local last = plan.stages[#plan.stages].stage
			assert.equal(plan.resolvedVariant, row[3], code)
			assert.equal(#plan.stages, row[4], code)
			assert.near(first.hitStartServerTime - 10, row[5] :: number, 1e-9, code .. " hitStart")
			assert.near(last.hitEndServerTime - 10, row[6] :: number, 1e-9, code .. " hitEnd")
			assert.near(plan.recoveryEndServerTime - 10, row[7] :: number, 1e-9, code .. " recovery")
			assert.equal(first.geometry.shape, row[8], code)
			local reach = first.geometry.length or first.geometry.radius
			assert.near(reach :: number, row[9] :: number, 1e-6, code .. " reach")
		end
	end)

	t.test("pilot B2/B7/B10/B15 neutral selection distribution is deterministic under injected RNG/clock", function()
		local loaded = DungeonTableLoader.build({
			consts = readRows("ConstDataSheet.txt"),
			dungeons = readRows("DungeonDataSheet.txt"),
			monsters = readRows("MonsterDataSheet.txt"),
			bossParts = readRows("BossPartDataSheet.txt"),
			bossPatterns = readRows("BossPatternDataSheet.txt"),
		})
		local expected: { { any } } = {
			{ 102, 10, { N01 = 41, N05 = 19, N08 = 180 } },
			{ 102, 16, { N01 = 42, N05 = 12, N06 = 9, N08 = 177 } },
			{ 102, 24, { N06 = 240 } },
			{ 107, 10, { N03 = 119, N06 = 89, N09 = 13, N10 = 19 } },
			{ 107, 16, { N03 = 50, N06 = 119, N09 = 40, N10 = 31 } },
			{ 107, 24, { N06 = 147, N09 = 44, N10 = 49 } },
			{ 110, 10, { N03 = 68, N09 = 152, N10 = 20 } },
			{ 110, 16, { N03 = 13, N06 = 147, N09 = 58, N10 = 22 } },
			{ 110, 24, { N06 = 169, N09 = 54, N10 = 17 } },
			{ 115, 10, { N01 = 196, N05 = 22, N08 = 22 } },
			{ 115, 16, { N01 = 36, N05 = 13, N06 = 153, N08 = 38 } },
			{ 115, 24, { N06 = 240 } },
		}
		local rolls = 240
		local clock = 20
		for _, row in expected do
			local monsterId = row[1] :: number
			local dist = row[2] :: number
			local want = row[3] :: { [string]: number }
			local patterns = loaded.bossPatternsByMonsterId[monsterId]
			local signatures = BossSignatureBudgetRules.getSignatureCodeSet(monsterId)
			local rng = seededRng(314 + monsterId * 10 + dist)
			local counts: { [string]: number } = {}
			for _ = 1, rolls do
				local picked = BossCombatFSM.choosePattern(patterns, dist, rng, {
					hpRatio = 1,
					isEnraged = false,
					brokenParts = {},
					now = clock,
					strictRange = true,
					excludedPatternCodes = signatures,
					weightMultiplier = function(candidate: BossCombatFSM.BossPatternConfig): number
						return BossNeutralHabitRules.computeWeightMultiplier(monsterId, candidate.patternCode, {
							distance = dist,
							targetBehindBoss = false,
							tailBroken = false,
							isEnraged = false,
						})
					end,
				})
				local code = if picked ~= nil then picked.patternCode else "NONE"
				counts[code] = (counts[code] or 0) + 1
			end
			for code, count in want do
				assert.equal(counts[code] or 0, count, tostring(monsterId) .. " d=" .. tostring(dist) .. " " .. code)
			end
			for code, count in counts do
				assert.equal(want[code] or 0, count, tostring(monsterId) .. " unexpected " .. code)
			end
		end
	end)

	t.test(
		"DungeonRuntimeDomain N08 tuning clears moveDist2 and preserves intact vs tail-broken windup and recovery",
		function()
			local loaded = DungeonTableLoader.build({
				consts = readRows("ConstDataSheet.txt"),
				dungeons = readRows("DungeonDataSheet.txt"),
				monsters = readRows("MonsterDataSheet.txt"),
				bossParts = readRows("BossPartDataSheet.txt"),
				bossPatterns = readRows("BossPatternDataSheet.txt"),
			})

			local function startN08Floor(tailBroken: boolean): DungeonRuntimeDomain.FloorRuntimeState
				local world = DungeonRuntimeDomain.createWorld(loaded)
				local ok1, w1 = DungeonRuntimeDomain.enterFloor(world, loaded, 1, 2, 10, 0, nil, 2)
				assert.equal(ok1, true)
				local ok2, w2 =
					DungeonRuntimeDomain.enterBossZone(w1 :: DungeonRuntimeDomain.DungeonWorldState, loaded, 1, 0)
				assert.equal(ok2, true)
				local w = w2 :: DungeonRuntimeDomain.DungeonWorldState
				local floor = w.floors[1]
				floor.bossIntroFreezeUntil = nil
				floor.signatureBudget = BossSignatureBudgetRules.clearPending(
					BossSignatureBudgetRules.onEncounterStart(floor.signatureBudget)
				)
				floor.session.bossEncounterActive = true
				floor.session.barrierActive = true
				floor.session.encounterParticipants[1] = true
				if tailBroken then
					for partId, part in floor.boss.parts do
						if partId == "Tail" then
							part.broken = true
							part.hp = 0
						end
					end
				end
				local floorCfg = loaded.floorsByNumber[2]
				for _, p in loaded.bossPatternsByMonsterId[floorCfg.bossMonsterId] or {} do
					if p.patternCode ~= "N08" then
						floor.patternCooldownUntil[p.id] = 100
					end
				end
				local stepped = DungeonRuntimeDomain.stepFloor(w, loaded, 1, 1.0, 0.1, {
					{ userId = 1, distance = 12, alive = true },
				}, function()
					return 0
				end)
				return stepped.floors[1]
			end

			local intactFloor = startN08Floor(false)
			local intactPat = intactFloor.boss.activePattern
			assert.truthy(intactPat ~= nil)
			assert.equal((intactPat :: any).patternCode, "N08")
			assert.equal((intactPat :: any).moveDist, -16)
			assert.equal((intactPat :: any).moveStartSec, 0)
			assert.equal((intactPat :: any).moveEndSec, 0.55)
			assert.equal((intactPat :: any).moveDist2, nil, "N08 must not apply conflicting hardcoded moveDist2")
			assert.near((intactPat :: any).hitStartSec, 1.20, 1e-6)
			assert.near((intactPat :: any).hitEndSec, 1.62, 1e-6)
			assert.truthy((intactPat :: any).recoveryEndSec >= 4.32 - 1e-6)
			assert.near((intactPat :: any).trackStopSec :: number, 0.85, 1e-6)

			-- Stepping FSM across backstep and active window produces only the -16 backstep delta.
			local backDelta = BossCombatFSM.computePatternMoveDelta(intactPat :: any, 0, 0.55)
			local pounceDelta = BossCombatFSM.computePatternMoveDelta(intactPat :: any, 0.55, 2.0)
			assert.near(backDelta, -16, 1e-6)
			assert.near(pounceDelta, 0, 1e-6)

			local brokenFloor = startN08Floor(true)
			local brokenPat = brokenFloor.boss.activePattern
			assert.truthy(brokenPat ~= nil)
			assert.equal((brokenPat :: any).patternCode, "N08")
			assert.equal((brokenPat :: any).moveDist2, nil)
			assert.near((brokenPat :: any).hitStartSec, 1.31, 1e-6)
			assert.near((brokenPat :: any).hitEndSec, 1.73, 1e-6)
			assert.truthy((brokenPat :: any).recoveryEndSec >= 4.83 - 1e-6)
			assert.near((brokenPat :: any).trackStopSec :: number, 0.85, 1e-6)
		end
	)

	t.test(
		"N08 lock-time sync retargets from wall-clamped backstep, stays immutable post-lock, respects wall/tail caps, and deduplicates hits",
		function()
			local arenaCenterX, arenaCenterZ, arenaRadius = 0, 0, 75
			local plan = BossMultiStageRules.buildCastPlan(
				"N08",
				baseCtx({
					originX = 0,
					originZ = -62,
					dirX = 0,
					dirZ = 1,
					startServerTime = 10,
				})
			) :: BossMultiStageRules.CastPlan
			local bp = plan.stages[1]
			local stage = bp.stage

			-- Simulate wall-clamped backstep (-16 from z=-62 along -Z clamps at z=-67 with pad 8).
			local backX, backZ = BossPoseRules.computeArenaClampedLungeWithWallHit(
				0,
				-62,
				0,
				-1,
				16,
				arenaCenterX,
				arenaCenterZ,
				arenaRadius,
				8
			)
			assert.near(backX, 0, 1e-6)
			assert.near(backZ, -67, 1e-6)

			-- Target sidesteps before lockAtServerTime (10.85), then locks once at lockAtServerTime.
			local lockTargetX, lockTargetZ = 12, -52
			local preLockStage, preDidLock = BossPatternStageRules.updateAimBeforeLock(stage, 10.70, backX, backZ, 0, 1)
			assert.equal(preDidLock, false)
			local lockedStage, didLock = BossPatternStageRules.updateAimBeforeLock(
				preLockStage,
				preLockStage.lockAtServerTime,
				backX,
				backZ,
				0,
				1
			)
			assert.equal(didLock, true)

			local resolved = BossMultiStageRules.resolveN08PounceAtLock(
				backX,
				backZ,
				lockTargetX,
				lockTargetZ,
				lockedStage.dirX,
				lockedStage.dirZ,
				false,
				arenaCenterX,
				arenaCenterZ,
				arenaRadius
			)
			lockedStage.originX = resolved.originX
			lockedStage.originZ = resolved.originZ
			lockedStage.dirX = resolved.dirX
			lockedStage.dirZ = resolved.dirZ
			lockedStage.geometry = table.clone(lockedStage.geometry)
			lockedStage.geometry.length = resolved.hitboxLength
			plan.lockedChargeEndX = resolved.endX
			plan.lockedChargeEndZ = resolved.endZ
			plan.chargeHitsWall = resolved.hitWall

			-- Post-lock immutability: further aim updates with a new target cannot mutate direction or origin.
			local postStage, postDidLock = BossPatternStageRules.updateAimBeforeLock(lockedStage, 11.10, 5, -50, 1, 0)
			assert.equal(postDidLock, false)
			assert.near(postStage.originX, resolved.originX, 1e-9)
			assert.near(postStage.originZ, resolved.originZ, 1e-9)
			assert.near(postStage.dirX, resolved.dirX, 1e-9)
			assert.near(postStage.dirZ, resolved.dirZ, 1e-9)
			assert.near(postStage.geometry.length :: number, resolved.hitboxLength, 1e-9)

			-- Stationary target at lock point is hit; post-lock sidestep is missed.
			assert.truthy(
				BossPatternStageRules.isPointInGeometry(
					lockedStage.originX,
					lockedStage.originZ,
					lockedStage.dirX,
					lockedStage.dirZ,
					lockTargetX,
					lockTargetZ,
					lockedStage.geometry
				),
				"stationary target at lock point is inside locked N08 line"
			)
			assert.falsy(
				BossPatternStageRules.isPointInGeometry(
					lockedStage.originX,
					lockedStage.originZ,
					lockedStage.dirX,
					lockedStage.dirZ,
					30,
					-52,
					lockedStage.geometry
				),
				"post-lock sidestepped target misses locked N08 line"
			)

			-- Wall-clamped trajectory shortening near far arena wall (wall limit at z = 67).
			local wallResolved = BossMultiStageRules.resolveN08PounceAtLock(
				0,
				50,
				0,
				64,
				0,
				1,
				false,
				arenaCenterX,
				arenaCenterZ,
				arenaRadius
			)
			assert.equal(wallResolved.hitWall, true)
			assert.near(wallResolved.endZ, 67, 1e-6)
			assert.near(wallResolved.hitboxLength, 17, 1e-6)

			-- Tail-broken cap (26 studs) vs intact cap (40 studs).
			local brokenResolved = BossMultiStageRules.resolveN08PounceAtLock(
				0,
				-16,
				0,
				24,
				0,
				1,
				true,
				arenaCenterX,
				arenaCenterZ,
				arenaRadius
			)
			local intactResolved = BossMultiStageRules.resolveN08PounceAtLock(
				0,
				-16,
				0,
				24,
				0,
				1,
				false,
				arenaCenterX,
				arenaCenterZ,
				arenaRadius
			)
			assert.near(brokenResolved.travelDist, 26, 1e-6)
			assert.near(brokenResolved.hitboxLength, 26, 1e-6)
			assert.near(brokenResolved.endZ, 10, 1e-6)
			assert.near(intactResolved.travelDist, 40, 1e-6)
			assert.near(intactResolved.endZ, 24, 1e-6)

			-- Single-hit deduplication across multiple active-window sweep ticks.
			local stageHitUsers: { [string]: boolean } = {}
			local hitCounts: { [number]: number } = { [101] = 0, [102] = 0 }
			for tick = 1, 5 do
				local combatants = {
					{ userId = 101, x = lockTargetX, z = lockTargetZ },
					{ userId = 102, x = if tick >= 3 then lockTargetX else 35, z = lockTargetZ },
				}
				for _, c in combatants do
					local key = tostring(bp.stageId) .. ":" .. tostring(c.userId)
					if not stageHitUsers[key] then
						local inside = BossPatternStageRules.isPointInGeometry(
							lockedStage.originX,
							lockedStage.originZ,
							lockedStage.dirX,
							lockedStage.dirZ,
							c.x,
							c.z,
							lockedStage.geometry
						)
						if inside then
							stageHitUsers[key] = true
							hitCounts[c.userId] += 1
						end
					end
				end
			end
			assert.equal(hitCounts[101], 1, "stationary player hit at most once during N08 active window")
			assert.equal(hitCounts[102], 1, "late-entering player hit at most once during N08 active window")
		end
	)

	t.test(
		"N06 width boundary checks halfWidth symmetrically, clamps under shrunk arena/hazards, and excludes un-escapable N06",
		function()
			-- B10 Magma Rhino chargeWidthMult = 1.60 -> finalWidth = 17.6, halfWidth = 8.8
			local plan = BossMultiStageRules.buildCastPlan(
				"N06",
				baseCtx({
					monsterId = 110,
					originX = 0,
					originZ = 0,
					dirX = 0,
					dirZ = 1,
					chargeWidthMult = 1.60,
					chargeSpeedMult = 1.25,
				})
			) :: BossMultiStageRules.CastPlan
			local stage = plan.stages[1].stage
			local finalWidth = stage.geometry.width :: number
			assert.near(finalWidth, 17.6, 1e-6)
			local halfWidth = finalWidth * 0.5
			local eps = 0.05

			-- Both +X (+perp) and -X (-perp) boundaries: halfWidth - eps hits, halfWidth + eps misses.
			assert.truthy(
				BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, halfWidth - eps, 16, stage.geometry),
				"+side inside halfWidth - eps must hit"
			)
			assert.falsy(
				BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, halfWidth + eps, 16, stage.geometry),
				"+side outside halfWidth + eps must miss"
			)
			assert.truthy(
				BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, -(halfWidth - eps), 16, stage.geometry),
				"-side inside halfWidth - eps must hit"
			)
			assert.falsy(
				BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, -(halfWidth + eps), 16, stage.geometry),
				"-side outside halfWidth + eps must miss"
			)

			-- Normal arena (R=75) does not clamp B14 Mammoth width (19.8).
			local normalCheck = DungeonRuntimeDomain.resolveSafeN06ChargeWidth(19.8, 75, 0, 0, 0, 0, 0, 1, 32, nil)
			assert.equal(normalCheck.viable, true)
			assert.equal(normalCheck.clamped, false)
			assert.near(normalCheck.finalWidth, 19.8, 1e-6)

			-- Shrunk arena (R=14) clamps 19.8 down to 16.0 (halfWidth=8.0, leaving 6.0 studs escape lane).
			local shrunkCheck = DungeonRuntimeDomain.resolveSafeN06ChargeWidth(19.8, 14, 0, 0, 0, 0, 0, 1, 32, nil)
			assert.equal(shrunkCheck.viable, true)
			assert.equal(shrunkCheck.clamped, true)
			assert.near(shrunkCheck.finalWidth, 16.0, 1e-6)

			-- Shrunk arena (R=14) + ground hazards covering both sides [4, 14] leaves < 6 studs escape lane -> un-escapable.
			local hazardBlocked = DungeonRuntimeDomain.resolveSafeN06ChargeWidth(17.6, 14, 0, 0, 0, 0, 0, 1, 32, {
				{ x = 9, z = 10, radius = 5 },
				{ x = -9, z = 10, radius = 5 },
			})
			assert.equal(hazardBlocked.viable, false)
			assert.equal(hazardBlocked.finalWidth, 0)

			-- Tiny shrunk arena (R=7.5) leaves maxSafeWidth = 3.0 < MIN_N06_CLAMPED_WIDTH (4.0) -> excluded in stepFloor.
			local loaded = DungeonTableLoader.build({
				consts = readRows("ConstDataSheet.txt"),
				dungeons = readRows("DungeonDataSheet.txt"),
				monsters = readRows("MonsterDataSheet.txt"),
				bossParts = readRows("BossPartDataSheet.txt"),
				bossPatterns = readRows("BossPatternDataSheet.txt"),
			})
			local world = DungeonRuntimeDomain.createWorld(loaded)
			local ok1, w1 = DungeonRuntimeDomain.enterFloor(world, loaded, 1, 7, 10, 0, nil, 7)
			assert.equal(ok1, true)
			local ok2, w2 =
				DungeonRuntimeDomain.enterBossZone(w1 :: DungeonRuntimeDomain.DungeonWorldState, loaded, 1, 0)
			assert.equal(ok2, true)
			local w = w2 :: DungeonRuntimeDomain.DungeonWorldState
			local floor = w.floors[1]
			floor.bossIntroFreezeUntil = nil
			floor.signatureBudget =
				BossSignatureBudgetRules.clearPending(BossSignatureBudgetRules.onEncounterStart(floor.signatureBudget))
			floor.session.bossEncounterActive = true
			floor.session.barrierActive = true
			floor.session.encounterParticipants[1] = true
			-- Put all non-N06 patterns on cooldown so only N06 could be chosen if viable.
			local floorCfg = loaded.floorsByNumber[7]
			for _, p in loaded.bossPatternsByMonsterId[floorCfg.bossMonsterId] or {} do
				if p.patternCode ~= "N06" then
					floor.patternCooldownUntil[p.id] = 100
				end
			end
			local stepped = DungeonRuntimeDomain.stepFloor(w, loaded, 1, 1.0, 0.1, {
				{ userId = 1, distance = 16, alive = true },
			}, function()
				return 0
			end, {
				bossX = 0,
				bossZ = 0,
				arenaCenterX = 0,
				arenaCenterZ = 0,
				arenaRadius = 75,
				safeArenaRadius = 7.5,
				aimTargetX = 0,
				aimTargetZ = 16,
			})
			assert.equal(stepped.floors[1].boss.activePattern, nil, "un-escapable N06 is excluded from selection")
		end
	)

	t.test("wall-crash single-trigger cancellation fires once per cast and blocks duplicate triggers", function()
		local boss = BossCombatFSM.createInitial(5000, 300, 300, {})
		local pat: BossCombatFSM.BossPatternConfig = {
			id = 206,
			patternCode = "N06",
			weight = 30,
			minRange = 10,
			maxRange = 36,
			telegraphSec = 0.90,
			hitStartSec = 0.90,
			hitEndSec = 1.45,
			recoveryEndSec = 3.25,
			damageMult = 1.35,
			targetThreatWeight = 1.0,
			targetDistWeight = 1.0,
			animClipName = "Boss_102_P002_Charge",
			preserveTimingFloors = true,
		}
		boss = BossCombatFSM.startPattern(boss, pat)
		boss, _ = BossCombatFSM.step(boss, 1.0)
		assert.equal(boss.phase, "Active")

		local stunned1, applied1, crashCastId1 = DungeonRuntimeDomain.applySingleWallCrash(boss, 42, 0)
		assert.equal(applied1, true)
		assert.equal(crashCastId1, 42)
		assert.equal(stunned1.phase, "Stunned")
		assert.equal(stunned1.activePattern, nil, "wall crash cancels active charge pattern")

		-- Duplicate trigger on same castId must be rejected cleanly.
		local stunned2, applied2, crashCastId2 = DungeonRuntimeDomain.applySingleWallCrash(stunned1, 42, crashCastId1)
		assert.equal(applied2, false)
		assert.equal(crashCastId2, 42)
		assert.equal(stunned2.phase, "Stunned")

		-- Even if a stale boss reference is passed for the same castId, duplicate trigger is blocked.
		local _, applied3, crashCastId3 = DungeonRuntimeDomain.applySingleWallCrash(boss, 42, crashCastId1)
		assert.equal(applied3, false)
		assert.equal(crashCastId3, 42)

		-- A subsequent cast (castId = 43) can wall-crash again.
		local nextBoss = BossCombatFSM.startPattern(BossCombatFSM.createInitial(5000, 300, 300, {}), pat)
		local stunned4, applied4, crashCastId4 = DungeonRuntimeDomain.applySingleWallCrash(nextBoss, 43, crashCastId1)
		assert.equal(applied4, true)
		assert.equal(crashCastId4, 43)
		assert.equal(stunned4.phase, "Stunned")
	end)

	t.test("pilot pairs B2/B15 and B7/B10 diverge on lock-to-hit, N06 width/speed, and punish windows", function()
		local loaded = DungeonTableLoader.build({
			consts = readRows("ConstDataSheet.txt"),
			dungeons = readRows("DungeonDataSheet.txt"),
			monsters = readRows("MonsterDataSheet.txt"),
			bossParts = readRows("BossPartDataSheet.txt"),
			bossPatterns = readRows("BossPatternDataSheet.txt"),
		})

		local function pilotPlan(monsterId: number, code: string): BossMultiStageRules.CastPlan
			local monster = loaded.monstersById[monsterId]
			local plan = BossMultiStageRules.buildCastPlan(
				code,
				baseCtx({
					monsterId = monsterId,
					startServerTime = 10,
					neutralSpeedMult = monster.attackSpeedMult,
					patternCastSpeedMult = monster.patternCastSpeedMult,
					chargeWidthMult = monster.chargeWidthMult,
					chargeSpeedMult = monster.chargeSpeedMult,
					recoveryMult = monster.recoveryMult,
				})
			)
			assert.truthy(plan ~= nil, tostring(monsterId) .. " " .. code)
			return plan :: BossMultiStageRules.CastPlan
		end

		local function lockToHit(plan: BossMultiStageRules.CastPlan): number
			local stage = plan.stages[1].stage
			return stage.hitStartServerTime - stage.lockAtServerTime
		end

		local function punishWindow(plan: BossMultiStageRules.CastPlan, monsterId: number): number
			local last = plan.stages[#plan.stages].stage
			local recovery = plan.recoveryEndServerTime - last.hitEndServerTime
			local idle =
				BossCombatFSM.computeAttackIntervalWait(0.80, loaded.monstersById[monsterId].attackIntervalMult)
			return recovery + idle
		end

		for _, code in { "N01", "N05", "N06", "N08" } do
			local fox = pilotPlan(102, code)
			local pom = pilotPlan(115, code)
			assert.truthy(math.abs(lockToHit(fox) - lockToHit(pom)) > 1e-6, code .. " B2 vs B15 lock-to-hit")
			assert.near(lockToHit(fox), 0.40, 1e-6, code .. " B2 lead")
			assert.near(lockToHit(pom), 0.30, 1e-6, code .. " B15 lead")
			assert.truthy(punishWindow(fox, 102) ~= punishWindow(pom, 115), code .. " B2 vs B15 punish")
		end

		for _, code in { "N03", "N06", "N09", "N10" } do
			local bull = pilotPlan(107, code)
			local rhino = pilotPlan(110, code)
			assert.truthy(math.abs(lockToHit(bull) - lockToHit(rhino)) > 1e-6, code .. " B7 vs B10 lock-to-hit")
			assert.near(lockToHit(bull), 0.45, 1e-6, code .. " B7 lead")
			assert.near(lockToHit(rhino), 0.50, 1e-6, code .. " B10 lead")
			assert.truthy(punishWindow(bull, 107) ~= punishWindow(rhino, 110), code .. " B7 vs B10 punish")
		end

		local foxCharge = pilotPlan(102, "N06")
		local pomCharge = pilotPlan(115, "N06")
		assert.near(foxCharge.stages[1].stage.geometry.width :: number, 9.9, 1e-6)
		assert.near(pomCharge.stages[1].stage.geometry.width :: number, 13.2, 1e-6)
		local foxTravel = foxCharge.stages[1].stage.hitEndServerTime - foxCharge.stages[1].stage.hitStartServerTime
		local pomTravel = pomCharge.stages[1].stage.hitEndServerTime - pomCharge.stages[1].stage.hitStartServerTime
		assert.truthy(math.abs(foxTravel - pomTravel) > 1e-6, "B2 vs B15 N06 speed")

		local bullCharge = pilotPlan(107, "N06")
		local rhinoCharge = pilotPlan(110, "N06")
		assert.near(bullCharge.stages[1].stage.geometry.width :: number, 14.3, 1e-6)
		assert.near(rhinoCharge.stages[1].stage.geometry.width :: number, 17.6, 1e-6)
		local bullTravel = bullCharge.stages[1].stage.hitEndServerTime - bullCharge.stages[1].stage.hitStartServerTime
		local rhinoTravel = rhinoCharge.stages[1].stage.hitEndServerTime
			- rhinoCharge.stages[1].stage.hitStartServerTime
		assert.truthy(math.abs(bullTravel - rhinoTravel) > 1e-6, "B7 vs B10 N06 speed")

		-- Multi-stage N01 computes each stage independently from that stage's start/hitStart.
		local foxN01 = pilotPlan(102, "N01")
		assert.equal(#foxN01.stages, 2)
		for _, blueprint in foxN01.stages do
			local stage = blueprint.stage
			assert.truthy(stage.startServerTime <= stage.lockAtServerTime)
			assert.truthy(stage.lockAtServerTime <= stage.hitStartServerTime)
			assert.near(
				stage.lockAtServerTime,
				BossCombatFSM.computeLockAtFromLeadTime(stage.hitStartServerTime, 0.40, stage.startServerTime),
				1e-9
			)
		end
		local pomN01 = pilotPlan(115, "N01")
		for _, blueprint in pomN01.stages do
			local stage = blueprint.stage
			assert.near(
				stage.lockAtServerTime,
				BossCombatFSM.computeLockAtFromLeadTime(stage.hitStartServerTime, 0.30, stage.startServerTime),
				1e-9
			)
		end
	end)

	t.test("tutorial, remaining-floor rollout, P044_Hyper, and downed/airborne protection stay unchanged", function()
		local loaded = DungeonTableLoader.build({
			consts = readRows("ConstDataSheet.txt"),
			dungeons = readRows("DungeonDataSheet.txt"),
			monsters = readRows("MonsterDataSheet.txt"),
			bossParts = readRows("BossPartDataSheet.txt"),
			bossPatterns = readRows("BossPatternDataSheet.txt"),
		})
		assert.equal(loaded.monstersById[100].chargeWidthMult, 1)
		assert.equal(loaded.monstersById[100].attackIntervalMult, 1)
		assert.equal(loaded.monstersById[100].recoveryMult, 1)
		assert.near(loaded.monstersById[104].chargeWidthMult, 1.15, 1e-9)
		assert.near(loaded.monstersById[109].chargeWidthMult, 1.10, 1e-9)
		assert.near(loaded.monstersById[114].chargeWidthMult, 1.80, 1e-9)
		assert.near(loaded.monstersById[108].attackSpeedMult, 1.20, 1e-9)
		assert.near(loaded.monstersById[114].recoveryMult, 1.40, 1e-9)

		local rabbit =
			BossMultiStageRules.buildCastPlan("N06", baseCtx({ monsterId = 101 })) :: BossMultiStageRules.CastPlan
		assert.near(
			rabbit.stages[1].stage.lockAtServerTime,
			BossCombatFSM.computeLockAtFromLeadTime(
				rabbit.stages[1].stage.hitStartServerTime,
				0.65,
				rabbit.stages[1].stage.startServerTime
			),
			1e-9
		)
		assert.near(rabbit.stages[1].stage.geometry.width :: number, 11.0, 1e-9)

		local hyper = BossMultiStageRules.buildCastPlan(
			"P044_Hyper",
			baseCtx({
				monsterId = 115,
				patternCastSpeedMult = loaded.monstersById[115].patternCastSpeedMult,
				recoveryMult = loaded.monstersById[115].recoveryMult,
			})
		) :: BossMultiStageRules.CastPlan
		assert.near(hyper.stages[2].stage.hitStartServerTime - hyper.stages[1].stage.hitStartServerTime, 1.35, 1e-9)
		assert.near(hyper.exhaustedDurationSec :: number, 2.50, 1e-9)

		local launched = CombatCcRules.applyImpact(CombatCcRules.createNone(), {
			impactType = "Launch",
			rawDamage = 20,
			launchHeight = 8,
			downDurationSec = 1.0,
		})
		assert.equal(launched.state.phase, "Launched")
		local airHit = CombatCcRules.applyImpact(launched.state, {
			impactType = "Knockback",
			rawDamage = 20,
			damageOnly = true,
		})
		assert.equal(airHit.appliedDamage, 20)
		local downed = CombatCcRules.applyImpact(CombatCcRules.createNone(), {
			impactType = "Knockdown",
			rawDamage = 20,
			downDurationSec = 1.0,
		})
		assert.equal(downed.state.phase, "KnockedDown")
		local iframe = CombatCcRules.applyImpact(downed.state, {
			impactType = "Flinch",
			rawDamage = 20,
			targetHasIFrame = true,
		})
		assert.truthy(iframe.evaded)
		assert.equal(iframe.appliedDamage, 0)
	end)

	t.test("post-recovery idle wait scales with AttackIntervalMult and ignores pattern CooldownSec", function()
		local loaded = DungeonTableLoader.build({
			consts = readRows("ConstDataSheet.txt"),
			dungeons = readRows("DungeonDataSheet.txt"),
			monsters = readRows("MonsterDataSheet.txt"),
			bossParts = readRows("BossPartDataSheet.txt"),
			bossPatterns = readRows("BossPatternDataSheet.txt"),
		})

		local function idleWaitAfterForcedN01(floorNumber: number): number
			local world = DungeonRuntimeDomain.createWorld(loaded)
			local owner = 1
			local ok1, w1 = DungeonRuntimeDomain.enterFloor(world, loaded, owner, floorNumber, 10, 0, nil, floorNumber)
			assert.equal(ok1, true)
			local ok2, w2 =
				DungeonRuntimeDomain.enterBossZone(w1 :: DungeonRuntimeDomain.DungeonWorldState, loaded, owner, 0)
			assert.equal(ok2, true)
			local w = w2 :: DungeonRuntimeDomain.DungeonWorldState
			local floor = w.floors[owner]
			floor.bossIntroFreezeUntil = nil
			floor.signatureBudget =
				BossSignatureBudgetRules.clearPending(BossSignatureBudgetRules.onEncounterStart(floor.signatureBudget))
			floor.session.bossEncounterActive = true
			floor.session.barrierActive = true
			floor.session.encounterParticipants[owner] = true
			local floorCfg = loaded.floorsByNumber[floorNumber]
			for _, p in loaded.bossPatternsByMonsterId[floorCfg.bossMonsterId] or {} do
				if p.patternCode ~= "N01" then
					floor.patternCooldownUntil[p.id] = 100
				end
			end
			local now = 1.0
			local started = false
			local endedAt: number? = nil
			for _ = 1, 400 do
				w = select(
					1,
					DungeonRuntimeDomain.stepFloor(w, loaded, owner, now, 0.05, {
						{ userId = owner, distance = 8, alive = true },
					}, function()
						return 0
					end)
				)
				local live = w.floors[owner]
				if live.boss.activePattern ~= nil then
					started = true
				elseif started and live.boss.phase == "Idle" then
					endedAt = now
					local allowed = live.nextPatternAllowedAt
					assert.truthy(allowed ~= nil)
					return (allowed :: number) - now
				end
				now += 0.05
			end
			error("pattern did not finish on floor " .. tostring(floorNumber) .. " endedAt=" .. tostring(endedAt))
		end

		assert.near(idleWaitAfterForcedN01(2), 0.80 * 0.85, 0.051)
		assert.near(idleWaitAfterForcedN01(15), 0.80 * 0.80, 0.051)
		assert.near(idleWaitAfterForcedN01(1), 0.80, 0.051)
	end)

	t.test(
		"pilot combos N17/N18/N16/N20 reuse neutral stages, enforce >=1.30s gaps, light intermediate stagger, and clear cues",
		function()
			local loaded = DungeonTableLoader.build({
				consts = readRows("ConstDataSheet.txt"),
				dungeons = readRows("DungeonDataSheet.txt"),
				monsters = readRows("MonsterDataSheet.txt"),
				bossParts = readRows("BossPartDataSheet.txt"),
				bossPatterns = readRows("BossPatternDataSheet.txt"),
			})

			local cases = {
				{
					code = "N17",
					monsterId = 102,
					steps = { "N01", "N08" },
					firstCue = "BackstepCue",
					expectedFinalImpact = "Knockback",
					minRecovery = 2.70,
				},
				{
					code = "N18",
					monsterId = 107,
					steps = { "N06", "N06" },
					firstCue = "BrakeTurnCue",
					expectedFinalImpact = "Launch",
					minRecovery = 2.70,
				},
				{
					code = "N16",
					monsterId = 110,
					steps = { "N10", "N06" },
					firstCue = "ChargeLineCue",
					expectedFinalImpact = "Launch",
					minRecovery = 1.98,
				},
				{
					code = "N20",
					monsterId = 115,
					steps = { "N01", "N08", "N06" },
					firstCue = "BackstepCue",
					expectedFinalImpact = "Launch",
					minRecovery = 2.40,
				},
			}

			for _, entry in cases do
				local monster = loaded.monstersById[entry.monsterId]
				local mults = DungeonRuntimeDomain.resolveBossCastPlanMultipliers(monster)
				local plan, err = BossMultiStageRules.buildCastPlan(
					entry.code,
					baseCtx({
						monsterId = entry.monsterId,
						startServerTime = 10,
						isEnraged = true,
						neutralSpeedMult = mults.neutralSpeedMult,
						patternCastSpeedMult = mults.patternCastSpeedMult,
						chargeWidthMult = mults.chargeWidthMult,
						chargeSpeedMult = mults.chargeSpeedMult,
						recoveryMult = mults.recoveryMult,
						comboSteps = entry.steps,
						comboRecoverySec = monster.comboRecoverySec,
					})
				)
				assert.equal(err, nil, entry.code)
				assert.truthy(plan ~= nil, entry.code)
				local p = plan :: BossMultiStageRules.CastPlan
				assert.equal(p.comboCode, entry.code)
				assert.deepEqual(p.comboSteps, entry.steps)
				assert.equal(p.stages[1].comboContinuationCue, entry.firstCue, entry.code .. " cue")

				-- Check step transitions: distinct dodge input gap >= 1.30s and intermediate light stagger only.
				local totalSteps = #entry.steps
				for idx, bp in p.stages do
					assert.equal(bp.damageOnly, false, entry.code)
					assert.equal(bp.noInterrupt, false, entry.code)
					if (bp.comboStepIndex or 1) < totalSteps then
						assert.equal(bp.impactType, "Flinch", entry.code .. " intermediate light stagger")
						assert.equal(bp.knockbackDist, 0, entry.code .. " intermediate zero knockback")
					end
					if idx > 1 and bp.comboStepIndex ~= p.stages[idx - 1].comboStepIndex then
						local gap = bp.stage.hitStartServerTime - p.stages[idx - 1].stage.hitStartServerTime
						assert.truthy(
							gap >= BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC - 1e-6,
							entry.code .. " dodge gap " .. tostring(gap)
						)
					end
				end

				local lastBp = p.stages[#p.stages]
				assert.equal(lastBp.impactType, entry.expectedFinalImpact, entry.code .. " final heavy impact")
				local recovery = p.recoveryEndServerTime - lastBp.stage.hitEndServerTime
				assert.truthy(recovery >= entry.minRecovery - 1e-6, entry.code .. " recovery " .. tostring(recovery))
			end

			-- B2 N17 felt difference vs legacy followUpAfterCode: chains N01 -> N08 directly without 1.40s+0.80s idle gap.
			local foxMonster = loaded.monstersById[102]
			local n01Single = BossMultiStageRules.buildCastPlan(
				"N01",
				baseCtx({ monsterId = 102, startServerTime = 10, neutralSpeedMult = foxMonster.attackSpeedMult })
			) :: BossMultiStageRules.CastPlan
			local n17Plan = BossMultiStageRules.buildCastPlan(
				"N17",
				baseCtx({ monsterId = 102, startServerTime = 10, neutralSpeedMult = foxMonster.attackSpeedMult })
			) :: BossMultiStageRules.CastPlan
			local legacyNextN08EarliestStart = n01Single.recoveryEndServerTime + 0.80 * foxMonster.attackIntervalMult
			local n17Step2Start = n17Plan.stages[#n17Plan.stages].stage.startServerTime
			assert.truthy(
				n17Step2Start < legacyNextN08EarliestStart,
				"N17 chains directly into N08 faster than legacy recovery+idle followUpAfterCode"
			)

			-- B10 N16 step 2 uses B10 Magma Rhino wide charge width (11.0 * 1.60 = 17.6).
			local rhinoMonster = loaded.monstersById[110]
			local n16Plan = BossMultiStageRules.buildCastPlan(
				"N16",
				baseCtx({
					monsterId = 110,
					startServerTime = 10,
					chargeWidthMult = rhinoMonster.chargeWidthMult,
					chargeSpeedMult = rhinoMonster.chargeSpeedMult,
				})
			) :: BossMultiStageRules.CastPlan
			assert.near(n16Plan.stages[2].stage.geometry.width :: number, 17.6, 1e-6)

			-- B15 N20 opens a clear GroggyExpose exhaustion window >= 2.40s.
			local pomMonster = loaded.monstersById[115]
			local n20Plan = BossMultiStageRules.buildCastPlan(
				"N20",
				baseCtx({
					monsterId = 115,
					startServerTime = 10,
					chargeWidthMult = pomMonster.chargeWidthMult,
					chargeSpeedMult = pomMonster.chargeSpeedMult,
					comboRecoverySec = pomMonster.comboRecoverySec,
				})
			) :: BossMultiStageRules.CastPlan
			assert.equal(n20Plan.recoveryDamageState, "GroggyExpose")
			assert.truthy((n20Plan.exhaustedDurationSec or 0) >= 2.40 - 1e-6)
		end
	)

	t.test(
		"B7 N18 wall-crash cancels step 2 immediately, B15 N20/P044_Hyper stay separated, and mid-combo CC/target-loss/reset clean up without starving signatures or comedy",
		function()
			local loaded = DungeonTableLoader.build({
				consts = readRows("ConstDataSheet.txt"),
				dungeons = readRows("DungeonDataSheet.txt"),
				monsters = readRows("MonsterDataSheet.txt"),
				bossParts = readRows("BossPartDataSheet.txt"),
				bossPatterns = readRows("BossPatternDataSheet.txt"),
			})

			local function startFloorEncounter(
				floorNumber: number,
				clearSignatures: boolean
			): DungeonRuntimeDomain.DungeonWorldState
				local world = DungeonRuntimeDomain.createWorld(loaded)
				local ok1, w1 = DungeonRuntimeDomain.enterFloor(world, loaded, 1, floorNumber, 10, 0, nil, floorNumber)
				assert.equal(ok1, true)
				local ok2, w2 =
					DungeonRuntimeDomain.enterBossZone(w1 :: DungeonRuntimeDomain.DungeonWorldState, loaded, 1, 0)
				assert.equal(ok2, true)
				local w = w2 :: DungeonRuntimeDomain.DungeonWorldState
				local floor = w.floors[1]
				floor.bossIntroFreezeUntil = nil
				floor.signatureBudget = BossSignatureBudgetRules.onEncounterStart(floor.signatureBudget)
				if clearSignatures then
					floor.signatureBudget = BossSignatureBudgetRules.clearPending(floor.signatureBudget)
				end
				floor.session.bossEncounterActive = true
				floor.session.barrierActive = true
				floor.session.encounterParticipants[1] = true
				return w
			end

			-- Exercise the actual server selector against sheet moves, cooldowns and enrage gates.
			for _, case in
				{
					{ 1, 10, "N13" },
					{ 4, 16, "N12", true },
					{ 6, 10, "N11" },
					{ 6, 23, "N15" },
					{ 9, 16, "N12" },
					{ 9, 10, "N14" },
					{ 11, 10, "N11" },
					{ 13, 10, "N19" },
					{ 14, 10, "N19" },
					{ 14, 23, "N15" },
				}
			do
				local room = startFloorEncounter(case[1], true)
				room.floors[1].boss.isEnraged = case[4] == true
				local stepped, events = DungeonRuntimeDomain.stepFloor(
					room,
					loaded,
					1,
					1,
					0.05,
					{ { userId = 1, distance = case[2], alive = true } },
					function()
						return 0.1
					end
				)
				local floor = stepped.floors[1]
				assert.equal(floor.activeComboCode, case[3], "B" .. case[1] .. " " .. case[3])
				local emitted = false
				for _, ev in events do
					if ev.kind == "PatternStarted" and ev.comboCode == case[3] then
						emitted = true
						assert.deepEqual(ev.comboSteps, floor.activeComboSteps)
					end
				end
				assert.truthy(emitted)
			end
			assert.equal(DungeonRuntimeDomain.isPilotComboUnlocked(104, false), false)
			assert.equal(DungeonRuntimeDomain.isPilotComboUnlocked(100, true), false)

			-- 1. B7 N18 selection (enrage-unlocked) + wall-crash step-2 cancel.
			local wBull = startFloorEncounter(7, true)
			wBull.floors[1].boss.isEnraged = true
			local wBullStep, bullEvents = DungeonRuntimeDomain.stepFloor(wBull, loaded, 1, 1.0, 0.05, {
				{ userId = 1, distance = 16, alive = true },
			}, function()
				return 0.1
			end)
			local bullFloor = wBullStep.floors[1]
			assert.equal(bullFloor.activeComboCode, "N18", "B7 selects N18 under roll < 0.40")
			assert.deepEqual(bullFloor.activeComboSteps, { "N06", "N06" })
			local startedN18 = false
			for _, ev in bullEvents do
				if ev.kind == "PatternStarted" and ev.patternCode == "N18" then
					startedN18 = true
					assert.equal(ev.comboCode, "N18")
				end
			end
			assert.truthy(startedN18)

			-- Step 1 wall-crash overrides step 2: wall crash stuns once and cancels active combo immediately.
			local stunnedBull, appliedWall, wallCastId =
				DungeonRuntimeDomain.applySingleWallCrash(bullFloor.boss, bullFloor.bossCastSeq, 0)
			assert.equal(appliedWall, true)
			assert.equal(stunnedBull.phase, "Stunned")
			assert.equal(stunnedBull.activePattern, nil)
			local cancelledCombo = DungeonRuntimeDomain.cancelActiveCombo(bullFloor, "WallCrash")
			assert.equal(cancelledCombo, true)
			assert.equal(bullFloor.activeComboCode, nil)
			assert.equal(bullFloor.activeComboSteps, nil)
			-- Duplicate wall crash on same castId rejected.
			local _, dupWall = DungeonRuntimeDomain.applySingleWallCrash(stunnedBull, bullFloor.bossCastSeq, wallCastId)
			assert.equal(dupWall, false)

			-- 2. B15 N20 / P044_Hyper separation in BOTH orders with zero signature starvation.
			local wPom = startFloorEncounter(15, true)
			local pomFloor = wPom.floors[1]
			-- Order A: P044_Hyper -> next exchange must NOT select N20.
			pomFloor.lastPatternCode = "P044_Hyper"
			local wPomAfterHyper = select(
				1,
				DungeonRuntimeDomain.stepFloor(wPom, loaded, 1, 1.0, 0.05, {
					{ userId = 1, distance = 12, alive = true },
				}, function()
					return 0.05
				end)
			)
			assert.truthy(wPomAfterHyper.floors[1].activeComboCode ~= "N20", "N20 forbidden right after P044_Hyper")

			-- Order B: N20 -> HP drops to 65% (P044_Hyper slot ready) -> separates with 1 neutral, then fires P044_Hyper without starving it.
			local wPomSep = startFloorEncounter(15, false)
			local sepFloor = wPomSep.floors[1]
			sepFloor.lastPatternCode = "N20"
			sepFloor.boss.hp = math.floor(sepFloor.boss.maxHp * 0.65)
			sepFloor.signatureBudget = BossSignatureBudgetRules.onHpRatioChanged(sepFloor.signatureBudget, 1.0, 0.65)
			local wSep1 = select(
				1,
				DungeonRuntimeDomain.stepFloor(wPomSep, loaded, 1, 1.0, 0.05, {
					{ userId = 1, distance = 12, alive = true },
				}, function()
					return 0.05
				end)
			)
			local pat1 = wSep1.floors[1].boss.activePattern
			assert.truthy(pat1 ~= nil)
			assert.truthy((pat1 :: any).patternCode ~= "P044_Hyper", "P044_Hyper separated from preceding N20")
			assert.truthy((pat1 :: any).patternCode ~= "N20", "pending signature blocks another N20")
			-- Verify P044_Hyper slot was NOT consumed and fires on the very next safe exchange boundary.
			local readyAfterNeutral = BossSignatureBudgetRules.peekReadySlot(wSep1.floors[1].signatureBudget, 0.65)
			assert.truthy(readyAfterNeutral ~= nil and readyAfterNeutral.patternCode == "P044_Hyper")
			wSep1.floors[1].boss.phase = "Idle"
			wSep1.floors[1].boss.activePattern = nil
			wSep1.floors[1].nextPatternAllowedAt = nil
			local wSep2 = select(
				1,
				DungeonRuntimeDomain.stepFloor(wSep1, loaded, 1, 10.0, 0.05, {
					{ userId = 1, distance = 12, alive = true },
				}, function()
					return 0.05
				end)
			)
			assert.equal(
				(wSep2.floors[1].boss.activePattern :: any).patternCode,
				"P044_Hyper",
				"P044_Hyper fires immediately on next safe exchange with zero starvation"
			)

			-- 3. Mid-combo target leave (pre-lock AND post-lock), Boss CC, and encounter reset cleanup.
			local wFox = startFloorEncounter(2, true)
			-- Step with dt=0.02 (< B2 N17 step 1 trackStopSec=0.05) so step 1 is still pre-lock.
			local wFoxComboPre = select(
				1,
				DungeonRuntimeDomain.stepFloor(wFox, loaded, 1, 1.0, 0.02, {
					{ userId = 1, distance = 12, alive = true },
				}, function()
					return 0.05
				end)
			)
			assert.equal(wFoxComboPre.floors[1].activeComboCode, "N17")
			assert.equal(wFoxComboPre.floors[1].boss.facingLocked, false)
			-- Target 1 dies/leaves pre-lock while another player 2 is present -> cancels combo with TargetLost.
			local wFoxLostPre, lostEventsPre = DungeonRuntimeDomain.stepFloor(wFoxComboPre, loaded, 1, 1.03, 0.02, {
				{ userId = 1, distance = 12, alive = false },
				{ userId = 2, distance = 20, alive = true },
			}, function()
				return 0.99
			end)
			local sawCancel = false
			for _, ev in lostEventsPre do
				if ev.kind == "PatternCancelled" and ev.comboCancelReason == "TargetLost" then
					sawCancel = true
				end
			end
			assert.truthy(sawCancel, "pre-lock target loss cancels N17 cleanly")
			assert.equal(wFoxLostPre.floors[1].activeComboCode, nil)

			-- Post-lock target loss: locked step stays locked (never snaps to player 2), remaining combo steps cleared.
			local wFoxComboPost = select(
				1,
				DungeonRuntimeDomain.stepFloor(wFox, loaded, 1, 1.0, 0.06, {
					{ userId = 1, distance = 12, alive = true },
				}, function()
					return 0.05
				end)
			)
			assert.equal(wFoxComboPost.floors[1].activeComboCode, "N17")
			assert.equal(wFoxComboPost.floors[1].boss.facingLocked, true)
			local wFoxLostPost = select(
				1,
				DungeonRuntimeDomain.stepFloor(wFoxComboPost, loaded, 1, 1.10, 0.05, {
					{ userId = 1, distance = 12, alive = false },
					{ userId = 2, distance = 20, alive = true },
				}, function()
					return 0.99
				end)
			)
			assert.equal(wFoxLostPost.floors[1].activeComboCode, nil, "post-lock target loss clears remaining combo")
			assert.equal(wFoxLostPost.floors[1].bossPatternTargetUserId, 1, "locked strike never snaps to player 2")

			-- Boss CC (stun) clears active combo cleanly.
			local wFoxCc = select(
				1,
				DungeonRuntimeDomain.stepFloor(wFox, loaded, 1, 1.0, 0.05, {
					{ userId = 1, distance = 12, alive = true },
				}, function()
					return 0.05
				end)
			)
			assert.equal(wFoxCc.floors[1].activeComboCode, "N17")
			local stunHit = DungeonRuntimeDomain.applyBossHit(wFoxCc, loaded, {
				userId = 1,
				damage = 10,
				stunDamage = wFoxCc.floors[1].boss.stunThreshold + 10,
				knockdownDamage = 0,
				partBreakDamage = 0,
			}, 1.2)
			assert.equal(stunHit.triggeredStun, true)
			assert.equal(stunHit.nextWorld.floors[1].activeComboCode, nil, "Boss CC clears active combo")
			assert.equal(stunHit.nextWorld.floors[1].activeComboSteps, nil)

			-- Encounter reset (boss timer expiry -> resetEncounterBoss) clears active combo cleanly.
			wFoxCc.floors[1].bossTimerExpiresAt = 1.5
			local wReset, resetEvents = DungeonRuntimeDomain.stepFloor(wFoxCc, loaded, 1, 2.0, 0.05, {
				{ userId = 1, distance = 12, alive = true },
			}, function()
				return 0.5
			end)
			local sawReset = false
			for _, ev in resetEvents do
				if ev.kind == "BossReset" then
					sawReset = true
				end
			end
			assert.truthy(sawReset)
			assert.equal(wReset.floors[1].activeComboCode, nil)
			assert.equal(wReset.floors[1].activeComboSteps, nil)

			-- 4. Zero comedy gimmick starvation (first-clear and repeat-clear) when combos are enabled.
			local function assertComedyFiresOnB2(repeatClear: boolean)
				local wCom = startFloorEncounter(2, true)
				local f = wCom.floors[1]
				f.bossEncounterElapsedSec = 40
				f.boss.hp = math.floor(f.boss.maxHp * 0.75)
				f.comedyRepeatClear = repeatClear
				local wAfter, comEvents = DungeonRuntimeDomain.stepFloor(wCom, loaded, 1, 45.0, 0.05, {
					{ userId = 1, distance = 12, alive = true },
				}, function()
					return 0.05
				end, {
					bossX = 0,
					bossZ = 0,
					arenaCenterX = 0,
					arenaCenterZ = 0,
					arenaRadius = 75,
					candidateRoll = 0.05,
				})
				local spawnedComedy = wAfter.floors[1].activeComedy ~= nil
				assert.truthy(
					spawnedComedy,
					"comedy gimmick not starved by pilot combo (repeat=" .. tostring(repeatClear) .. ")"
				)
				assert.equal(wAfter.floors[1].activeComboCode, nil)
				assert.truthy(#comEvents > 0)
			end
			assertComedyFiresOnB2(false)
			assertComedyFiresOnB2(true)
		end
	)

	t.test(
		"adaptive habit memory isolates users, clears on leave/reset, never mutates in-flight attacks, and shifts next-exchange distribution",
		function()
			local loaded = DungeonTableLoader.build({
				consts = readRows("ConstDataSheet.txt"),
				dungeons = readRows("DungeonDataSheet.txt"),
				monsters = readRows("MonsterDataSheet.txt"),
				bossParts = readRows("BossPartDataSheet.txt"),
				bossPatterns = readRows("BossPatternDataSheet.txt"),
			})

			local function startTwoPlayerEncounter(floorNumber: number): DungeonRuntimeDomain.DungeonWorldState
				local world = DungeonRuntimeDomain.createWorld(loaded)
				local ok1, w1 = DungeonRuntimeDomain.enterFloor(world, loaded, 1, floorNumber, 10, 0, nil, floorNumber)
				assert.equal(ok1, true)
				local okJoin, wJoin = DungeonRuntimeDomain.joinInstance(
					w1 :: DungeonRuntimeDomain.DungeonWorldState,
					loaded,
					2,
					1,
					10,
					0,
					floorNumber
				)
				assert.equal(okJoin, true)
				local ok2, w2 =
					DungeonRuntimeDomain.enterBossZone(wJoin :: DungeonRuntimeDomain.DungeonWorldState, loaded, 1, 0)
				assert.equal(ok2, true)
				local ok3, w3 =
					DungeonRuntimeDomain.enterBossZone(w2 :: DungeonRuntimeDomain.DungeonWorldState, loaded, 2, 0)
				assert.equal(ok3, true)
				local w = w3 :: DungeonRuntimeDomain.DungeonWorldState
				local floor = w.floors[1]
				floor.bossIntroFreezeUntil = nil
				floor.signatureBudget = BossSignatureBudgetRules.clearPending(
					BossSignatureBudgetRules.onEncounterStart(floor.signatureBudget)
				)
				floor.session.bossEncounterActive = true
				floor.session.barrierActive = true
				floor.session.encounterParticipants[1] = true
				floor.session.encounterParticipants[2] = true
				return w
			end

			-- 1. Isolation, immutability on copyFloor, clear on leave, wipe on encounter reset.
			local wBase = startTwoPlayerEncounter(2)
			local wObs = DungeonRuntimeDomain.recordObservedTargetBehavior(wBase, 1, 1, "CloseSpam", 10.0, 2.5)
			assert.equal((wBase.floors[1].habitMemoryByUserId or {})[1], nil, "input world stays immutable")
			assert.truthy((wObs.floors[1].habitMemoryByUserId :: any)[1] ~= nil)
			assert.equal((wObs.floors[1].habitMemoryByUserId :: any)[2], nil, "no cross-user leak")

			-- Leaving floor clears departing user only without touching party member's memory.
			local wObsBoth = DungeonRuntimeDomain.recordObservedTargetBehavior(wObs, 1, 2, "FarKite", 10.5, 2.0)
			local wLeftWorld = DungeonRuntimeDomain.leaveFloor(wObsBoth, loaded, 1, 11.0)
			assert.equal((wLeftWorld.floors[1].habitMemoryByUserId or {})[1], nil, "departing user memory cleared")
			assert.truthy((wLeftWorld.floors[1].habitMemoryByUserId or {})[2] ~= nil, "remaining user memory kept")

			-- Encounter reset wipes all habit memory.
			local wObs2 = DungeonRuntimeDomain.recordObservedTargetBehavior(wObs, 1, 2, "FarKite", 10.5, 2.0)
			wObs2.floors[1].bossTimerExpiresAt = 11.0
			local wReset = select(
				1,
				DungeonRuntimeDomain.stepFloor(wObs2, loaded, 1, 12.0, 0.05, {
					{ userId = 1, distance = 12, alive = true },
					{ userId = 2, distance = 12, alive = true },
				}, function()
					return 0.5
				end)
			)
			assert.equal(next(wReset.floors[1].habitMemoryByUserId or {}), nil, "reset wipes habit memory")

			-- 2. In-flight attack is never mutated when behavior is recorded mid-cast.
			local wInFlight = select(
				1,
				DungeonRuntimeDomain.stepFloor(wBase, loaded, 1, 1.0, 0.05, {
					{ userId = 1, distance = 12, alive = true },
				}, function()
					return 0.85
				end)
			)
			local inFlightPattern = wInFlight.floors[1].boss.activePattern
			assert.truthy(inFlightPattern ~= nil)
			local origCode = (inFlightPattern :: any).patternCode
			local origTarget = wInFlight.floors[1].bossPatternTargetUserId
			local wMidObs = DungeonRuntimeDomain.recordObservedTargetBehavior(wInFlight, 1, 1, "CloseSpam", 1.1, 3.0)
			assert.equal((wMidObs.floors[1].boss.activePattern :: any).patternCode, origCode)
			assert.equal(wMidObs.floors[1].bossPatternTargetUserId, origTarget)

			-- 3. Repeated CloseSpam shifts B2 Fox next-exchange N08/N17 selection upward.
			local function sampleB2BackstepRate(withCloseSpam: boolean): number
				local rng = seededRng(32302)
				local backstepCount = 0
				local trials = 160
				for i = 1, trials do
					local w = startTwoPlayerEncounter(2)
					if withCloseSpam then
						w = DungeonRuntimeDomain.recordObservedTargetBehavior(w, 1, 1, "CloseSpam", 10.0, 3.0)
					end
					local stepped = select(
						1,
						DungeonRuntimeDomain.stepFloor(w, loaded, 1, 10.0, 0.05, {
							{ userId = 1, distance = 12, alive = true },
						}, rng)
					)
					local pat = stepped.floors[1].boss.activePattern
					local code = if pat ~= nil then pat.patternCode else ""
					if code == "N08" or code == "N17" then
						backstepCount += 1
					end
					local _ = i
				end
				return backstepCount / trials
			end

			local baseRate = sampleB2BackstepRate(false)
			local adaptedRate = sampleB2BackstepRate(true)
			assert.truthy(
				adaptedRate > baseRate + 0.05,
				"CloseSpam increases B2 backstep counter rate: base="
					.. tostring(baseRate)
					.. " adapted="
					.. tostring(adaptedRate)
			)
		end
	)

	t.test(
		"party HitAny suppresses whiff bonus, AllMissed grants it once, and WallCrash never double-stacks",
		function()
			local loaded = DungeonTableLoader.build({
				consts = readRows("ConstDataSheet.txt"),
				dungeons = readRows("DungeonDataSheet.txt"),
				monsters = readRows("MonsterDataSheet.txt"),
				bossParts = readRows("BossPartDataSheet.txt"),
				bossPatterns = readRows("BossPatternDataSheet.txt"),
			})

			local function startB7N06(): DungeonRuntimeDomain.FloorRuntimeState
				local world = DungeonRuntimeDomain.createWorld(loaded)
				local ok1, w1 = DungeonRuntimeDomain.enterFloor(world, loaded, 1, 7, 10, 0, nil, 7)
				assert.equal(ok1, true)
				local ok2, w2 =
					DungeonRuntimeDomain.enterBossZone(w1 :: DungeonRuntimeDomain.DungeonWorldState, loaded, 1, 0)
				assert.equal(ok2, true)
				local w = w2 :: DungeonRuntimeDomain.DungeonWorldState
				local floor = w.floors[1]
				floor.bossIntroFreezeUntil = nil
				floor.signatureBudget = BossSignatureBudgetRules.clearPending(
					BossSignatureBudgetRules.onEncounterStart(floor.signatureBudget)
				)
				floor.session.bossEncounterActive = true
				floor.session.barrierActive = true
				floor.session.encounterParticipants[1] = true
				local floorCfg = loaded.floorsByNumber[7]
				for _, p in loaded.bossPatternsByMonsterId[floorCfg.bossMonsterId] or {} do
					if p.patternCode ~= "N06" then
						floor.patternCooldownUntil[p.id] = 100
					end
				end
				local stepped = select(
					1,
					DungeonRuntimeDomain.stepFloor(w, loaded, 1, 1.0, 0.05, {
						{ userId = 1, distance = 16, alive = true },
					}, function()
						return 0.5
					end)
				)
				return stepped.floors[1]
			end

			-- Case A: AllMissed (castHitUserCount == 0) grants whiff bonus once and extends recoveryEndSec.
			local whiffFloor = startB7N06()
			local origRecoveryEnd = (whiffFloor.boss.activePattern :: any).recoveryEndSec
			local resWhiff = DungeonRuntimeDomain.resolveCastActiveWindowEnd(whiffFloor, whiffFloor.bossCastSeq, 1.80)
			assert.truthy(resWhiff ~= nil)
			assert.equal((resWhiff :: any).outcome, "AllMissed")
			assert.near((resWhiff :: any).bonusExposureSec, 0.55, 1e-6)
			assert.near((whiffFloor.boss.activePattern :: any).recoveryEndSec, origRecoveryEnd + 0.55, 1e-6)
			-- Second call on same castId is idempotent (no double-stack).
			local resWhiffDup =
				DungeonRuntimeDomain.resolveCastActiveWindowEnd(whiffFloor, whiffFloor.bossCastSeq, 1.80)
			assert.equal((resWhiffDup :: any).outcome, "AllMissed")
			assert.near((whiffFloor.boss.activePattern :: any).recoveryEndSec, origRecoveryEnd + 0.55, 1e-6)

			-- Case B: Party HitAny (player 1 dodges, player 2 gets hit -> castHitUserCount == 1) suppresses whiff bonus.
			local hitAnyFloor = startB7N06()
			local origHitAnyRecovery = (hitAnyFloor.boss.activePattern :: any).recoveryEndSec
			local count1 = DungeonRuntimeDomain.recordCastPlayerHit(hitAnyFloor, hitAnyFloor.bossCastSeq, 2)
			local countDup = DungeonRuntimeDomain.recordCastPlayerHit(hitAnyFloor, hitAnyFloor.bossCastSeq, 2)
			assert.equal(count1, 1)
			assert.equal(countDup, 1, "same user deduped per cast")
			local resHitAny =
				DungeonRuntimeDomain.resolveCastActiveWindowEnd(hitAnyFloor, hitAnyFloor.bossCastSeq, 1.80)
			assert.equal((resHitAny :: any).outcome, "HitAny")
			assert.equal((resHitAny :: any).bonusExposureSec, 0)
			assert.near((hitAnyFloor.boss.activePattern :: any).recoveryEndSec, origHitAnyRecovery, 1e-6)

			-- Case C: WallCrash grants wall-crash stun ONLY and never stacks whiff bonus even with 0 hits.
			local wallFloor = startB7N06()
			local stunnedBoss, appliedWall =
				DungeonRuntimeDomain.applySingleWallCrash(wallFloor.boss, wallFloor.bossCastSeq, 0)
			assert.equal(appliedWall, true)
			wallFloor.boss = stunnedBoss
			wallFloor.castWallCrashed = true
			local resWall = DungeonRuntimeDomain.resolveCastActiveWindowEnd(
				wallFloor,
				wallFloor.bossCastSeq,
				1.80,
				0.55,
				BossCombatFSM.WALL_CRASH_STUN_SEC
			)
			assert.equal((resWall :: any).outcome, "WallCrash")
			assert.near((resWall :: any).bonusExposureSec, BossCombatFSM.WALL_CRASH_STUN_SEC, 1e-6)
			assert.near((resWall :: any).totalRecoverySec, 1.80 + BossCombatFSM.WALL_CRASH_STUN_SEC, 1e-6)
		end
	)

	t.test(
		"pilot enrage evolutions (B2/B7/B10/B15) apply at next safe exchange and preserve tail break, signatures, comedy, and downed protection",
		function()
			local loaded = DungeonTableLoader.build({
				consts = readRows("ConstDataSheet.txt"),
				dungeons = readRows("DungeonDataSheet.txt"),
				monsters = readRows("MonsterDataSheet.txt"),
				bossParts = readRows("BossPartDataSheet.txt"),
				bossPatterns = readRows("BossPatternDataSheet.txt"),
			})

			local function startFloor(floorNumber: number, clearSig: boolean): DungeonRuntimeDomain.DungeonWorldState
				local world = DungeonRuntimeDomain.createWorld(loaded)
				local ok1, w1 = DungeonRuntimeDomain.enterFloor(world, loaded, 1, floorNumber, 10, 0, nil, floorNumber)
				assert.equal(ok1, true)
				local ok2, w2 =
					DungeonRuntimeDomain.enterBossZone(w1 :: DungeonRuntimeDomain.DungeonWorldState, loaded, 1, 0)
				assert.equal(ok2, true)
				local w = w2 :: DungeonRuntimeDomain.DungeonWorldState
				local floor = w.floors[1]
				floor.bossIntroFreezeUntil = nil
				floor.signatureBudget = BossSignatureBudgetRules.onEncounterStart(floor.signatureBudget)
				if clearSig then
					floor.signatureBudget = BossSignatureBudgetRules.clearPending(floor.signatureBudget)
				end
				floor.session.bossEncounterActive = true
				floor.session.barrierActive = true
				floor.session.encounterParticipants[1] = true
				return w
			end

			-- 1. B2 Fox (102): enrage increases N08/N17 backstep-counter frequency on next safe exchange.
			local function sampleB2EnrageBackstep(isEnraged: boolean): number
				local rng = seededRng(323102)
				local hits = 0
				local n = 160
				for _ = 1, n do
					local w = startFloor(2, true)
					w.floors[1].boss.isEnraged = isEnraged
					local stepped = select(
						1,
						DungeonRuntimeDomain.stepFloor(w, loaded, 1, 1.0, 0.05, {
							{ userId = 1, distance = 12, alive = true },
						}, rng)
					)
					local pat = stepped.floors[1].boss.activePattern
					if pat ~= nil and (pat.patternCode == "N08" or pat.patternCode == "N17") then
						hits += 1
					end
				end
				return hits / n
			end
			local b2Normal = sampleB2EnrageBackstep(false)
			local b2Enraged = sampleB2EnrageBackstep(true)
			assert.truthy(
				b2Enraged > b2Normal + 0.05,
				"B2 enrage increases backstep-counter rate: normal="
					.. tostring(b2Normal)
					.. " enraged="
					.. tostring(b2Enraged)
			)

			-- 2. B7 Bull (107): N18 locked pre-enrage, unlocked post-enrage on next safe exchange.
			local wBullPre = startFloor(7, true)
			local wBullPreStep = select(
				1,
				DungeonRuntimeDomain.stepFloor(wBullPre, loaded, 1, 1.0, 0.05, {
					{ userId = 1, distance = 16, alive = true },
				}, function()
					return 0.05
				end)
			)
			assert.equal(wBullPreStep.floors[1].activeComboCode, nil, "B7 N18 locked before enrage")

			local wBullEnr = startFloor(7, true)
			wBullEnr.floors[1].boss.isEnraged = true
			local wBullEnrStep = select(
				1,
				DungeonRuntimeDomain.stepFloor(wBullEnr, loaded, 1, 1.0, 0.05, {
					{ userId = 1, distance = 16, alive = true },
				}, function()
					return 0.05
				end)
			)
			assert.equal(wBullEnrStep.floors[1].activeComboCode, "N18", "B7 N18 unlocked after enrage")

			-- 3. B10 Magma Rhino (110): magma trail persistence enhanced ONLY when enraged AND escape-lane passes.
			local b10Pre = DungeonRuntimeDomain.resolveB10EnrageMagmaTrailPersistence(
				110,
				false,
				12.0,
				75,
				0,
				0,
				0,
				0,
				0,
				1,
				54,
				nil
			)
			assert.equal(b10Pre.enhanced, false)
			assert.near(b10Pre.durationSec, 12.0, 1e-6)

			local b10EnrOpen = DungeonRuntimeDomain.resolveB10EnrageMagmaTrailPersistence(
				110,
				true,
				12.0,
				75,
				0,
				0,
				0,
				0,
				0,
				1,
				54,
				nil
			)
			assert.equal(b10EnrOpen.enhanced, true)
			assert.near(b10EnrOpen.durationSec, 16.0, 1e-6)

			local b10EnrBlocked =
				DungeonRuntimeDomain.resolveB10EnrageMagmaTrailPersistence(110, true, 12.0, 14, 0, 0, 0, 0, 0, 1, 54, {
					{ x = 9, z = 10, radius = 5 },
					{ x = -9, z = 10, radius = 5 },
				})
			assert.equal(b10EnrBlocked.enhanced, false, "blocked escape lane suppresses B10 enrage trail extension")
			assert.near(b10EnrBlocked.durationSec, 12.0, 1e-6)

			-- 4. B15 Pomeranian (115): N20 locked pre-enrage, unlocked post-enrage, still forbidden back-to-back with P044_Hyper.
			local wPomPre = startFloor(15, true)
			local wPomPreStep = select(
				1,
				DungeonRuntimeDomain.stepFloor(wPomPre, loaded, 1, 1.0, 0.05, {
					{ userId = 1, distance = 12, alive = true },
				}, function()
					return 0.05
				end)
			)
			assert.equal(wPomPreStep.floors[1].activeComboCode, nil, "B15 N20 locked before enrage")

			local wPomEnr = startFloor(15, true)
			wPomEnr.floors[1].boss.isEnraged = true
			local wPomEnrStep = select(
				1,
				DungeonRuntimeDomain.stepFloor(wPomEnr, loaded, 1, 1.0, 0.05, {
					{ userId = 1, distance = 12, alive = true },
				}, function()
					return 0.05
				end)
			)
			assert.equal(wPomEnrStep.floors[1].activeComboCode, "N20", "B15 N20 unlocked after enrage")

			-- 5. Invariant: enrage never regenerates an already-broken Tail and never mutates in-flight pattern.
			local wTail = startFloor(7, true)
			local tailThreshold = wTail.floors[1].boss.parts.Tail.threshold
			local tailBreakHit = DungeonRuntimeDomain.applyBossHit(wTail, loaded, {
				userId = 1,
				damage = 100,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = tailThreshold + 10,
				partId = "Tail",
			}, 2.0)
			assert.equal(tailBreakHit.brokenPartId, "Tail")
			assert.equal(tailBreakHit.nextWorld.floors[1].boss.parts.Tail.broken, true)
			local enrageHit = DungeonRuntimeDomain.applyBossHit(tailBreakHit.nextWorld, loaded, {
				userId = 1,
				damage = tailBreakHit.nextWorld.floors[1].boss.maxHp * 0.65,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
			}, 3.0)
			assert.equal(enrageHit.nextWorld.floors[1].boss.isEnraged, true)
			assert.equal(
				enrageHit.nextWorld.floors[1].boss.parts.Tail.broken,
				true,
				"enrage never regenerates broken tail"
			)
		end
	)

	t.test("pilot gate metrics compare before/after for B2/B7/B10/B15 and verify positive punish windows", function()
		local loaded = DungeonTableLoader.build({
			consts = readRows("ConstDataSheet.txt"),
			dungeons = readRows("DungeonDataSheet.txt"),
			monsters = readRows("MonsterDataSheet.txt"),
			bossParts = readRows("BossPartDataSheet.txt"),
			bossPatterns = readRows("BossPatternDataSheet.txt"),
		})

		local pilots = {
			{ floor = 2, monsterId = 102, name = "B2_Fox", evalDist = 12, keyPattern = "N08" },
			{ floor = 7, monsterId = 107, name = "B7_Bull", evalDist = 16, keyPattern = "N06" },
			{ floor = 10, monsterId = 110, name = "B10_Rhino", evalDist = 16, keyPattern = "N06" },
			{ floor = 15, monsterId = 115, name = "B15_Pom", evalDist = 12, keyPattern = "N06" },
		}

		-- Player regain-control timing on a standard Knockback hit (from CombatCcRules) and approach to punish.
		local ccKnockback = CombatCcRules.applyImpact(CombatCcRules.createNone(), {
			impactType = "Knockback",
			rawDamage = 50,
			knockbackDist = 12,
			downDurationSec = 0.65,
		})
		local playerControlDelaySec = math.max(0.35, ccKnockback.state.durationSec)
		local reachPunishDelaySec = 0.45

		local function measurePilot(entry: any, afterMode: boolean)
			local monster = loaded.monstersById[entry.monsterId]
			local mults = if afterMode
				then DungeonRuntimeDomain.resolveBossCastPlanMultipliers(monster)
				else {
					neutralSpeedMult = 1,
					patternCastSpeedMult = 1,
					chargeWidthMult = 1,
					chargeSpeedMult = 1,
					recoveryMult = 1,
				}
			local plan = BossMultiStageRules.buildCastPlan(
				entry.keyPattern,
				baseCtx({
					monsterId = if afterMode then entry.monsterId else nil,
					startServerTime = 10.0,
					isEnraged = afterMode,
					neutralSpeedMult = mults.neutralSpeedMult,
					patternCastSpeedMult = mults.patternCastSpeedMult,
					chargeWidthMult = mults.chargeWidthMult,
					chargeSpeedMult = mults.chargeSpeedMult,
					recoveryMult = mults.recoveryMult,
				})
			) :: BossMultiStageRules.CastPlan
			local firstStage = plan.stages[1].stage
			local lastStage = plan.stages[#plan.stages].stage
			local lockToHitSec = firstStage.hitStartServerTime - firstStage.lockAtServerTime
			local bossExposeStart = lastStage.hitEndServerTime
			local playerControlAt = lastStage.hitStartServerTime + playerControlDelaySec
			local reachPunishAt = bossExposeStart + reachPunishDelaySec
			local idleWait =
				BossCombatFSM.computeAttackIntervalWait(0.80, if afterMode then monster.attackIntervalMult else 1)
			local nextDangerStart = plan.recoveryEndServerTime + idleWait + 0.45
			local punishWindowSec = nextDangerStart - math.max(playerControlAt, reachPunishAt, bossExposeStart)

			-- Sample 100 exchanges for attack selection distribution and average combo length (same seed for fair before/after diff).
			local rng = seededRng(323000 + entry.monsterId)
			local counts: { [string]: number } = {}
			local totalSteps = 0
			local trials = 100
			for _ = 1, trials do
				local world = DungeonRuntimeDomain.createWorld(loaded)
				local _, w1 = DungeonRuntimeDomain.enterFloor(world, loaded, 1, entry.floor, 10, 0, nil, entry.floor)
				local _, w2 =
					DungeonRuntimeDomain.enterBossZone(w1 :: DungeonRuntimeDomain.DungeonWorldState, loaded, 1, 0)
				local w = w2 :: DungeonRuntimeDomain.DungeonWorldState
				local f = w.floors[1]
				f.bossIntroFreezeUntil = nil
				f.signatureBudget =
					BossSignatureBudgetRules.clearPending(BossSignatureBudgetRules.onEncounterStart(f.signatureBudget))
				f.session.bossEncounterActive = true
				f.session.barrierActive = true
				f.session.encounterParticipants[1] = true
				f.boss.isEnraged = afterMode
				if not afterMode then
					-- Baseline before pilot combos: force neutral-only selection by disabling combo unlock via non-enrage + neutral roll.
					f.activeComboCode = nil
				end
				local stepped = select(
					1,
					DungeonRuntimeDomain.stepFloor(w, loaded, 1, 1.0, 0.05, {
						{ userId = 1, distance = entry.evalDist, alive = true },
					}, rng)
				)
				local sf = stepped.floors[1]
				local code = if sf.boss.activePattern ~= nil then sf.boss.activePattern.patternCode else "NONE"
				counts[code] = (counts[code] or 0) + 1
				local steps = if sf.activeComboSteps ~= nil then #sf.activeComboSteps else 1
				totalSteps += steps
			end

			return {
				counts = counts,
				avgComboLen = totalSteps / trials,
				lockToHitSec = lockToHitSec,
				playerControlDelaySec = playerControlDelaySec,
				punishWindowSec = punishWindowSec,
			}
		end

		for _, entry in pilots do
			local before = measurePilot(entry, false)
			local after = measurePilot(entry, true)
			assert.truthy(after.lockToHitSec >= 0.30 - 1e-6, entry.name .. " lock-to-hit >= 0.30s")
			assert.truthy(after.punishWindowSec >= 1.40 - 1e-6, entry.name .. " punish window >= 1.40s")
			assert.truthy(after.avgComboLen >= before.avgComboLen, entry.name .. " avg combo len >= baseline")
			if entry.monsterId == 107 or entry.monsterId == 115 then
				assert.truthy(after.avgComboLen > 1.0, entry.name .. " enrage unlocks multi-step combo")
			end
			print(
				string.format(
					"[PilotGate] %s | avgCombo %.2f->%.2f | lockToHit %.2fs->%.2fs | ctrlDelay %.2fs | punish %.2fs->%.2fs",
					entry.name,
					before.avgComboLen,
					after.avgComboLen,
					before.lockToHitSec,
					after.lockToHitSec,
					after.playerControlDelaySec,
					before.punishWindowSec,
					after.punishWindowSec
				)
			)
		end
	end)
end
