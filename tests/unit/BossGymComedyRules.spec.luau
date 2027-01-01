--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local BossClipTimingConfig = require("../../src/ReplicatedStorage/Shared/Config/BossClipTimingConfig")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local BossGymComedyRules = require("../../src/ReplicatedStorage/Shared/Rules/BossGymComedyRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadTables()
	return {
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	}
end

local function idleCtx(overrides: { [string]: any }?): BossGymComedyRules.ComedySelectContext
	local ctx: any = {
		now = 20,
		elapsedSec = 20,
		hpRatio = 0.50,
		bossPhase = "Idle",
		introFrozen = false,
		hasActiveComedy = false,
		hasReadySignatureSlot = false,
		b15ClimaxConsumed = false,
		pool = { "G02", "G03", "G01" },
	}
	if overrides ~= nil then
		for key, value in overrides do
			ctx[key] = value
		end
	end
	return ctx
end

local function arenaCtx(overrides: { [string]: any }?): BossGymComedyRules.MirrorPlacementContext
	local ctx: any = {
		arenaCenterX = 0,
		arenaCenterZ = 0,
		arenaRadius = 75,
		bossX = 0,
		bossZ = 0,
		bossScale = 1.30,
		doorways = {
			{ x = 0, z = 75, widthStuds = 16 },
			{ x = -75, z = 0, widthStuds = 16 },
			{ x = 75, z = 0, widthStuds = 16 },
		},
		forbiddenCircles = {},
		baseAngleRad = 0,
	}
	if overrides ~= nil then
		for key, value in overrides do
			ctx[key] = value
		end
	end
	return ctx
end

local function mustPlace(ctx: BossGymComedyRules.MirrorPlacementContext): BossGymComedyRules.MirrorPlacement
	local placement = BossGymComedyRules.resolveMirrorPlacement(ctx)
	if placement == nil then
		error("expected placement", 2)
	end
	return placement
end

local function startMirror(tailBroken: boolean?): BossGymComedyRules.MirrorState
	local placement = mustPlace(arenaCtx())
	local maxHp = BossGymComedyRules.computeMirrorMaxHp(980000)
	return BossGymComedyRules.createMirrorState(7, placement, maxHp, tailBroken == true, 12, nil)
end

local function countEvents(events: { string }, name: string): number
	local count = 0
	for _, eventName in events do
		if eventName == name then
			count += 1
		end
	end
	return count
end

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

return function(t: any)
	local assert = t.assert

	t.test("parsePool splits, trims, preserves order, and disables malformed pools", function()
		assert.deepEqual(BossGymComedyRules.parsePool("G02"), { "G02" })
		assert.deepEqual(BossGymComedyRules.parsePool(" G03 ; G05 ; G01 "), { "G03", "G05", "G01" })
		assert.deepEqual(BossGymComedyRules.parsePool(nil), {})
		assert.deepEqual(BossGymComedyRules.parsePool(""), {})
		assert.deepEqual(BossGymComedyRules.parsePool("   "), {})
		assert.deepEqual(BossGymComedyRules.parsePool("G09"), {})
		assert.deepEqual(BossGymComedyRules.parsePool("g02"), {})
		assert.deepEqual(BossGymComedyRules.parsePool("G02;G02"), {})
		assert.deepEqual(BossGymComedyRules.parsePool("G02;"), {})
		assert.deepEqual(BossGymComedyRules.parsePool(";G02"), {})
		assert.deepEqual(BossGymComedyRules.parsePool("G02;;G03"), {})
		assert.deepEqual(BossGymComedyRules.parsePool("G01;G02;G03;G04"), {})
	end)

	t.test("serialized DungeonDataSheet authors 15 valid comedy pools; B1 is G02 and all eight appear by B9", function()
		local loaded = DungeonTableLoader.build(loadTables())
		local expected = {
			{ "G02" },
			{ "G01", "G02" },
			{ "G04", "G01" },
			{ "G07", "G04" },
			{ "G05", "G07" },
			{ "G03", "G05", "G01" },
			{ "G06", "G03", "G04" },
			{ "G04", "G06", "G05" },
			{ "G08", "G02", "G03" },
			{ "G06", "G04", "G03" },
			{ "G07", "G01", "G05" },
			{ "G08", "G05", "G02" },
			{ "G05", "G07", "G06" },
			{ "G03", "G04", "G08" },
			{ "G08", "G02", "G07" },
		}
		assert.equal(#loaded.floorList, 15)
		local introduced: { [string]: boolean } = {}
		for floor = 1, 15 do
			local pool = loaded.floorsByNumber[floor].bossComedyPool
			assert.truthy(pool ~= nil, "floor " .. tostring(floor) .. " pool")
			assert.deepEqual(pool, expected[floor])
			assert.deepEqual(BossGymComedyRules.parsePool(table.concat(expected[floor], ";")), expected[floor])
			if floor <= 9 then
				for _, patternId in expected[floor] do
					introduced[patternId] = true
				end
			end
		end
		assert.deepEqual(loaded.floorsByNumber[1].bossComedyPool, { "G02" })
		for _, patternId in { "G01", "G02", "G03", "G04", "G05", "G06", "G07", "G08" } do
			assert.truthy(introduced[patternId], patternId .. " introduced by B9")
		end
	end)

	t.test("scheduler boundaries: 12s, 0.65 HP, 35s fallback, 0.15 suppress, 40s cooldown, max 3", function()
		local scheduler = BossGymComedyRules.createSchedulerState(113)
		assert.falsy(BossGymComedyRules.canSelectComedy(scheduler, idleCtx({ elapsedSec = 11.999, hpRatio = 0.50 })))
		assert.truthy(BossGymComedyRules.canSelectComedy(scheduler, idleCtx({ elapsedSec = 12, hpRatio = 0.65 })))
		assert.falsy(BossGymComedyRules.canSelectComedy(scheduler, idleCtx({ elapsedSec = 20, hpRatio = 0.651 })))
		assert.truthy(BossGymComedyRules.canSelectComedy(scheduler, idleCtx({ elapsedSec = 35, hpRatio = 0.80 })))
		assert.falsy(BossGymComedyRules.canSelectComedy(scheduler, idleCtx({ elapsedSec = 34.999, hpRatio = 0.80 })))
		assert.falsy(BossGymComedyRules.canSelectComedy(scheduler, idleCtx({ hpRatio = 0.15 })))
		assert.truthy(BossGymComedyRules.canSelectComedy(scheduler, idleCtx({ hpRatio = 0.1500001 })))
		assert.falsy(BossGymComedyRules.canSelectComedy(scheduler, idleCtx({ hpRatio = 0 / 0 })))
		assert.falsy(BossGymComedyRules.canSelectComedy(scheduler, idleCtx({ hpRatio = -0.1 })))
		assert.falsy(BossGymComedyRules.canSelectComedy(scheduler, idleCtx({ hpRatio = math.huge })))

		scheduler = BossGymComedyRules.markComedyStarted(scheduler, "G02")
		scheduler = BossGymComedyRules.markComedyEnded(scheduler, 20)
		assert.falsy(BossGymComedyRules.canSelectComedy(scheduler, idleCtx({ now = 59.999, elapsedSec = 50 })))
		assert.equal(BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ now = 60, elapsedSec = 50 })), "G03")

		local capped = BossGymComedyRules.createSchedulerState(113)
		capped.usedCount = 3
		assert.falsy(BossGymComedyRules.canSelectComedy(capped, idleCtx()))
	end)

	t.test("single-use pool draws, non-Idle zero queueing, and tutorial or out-of-range bosses never select", function()
		local scheduler = BossGymComedyRules.createSchedulerState(113)
		assert.equal(BossGymComedyRules.trySelectComedy(scheduler, idleCtx()), "G02")
		assert.equal(scheduler.usedCount, 0)
		scheduler = BossGymComedyRules.markComedyStarted(scheduler, "G02")
		assert.equal(scheduler.usedCount, 1)
		assert.truthy(scheduler.usedPatterns.G02)
		scheduler = BossGymComedyRules.markComedyEnded(scheduler, 20)
		assert.equal(BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ now = 70, elapsedSec = 70 })), "G03")
		scheduler = BossGymComedyRules.markComedyStarted(scheduler, "G03")
		scheduler = BossGymComedyRules.markComedyEnded(scheduler, 70)
		assert.equal(BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ now = 120, elapsedSec = 120 })), "G01")
		scheduler = BossGymComedyRules.markComedyStarted(scheduler, "G01")
		scheduler = BossGymComedyRules.markComedyEnded(scheduler, 120)
		assert.equal(BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ now = 170, elapsedSec = 170 })), nil)

		local fresh = BossGymComedyRules.createSchedulerState(113)
		assert.falsy(BossGymComedyRules.canSelectComedy(fresh, idleCtx({ bossPhase = "Telegraph" })))
		assert.falsy(BossGymComedyRules.canSelectComedy(fresh, idleCtx({ introFrozen = true })))
		assert.falsy(BossGymComedyRules.canSelectComedy(fresh, idleCtx({ hasActiveComedy = true })))
		assert.equal(BossGymComedyRules.trySelectComedy(BossGymComedyRules.createSchedulerState(101), idleCtx()), "G02")
		assert.equal(BossGymComedyRules.trySelectComedy(BossGymComedyRules.createSchedulerState(100), idleCtx()), nil)
		assert.equal(BossGymComedyRules.trySelectComedy(BossGymComedyRules.createSchedulerState(116), idleCtx()), nil)
		assert.equal(BossGymComedyRules.trySelectComedy(BossGymComedyRules.createSchedulerState(101.5), idleCtx()), nil)
		local missingPool = idleCtx()
		missingPool.pool = nil
		assert.equal(BossGymComedyRules.trySelectComedy(fresh, missingPool), nil)
		assert.equal(BossGymComedyRules.trySelectComedy(fresh, idleCtx({ pool = {} })), nil)
		assert.equal(BossGymComedyRules.trySelectComedy(fresh, idleCtx({ isTutorial = true })), nil)
		assert.equal(BossGymComedyRules.resetScheduler(113).usedCount, 0)
	end)

	t.test("signature slot and B15 P035 climax take priority over comedy", function()
		local b13 = BossGymComedyRules.createSchedulerState(113)
		assert.falsy(BossGymComedyRules.canSelectComedy(b13, idleCtx({ hasReadySignatureSlot = true })))
		assert.truthy(BossGymComedyRules.canSelectComedy(b13, idleCtx({ hasReadySignatureSlot = false })))

		local b15 = BossGymComedyRules.createSchedulerState(115)
		assert.falsy(BossGymComedyRules.canSelectComedy(b15, idleCtx({ hpRatio = 0.30, b15ClimaxConsumed = false })))
		assert.falsy(BossGymComedyRules.canSelectComedy(b15, idleCtx({ hpRatio = 0.22, b15ClimaxConsumed = false })))
		assert.truthy(BossGymComedyRules.canSelectComedy(b15, idleCtx({ hpRatio = 0.22, b15ClimaxConsumed = true })))
		assert.truthy(BossGymComedyRules.canSelectComedy(b15, idleCtx({ hpRatio = 0.31, b15ClimaxConsumed = false })))
	end)

	t.test("placement solver uses TASK-276 B13/B15 scales and rejects tiny arenas", function()
		assert.equal(BossGymComedyRules.computeStandOffset(1.30), 17)
		assert.equal(BossGymComedyRules.computeStandOffset(0.85), 12)
		assert.near(BossGymComedyRules.computeMirrorScale(1.30), 2.0)
		assert.near(BossGymComedyRules.computeMirrorScale(0.85), 1.4)
		assert.equal(BossGymComedyRules.MIRROR_DIST_RATIO, 0.72)

		local b13 = mustPlace(arenaCtx({ bossScale = 1.30 }))
		assert.equal(b13.standOffsetStuds, 17)
		assert.near(b13.mirrorScale, 2.0)
		assert.near(dist(b13.mirrorX, b13.mirrorZ, 0, 0), 54, 1e-6)
		assert.near(dist(b13.standX, b13.standZ, 0, 0), 37, 1e-6)
		assert.near(b13.bossFaceX, -b13.mirrorFaceX)
		assert.near(b13.bossFaceZ, -b13.mirrorFaceZ)

		local b15 = mustPlace(arenaCtx({ bossScale = 0.85 }))
		assert.equal(b15.standOffsetStuds, 12)
		assert.near(b15.mirrorScale, 1.4)
		assert.near(dist(b15.standX, b15.standZ, 0, 0), 42, 1e-6)

		assert.equal(BossGymComedyRules.resolveMirrorPlacement(arenaCtx({ arenaRadius = 10 })), nil)
		assert.equal(BossGymComedyRules.resolveMirrorPlacement(arenaCtx({ arenaRadius = 0 / 0 })), nil)
	end)

	t.test("placement solver avoids doorways, braziers, and returns nil when fully blocked", function()
		local open = mustPlace(arenaCtx())
		assert.truthy(dist(open.mirrorX, open.mirrorZ, 75, 0) >= 16)
		assert.truthy(dist(open.standX, open.standZ, 75, 0) >= 16)

		local blockedDoor = BossGymComedyRules.resolveMirrorPlacement(arenaCtx({
			doorways = {
				{ x = 54, z = 0, widthStuds = 200 },
			},
		}))
		assert.equal(blockedDoor, nil)

		local braziers = {
			{ x = 37.5, z = 0, radius = 12 },
			{ x = -18.75, z = 32.475, radius = 12 },
			{ x = -18.75, z = -32.475, radius = 12 },
		}
		local aroundBraziers = mustPlace(arenaCtx({ forbiddenCircles = braziers, bossScale = 1.30 }))
		for _, brazier in braziers do
			assert.truthy(dist(aroundBraziers.mirrorX, aroundBraziers.mirrorZ, brazier.x, brazier.z) >= 22)
			assert.truthy(dist(aroundBraziers.standX, aroundBraziers.standZ, brazier.x, brazier.z) >= 22)
		end

		local coverAll = {}
		for i = 0, 15 do
			local angle = i * (math.pi * 2 / 16)
			table.insert(coverAll, {
				x = math.cos(angle) * 54,
				z = math.sin(angle) * 54,
				radius = 20,
			})
		end
		assert.equal(BossGymComedyRules.resolveMirrorPlacement(arenaCtx({ forbiddenCircles = coverAll })), nil)
	end)

	t.test("G02 expired happy path walks Spotted -> Run -> Flex -> Expired", function()
		local state = startMirror(false)
		assert.equal(state.subPhase, "Spotted")
		assert.truthy(state.showTailHint)
		local events: { string }
		state, events = BossGymComedyRules.stepMirror(state, 1.20, 0, 0)
		assert.equal(state.subPhase, "RunningToMirror")
		assert.equal(countEvents(events, "RunStarted"), 1)

		state, events = BossGymComedyRules.stepMirror(state, 0.1, state.standX, state.standZ)
		assert.equal(state.subPhase, "Flexing")
		assert.equal(countEvents(events, "FlexStarted"), 1)

		state, events = BossGymComedyRules.stepMirror(state, 7.5, state.standX, state.standZ)
		assert.equal(state.subPhase, "Resolved_Expired")
		assert.truthy(state.resolved)
		assert.falsy(state.grantMirrorDownReward)
		assert.equal(countEvents(events, "MirrorExpired"), 1)
		assert.truthy(BossGymComedyRules.isTerminal(state))
	end)

	t.test("G02 shatter happy path grants knockdown after ShockFreeze", function()
		local state = startMirror(false)
		local shattered: boolean
		state, shattered = BossGymComedyRules.damageMirror(state, state.mirrorMaxHp)
		assert.truthy(shattered)
		assert.equal(state.subPhase, "ShockFreeze")
		assert.equal(state.mirrorHp, 0)

		local again: boolean
		state, again = BossGymComedyRules.damageMirror(state, 50)
		assert.falsy(again)

		local events: { string }
		state, events = BossGymComedyRules.stepMirror(state, 0.55, 0, 0)
		assert.equal(state.subPhase, "Resolved_MirrorShattered")
		assert.truthy(state.grantMirrorDownReward)
		assert.equal(state.downDurationSec, 5.5)
		assert.equal(countEvents(events, "MirrorShatterKnockdown"), 1)
	end)

	t.test("FlexSparkleBeat fires at 0.20s and 1.40s across cycles without skip or duplicate", function()
		local state = startMirror(false)
		state = select(1, BossGymComedyRules.stepMirror(state, 1.20, 0, 0))
		state = select(1, BossGymComedyRules.stepMirror(state, 3.0, 0, 0))
		assert.equal(state.subPhase, "Flexing")

		local events: { string }
		state, events = BossGymComedyRules.stepMirror(state, 0.19, state.standX, state.standZ)
		assert.equal(countEvents(events, "FlexSparkleBeat"), 0)

		state, events = BossGymComedyRules.stepMirror(state, 0.01, state.standX, state.standZ)
		assert.equal(countEvents(events, "FlexSparkleBeat"), 1)

		state, events = BossGymComedyRules.stepMirror(state, 1.20, state.standX, state.standZ)
		assert.equal(countEvents(events, "FlexSparkleBeat"), 1)

		local cycle = BossGymComedyRules.FLEX_CLIP_LENGTH_SEC
		state, events = BossGymComedyRules.stepMirror(state, cycle, state.standX, state.standZ)
		assert.equal(countEvents(events, "FlexSparkleBeat"), 2)
		assert.equal(state.flexBeatCount, 4)
	end)

	t.test("Tail 3x multiplier applies only while Flexing with an intact tail", function()
		local intact = startMirror(false)
		assert.equal(BossGymComedyRules.getTailBreakMultiplier(intact, false), 1.0)
		intact = select(1, BossGymComedyRules.stepMirror(intact, 1.20, 0, 0))
		assert.equal(BossGymComedyRules.getTailBreakMultiplier(intact, false), 1.0)
		intact = select(1, BossGymComedyRules.stepMirror(intact, 0.1, intact.standX, intact.standZ))
		assert.equal(intact.subPhase, "Flexing")
		assert.equal(BossGymComedyRules.getTailBreakMultiplier(intact, false), 3.0)
		assert.equal(BossGymComedyRules.getTailBreakMultiplier(intact, true), 1.0)

		local prebroken = startMirror(true)
		assert.falsy(prebroken.showTailHint)
		prebroken = select(1, BossGymComedyRules.stepMirror(prebroken, 1.20, 0, 0))
		prebroken = select(1, BossGymComedyRules.stepMirror(prebroken, 0.1, prebroken.standX, prebroken.standZ))
		assert.equal(prebroken.subPhase, "Flexing")
		assert.equal(BossGymComedyRules.getTailBreakMultiplier(prebroken, false), 1.0)

		intact = select(1, BossGymComedyRules.damageMirror(intact, intact.mirrorMaxHp))
		assert.equal(BossGymComedyRules.getTailBreakMultiplier(intact, false), 1.0)
		assert.equal(BossGymComedyRules.getTailBreakMultiplier(nil, false), 1.0)
	end)

	t.test("same-tick Tail break beats Mirror shatter and never double-grants knockdown", function()
		local shatterFirst = startMirror(false)
		local shattered: boolean
		shatterFirst, shattered = BossGymComedyRules.damageMirror(shatterFirst, shatterFirst.mirrorMaxHp)
		assert.truthy(shattered)
		local cancelled: boolean
		shatterFirst, cancelled = BossGymComedyRules.onBossTailBroken(shatterFirst)
		assert.truthy(cancelled)
		assert.equal(shatterFirst.subPhase, "Cancelled_TailBroken")
		assert.falsy(shatterFirst.grantMirrorDownReward)
		shatterFirst = select(1, BossGymComedyRules.stepMirror(shatterFirst, 1.0, 0, 0))
		assert.equal(shatterFirst.subPhase, "Cancelled_TailBroken")
		assert.falsy(shatterFirst.grantMirrorDownReward)

		local tailFirst = startMirror(false)
		tailFirst, cancelled = BossGymComedyRules.onBossTailBroken(tailFirst)
		assert.truthy(cancelled)
		tailFirst, shattered = BossGymComedyRules.damageMirror(tailFirst, 999999)
		assert.falsy(shattered)
		assert.equal(tailFirst.subPhase, "Cancelled_TailBroken")
	end)

	t.test("NaN/Inf/negative damage and dt are sanitized; cancelMirror aborts cleanly", function()
		local state = startMirror(false)
		local shattered: boolean
		state, shattered = BossGymComedyRules.damageMirror(state, 0)
		assert.falsy(shattered)
		state, shattered = BossGymComedyRules.damageMirror(state, -10)
		assert.falsy(shattered)
		state, shattered = BossGymComedyRules.damageMirror(state, 0 / 0)
		assert.falsy(shattered)
		state, shattered = BossGymComedyRules.damageMirror(state, math.huge)
		assert.falsy(shattered)
		assert.equal(state.mirrorHp, state.mirrorMaxHp)

		local events: { string }
		state, events = BossGymComedyRules.stepMirror(state, 0 / 0, 0, 0)
		assert.equal(state.subPhase, "Spotted")
		assert.equal(#events, 0)
		state, events = BossGymComedyRules.stepMirror(state, -4, 0, 0)
		assert.equal(state.subPhase, "Spotted")

		state = BossGymComedyRules.cancelMirror(state)
		assert.equal(state.subPhase, "Cancelled_Aborted")
		assert.truthy(BossGymComedyRules.isTerminal(state))

		assert.equal(BossGymComedyRules.computeMirrorMaxHp(100), 100)
		assert.equal(BossGymComedyRules.computeMirrorMaxHp(980000), 39200)
		assert.equal(BossGymComedyRules.computeMirrorMaxHp(0 / 0), 100)
		local defaults = BossGymComedyRules.resolveConfig({ minElapsedSec = 0 / 0, g02TailBreakMult = 4 })
		assert.equal(defaults.minElapsedSec, 12)
		assert.equal(defaults.g02TailBreakMult, 4)
	end)

	t.test("BossClipTimingConfig exposes measured Boss_Gym_Intro_Flex", function()
		local clip = BossClipTimingConfig.get("Boss_Gym_Intro_Flex")
		assert.truthy(clip ~= nil)
		assert.near((clip :: any).lengthSec, 1.967)
		assert.truthy((clip :: any).looped)
		assert.equal((clip :: any).hitStartSec, nil)
		assert.equal(BossClipTimingConfig.get("Missing_Clip"), nil)
		assert.near(BossGymComedyRules.FLEX_CLIP_LENGTH_SEC, 59 / 30)
		assert.deepEqual(BossGymComedyRules.FLEX_POSE_BEATS_SEC, { 0.0, 1.2 })
		assert.equal(BossGymComedyRules.FLEX_VFX_DELAY_SEC, 0.20)
	end)

	t.test("DungeonTableLoader parses BossComedy/BossG02/BossG03 consts with fallbacks", function()
		local loaded = DungeonTableLoader.build(loadTables())
		local comedy = loaded.bossComedyConfig
		assert.truthy(comedy ~= nil)
		assert.equal((comedy :: any).minElapsedSec, 12)
		assert.equal((comedy :: any).hpGateRatio, 0.65)
		assert.equal((comedy :: any).fallbackElapsedSec, 35)
		assert.equal((comedy :: any).minHpRatio, 0.15)
		assert.equal((comedy :: any).cooldownSec, 40)
		assert.equal((comedy :: any).maxPerEncounter, 3)
		assert.equal((comedy :: any).g02MirrorHpRatio, 0.04)
		assert.equal((comedy :: any).g02FlexDurationSec, 7.5)
		assert.equal((comedy :: any).g02ShatterDownSec, 5.5)
		assert.equal((comedy :: any).g02TailBreakMult, 3)
		assert.equal((comedy :: any).g02SpottedSec, 1.20)
		assert.equal((comedy :: any).g02ShockFreezeSec, 0.55)
		assert.equal((comedy :: any).g03TotalReps, 5)
		assert.equal((comedy :: any).g03LegKnockdownMult, 3)
		assert.equal((comedy :: any).g03ToppleThresholdRatio, 0.75)
		assert.equal((comedy :: any).g03ToppleDownSec, 5)
		assert.equal((comedy :: any).g03ExhaustedSec, 2.5)
		assert.equal((comedy :: any).g03ShockwaveDamageMult, 0.85)
		assert.equal((comedy :: any).g03DropSec, 1.20)
		assert.equal((comedy :: any).g03RunTimeoutSec, 3.0)
		assert.equal((comedy :: any).g03ToppleFallSec, 1.15)
		assert.equal((comedy :: any).g01TargetClearSec, 55)
		assert.equal((comedy :: any).g01InterruptDpsSec, 3)
		assert.equal((comedy :: any).g01DrinkDurationSec, 5)
		assert.equal((comedy :: any).g01InterruptDownSec, 5)
		assert.equal((comedy :: any).g01RageDurationSec, 8)
		assert.equal((comedy :: any).g01RageDamageMult, 1.4)
		assert.equal((comedy :: any).g01RageSpeedMult, 1.3)
		assert.equal((comedy :: any).g01RageExhaustedSec, 2)
		assert.equal((comedy :: any).g01SpottedSec, 1.20)
		assert.equal((comedy :: any).g01MaxCombinedSpeedMult, 1.45)
		assert.equal((comedy :: any).g04TotalSwings, 3)
		assert.equal((comedy :: any).g04FlightSpeed, 184)
		assert.equal((comedy :: any).g04FlightDamageMult, 1.15)
		assert.equal((comedy :: any).g04BounceDamageMult, 0.95)
		assert.equal((comedy :: any).g04BounceDurationSec, 0.6)
		assert.equal((comedy :: any).g04OffBalanceSec, 3.8)
		assert.equal((comedy :: any).g04CounterDpsSec, 1.6)
		assert.equal((comedy :: any).g04ToppleDownSec, 5)
		assert.equal((comedy :: any).g04DropSec, 1.20)
		assert.equal((comedy :: any).g04SlipRecoilSec, 0.70)
		assert.equal((comedy :: any).g04ToppleFallSec, 1.15)
		assert.equal((comedy :: any).g06RunDurationSec, 10)
		assert.equal((comedy :: any).g06ButtonCooldownSec, 0.45)
		assert.equal((comedy :: any).g06OverdriveWindupSec, 0.45)
		assert.equal((comedy :: any).g06LaunchDurationSec, 0.7)
		assert.equal((comedy :: any).g06WallCrashFallSec, 1.15)
		assert.equal((comedy :: any).g06WallCrashDownSec, 5)
		assert.equal((comedy :: any).g06LaunchApexHeight, 10)
		assert.equal((comedy :: any).g06DropSec, 1.20)
		assert.equal((comedy :: any).g06RunTimeoutSec, 3.0)
		assert.equal((comedy :: any).g05TotalReps, 5)
		assert.equal((comedy :: any).g05ShockwaveDamageMult, 0.85)
		assert.equal((comedy :: any).g05FinisherDamageMult, 1.1)
		assert.equal((comedy :: any).g05LaneHalfWidth, 5.5)
		assert.equal((comedy :: any).g05LaneLength, 68)
		assert.equal((comedy :: any).g05CrushDpsSec, 2.6)
		assert.equal((comedy :: any).g05CrushDownSec, 5)
		assert.equal((comedy :: any).g05ExhaustedSec, 2)
		assert.equal((comedy :: any).g05DropSec, 1.20)
		assert.equal((comedy :: any).g05RunTimeoutSec, 3.0)
		assert.equal((comedy :: any).g05CrushCollapseSec, 0.55)
		assert.equal((comedy :: any).g05FinisherFlexSec, 1.15)
		assert.equal((comedy :: any).g07RaceTimeoutSec, 14)
		assert.equal((comedy :: any).g07PickupRadius, 7)
		assert.equal((comedy :: any).g07BellySlamRadius, 24)
		assert.equal((comedy :: any).g07BellySlamDamageMult, 1.15)
		assert.equal((comedy :: any).g07PlayerHealRatio, 0.25)
		assert.equal((comedy :: any).g07PlayerAtkBonusPerStack, 0.25)
		assert.equal((comedy :: any).g07PlayerBuffDurationSec, 10)
		assert.equal((comedy :: any).g07TantrumDownSec, 5)
		assert.equal((comedy :: any).g07DropSec, 1.20)
		assert.equal((comedy :: any).g07BossEatSec, 0.857)
		assert.equal((comedy :: any).g07BellySlamSec, 1.25)
		assert.equal((comedy :: any).g07TantrumSec, 1.60)
		assert.equal((comedy :: any).g07ExhaustedSec, 1.80)
		assert.equal((comedy :: any).g08WinsRequired, 2)
		assert.equal((comedy :: any).g08TelegraphBaseSec, 1.15)
		assert.equal((comedy :: any).g08WindowBaseSec, 0.65)
		assert.equal((comedy :: any).g08EarlyLockoutSec, 0.4)
		assert.equal((comedy :: any).g08RoundShockwaveRadius, 22)
		assert.equal((comedy :: any).g08ChampionShockwaveRadius, 26)
		assert.equal((comedy :: any).g08ChampionShockwaveDamageMult, 1.25)
		assert.equal((comedy :: any).g08CollapseDownSec, 5.5)

		local tables = loadTables()
		tables.consts = {}
		local fallback = DungeonTableLoader.build(tables).bossComedyConfig
		assert.truthy(fallback ~= nil)
		assert.equal((fallback :: any).minElapsedSec, 12)
		assert.equal((fallback :: any).g02TailBreakMult, 3)
		assert.equal((fallback :: any).g03TotalReps, 5)
		assert.equal((fallback :: any).g03ShockwaveDamageMult, 0.85)
		assert.equal((fallback :: any).g01TargetClearSec, 55)
		assert.equal((fallback :: any).g01RageDamageMult, 1.4)
		assert.equal((fallback :: any).g01DrinkDurationSec, 5)
		assert.equal((fallback :: any).g04TotalSwings, 3)
		assert.equal((fallback :: any).g04FlightSpeed, 184)
		assert.equal((fallback :: any).g04OffBalanceSec, 3.8)
		assert.equal((fallback :: any).g04ToppleDownSec, 5)
		assert.equal((fallback :: any).g06RunDurationSec, 10)
		assert.equal((fallback :: any).g06ButtonCooldownSec, 0.45)
		assert.equal((fallback :: any).g06LaunchDurationSec, 0.7)
		assert.equal((fallback :: any).g06WallCrashDownSec, 5)
		assert.equal((fallback :: any).g06LaunchApexHeight, 10)
		assert.equal((fallback :: any).g05TotalReps, 5)
		assert.equal((fallback :: any).g05ShockwaveDamageMult, 0.85)
		assert.equal((fallback :: any).g05FinisherDamageMult, 1.1)
		assert.equal((fallback :: any).g05LaneHalfWidth, 5.5)
		assert.equal((fallback :: any).g05LaneLength, 68)
		assert.equal((fallback :: any).g05CrushDpsSec, 2.6)
		assert.equal((fallback :: any).g05CrushDownSec, 5)
		assert.equal((fallback :: any).g05ExhaustedSec, 2)
		assert.equal((fallback :: any).g07RaceTimeoutSec, 14)
		assert.equal((fallback :: any).g07PickupRadius, 7)
		assert.equal((fallback :: any).g07BellySlamRadius, 24)
		assert.equal((fallback :: any).g07BellySlamDamageMult, 1.15)
		assert.equal((fallback :: any).g07PlayerHealRatio, 0.25)
		assert.equal((fallback :: any).g07PlayerAtkBonusPerStack, 0.25)
		assert.equal((fallback :: any).g07PlayerBuffDurationSec, 10)
		assert.equal((fallback :: any).g07TantrumDownSec, 5)
		assert.equal((fallback :: any).g08WinsRequired, 2)
		assert.equal((fallback :: any).g08TelegraphBaseSec, 1.15)
		assert.equal((fallback :: any).g08WindowBaseSec, 0.65)
		assert.equal((fallback :: any).g08EarlyLockoutSec, 0.4)
		assert.equal((fallback :: any).g08RoundShockwaveRadius, 22)
		assert.equal((fallback :: any).g08ChampionShockwaveRadius, 26)
		assert.equal((fallback :: any).g08ChampionShockwaveDamageMult, 1.25)
		assert.equal((fallback :: any).g08CollapseDownSec, 5.5)
	end)

	local function barbellCtx(overrides: { [string]: any }?): BossGymComedyRules.BarbellPlacementContext
		local ctx: any = {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossScale = 1.30,
			monsterId = 113,
			doorways = {
				{ x = 0, z = 75, widthStuds = 16 },
				{ x = -75, z = 0, widthStuds = 16 },
				{ x = 75, z = 0, widthStuds = 16 },
			},
			forbiddenCircles = {},
			baseAngleRad = 0,
		}
		if overrides ~= nil then
			for key, value in overrides do
				ctx[key] = value
			end
		end
		return ctx
	end

	local function mustBarbell(ctx: BossGymComedyRules.BarbellPlacementContext): BossGymComedyRules.BarbellPlacement
		local placement = BossGymComedyRules.resolveBarbellPlacement(ctx)
		if placement == nil then
			error("expected barbell placement", 2)
		end
		return placement
	end

	local function startSquat(config: BossGymComedyRules.ComedyConfig?): BossGymComedyRules.SquatState
		local placement = mustBarbell(barbellCtx())
		return BossGymComedyRules.createSquatState(9, placement, 200, 12, config)
	end

	local function enterSquatting(state: BossGymComedyRules.SquatState): BossGymComedyRules.SquatState
		state = select(1, BossGymComedyRules.stepSquat(state, 1.20, 0, 0))
		return select(1, BossGymComedyRules.stepSquat(state, 0, state.standX, state.standZ))
	end

	t.test("first clear always picks pool[1]; later draws use remaining without replacement", function()
		local scheduler = BossGymComedyRules.createSchedulerState(113)
		local sharedPool = { "G03", "G05", "G01" }
		assert.equal(BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ pool = sharedPool })), "G03")
		assert.equal(
			BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ pool = sharedPool, candidateRoll = 0.99 })),
			"G03"
		)
		assert.deepEqual(sharedPool, { "G03", "G05", "G01" })

		scheduler = BossGymComedyRules.markComedyStarted(scheduler, "G03")
		assert.equal(scheduler.usedCount, 1)
		assert.equal(
			BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ pool = sharedPool, candidateRoll = 0 })),
			"G05"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ pool = sharedPool, candidateRoll = 0.49 })),
			"G05"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ pool = sharedPool, candidateRoll = 0.50 })),
			"G01"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ pool = sharedPool, candidateRoll = 1 })),
			"G01"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ pool = sharedPool, candidateRoll = 0 / 0 })),
			"G05"
		)

		scheduler = BossGymComedyRules.markComedyStarted(scheduler, "G05")
		assert.equal(
			BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ pool = sharedPool, candidateRoll = 0.99 })),
			"G01"
		)
		scheduler = BossGymComedyRules.markComedyStarted(scheduler, "G01")
		assert.equal(
			BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ pool = sharedPool, candidateRoll = 0.99 })),
			nil
		)
		assert.deepEqual(sharedPool, { "G03", "G05", "G01" })
	end)

	t.test("repeat-clear first draw uses size weights and clamps rolls", function()
		local scheduler = BossGymComedyRules.createSchedulerState(106)
		local size1 = { "G02" }
		assert.equal(
			BossGymComedyRules.trySelectComedy(
				scheduler,
				idleCtx({ pool = size1, repeatClear = true, candidateRoll = 0.99 })
			),
			"G02"
		)

		local size2 = { "G01", "G02" }
		assert.equal(
			BossGymComedyRules.trySelectComedy(
				scheduler,
				idleCtx({ pool = size2, repeatClear = true, candidateRoll = 0.69999 })
			),
			"G01"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(
				scheduler,
				idleCtx({ pool = size2, repeatClear = true, candidateRoll = 0.70 })
			),
			"G02"
		)

		local size3 = { "G03", "G05", "G01" }
		assert.equal(
			BossGymComedyRules.trySelectComedy(
				scheduler,
				idleCtx({ pool = size3, repeatClear = true, candidateRoll = 0.59999 })
			),
			"G03"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(
				scheduler,
				idleCtx({ pool = size3, repeatClear = true, candidateRoll = 0.60 })
			),
			"G05"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(
				scheduler,
				idleCtx({ pool = size3, repeatClear = true, candidateRoll = 0.79999 })
			),
			"G05"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(
				scheduler,
				idleCtx({ pool = size3, repeatClear = true, candidateRoll = 0.80 })
			),
			"G01"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(
				scheduler,
				idleCtx({ pool = size3, repeatClear = true, candidateRoll = 1 })
			),
			"G01"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(
				scheduler,
				idleCtx({ pool = size3, repeatClear = true, candidateRoll = 0 / 0 })
			),
			"G03"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(
				scheduler,
				idleCtx({ pool = size3, repeatClear = true, candidateRoll = math.huge })
			),
			"G03"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(scheduler, idleCtx({ pool = size3, repeatClear = true })),
			"G03"
		)

		local afterFirst = BossGymComedyRules.markComedyStarted(scheduler, "G05")
		assert.equal(
			BossGymComedyRules.trySelectComedy(
				afterFirst,
				idleCtx({ pool = size3, repeatClear = true, candidateRoll = 0 })
			),
			"G03"
		)
		assert.equal(
			BossGymComedyRules.trySelectComedy(
				afterFirst,
				idleCtx({ pool = size3, repeatClear = true, candidateRoll = 0.50 })
			),
			"G01"
		)
	end)

	t.test("barbell scale, rest Y, and tangential placement honor TASK-280 constants", function()
		assert.equal(BossGymComedyRules.computeBarbellScale(1.30, 113), 1.24)
		assert.equal(BossGymComedyRules.computeBarbellScale(0.85, 115), 0.78)
		assert.equal(BossGymComedyRules.computeBarbellScale(1.30, nil), 1.24)
		assert.equal(BossGymComedyRules.computeBarbellScale(0.85, nil), 0.78)
		assert.equal(BossGymComedyRules.computeBarbellScale(0 / 0, nil), 0.93)
		assert.equal(BossGymComedyRules.BARBELL_DIST_RATIO, 38 / 75)
		assert.equal(BossGymComedyRules.BARBELL_STAND_OFFSET_STUDS, 15)

		assert.near(BossGymComedyRules.computeBarbellRestY(0, 1, 1.24), 1.65 * 1.24 + 0.05)
		assert.near(BossGymComedyRules.computeBarbellRestY(0, 5, 1.24), 3.00 * 1.24 + 0.05)
		assert.near(BossGymComedyRules.computeBarbellRestY(0, 1, 0.78), 1.65 * 0.78 + 0.05)
		assert.near(BossGymComedyRules.computeBarbellRestY(0, 5, 0.78), 3.00 * 0.78 + 0.05)
		assert.near(BossGymComedyRules.computeBarbellRestY(2, 0, 1), 1.65 + 0.05 + 2)
		assert.near(BossGymComedyRules.computeBarbellRestY(0 / 0, 9, 0 / 0), 3.00 + 0.05)

		local b13 = mustBarbell(barbellCtx({ monsterId = 113, bossScale = 1.30 }))
		assert.equal(b13.barbellScale, 1.24)
		assert.equal(b13.standOffsetStuds, 15)
		assert.near(dist(b13.barbellX, b13.barbellZ, 0, 0), 38, 1e-6)
		assert.near(dist(b13.standX, b13.standZ, 0, 0), 23, 1e-6)
		assert.near(b13.halfLengthStuds, 13.05 * 1.24, 1e-6)
		assert.near(b13.barAxisX * b13.barbellX + b13.barAxisZ * b13.barbellZ, 0, 1e-6)
		assert.near(b13.bossFaceX, -((0 - b13.barbellX) / 38), 1e-5)
		local leftX = b13.barbellX - b13.barAxisX * b13.halfLengthStuds
		local leftZ = b13.barbellZ - b13.barAxisZ * b13.halfLengthStuds
		local rightX = b13.barbellX + b13.barAxisX * b13.halfLengthStuds
		local rightZ = b13.barbellZ + b13.barAxisZ * b13.halfLengthStuds
		assert.truthy(dist(leftX, leftZ, 0, 0) <= 65)
		assert.truthy(dist(rightX, rightZ, 0, 0) <= 65)

		local b15 = mustBarbell(barbellCtx({ monsterId = 115, bossScale = 0.85 }))
		assert.equal(b15.barbellScale, 0.78)
		assert.near(b15.halfLengthStuds, 13.05 * 0.78, 1e-6)

		assert.equal(BossGymComedyRules.resolveBarbellPlacement(barbellCtx({ arenaRadius = 0 })), nil)
		assert.equal(BossGymComedyRules.resolveBarbellPlacement(barbellCtx({ arenaRadius = 0 / 0 })), nil)
	end)

	t.test("barbell placement avoids doorways, braziers, and returns nil when fully blocked", function()
		local open = mustBarbell(barbellCtx())
		assert.truthy(dist(open.barbellX, open.barbellZ, 75, 0) >= 16)
		assert.truthy(dist(open.standX, open.standZ, 75, 0) >= 16)

		local blockedDoor = BossGymComedyRules.resolveBarbellPlacement(barbellCtx({
			doorways = {
				{ x = 38, z = 0, widthStuds = 200 },
			},
		}))
		assert.equal(blockedDoor, nil)

		local braziers = {
			{ x = 37.5, z = 0, radius = 12 },
			{ x = -18.75, z = 32.475, radius = 12 },
			{ x = -18.75, z = -32.475, radius = 12 },
		}
		local aroundBraziers = mustBarbell(barbellCtx({ forbiddenCircles = braziers }))
		for _, brazier in braziers do
			assert.truthy(dist(aroundBraziers.barbellX, aroundBraziers.barbellZ, brazier.x, brazier.z) >= 22)
			assert.truthy(dist(aroundBraziers.standX, aroundBraziers.standZ, brazier.x, brazier.z) >= 22)
		end

		local coverAll = {}
		for i = 0, 15 do
			local angle = i * (math.pi * 2 / 16)
			table.insert(coverAll, {
				x = math.cos(angle) * 38,
				z = math.sin(angle) * 38,
				radius = 20,
			})
		end
		assert.equal(BossGymComedyRules.resolveBarbellPlacement(barbellCtx({ forbiddenCircles = coverAll })), nil)
	end)

	t.test("G03 wave profiles escalate Slow -> Fast -> Finisher and honor totalReps", function()
		local slow = BossGymComedyRules.getSquatWaveProfile(1, 5)
		assert.equal(slow.tier, "Slow")
		assert.equal(slow.ringSpeed, 24)
		assert.near(slow.damageMult, 0.85)
		assert.equal(slow.telegraphLeadSec, 0.90)
		assert.falsy(slow.isFinisher)
		assert.equal(BossGymComedyRules.getSquatWaveProfile(2, 5).tier, "Slow")
		local fast = BossGymComedyRules.getSquatWaveProfile(3, 5)
		assert.equal(fast.tier, "Fast")
		assert.equal(fast.ringSpeed, 34)
		assert.near(fast.damageMult, 0.85 * 1.18)
		assert.equal(fast.telegraphLeadSec, 0.70)
		assert.equal(BossGymComedyRules.getSquatWaveProfile(4, 5).tier, "Fast")
		local finisher = BossGymComedyRules.getSquatWaveProfile(5, 5)
		assert.equal(finisher.tier, "Finisher")
		assert.equal(finisher.ringSpeed, 38)
		assert.near(finisher.damageMult, 0.85 * 1.6)
		assert.truthy(finisher.isFinisher)
		assert.equal(BossGymComedyRules.getSquatWaveProfile(3, 3).tier, "Finisher")
		assert.equal(BossGymComedyRules.getSquatWaveProfile(0 / 0, 0 / 0).tier, "Slow")
	end)

	t.test("G03 5-rep completion fires one shockwave per rep and a unique finisher", function()
		local state = startSquat()
		assert.equal(state.subPhase, "BarbellDrop")
		assert.equal(state.repIndex, 0)
		local events: { string }
		state, events = BossGymComedyRules.stepSquat(state, 1.20, 0, 0)
		assert.equal(state.subPhase, "RunningToBarbell")
		assert.equal(countEvents(events, "SquatRunStarted"), 1)

		state, events = BossGymComedyRules.stepSquat(state, 0, state.standX, state.standZ)
		assert.equal(state.subPhase, "Squatting")
		assert.equal(state.repIndex, 1)
		assert.equal(state.platePairs, 1)
		assert.equal(state.repElapsed, 0)
		assert.equal(countEvents(events, "SquatLiftStarted"), 1)
		assert.equal(countEvents(events, "SquatRepStarted"), 1)

		local clip = BossGymComedyRules.SQUAT_CLIP_LENGTH_SEC
		local shockwaves = 0
		local finishers = 0
		for rep = 1, 5 do
			assert.equal(state.repIndex, rep)
			assert.equal(state.platePairs, rep)
			state, events = BossGymComedyRules.stepSquat(state, 0.899, state.standX, state.standZ)
			assert.equal(countEvents(events, "SquatShockwave"), 0)
			assert.equal(countEvents(events, "SquatFinisherSlam"), 0)
			state, events = BossGymComedyRules.stepSquat(state, 0.001, state.standX, state.standZ)
			if rep < 5 then
				assert.equal(countEvents(events, "SquatShockwave"), 1)
				assert.equal(countEvents(events, "SquatFinisherSlam"), 0)
				shockwaves += 1
			else
				assert.equal(countEvents(events, "SquatShockwave"), 0)
				assert.equal(countEvents(events, "SquatFinisherSlam"), 1)
				finishers += 1
			end
			state, events = BossGymComedyRules.stepSquat(state, clip - 0.900, state.standX, state.standZ)
			assert.equal(countEvents(events, "SquatShockwave"), 0)
			assert.equal(countEvents(events, "SquatFinisherSlam"), 0)
			if rep < 5 then
				assert.equal(countEvents(events, "SquatRepStarted"), 1)
			else
				assert.equal(state.subPhase, "Exhausted")
				assert.equal(countEvents(events, "SquatExhaustedStarted"), 1)
			end
		end
		assert.equal(shockwaves, 4)
		assert.equal(finishers, 1)
		assert.equal(state.shockwavesEmitted, 4)
		assert.truthy(state.finisherEmitted)

		state, events = BossGymComedyRules.stepSquat(state, 2.5, state.standX, state.standZ)
		assert.equal(state.subPhase, "Resolved_Completed")
		assert.truthy(state.resolved)
		assert.falsy(state.grantToppleDownReward)
		assert.equal(state.downDurationSec, 0)
		assert.equal(countEvents(events, "SquatCompleted"), 1)
		assert.truthy(BossGymComedyRules.isTerminal(state))
	end)

	t.test("configurable g03TotalReps finishes on the last configured rep", function()
		local config = BossGymComedyRules.resolveConfig({ g03TotalReps = 3 })
		assert.equal(config.g03TotalReps, 3)
		assert.equal(BossGymComedyRules.resolveConfig({ g03TotalReps = 9 }).g03TotalReps, 5)
		assert.equal(BossGymComedyRules.resolveConfig({ g03TotalReps = 0 }).g03TotalReps, 1)
		assert.equal(BossGymComedyRules.resolveConfig({ g03TotalReps = 0 / 0 }).g03TotalReps, 5)

		local state = enterSquatting(startSquat(config))
		assert.equal(state.totalReps, 3)
		local clip = BossGymComedyRules.SQUAT_CLIP_LENGTH_SEC
		local events: { string }
		state, events = BossGymComedyRules.stepSquat(state, clip * 2 + 0.90, state.standX, state.standZ)
		assert.equal(countEvents(events, "SquatShockwave"), 2)
		assert.equal(countEvents(events, "SquatFinisherSlam"), 1)
		assert.equal(state.repIndex, 3)
		assert.equal(state.platePairs, 3)
		assert.truthy(state.finisherEmitted)
	end)

	t.test("3x knockdown applies only in [0, 53/30) and mid-squat topple cancels remaining waves", function()
		local state = enterSquatting(startSquat())
		assert.truthy(BossGymComedyRules.isInSquatVulnerabilityWindow(state))
		assert.equal(BossGymComedyRules.getSquatKnockdownMultiplier(state), 3.0)
		assert.equal(BossGymComedyRules.computeSquatToppleThreshold(200), 150)
		assert.equal(BossGymComedyRules.computeSquatToppleThreshold(40), 50)
		assert.equal(state.legToppleThreshold, 150)

		local applied: number
		local toppled: boolean
		state, toppled, applied = BossGymComedyRules.applySquatKnockdownBuildup(state, 10)
		assert.falsy(toppled)
		assert.equal(applied, 30)
		assert.equal(state.legBuildup, 30)

		state = select(1, BossGymComedyRules.stepSquat(state, BossGymComedyRules.SQUAT_WINDOW_END_SEC, 0, 0))
		assert.falsy(BossGymComedyRules.isInSquatVulnerabilityWindow(state))
		assert.equal(BossGymComedyRules.getSquatKnockdownMultiplier(state), 1.0)
		state, toppled, applied = BossGymComedyRules.applySquatKnockdownBuildup(state, 10)
		assert.equal(applied, 10)
		assert.equal(state.legBuildup, 40)

		state = enterSquatting(startSquat())
		state = select(1, BossGymComedyRules.stepSquat(state, 0.40, state.standX, state.standZ))
		state, toppled, applied = BossGymComedyRules.applySquatKnockdownBuildup(state, 50)
		assert.truthy(toppled)
		assert.equal(applied, 150)
		assert.equal(state.subPhase, "ToppleFall")
		local again: boolean
		state, again, applied = BossGymComedyRules.applySquatKnockdownBuildup(state, 50)
		assert.falsy(again)
		assert.equal(applied, 0)

		local events: { string }
		state, events = BossGymComedyRules.stepSquat(state, 1.15, state.standX, state.standZ)
		assert.equal(state.subPhase, "Resolved_Toppled")
		assert.truthy(state.grantToppleDownReward)
		assert.equal(state.downDurationSec, 5.0)
		assert.equal(countEvents(events, "SquatToppleKnockdown"), 1)
		assert.equal(countEvents(events, "SquatShockwave"), 0)
		assert.equal(state.shockwavesEmitted, 0)
	end)

	t.test("Tail-break cancels Squatting and ToppleFall; G03 never uses the G02 tail multiplier", function()
		local squatting = enterSquatting(startSquat())
		assert.equal(BossGymComedyRules.getTailBreakMultiplier(squatting, false), 1.0)
		local cancelled: boolean
		squatting, cancelled = BossGymComedyRules.onSquatBossTailBroken(squatting)
		assert.truthy(cancelled)
		assert.equal(squatting.subPhase, "Cancelled_TailBroken")
		assert.falsy(squatting.grantToppleDownReward)

		local toppled = enterSquatting(startSquat())
		toppled = select(1, BossGymComedyRules.applySquatKnockdownBuildup(toppled, 50))
		assert.equal(toppled.subPhase, "ToppleFall")
		toppled, cancelled = BossGymComedyRules.onSquatBossTailBroken(toppled)
		assert.truthy(cancelled)
		assert.equal(toppled.subPhase, "Cancelled_TailBroken")
		assert.falsy(toppled.grantToppleDownReward)
		assert.equal(toppled.downDurationSec, 0)
		toppled = select(1, BossGymComedyRules.stepSquat(toppled, 2.0, 0, 0))
		assert.equal(toppled.subPhase, "Cancelled_TailBroken")

		local aborted = BossGymComedyRules.cancelSquat(startSquat())
		assert.equal(aborted.subPhase, "Cancelled_Aborted")
		assert.truthy(BossGymComedyRules.isTerminal(aborted))
	end)

	t.test("G03 sanitizes NaN/Inf/negative dt and knockdown, and ignores hits outside Squatting", function()
		local drop = startSquat()
		local toppled: boolean
		local applied: number
		drop, toppled, applied = BossGymComedyRules.applySquatKnockdownBuildup(drop, 50)
		assert.falsy(toppled)
		assert.equal(applied, 0)

		local state = enterSquatting(startSquat())
		state, toppled, applied = BossGymComedyRules.applySquatKnockdownBuildup(state, 0)
		assert.falsy(toppled)
		state, toppled, applied = BossGymComedyRules.applySquatKnockdownBuildup(state, -4)
		assert.equal(applied, 0)
		state, toppled, applied = BossGymComedyRules.applySquatKnockdownBuildup(state, 0 / 0)
		assert.equal(state.legBuildup, 0)
		state, toppled, applied = BossGymComedyRules.applySquatKnockdownBuildup(state, math.huge)
		assert.equal(state.legBuildup, 0)

		local events: { string }
		state, events = BossGymComedyRules.stepSquat(state, 0 / 0, state.standX, state.standZ)
		assert.equal(state.subPhase, "Squatting")
		assert.equal(#events, 0)
		state, events = BossGymComedyRules.stepSquat(state, -2, state.standX, state.standZ)
		assert.equal(state.repElapsed, 0)
	end)

	t.test("BossClipTimingConfig exposes OverheadSquat looped and FallBack non-looped", function()
		local squat = BossClipTimingConfig.get("Boss_Gym_Exercise_OverheadSquat")
		assert.truthy(squat ~= nil)
		assert.near((squat :: any).lengthSec, 1.867)
		assert.truthy((squat :: any).looped)
		assert.equal((squat :: any).hitStartSec, nil)

		local fallback = BossClipTimingConfig.get("Boss_Gym_Defeat_FallBack")
		assert.truthy(fallback ~= nil)
		assert.near((fallback :: any).lengthSec, 1.967)
		assert.falsy((fallback :: any).looped)
		assert.near(BossGymComedyRules.SQUAT_CLIP_LENGTH_SEC, 56 / 30)
		assert.near(BossGymComedyRules.SQUAT_BOTTOM_SEC, 27 / 30)
		assert.near(BossGymComedyRules.SQUAT_WINDOW_END_SEC, 53 / 30)
		assert.near(BossGymComedyRules.FALLBACK_CLIP_LENGTH_SEC, 59 / 30)
		assert.equal(BossGymComedyRules.FALLBACK_BLEND_OUT_SEC, 1.15)
	end)

	local function shakerCtx(overrides: { [string]: any }?): BossGymComedyRules.ShakerPlacementContext
		local ctx: any = {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossScale = 1.30,
			monsterId = 113,
			doorways = {
				{ x = 0, z = 75, widthStuds = 16 },
				{ x = -75, z = 0, widthStuds = 16 },
				{ x = 75, z = 0, widthStuds = 16 },
			},
			forbiddenCircles = {},
			baseAngleRad = 0,
		}
		if overrides ~= nil then
			for key, value in overrides do
				ctx[key] = value
			end
		end
		return ctx
	end

	local function mustShaker(ctx: BossGymComedyRules.ShakerPlacementContext): BossGymComedyRules.ShakerPlacement
		local placement = BossGymComedyRules.resolveShakerPlacement(ctx)
		if placement == nil then
			error("expected shaker placement", 2)
		end
		return placement
	end

	local function startProtein(
		scaledHp: number?,
		config: BossGymComedyRules.ComedyConfig?
	): BossGymComedyRules.ProteinState
		local placement = mustShaker(shakerCtx())
		return BossGymComedyRules.createProteinState(11, placement, scaledHp or 980000, 12, config)
	end

	local function enterDrinking(state: BossGymComedyRules.ProteinState): BossGymComedyRules.ProteinState
		state = select(1, BossGymComedyRules.stepProtein(state, 1.20, 0, 0))
		return select(1, BossGymComedyRules.stepProtein(state, 0, state.standX, state.standZ))
	end

	t.test("shaker scale, rest Y, and per-rig grip spec honor TASK-284 constants", function()
		assert.equal(BossGymComedyRules.computeShakerScale(1.30, 113), 1.29)
		assert.equal(BossGymComedyRules.computeShakerScale(0.85, 115), 0.92)
		assert.equal(BossGymComedyRules.computeShakerScale(1.30, nil), 1.29)
		assert.equal(BossGymComedyRules.computeShakerScale(0.85, nil), 0.92)
		assert.equal(BossGymComedyRules.computeShakerScale(0 / 0, nil), 1.04)
		assert.equal(BossGymComedyRules.SHAKER_REST_OFFSET_Y, 2.20)
		assert.equal(BossGymComedyRules.SHAKER_DIST_RATIO, 51 / 75)
		assert.equal(BossGymComedyRules.SHAKER_STAND_OFFSET_STUDS, 10)
		assert.near(BossGymComedyRules.computeShakerRestY(0, 1.29), 2.20 * 1.29)
		assert.near(BossGymComedyRules.computeShakerRestY(4, 0.92), 4 + 2.20 * 0.92)
		assert.near(BossGymComedyRules.computeShakerRestY(0 / 0, 0 / 0), 2.20)
		assert.near(BossGymComedyRules.computeShakerRestY(1, -2), 2.20 + 1)

		local b13 = BossGymComedyRules.getShakerGripSpec(113)
		assert.equal(b13.posX, 0)
		assert.equal(b13.posY, 0.17)
		assert.equal(b13.posZ, 0.69)
		assert.equal(b13.rotXDeg, -25.85)
		assert.equal(b13.rotYDeg, 57.83)
		assert.equal(b13.rotZDeg, 57.40)
		assert.falsy(b13.isOverride)
		local b15 = BossGymComedyRules.getShakerGripSpec(115)
		assert.equal(b15.posY, 0.19)
		assert.equal(b15.posZ, 1.36)
		assert.equal(b15.rotXDeg, -31.10)
		assert.equal(b15.rotYDeg, 62.22)
		assert.equal(b15.rotZDeg, 63.14)
		assert.truthy(b15.isOverride)
		assert.falsy(BossGymComedyRules.getShakerGripSpec(nil).isOverride)
	end)

	t.test("shaker placement solver honors wall clearance, doorways, braziers, and all-blocked nil", function()
		local b13 = mustShaker(shakerCtx({ monsterId = 113, bossScale = 1.30 }))
		assert.equal(b13.shakerScale, 1.29)
		assert.equal(b13.standOffsetStuds, 10)
		assert.near(dist(b13.shakerX, b13.shakerZ, 0, 0), 51, 1e-6)
		assert.near(dist(b13.standX, b13.standZ, 0, 0), 41, 1e-6)
		assert.near(b13.bossFaceX, -((0 - b13.shakerX) / 51), 1e-5)
		assert.truthy(dist(b13.shakerX, b13.shakerZ, 75, 0) >= 16)
		assert.truthy(dist(b13.standX, b13.standZ, 75, 0) >= 16)

		local b15 = mustShaker(shakerCtx({ monsterId = 115, bossScale = 0.85 }))
		assert.equal(b15.shakerScale, 0.92)

		assert.equal(BossGymComedyRules.resolveShakerPlacement(shakerCtx({ arenaRadius = 10 })), nil)
		assert.equal(BossGymComedyRules.resolveShakerPlacement(shakerCtx({ arenaRadius = 0 / 0 })), nil)

		local blockedDoor = BossGymComedyRules.resolveShakerPlacement(shakerCtx({
			doorways = {
				{ x = 51, z = 0, widthStuds = 200 },
			},
		}))
		assert.equal(blockedDoor, nil)

		local braziers = {
			{ x = 37.5, z = 0, radius = 12 },
			{ x = -18.75, z = 32.475, radius = 12 },
			{ x = -18.75, z = -32.475, radius = 12 },
		}
		local aroundBraziers = mustShaker(shakerCtx({ forbiddenCircles = braziers }))
		for _, brazier in braziers do
			assert.truthy(dist(aroundBraziers.shakerX, aroundBraziers.shakerZ, brazier.x, brazier.z) >= 22)
			assert.truthy(dist(aroundBraziers.standX, aroundBraziers.standZ, brazier.x, brazier.z) >= 22)
		end

		local coverAll = {}
		for i = 0, 15 do
			local angle = i * (math.pi * 2 / 16)
			table.insert(coverAll, {
				x = math.cos(angle) * 51,
				z = math.sin(angle) * 51,
				radius = 20,
			})
		end
		assert.equal(BossGymComedyRules.resolveShakerPlacement(shakerCtx({ forbiddenCircles = coverAll })), nil)
	end)

	t.test("frozen DPS interrupt threshold scales once with party HP and floors at 100", function()
		assert.equal(BossGymComedyRules.computeProteinInterruptThreshold(0 / 0), 100)
		assert.equal(BossGymComedyRules.computeProteinInterruptThreshold(0), 100)
		assert.equal(BossGymComedyRules.computeProteinInterruptThreshold(-10), 100)
		assert.equal(BossGymComedyRules.computeProteinInterruptThreshold(1000), 100)

		local soloHp = 980000
		local partyHp = soloHp * 3.2
		local solo = BossGymComedyRules.computeProteinInterruptThreshold(soloHp)
		local party = BossGymComedyRules.computeProteinInterruptThreshold(partyHp)
		assert.equal(solo, math.ceil((soloHp / 55) * 3))
		assert.equal(party, math.ceil((partyHp / 55) * 3))
		assert.truthy(party ~= math.ceil(solo * 3.2))

		local inflated = BossGymComedyRules.computeProteinInterruptThreshold(soloHp)
		assert.equal(inflated, solo)

		local state = startProtein(partyHp)
		assert.equal(state.interruptThreshold, party)
		local frozen = state.interruptThreshold
		state = enterDrinking(state)
		local interrupted: boolean
		local applied: number
		state, interrupted, applied = BossGymComedyRules.applyProteinDamage(state, 10)
		assert.falsy(interrupted)
		assert.equal(applied, 10)
		assert.equal(state.interruptThreshold, frozen)
		assert.equal(state.damageDealt, 10)
	end)

	t.test("G01 drink completion walks Spotted -> Run -> Drink 4-0 -> TossAndFlex -> Enraged", function()
		assert.equal(BossGymComedyRules.computeProteinLiquidStage(0, 5), 4)
		assert.equal(BossGymComedyRules.computeProteinLiquidStage(1.249, 5), 4)
		assert.equal(BossGymComedyRules.computeProteinLiquidStage(1.25, 5), 3)
		assert.equal(BossGymComedyRules.computeProteinLiquidStage(2.5, 5), 2)
		assert.equal(BossGymComedyRules.computeProteinLiquidStage(3.75, 5), 1)
		assert.equal(BossGymComedyRules.computeProteinLiquidStage(5, 5), 0)
		assert.equal(BossGymComedyRules.computeProteinLiquidStage(1, 0), 0)
		assert.equal(BossGymComedyRules.computeProteinLiquidStage(1, 0 / 0), 0)

		local state = startProtein()
		assert.equal(state.subPhase, "Spotted")
		assert.equal(state.liquidStage, 4)
		local events: { string }
		state, events = BossGymComedyRules.stepProtein(state, 1.20, 0, 0)
		assert.equal(state.subPhase, "RunningToShaker")
		assert.equal(countEvents(events, "ProteinRunStarted"), 1)

		local chaseHit: boolean
		local applied: number
		state, chaseHit, applied = BossGymComedyRules.applyProteinDamage(state, 999999)
		assert.falsy(chaseHit)
		assert.equal(applied, 0)
		assert.equal(state.damageDealt, 0)

		state, events = BossGymComedyRules.stepProtein(state, 0, state.standX, state.standZ)
		assert.equal(state.subPhase, "Drinking")
		assert.equal(state.liquidStage, 4)
		assert.equal(countEvents(events, "ProteinDrinkStarted"), 1)

		state, events = BossGymComedyRules.stepProtein(state, 0.64, state.standX, state.standZ)
		assert.equal(countEvents(events, "ProteinGulpBeat"), 0)
		state, events = BossGymComedyRules.stepProtein(state, 0.01, state.standX, state.standZ)
		assert.equal(countEvents(events, "ProteinGulpBeat"), 1)
		state, events = BossGymComedyRules.stepProtein(state, 0.45, state.standX, state.standZ)
		assert.equal(countEvents(events, "ProteinGulpBeat"), 1)

		state, events = BossGymComedyRules.stepProtein(state, 0.15, state.standX, state.standZ)
		assert.equal(state.liquidStage, 3)
		assert.equal(countEvents(events, "ProteinLiquidDrained"), 1)

		state, events = BossGymComedyRules.stepProtein(state, 3.75, state.standX, state.standZ)
		assert.equal(state.subPhase, "TossAndFlex")
		assert.equal(state.liquidStage, 0)
		assert.equal(countEvents(events, "ProteinDrinkCompleted"), 1)
		assert.truthy(state.gulpBeatCount >= 6)

		state, events = BossGymComedyRules.stepProtein(state, 31 / 30 - 0.001, state.standX, state.standZ)
		assert.equal(countEvents(events, "ProteinBottleTossed"), 0)
		assert.falsy(state.tossReleased)
		state, events = BossGymComedyRules.stepProtein(state, 0.001, state.standX, state.standZ)
		assert.equal(countEvents(events, "ProteinBottleTossed"), 1)
		assert.truthy(state.tossReleased)
		state, events = BossGymComedyRules.stepProtein(state, 0.2, state.standX, state.standZ)
		assert.equal(countEvents(events, "ProteinBottleTossed"), 0)

		state, events = BossGymComedyRules.stepProtein(state, 1.65, state.standX, state.standZ)
		assert.equal(state.subPhase, "Resolved_Enraged")
		assert.truthy(state.resolved)
		assert.truthy(state.grantProteinRageBuff)
		assert.equal(state.rageDurationSec, 8.0)
		assert.equal(state.rageExhaustedSec, 2.0)
		assert.falsy(state.grantInterruptDownReward)
		assert.equal(countEvents(events, "ProteinRageGranted"), 1)
		assert.truthy(BossGymComedyRules.isTerminal(state))
	end)

	t.test("G01 mid-chug interrupt spit-takes then grants 5s knockdown", function()
		local state = enterDrinking(startProtein(980000))
		assert.equal(state.subPhase, "Drinking")
		local threshold = state.interruptThreshold
		local interrupted: boolean
		local applied: number
		state, interrupted, applied = BossGymComedyRules.applyProteinDamage(state, threshold - 1)
		assert.falsy(interrupted)
		assert.equal(state.damageDealt, threshold - 1)
		state, interrupted, applied = BossGymComedyRules.applyProteinDamage(state, 1)
		assert.truthy(interrupted)
		assert.equal(applied, 1)
		assert.equal(state.subPhase, "SpitTake")
		state, interrupted, applied = BossGymComedyRules.applyProteinDamage(state, 50)
		assert.falsy(interrupted)
		assert.equal(applied, 0)

		local events: { string }
		state, events = BossGymComedyRules.stepProtein(state, 0.65, state.standX, state.standZ)
		assert.equal(state.subPhase, "Resolved_Interrupted")
		assert.truthy(state.grantInterruptDownReward)
		assert.equal(state.downDurationSec, 5.0)
		assert.falsy(state.grantProteinRageBuff)
		assert.equal(countEvents(events, "ProteinInterruptKnockdown"), 1)
	end)

	t.test("ProteinBuffState rage/exhausted and enrage-overlap speed cap at 1.45x", function()
		local buff = BossGymComedyRules.createProteinBuffState()
		assert.equal(buff.phase, "Rage")
		assert.equal(buff.remainingSec, 8.0)
		assert.equal(buff.exhaustedSec, 2.0)
		assert.equal(buff.damageMult, 1.40)
		assert.equal(buff.speedMult, 1.30)

		local idle = BossGymComedyRules.resolveProteinCombatModifiers(1.2, 1.3, false, buff)
		assert.near(idle.damageMult, 1.40)
		assert.near(idle.speedMult, 1.30)
		assert.truthy(idle.isRageActive)
		assert.falsy(idle.isExhausted)

		local overlap = BossGymComedyRules.resolveProteinCombatModifiers(1.25, 1.40, true, buff)
		assert.near(overlap.damageMult, 1.40 * 1.40)
		assert.near(overlap.speedMult, 1.45)
		assert.truthy(overlap.isRageActive)

		local events: { string }
		buff, events = BossGymComedyRules.stepProteinBuff(buff, 8.0)
		assert.equal(buff.phase, "Exhausted")
		assert.equal(buff.remainingSec, 2.0)
		assert.equal(countEvents(events, "ProteinExhaustedStarted"), 1)
		local tired = BossGymComedyRules.resolveProteinCombatModifiers(1.25, 1.40, true, buff)
		assert.near(tired.damageMult, 1.40)
		assert.near(tired.speedMult, 1.25)
		assert.falsy(tired.isRageActive)
		assert.truthy(tired.isExhausted)

		buff, events = BossGymComedyRules.stepProteinBuff(buff, 2.0)
		assert.equal(buff.phase, "Ended")
		assert.equal(countEvents(events, "ProteinBuffEnded"), 1)

		local skip = BossGymComedyRules.createProteinBuffState()
		skip, events = BossGymComedyRules.stepProteinBuff(skip, 10.0)
		assert.equal(skip.phase, "Ended")
		assert.equal(events[1], "ProteinExhaustedStarted")
		assert.equal(events[2], "ProteinBuffEnded")

		local frozen = BossGymComedyRules.createProteinBuffState()
		frozen, events = BossGymComedyRules.stepProteinBuff(frozen, 0 / 0)
		assert.equal(frozen.phase, "Rage")
		assert.equal(#events, 0)
		frozen, events = BossGymComedyRules.stepProteinBuff(frozen, -1)
		assert.equal(frozen.remainingSec, 8.0)
	end)

	t.test("Tail-break cancels Drinking, SpitTake, and TossAndFlex without rewards", function()
		local drinking = enterDrinking(startProtein())
		local cancelled: boolean
		drinking, cancelled = BossGymComedyRules.onProteinBossTailBroken(drinking)
		assert.truthy(cancelled)
		assert.equal(drinking.subPhase, "Cancelled_TailBroken")
		assert.falsy(drinking.grantInterruptDownReward)
		assert.falsy(drinking.grantProteinRageBuff)

		local spit = enterDrinking(startProtein())
		spit = select(1, BossGymComedyRules.applyProteinDamage(spit, spit.interruptThreshold))
		assert.equal(spit.subPhase, "SpitTake")
		spit, cancelled = BossGymComedyRules.onProteinBossTailBroken(spit)
		assert.truthy(cancelled)
		assert.equal(spit.subPhase, "Cancelled_TailBroken")
		assert.falsy(spit.grantInterruptDownReward)
		spit = select(1, BossGymComedyRules.stepProtein(spit, 1.20, 0, 0))
		assert.equal(spit.subPhase, "Cancelled_TailBroken")

		local toss = enterDrinking(startProtein())
		toss = select(1, BossGymComedyRules.stepProtein(toss, 5.0, toss.standX, toss.standZ))
		assert.equal(toss.subPhase, "TossAndFlex")
		toss, cancelled = BossGymComedyRules.onProteinBossTailBroken(toss)
		assert.truthy(cancelled)
		assert.equal(toss.subPhase, "Cancelled_TailBroken")
		assert.falsy(toss.grantProteinRageBuff)
		assert.equal(toss.downDurationSec, 0)

		local aborted = BossGymComedyRules.cancelProtein(startProtein())
		assert.equal(aborted.subPhase, "Cancelled_Aborted")
		assert.truthy(BossGymComedyRules.isTerminal(aborted))
	end)

	t.test("G01 sanitizes NaN/Inf/negative damage and dt", function()
		local spotted = startProtein()
		local interrupted: boolean
		local applied: number
		spotted, interrupted, applied = BossGymComedyRules.applyProteinDamage(spotted, 50)
		assert.falsy(interrupted)
		assert.equal(applied, 0)

		local state = enterDrinking(startProtein())
		state, interrupted, applied = BossGymComedyRules.applyProteinDamage(state, 0)
		assert.equal(applied, 0)
		state, interrupted, applied = BossGymComedyRules.applyProteinDamage(state, -4)
		assert.equal(applied, 0)
		state, interrupted, applied = BossGymComedyRules.applyProteinDamage(state, 0 / 0)
		assert.equal(state.damageDealt, 0)
		state, interrupted, applied = BossGymComedyRules.applyProteinDamage(state, math.huge)
		assert.equal(state.damageDealt, 0)

		local events: { string }
		state, events = BossGymComedyRules.stepProtein(state, 0 / 0, state.standX, state.standZ)
		assert.equal(state.subPhase, "Drinking")
		assert.equal(#events, 0)
		state, events = BossGymComedyRules.stepProtein(state, -2, state.standX, state.standZ)
		assert.equal(state.subPhaseElapsed, 0)

		local defaults = BossGymComedyRules.resolveConfig({ g01DrinkDurationSec = 0 / 0, g01RageDamageMult = 1.5 })
		assert.equal(defaults.g01DrinkDurationSec, 5.0)
		assert.equal(defaults.g01RageDamageMult, 1.5)
	end)

	t.test("BossClipTimingConfig exposes measured Boss_Gym_Comedy_ProteinDrink", function()
		local clip = BossClipTimingConfig.get("Boss_Gym_Comedy_ProteinDrink")
		assert.truthy(clip ~= nil)
		assert.near((clip :: any).lengthSec, 1.800)
		assert.truthy((clip :: any).looped)
		assert.equal((clip :: any).hitStartSec, nil)
		assert.near(BossGymComedyRules.PROTEIN_DRINK_CLIP_LENGTH_SEC, 1.8)
		assert.deepEqual(BossGymComedyRules.PROTEIN_GULP_BEATS_SEC, { 0.65, 1.10 })
		assert.near(BossGymComedyRules.PROTEIN_THROW_RELEASE_SEC, 31 / 30)
		local toss = BossClipTimingConfig.get("Boss_Common_Throw_Dumbbell")
		assert.truthy(toss ~= nil)
		assert.near((toss :: any).hitStartSec, 1.033)
	end)

	local function kettlebellCtx(overrides: { [string]: any }?): BossGymComedyRules.KettlebellPlacementContext
		local ctx: any = {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossScale = 1.30,
			monsterId = 113,
			doorways = {
				{ x = 0, z = 75, widthStuds = 16 },
				{ x = -75, z = 0, widthStuds = 16 },
				{ x = 75, z = 0, widthStuds = 16 },
			},
			forbiddenCircles = {},
			baseAngleRad = 0,
		}
		if overrides ~= nil then
			for key, value in overrides do
				ctx[key] = value
			end
		end
		return ctx
	end

	local function mustKettlebell(
		ctx: BossGymComedyRules.KettlebellPlacementContext
	): BossGymComedyRules.KettlebellPlacement
		local placement = BossGymComedyRules.resolveKettlebellPlacement(ctx)
		if placement == nil then
			error("expected kettlebell placement", 2)
		end
		return placement
	end

	local function startKettlebell(
		monsterId: number?,
		scaledHp: number?,
		config: BossGymComedyRules.ComedyConfig?
	): BossGymComedyRules.KettlebellState
		local id = monsterId or 113
		local scale = if id == 115 then 0.85 else 1.30
		local placement = mustKettlebell(kettlebellCtx({ monsterId = id, bossScale = scale }))
		return BossGymComedyRules.createKettlebellState(13, placement, 0, 0, 75, id, scaledHp or 980000, 12, config)
	end

	local function enterSwinging(state: BossGymComedyRules.KettlebellState): BossGymComedyRules.KettlebellState
		state = select(1, BossGymComedyRules.stepKettlebell(state, 1.20, 0, 0, nil, nil))
		return select(1, BossGymComedyRules.stepKettlebell(state, 0.05, state.standX, state.standZ, nil, nil))
	end

	t.test("kettlebell scale, rest Y, release offsets, and swing speed honor TASK-288 constants", function()
		assert.equal(BossGymComedyRules.computeKettlebellScale(1.30, 113), 1.30)
		assert.equal(BossGymComedyRules.computeKettlebellScale(0.85, 115), 0.85)
		assert.equal(BossGymComedyRules.computeKettlebellScale(nil, 113), 1.30)
		assert.equal(BossGymComedyRules.computeKettlebellScale(nil, 115), 0.85)
		assert.equal(BossGymComedyRules.computeKettlebellScale(0 / 0, nil), 1.0)
		assert.equal(BossGymComedyRules.computeKettlebellScale(9, nil), 2.5)
		assert.equal(BossGymComedyRules.computeKettlebellScale(0.1, nil), 0.5)
		assert.equal(BossGymComedyRules.KETTLEBELL_REST_OFFSET_Y, 0.81)
		assert.equal(BossGymComedyRules.KETTLEBELL_BODY_RADIUS_STUDS, 1.40)
		assert.equal(BossGymComedyRules.KETTLEBELL_DIST_RATIO, 40 / 75)
		assert.equal(BossGymComedyRules.KETTLEBELL_STAND_OFFSET_STUDS, 10)
		assert.near(BossGymComedyRules.computeKettlebellRestY(0, 1.30), 0.81 * 1.30)
		assert.near(BossGymComedyRules.computeKettlebellRestY(4, 0.85), 4 + 0.81 * 0.85)
		assert.near(BossGymComedyRules.computeKettlebellRestY(0 / 0, 0 / 0), 0.81)

		local b13 = BossGymComedyRules.getKettlebellReleaseOffset(113)
		assert.equal(b13.right, 0.96723)
		assert.equal(b13.height, 3.87972)
		assert.equal(b13.forward, 7.35286)
		local b15 = BossGymComedyRules.getKettlebellReleaseOffset(115)
		assert.equal(b15.right, 0.63055)
		assert.equal(b15.height, 4.47154)
		assert.equal(b15.forward, 7.12450)
		local fallback = BossGymComedyRules.getKettlebellReleaseOffset(nil)
		assert.equal(fallback.right, 0.80)
		assert.equal(fallback.height, 4.18)
		assert.equal(fallback.forward, 7.24)

		assert.near(BossGymComedyRules.computeKettlebellSwingSpeed(1, 3), 1.00)
		assert.near(BossGymComedyRules.computeKettlebellSwingSpeed(2, 3), 1.25)
		assert.near(BossGymComedyRules.computeKettlebellSwingSpeed(3, 3), 1.50)
		assert.near(BossGymComedyRules.computeKettlebellSwingSpeed(0 / 0, 0 / 0), 1.00)
		assert.near(BossGymComedyRules.KETTLEBELL_SWING_CLIP_LENGTH_SEC, 59 / 30)
		assert.near(BossGymComedyRules.KETTLEBELL_SWING_RELEASE_SEC, 11 / 30)
	end)

	t.test("kettlebell placement solver honors wall clearance, doorways, braziers, and all-blocked nil", function()
		local b13 = mustKettlebell(kettlebellCtx({ monsterId = 113, bossScale = 1.30 }))
		assert.equal(b13.kettlebellScale, 1.30)
		assert.equal(b13.standOffsetStuds, 10)
		assert.near(dist(b13.kettlebellX, b13.kettlebellZ, 0, 0), 40, 1e-6)
		assert.near(dist(b13.standX, b13.standZ, 0, 0), 30, 1e-6)
		assert.truthy(dist(b13.kettlebellX, b13.kettlebellZ, 0, 0) <= 75 - 12)
		assert.truthy(dist(b13.standX, b13.standZ, 75, 0) >= 16)

		local b15 = mustKettlebell(kettlebellCtx({ monsterId = 115, bossScale = 0.85 }))
		assert.equal(b15.kettlebellScale, 0.85)

		assert.equal(BossGymComedyRules.resolveKettlebellPlacement(kettlebellCtx({ arenaRadius = 10 })), nil)
		assert.equal(BossGymComedyRules.resolveKettlebellPlacement(kettlebellCtx({ arenaRadius = 0 / 0 })), nil)

		local blockedDoor = BossGymComedyRules.resolveKettlebellPlacement(kettlebellCtx({
			doorways = {
				{ x = 40, z = 0, widthStuds = 200 },
			},
		}))
		assert.equal(blockedDoor, nil)

		local braziers = {
			{ x = 37.5, z = 0, radius = 12 },
			{ x = -18.75, z = 32.475, radius = 12 },
			{ x = -18.75, z = -32.475, radius = 12 },
		}
		local aroundBraziers = mustKettlebell(kettlebellCtx({ forbiddenCircles = braziers }))
		for _, brazier in braziers do
			assert.truthy(dist(aroundBraziers.kettlebellX, aroundBraziers.kettlebellZ, brazier.x, brazier.z) >= 22)
			assert.truthy(dist(aroundBraziers.standX, aroundBraziers.standZ, brazier.x, brazier.z) >= 22)
		end

		local coverAll = {}
		for i = 0, 15 do
			local angle = i * (math.pi * 2 / 16)
			table.insert(coverAll, {
				x = math.cos(angle) * 40,
				z = math.sin(angle) * 40,
				radius = 20,
			})
		end
		assert.equal(BossGymComedyRules.resolveKettlebellPlacement(kettlebellCtx({ forbiddenCircles = coverAll })), nil)
	end)

	t.test("ray-circle trajectory, inward bounce, and swept-segment hits prevent tunneling", function()
		local traj = BossGymComedyRules.computeKettlebellTrajectory(0, 0, 75, 0, 0, 1, 0, 1.30, 113, nil)
		assert.near(traj.dirX, 1, 1e-6)
		assert.near(traj.dirZ, 0, 1e-6)
		assert.truthy(traj.flightDist >= 6)
		assert.near(dist(traj.impactX, traj.impactZ, 0, 0), 75 - math.max(4.0, 1.40 * 1.30 + 2.0), 1e-4)
		assert.truthy(traj.flightDurationSec >= 0.35 and traj.flightDurationSec <= 1.40)
		assert.truthy(traj.lineHalfWidth >= 3.5)
		local bounceInward = (0 - traj.impactX) * (traj.bounceX - traj.impactX)
			+ (0 - traj.impactZ) * (traj.bounceZ - traj.impactZ)
		assert.truthy(bounceInward > 0)
		assert.truthy(traj.bounceDist >= 16 and traj.bounceDist <= 28)
		assert.equal(traj.bounceDurationSec, 0.60)

		local degenerate = BossGymComedyRules.computeKettlebellTrajectory(0, 0, 75, 0, 0, 0, 0, 1.30, 113, nil)
		assert.near(degenerate.dirX, 0, 1e-6)
		assert.near(degenerate.dirZ, -1, 1e-6)

		assert.truthy(BossGymComedyRules.isPointHitByKettlebellSweep(0, 0, 10, 0, 5, 0, 0.5))
		assert.truthy(BossGymComedyRules.isPointHitByKettlebellSweep(-20, 0, 20, 0, 0, 0.2, 0.5))
		assert.falsy(BossGymComedyRules.isPointHitByKettlebellSweep(0, 0, 10, 0, 5, 3, 0.5))
		assert.truthy(BossGymComedyRules.isPointHitByKettlebellSweep(2, 2, 2, 2, 2.1, 2, 0.2))
		assert.falsy(BossGymComedyRules.isPointHitByKettlebellSweep(0, 0, 1, 0, 0, 0, 0))
		assert.falsy(BossGymComedyRules.isPointHitByKettlebellSweep(0 / 0, 0, 1, 0, 0, 0, 1))
	end)

	t.test("frozen off-balance counter threshold scales once with party HP and floors at 80", function()
		assert.equal(BossGymComedyRules.computeKettlebellCounterThreshold(0 / 0), 80)
		assert.equal(BossGymComedyRules.computeKettlebellCounterThreshold(0), 80)
		assert.equal(BossGymComedyRules.computeKettlebellCounterThreshold(-10), 80)
		assert.equal(BossGymComedyRules.computeKettlebellCounterThreshold(1000), 80)

		local soloHp = 980000
		local partyHp = soloHp * 3.2
		local solo = BossGymComedyRules.computeKettlebellCounterThreshold(soloHp)
		local party = BossGymComedyRules.computeKettlebellCounterThreshold(partyHp)
		assert.equal(solo, math.ceil((soloHp / 55) * 1.6))
		assert.equal(party, math.ceil((partyHp / 55) * 1.6))
		assert.truthy(party ~= math.ceil(solo * 3.2))

		local state = startKettlebell(113, partyHp)
		assert.equal(state.counterThreshold, party)
	end)

	t.test(
		"G04 recovery walks Drop -> Run -> 3 accelerating swings -> slip at 11/30 -> OffBalance -> Recovered",
		function()
			local state = startKettlebell(113)
			local events: { string }
			state, events = BossGymComedyRules.stepKettlebell(state, 1.20, 0, 0, 20, 0)
			assert.equal(state.subPhase, "RunningToKettlebell")
			assert.equal(countEvents(events, "KettlebellRunStarted"), 1)

			state, events = BossGymComedyRules.stepKettlebell(state, 0.05, state.standX, state.standZ, 20, 0)
			assert.equal(state.subPhase, "Swinging")
			assert.equal(state.swingIndex, 1)
			assert.near(state.swingSpeedMult, 1.00)
			assert.equal(countEvents(events, "KettlebellPickupStarted"), 1)
			assert.equal(countEvents(events, "KettlebellSwingStarted"), 1)

			local clip = BossGymComedyRules.KETTLEBELL_SWING_CLIP_LENGTH_SEC
			state, events = BossGymComedyRules.stepKettlebell(state, clip / 1.00, state.standX, state.standZ, 20, 0)
			assert.equal(state.swingIndex, 2)
			assert.near(state.swingSpeedMult, 1.25)
			assert.equal(countEvents(events, "KettlebellSwingStarted"), 1)
			assert.falsy(state.aimLocked)

			state, events = BossGymComedyRules.stepKettlebell(state, clip / 1.25, state.standX, state.standZ, 20, 0)
			assert.equal(state.swingIndex, 3)
			assert.near(state.swingSpeedMult, 1.50)
			assert.truthy(state.aimLocked)
			assert.equal(countEvents(events, "KettlebellAimLocked"), 1)
			assert.truthy(state.trajectory ~= nil)

			local releaseReal = BossGymComedyRules.KETTLEBELL_SWING_RELEASE_SEC / 1.50
			state, events = BossGymComedyRules.stepKettlebell(state, releaseReal, state.standX, state.standZ, 20, 0)
			assert.equal(state.subPhase, "SlipRecoil")
			assert.equal(state.projectilePhase, "Flying")
			assert.equal(countEvents(events, "KettlebellSlipLaunched"), 1)
			local flying = BossGymComedyRules.sampleKettlebellProjectile(state)
			assert.equal(flying.phase, "Flying")
			assert.truthy(flying.activeHazard)

			state, events = BossGymComedyRules.stepKettlebell(state, 0.70, state.standX, state.standZ, 20, 0)
			assert.equal(state.subPhase, "OffBalance")
			assert.equal(countEvents(events, "KettlebellOffBalanceStarted"), 1)
			assert.truthy(
				state.projectilePhase == "Bouncing"
					or state.projectilePhase == "Landed"
					or state.projectilePhase == "Flying"
			)

			local landGuard = 0
			while state.projectilePhase ~= "Landed" and landGuard < 40 do
				state, events = BossGymComedyRules.stepKettlebell(state, 0.05, state.standX, state.standZ, 20, 0)
				landGuard += 1
			end
			assert.equal(state.projectilePhase, "Landed")
			local landed = BossGymComedyRules.sampleKettlebellProjectile(state)
			assert.equal(landed.phase, "Landed")
			assert.falsy(landed.activeHazard)

			state, events = BossGymComedyRules.stepKettlebell(state, 3.80, state.standX, state.standZ, 20, 0)
			assert.equal(state.subPhase, "Resolved_Recovered")
			assert.truthy(state.resolved)
			assert.falsy(state.grantToppleDownReward)
			assert.equal(state.downDurationSec, 0)
			assert.equal(countEvents(events, "KettlebellRecovered"), 1)
			assert.truthy(BossGymComedyRules.isTerminal(state))
		end
	)

	t.test("G04 off-balance counter-topple cancels remaining flight and grants 5.0s down", function()
		local state = enterSwinging(startKettlebell(115, 980000 * 3.2))
		local clip = BossGymComedyRules.KETTLEBELL_SWING_CLIP_LENGTH_SEC
		state = select(1, BossGymComedyRules.stepKettlebell(state, clip / 1.00, state.standX, state.standZ, -20, 0))
		state = select(1, BossGymComedyRules.stepKettlebell(state, clip / 1.25, state.standX, state.standZ, -20, 0))
		state = select(
			1,
			BossGymComedyRules.stepKettlebell(
				state,
				BossGymComedyRules.KETTLEBELL_SWING_RELEASE_SEC / 1.50,
				state.standX,
				state.standZ,
				-20,
				0
			)
		)
		assert.equal(state.subPhase, "SlipRecoil")
		assert.equal(state.projectilePhase, "Flying")

		local swingingHit: boolean
		local applied: number
		local beforeSlip = enterSwinging(startKettlebell(115))
		beforeSlip, swingingHit, applied = BossGymComedyRules.applyKettlebellCounterDamage(beforeSlip, 500)
		assert.falsy(swingingHit)
		assert.equal(applied, 0)

		local toppled: boolean
		state, toppled, applied = BossGymComedyRules.applyKettlebellCounterDamage(state, state.counterThreshold)
		assert.truthy(toppled)
		assert.equal(applied, state.counterThreshold)
		assert.equal(state.subPhase, "ToppleFall")
		assert.equal(state.projectilePhase, "Cancelled")
		local cancelledSample = BossGymComedyRules.sampleKettlebellProjectile(state)
		assert.falsy(cancelledSample.activeHazard)

		local events: { string }
		state, events = BossGymComedyRules.stepKettlebell(state, 1.15, state.standX, state.standZ, nil, nil)
		assert.equal(state.subPhase, "Resolved_Toppled")
		assert.truthy(state.grantToppleDownReward)
		assert.equal(state.downDurationSec, 5.0)
		assert.equal(countEvents(events, "KettlebellToppleKnockdown"), 1)
	end)

	t.test("Tail-break and abort cancel every G04 subPhase and halt the projectile hazard", function()
		local drop = startKettlebell()
		local cancelled: boolean
		drop, cancelled = BossGymComedyRules.onKettlebellBossTailBroken(drop)
		assert.truthy(cancelled)
		assert.equal(drop.subPhase, "Cancelled_TailBroken")
		assert.equal(drop.projectilePhase, "Cancelled")

		local swinging = enterSwinging(startKettlebell())
		swinging, cancelled = BossGymComedyRules.onKettlebellBossTailBroken(swinging)
		assert.truthy(cancelled)
		assert.equal(swinging.subPhase, "Cancelled_TailBroken")
		swinging =
			select(1, BossGymComedyRules.stepKettlebell(swinging, 1.0, swinging.standX, swinging.standZ, nil, nil))
		assert.equal(swinging.subPhase, "Cancelled_TailBroken")

		local flying = enterSwinging(startKettlebell())
		local clip = BossGymComedyRules.KETTLEBELL_SWING_CLIP_LENGTH_SEC
		flying = select(1, BossGymComedyRules.stepKettlebell(flying, clip / 1.00, flying.standX, flying.standZ, 20, 0))
		flying = select(1, BossGymComedyRules.stepKettlebell(flying, clip / 1.25, flying.standX, flying.standZ, 20, 0))
		flying = select(
			1,
			BossGymComedyRules.stepKettlebell(
				flying,
				BossGymComedyRules.KETTLEBELL_SWING_RELEASE_SEC / 1.50,
				flying.standX,
				flying.standZ,
				20,
				0
			)
		)
		assert.equal(flying.projectilePhase, "Flying")
		flying, cancelled = BossGymComedyRules.onKettlebellBossTailBroken(flying)
		assert.truthy(cancelled)
		assert.equal(flying.projectilePhase, "Cancelled")
		assert.falsy(flying.grantToppleDownReward)

		local aborted = BossGymComedyRules.cancelKettlebell(startKettlebell())
		assert.equal(aborted.subPhase, "Cancelled_Aborted")
		assert.equal(aborted.projectilePhase, "Cancelled")
		assert.truthy(BossGymComedyRules.isTerminal(aborted))
	end)

	t.test("G04 sanitizes NaN/Inf/negative dt and counter damage", function()
		local state = startKettlebell()
		local events: { string }
		state, events = BossGymComedyRules.stepKettlebell(state, 0 / 0, 0, 0, nil, nil)
		assert.equal(state.subPhase, "KettlebellDrop")
		assert.equal(#events, 0)
		state, events = BossGymComedyRules.stepKettlebell(state, -1, 0, 0, nil, nil)
		assert.equal(state.subPhaseElapsed, 0)

		state = enterSwinging(state)
		local toppled: boolean
		local applied: number
		state, toppled, applied = BossGymComedyRules.applyKettlebellCounterDamage(state, 0 / 0)
		assert.equal(applied, 0)
		state, toppled, applied = BossGymComedyRules.applyKettlebellCounterDamage(state, math.huge)
		assert.equal(applied, 0)

		local defaults = BossGymComedyRules.resolveConfig({ g04FlightSpeed = 0 / 0, g04OffBalanceSec = 4.1 })
		assert.equal(defaults.g04FlightSpeed, 184.0)
		assert.equal(defaults.g04OffBalanceSec, 4.1)
		assert.equal(BossGymComedyRules.resolveConfig({ g04TotalSwings = 9 }).g04TotalSwings, 5)
		assert.equal(BossGymComedyRules.resolveConfig({ g04TotalSwings = 1 }).g04TotalSwings, 2)
	end)

	t.test("BossClipTimingConfig exposes measured KettlebellSwing and Stun_Loop", function()
		local swing = BossClipTimingConfig.get("Boss_Gym_Exercise_KettlebellSwing")
		assert.truthy(swing ~= nil)
		assert.near((swing :: any).lengthSec, 1.967)
		assert.truthy((swing :: any).looped)
		assert.equal((swing :: any).hitStartSec, nil)
		local stun = BossClipTimingConfig.get("Boss_Common_Stun_Loop")
		assert.truthy(stun ~= nil)
		assert.near((stun :: any).lengthSec, 2.200)
		assert.truthy((stun :: any).looped)
		local brake = BossClipTimingConfig.get("Boss_Common_Brake")
		assert.truthy(brake ~= nil)
		assert.near((brake :: any).lengthSec, 0.700)
		assert.falsy((brake :: any).looped)
		assert.equal(BossGymComedyRules.KETTLEBELL_SWING_CLIP_NAME, "Boss_Gym_Exercise_KettlebellSwing")
		assert.equal(BossGymComedyRules.KETTLEBELL_STUMBLE_ENTRY_CLIP_NAME, "Boss_Common_Brake")
		assert.equal(BossGymComedyRules.KETTLEBELL_STUMBLE_LOOP_CLIP_NAME, "Boss_Common_Stun_Loop")
	end)

	local function treadmillCtx(overrides: { [string]: any }?): BossGymComedyRules.TreadmillPlacementContext
		local ctx: any = {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossScale = 1.30,
			monsterId = 113,
			doorways = {
				{ x = 0, z = 75, widthStuds = 16 },
				{ x = -75, z = 0, widthStuds = 16 },
				{ x = 75, z = 0, widthStuds = 16 },
			},
			forbiddenCircles = {},
			baseAngleRad = 0,
		}
		if overrides ~= nil then
			for key, value in overrides do
				ctx[key] = value
			end
		end
		return ctx
	end

	local function mustTreadmill(
		ctx: BossGymComedyRules.TreadmillPlacementContext
	): BossGymComedyRules.TreadmillPlacement
		local placement = BossGymComedyRules.resolveTreadmillPlacement(ctx)
		if placement == nil then
			error("expected treadmill placement", 2)
		end
		return placement
	end

	local function startTreadmill(monsterId: number?, bossScale: number?): BossGymComedyRules.TreadmillState
		local id = monsterId or 113
		local scale = bossScale or if id == 115 then 0.85 else 1.30
		local placement = mustTreadmill(treadmillCtx({ monsterId = id, bossScale = scale }))
		return BossGymComedyRules.createTreadmillState(11, placement, id, 12, nil)
	end

	local function enterBelt(state: BossGymComedyRules.TreadmillState): BossGymComedyRules.TreadmillState
		state = select(1, BossGymComedyRules.stepTreadmill(state, 1.20, 0, 0))
		return select(1, BossGymComedyRules.stepTreadmill(state, 0.05, state.bossDeckX, state.bossDeckZ))
	end

	local function mashToOverdrive(state: BossGymComedyRules.TreadmillState): BossGymComedyRules.TreadmillState
		for _ = 1, 4 do
			local increased: boolean
			state, increased = BossGymComedyRules.hitTreadmillSpeedButton(state)
			assert.truthy(increased)
			if state.subPhase == "RunningOnBelt" then
				state = select(1, BossGymComedyRules.stepTreadmill(state, 0.45, state.bossDeckX, state.bossDeckZ))
			end
		end
		return state
	end

	t.test("treadmill scale, belt Y, contact trims, rebound profiles, and speed tiers honor TASK-292", function()
		assert.equal(BossGymComedyRules.computeTreadmillScale(1.30, 113), 2.60)
		assert.equal(BossGymComedyRules.computeTreadmillScale(0.85, 115), 1.70)
		assert.equal(BossGymComedyRules.computeTreadmillScale(0 / 0, 113), 2.60)
		assert.equal(BossGymComedyRules.computeTreadmillScale(0 / 0, 115), 1.70)
		assert.equal(BossGymComedyRules.computeTreadmillScale(0 / 0, nil), 2.00)
		assert.equal(BossGymComedyRules.computeTreadmillScale(3.0, nil), 4.00)
		assert.near(BossGymComedyRules.computeTreadmillBeltTopY(2.60), 3.328)
		assert.near(BossGymComedyRules.computeTreadmillBeltTopY(1.70), 2.176)
		assert.near(BossGymComedyRules.computeTreadmillBeltTopY(0 / 0), 2.56)

		local b13Trims = BossGymComedyRules.getTreadmillContactTrims(113)
		assert.equal(b13Trims.walk, 0.45)
		assert.equal(b13Trims.chase, 0.11)
		assert.equal(b13Trims.sprint, 0.46)
		local b15Trims = BossGymComedyRules.getTreadmillContactTrims(115)
		assert.equal(b15Trims.walk, 0.26)
		assert.equal(b15Trims.chase, 0.10)
		assert.equal(b15Trims.sprint, 0.25)
		local fallbackTrims = BossGymComedyRules.getTreadmillContactTrims(nil)
		assert.equal(fallbackTrims.walk, 0.35)
		assert.equal(fallbackTrims.chase, 0.10)
		assert.equal(fallbackTrims.sprint, 0.35)

		local b13Rebound = BossGymComedyRules.getTreadmillReboundProfile(113)
		assert.equal(b13Rebound.wallInsetStuds, 14.0)
		assert.equal(b13Rebound.lateralOffsetStuds, -3.0)
		assert.equal(b13Rebound.yawOffsetDeg, 101.0)
		local b15Rebound = BossGymComedyRules.getTreadmillReboundProfile(115)
		assert.equal(b15Rebound.wallInsetStuds, 12.0)
		assert.equal(b15Rebound.lateralOffsetStuds, 0.0)
		assert.equal(b15Rebound.yawOffsetDeg, 90.0)
		local fallbackRebound = BossGymComedyRules.getTreadmillReboundProfile(nil)
		assert.equal(fallbackRebound.wallInsetStuds, 13.0)
		assert.equal(fallbackRebound.lateralOffsetStuds, 0.0)
		assert.equal(fallbackRebound.yawOffsetDeg, 95.0)

		local expected = {
			{ 1, 10, "Boss_Common_Walk_Loop", 1.05, "walk" },
			{ 2, 20, "Boss_Common_Chase_Loop", 1.15, "chase" },
			{ 3, 40, "Boss_Common_Charge_Sprint_Loop", 1.35, "sprint" },
			{ 4, 80, "Boss_Common_Charge_Sprint_Loop", 1.80, "sprint" },
			{ 5, 999, "Boss_Common_Charge_Sprint_Loop", 2.20, "sprint" },
		}
		for _, row in expected do
			local info = BossGymComedyRules.getTreadmillSpeedTierInfo(row[1] :: number)
			assert.equal(info.tier, row[1])
			assert.equal(info.speedLabel, row[2])
			assert.equal(info.clipName, row[3])
			assert.near(info.animSpeed, row[4] :: number)
			assert.equal(info.trimKind, row[5])
		end
		assert.equal(BossGymComedyRules.getTreadmillSpeedTierInfo(0 / 0).tier, 1)
		assert.equal(BossGymComedyRules.getTreadmillSpeedTierInfo(99).speedLabel, 999)
		assert.deepEqual(BossGymComedyRules.TREADMILL_SPEED_VALUES, { 10, 20, 40, 80, 999 })
		assert.equal(BossGymComedyRules.TREADMILL_DIST_RATIO, 28 / 75)
	end)

	t.test(
		"treadmill placement solver honors rear flight clearance, doorways, braziers, and all-blocked nil",
		function()
			local b13 = mustTreadmill(treadmillCtx({ monsterId = 113, bossScale = 1.30 }))
			assert.equal(b13.treadmillScale, 2.60)
			assert.near(b13.beltTopY, 3.328)
			assert.near(dist(b13.treadmillX, b13.treadmillZ, 0, 0), 28, 1e-6)
			assert.near(b13.faceX, -b13.rearX, 1e-6)
			assert.near(b13.faceZ, -b13.rearZ, 1e-6)
			assert.near(dist(b13.bossDeckX, b13.bossDeckZ, 0, 0), 28 + 1.55 * 2.60, 1e-6)
			assert.truthy((28 + 7.67 * 2.60) < 75 - 18)
			assert.near(b13.reboundYawOffsetDeg, 101)
			local b13RightX = -b13.faceZ
			local b13RightZ = b13.faceX
			assert.near(b13.reboundX, b13.rearX * 61 + b13RightX * -3, 1e-5)
			assert.near(b13.reboundZ, b13.rearZ * 61 + b13RightZ * -3, 1e-5)
			local yaw = math.rad(101)
			local expectFaceX = b13.faceX * math.cos(yaw) + b13.faceZ * math.sin(yaw)
			local expectFaceZ = -b13.faceX * math.sin(yaw) + b13.faceZ * math.cos(yaw)
			assert.near(b13.reboundFaceX, expectFaceX, 1e-5)
			assert.near(b13.reboundFaceZ, expectFaceZ, 1e-5)

			local b15 = mustTreadmill(treadmillCtx({ monsterId = 115, bossScale = 0.85 }))
			assert.equal(b15.treadmillScale, 1.70)
			assert.near(b15.beltTopY, 2.176)
			assert.near(b15.reboundYawOffsetDeg, 90)
			assert.near(dist(b15.reboundX, b15.reboundZ, 0, 0), 63, 1e-5)
			assert.truthy((28 + 7.67 * 1.70) < 75 - 18)

			assert.equal(BossGymComedyRules.resolveTreadmillPlacement(treadmillCtx({ arenaRadius = 20 })), nil)
			assert.equal(BossGymComedyRules.resolveTreadmillPlacement(treadmillCtx({ arenaRadius = 0 / 0 })), nil)
			assert.equal(BossGymComedyRules.resolveTreadmillPlacement(treadmillCtx({ bossX = 0 / 0 })), nil)

			local blockedDoor = BossGymComedyRules.resolveTreadmillPlacement(treadmillCtx({
				doorways = {
					{ x = 28, z = 0, widthStuds = 400 },
				},
			}))
			assert.equal(blockedDoor, nil)

			local braziers = {
				{ x = 37.5, z = 0, radius = 12 },
				{ x = -18.75, z = 32.475, radius = 12 },
				{ x = -18.75, z = -32.475, radius = 12 },
			}
			local aroundBraziers = mustTreadmill(treadmillCtx({ forbiddenCircles = braziers }))
			for _, brazier in braziers do
				assert.truthy(dist(aroundBraziers.treadmillX, aroundBraziers.treadmillZ, brazier.x, brazier.z) >= 22)
				assert.truthy(dist(aroundBraziers.bossDeckX, aroundBraziers.bossDeckZ, brazier.x, brazier.z) >= 22)
				assert.truthy(dist(aroundBraziers.consoleX, aroundBraziers.consoleZ, brazier.x, brazier.z) >= 22)
				assert.truthy(dist(aroundBraziers.reboundX, aroundBraziers.reboundZ, brazier.x, brazier.z) >= 22)
			end

			local coverAll = {}
			for i = 0, 15 do
				local angle = i * (math.pi * 2 / 16)
				table.insert(coverAll, {
					x = math.cos(angle) * 28,
					z = math.sin(angle) * 28,
					radius = 24,
				})
			end
			assert.equal(
				BossGymComedyRules.resolveTreadmillPlacement(treadmillCtx({ forbiddenCircles = coverAll })),
				nil
			)
		end
	)

	t.test(
		"G06 crash path walks Drop -> Run -> Belt 10-20-40-80-999 -> Overdrive -> Launch -> WallCrash -> 5.0s down",
		function()
			local state = startTreadmill(113, 1.30)
			local events: { string }
			state, events = BossGymComedyRules.stepTreadmill(state, 1.20, 0, 0)
			assert.equal(state.subPhase, "RunningToTreadmill")
			assert.equal(countEvents(events, "TreadmillRunStarted"), 1)

			state, events = BossGymComedyRules.stepTreadmill(state, 0.05, state.bossDeckX, state.bossDeckZ)
			assert.equal(state.subPhase, "RunningOnBelt")
			assert.equal(state.speedTier, 1)
			assert.equal(state.speedValue, 10)
			assert.equal(countEvents(events, "TreadmillMounted"), 1)
			assert.truthy(state.despawnTreadmillOnLaunch)

			local increased: boolean
			local overdrive: boolean
			state, increased, overdrive = BossGymComedyRules.hitTreadmillSpeedButton(state)
			assert.truthy(increased)
			assert.falsy(overdrive)
			assert.equal(state.speedTier, 2)
			assert.equal(state.speedValue, 20)
			state, increased, overdrive = BossGymComedyRules.hitTreadmillSpeedButton(state)
			assert.falsy(increased)
			assert.equal(state.speedTier, 2)

			state = select(1, BossGymComedyRules.stepTreadmill(state, 0.45, state.bossDeckX, state.bossDeckZ))
			state, increased, overdrive = BossGymComedyRules.hitTreadmillSpeedButton(state)
			assert.truthy(increased)
			assert.equal(state.speedValue, 40)
			state = select(1, BossGymComedyRules.stepTreadmill(state, 0.45, state.bossDeckX, state.bossDeckZ))
			state, increased, overdrive = BossGymComedyRules.hitTreadmillSpeedButton(state)
			assert.equal(state.speedValue, 80)
			state = select(1, BossGymComedyRules.stepTreadmill(state, 0.45, state.bossDeckX, state.bossDeckZ))
			state, increased, overdrive = BossGymComedyRules.hitTreadmillSpeedButton(state)
			assert.truthy(increased)
			assert.truthy(overdrive)
			assert.equal(state.speedTier, 5)
			assert.equal(state.speedValue, 999)
			assert.equal(state.buttonHitCount, 4)
			assert.equal(state.subPhase, "OverdriveSpin")

			local dropHit = startTreadmill()
			dropHit, increased, overdrive = BossGymComedyRules.hitTreadmillSpeedButton(dropHit)
			assert.falsy(increased)

			state, events = BossGymComedyRules.stepTreadmill(state, 0.45, state.bossDeckX, state.bossDeckZ)
			assert.equal(state.subPhase, "LaunchingBackward")
			assert.equal(countEvents(events, "TreadmillLaunched"), 1)
			local startSample = BossGymComedyRules.sampleTreadmillLaunch(state)
			assert.truthy(startSample.inFlight)
			assert.near(startSample.progress, 0)
			assert.near(startSample.y, state.beltTopY, 1e-6)

			state = select(1, BossGymComedyRules.stepTreadmill(state, 0.35, state.bossDeckX, state.bossDeckZ))
			local mid = BossGymComedyRules.sampleTreadmillLaunch(state)
			assert.truthy(mid.inFlight)
			assert.near(mid.progress, 0.5, 1e-6)
			assert.truthy(mid.y > 8)
			assert.truthy(mid.y < state.beltTopY + state.launchApexHeight + 1e-6)

			state, events = BossGymComedyRules.stepTreadmill(state, 0.35, state.bossDeckX, state.bossDeckZ)
			assert.equal(state.subPhase, "WallCrashFall")
			assert.equal(countEvents(events, "TreadmillWallImpact"), 1)
			local landed = BossGymComedyRules.sampleTreadmillLaunch(state)
			assert.falsy(landed.inFlight)
			assert.near(landed.x, state.reboundX, 1e-6)
			assert.near(landed.z, state.reboundZ, 1e-6)
			assert.equal(landed.y, 0)
			assert.equal(landed.progress, 1)

			state, events = BossGymComedyRules.stepTreadmill(state, 1.15, state.bossDeckX, state.bossDeckZ)
			assert.equal(state.subPhase, "Resolved_WallCrashed")
			assert.truthy(state.resolved)
			assert.truthy(state.grantWallCrashDownReward)
			assert.equal(state.downDurationSec, 5.0)
			assert.equal(countEvents(events, "TreadmillCrashKnockdown"), 1)
			assert.truthy(BossGymComedyRules.isTerminal(state))
		end
	)

	t.test("ignored treadmill finishes cleanly after the 10s cardio window", function()
		local state = enterBelt(startTreadmill(115, 0.85))
		assert.equal(state.subPhase, "RunningOnBelt")
		local events: { string }
		state, events = BossGymComedyRules.stepTreadmill(state, 10.0, state.bossDeckX, state.bossDeckZ)
		assert.equal(state.subPhase, "Resolved_Finished")
		assert.truthy(state.resolved)
		assert.falsy(state.grantWallCrashDownReward)
		assert.equal(state.downDurationSec, 0)
		assert.equal(countEvents(events, "TreadmillFinished"), 1)
		assert.truthy(BossGymComedyRules.isTerminal(state))
	end)

	t.test("Tail-break and abort cancel every G06 subPhase and never grant the wall-crash reward", function()
		local phases: { BossGymComedyRules.TreadmillState } = {}
		local drop = startTreadmill()
		table.insert(phases, drop)
		local running = select(1, BossGymComedyRules.stepTreadmill(drop, 1.20, 0, 0))
		table.insert(phases, running)
		local belt = enterBelt(startTreadmill())
		table.insert(phases, belt)
		local overdrive = mashToOverdrive(enterBelt(startTreadmill()))
		assert.equal(overdrive.subPhase, "OverdriveSpin")
		table.insert(phases, overdrive)
		local launching =
			select(1, BossGymComedyRules.stepTreadmill(overdrive, 0.45, overdrive.bossDeckX, overdrive.bossDeckZ))
		assert.equal(launching.subPhase, "LaunchingBackward")
		table.insert(phases, launching)
		local wallFall =
			select(1, BossGymComedyRules.stepTreadmill(launching, 0.70, launching.bossDeckX, launching.bossDeckZ))
		assert.equal(wallFall.subPhase, "WallCrashFall")
		table.insert(phases, wallFall)

		for _, phaseState in phases do
			local cancelled: boolean
			local nextState: BossGymComedyRules.TreadmillState
			nextState, cancelled = BossGymComedyRules.onTreadmillBossTailBroken(phaseState)
			assert.truthy(cancelled)
			assert.equal(nextState.subPhase, "Cancelled_TailBroken")
			assert.falsy(nextState.grantWallCrashDownReward)
			assert.equal(nextState.downDurationSec, 0)
			assert.truthy(BossGymComedyRules.isTerminal(nextState))
		end

		local aborted = BossGymComedyRules.cancelTreadmill(enterBelt(startTreadmill()))
		assert.equal(aborted.subPhase, "Cancelled_Aborted")
		assert.falsy(aborted.grantWallCrashDownReward)
		assert.truthy(BossGymComedyRules.isTerminal(aborted))
	end)

	t.test("G06 sanitizes NaN/Inf/negative dt and ignores speed hits outside RunningOnBelt", function()
		local state = startTreadmill()
		local events: { string }
		state, events = BossGymComedyRules.stepTreadmill(state, 0 / 0, 0, 0)
		assert.equal(state.subPhase, "TreadmillDrop")
		assert.equal(#events, 0)
		state, events = BossGymComedyRules.stepTreadmill(state, -1, 0, 0)
		assert.equal(state.subPhaseElapsed, 0)
		state, events = BossGymComedyRules.stepTreadmill(state, math.huge, 0, 0)
		assert.equal(state.subPhase, "TreadmillDrop")

		state = enterBelt(state)
		local increased: boolean
		state, increased = BossGymComedyRules.hitTreadmillSpeedButton(state)
		assert.truthy(increased)
		state = select(1, BossGymComedyRules.stepTreadmill(state, 0 / 0, state.bossDeckX, state.bossDeckZ))
		assert.equal(state.speedTier, 2)

		local defaults = BossGymComedyRules.resolveConfig({ g06LaunchDurationSec = 0 / 0, g06WallCrashDownSec = 4.5 })
		assert.equal(defaults.g06LaunchDurationSec, 0.70)
		assert.equal(defaults.g06WallCrashDownSec, 4.5)
		assert.equal(BossGymComedyRules.resolveConfig({ g06ButtonCooldownSec = math.huge }).g06ButtonCooldownSec, 0.45)
	end)

	t.test("BossClipTimingConfig exposes measured Boss_Common_Chase_Loop", function()
		local chase = BossClipTimingConfig.get("Boss_Common_Chase_Loop")
		assert.truthy(chase ~= nil)
		assert.near((chase :: any).lengthSec, 0.880)
		assert.truthy((chase :: any).looped)
		assert.equal((chase :: any).hitStartSec, nil)
		local walk = BossClipTimingConfig.get("Boss_Common_Walk_Loop")
		assert.truthy(walk ~= nil)
		assert.near((walk :: any).lengthSec, 0.867)
		local sprint = BossClipTimingConfig.get("Boss_Common_Charge_Sprint_Loop")
		assert.truthy(sprint ~= nil)
		assert.near((sprint :: any).lengthSec, 1.067)
		local flail = BossClipTimingConfig.get("Boss_Common_Knockdown_Flail_Loop")
		assert.truthy(flail ~= nil)
		assert.near((flail :: any).lengthSec, 0.800)
		assert.equal(BossGymComedyRules.TREADMILL_CHASE_CLIP_NAME, "Boss_Common_Chase_Loop")
		assert.equal(BossGymComedyRules.TREADMILL_FLAIL_CLIP_NAME, "Boss_Common_Knockdown_Flail_Loop")
		assert.near(BossGymComedyRules.TREADMILL_FLAIL_ANIM_SPEED, 1.30)
	end)

	local function pushUpCtx(overrides: { [string]: any }?): BossGymComedyRules.PushUpPlacementContext
		local ctx: any = {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossScale = 1.30,
			monsterId = 113,
			doorways = {
				{ x = 0, z = 75, widthStuds = 16 },
				{ x = -75, z = 0, widthStuds = 16 },
				{ x = 75, z = 0, widthStuds = 16 },
			},
			forbiddenCircles = {},
			baseAngleRad = 0,
		}
		if overrides ~= nil then
			for key, value in overrides do
				ctx[key] = value
			end
		end
		return ctx
	end

	local function mustPushUp(ctx: BossGymComedyRules.PushUpPlacementContext): BossGymComedyRules.PushUpPlacement
		local placement = BossGymComedyRules.resolvePushUpPlacement(ctx)
		if placement == nil then
			error("expected push-up placement", 2)
		end
		return placement
	end

	local function startPushUp(
		monsterId: number?,
		bossScale: number?,
		config: BossGymComedyRules.ComedyConfig?
	): BossGymComedyRules.PushUpState
		local id = monsterId or 113
		local scale = bossScale or if id == 115 then 0.85 else 1.30
		local placement = mustPushUp(pushUpCtx({ monsterId = id, bossScale = scale }))
		return BossGymComedyRules.createPushUpState(13, placement, id, 100, 12, config)
	end

	local function enterPushUps(state: BossGymComedyRules.PushUpState): BossGymComedyRules.PushUpState
		state = select(1, BossGymComedyRules.stepPushUp(state, 1.20, 0, 0))
		return select(1, BossGymComedyRules.stepPushUp(state, 0.05, state.matX, state.matZ))
	end

	t.test("push-up scale, matTopY, trim, pitch, and back-plate profiles honor TASK-297", function()
		assert.equal(BossGymComedyRules.computePushUpMatScale(1.30, 113), 2.60)
		assert.equal(BossGymComedyRules.computePushUpMatScale(0.85, 115), 1.70)
		assert.equal(BossGymComedyRules.computePushUpMatScale(0 / 0, 113), 2.60)
		assert.equal(BossGymComedyRules.computePushUpMatScale(0 / 0, 115), 1.70)
		assert.equal(BossGymComedyRules.computePushUpMatScale(0 / 0, nil), 2.00)
		assert.equal(BossGymComedyRules.computePushUpMatScale(3.0, nil), 4.00)
		assert.near(BossGymComedyRules.computePushUpMatTopY(2.60), 1.118)
		assert.near(BossGymComedyRules.computePushUpMatTopY(1.70), 0.731)
		assert.near(BossGymComedyRules.computePushUpMatTopY(0 / 0), 0.86)
		assert.equal(BossGymComedyRules.getPushUpDownwardTrim(113), 1.55)
		assert.equal(BossGymComedyRules.getPushUpDownwardTrim(115), 1.04)
		assert.equal(BossGymComedyRules.getPushUpDownwardTrim(nil), 1.30)

		local b13Pitch = BossGymComedyRules.getPushUpPitchProfile(113)
		assert.near(b13Pitch.spineBaseY, -7.80536)
		assert.near(b13Pitch.spineSpan, 6.2721)
		assert.near(b13Pitch.dipPitchDeg, 2.8)
		assert.near(b13Pitch.extendPitchDeg, -1.2)
		local dipDeg, dipU = BossGymComedyRules.computePushUpPitchDeg(113, -7.80536)
		assert.near(dipU, 0)
		assert.near(dipDeg, 2.8)
		local extDeg, extU = BossGymComedyRules.computePushUpPitchDeg(113, -7.80536 + 6.2721)
		assert.near(extU, 1)
		assert.near(extDeg, -1.2)
		local midDeg, midU = BossGymComedyRules.computePushUpPitchDeg(113, -7.80536 + 3.13605)
		assert.near(midU, 0.5, 1e-6)
		assert.near(midDeg, 0.8, 1e-6)
		local nanDeg, nanU = BossGymComedyRules.computePushUpPitchDeg(115, 0 / 0)
		assert.near(nanU, 0)
		assert.near(nanDeg, 2.3)

		local b13Plates = BossGymComedyRules.getPushUpBackPlateProfile(113, 1.30)
		assert.near(b13Plates.plateScale, 2.886)
		assert.near(b13Plates.stackSpacingStuds, 1.3585)
		assert.equal(b13Plates.backHeightFactor, 3.32)
		assert.equal(b13Plates.backHeightDropU, 0.30)
		assert.equal(b13Plates.backOffsetZFactor, 0.80)
		assert.equal(b13Plates.backTiltDeg, 16.0)
		local b15Plates = BossGymComedyRules.getPushUpBackPlateProfile(115, 0.85)
		assert.near(b15Plates.plateScale, 1.887)
		assert.near(b15Plates.stackSpacingStuds, 0.88825)
		assert.equal(b15Plates.backHeightFactor, 2.91)
		local fallbackPlates = BossGymComedyRules.getPushUpBackPlateProfile(nil, 0 / 0)
		assert.near(fallbackPlates.plateScale, 2.22)
		assert.equal(fallbackPlates.backHeightFactor, 3.10)
		assert.equal(BossGymComedyRules.PUSHUP_MAT_DIST_RATIO, 18 / 75)
		assert.equal(BossGymComedyRules.PUSHUP_CLIP_NAME, "Boss_Gym_Exercise_PushUp")
		assert.equal(BossGymComedyRules.PUSHUP_CRUSH_CLIP_NAME, "Boss_Common_Knockdown_Loop")
		assert.near(BossGymComedyRules.PUSHUP_CLIP_LENGTH_SEC, 1.5333333)
		assert.near(BossGymComedyRules.PUSHUP_BOTTOM_NORMALIZED, 1 / 46)
		assert.near(BossGymComedyRules.PUSHUP_IMPACT_NORMALIZED, 45 / 46)
	end)

	t.test("G05 5-rep speedMult escalates and wave patterns alternate Plus/Cross", function()
		assert.deepEqual(BossGymComedyRules.PUSHUP_REP_SPEED_MULTS, { 1.00, 1.10, 1.22, 1.38, 1.55 })
		assert.equal(BossGymComedyRules.getPushUpRepSpeedMult(1), 1.00)
		assert.equal(BossGymComedyRules.getPushUpRepSpeedMult(2), 1.10)
		assert.equal(BossGymComedyRules.getPushUpRepSpeedMult(3), 1.22)
		assert.equal(BossGymComedyRules.getPushUpRepSpeedMult(4), 1.38)
		assert.equal(BossGymComedyRules.getPushUpRepSpeedMult(5), 1.55)
		assert.equal(BossGymComedyRules.getPushUpRepSpeedMult(0 / 0), 1.00)
		assert.equal(BossGymComedyRules.getPushUpRepSpeedMult(99), 1.55)
		assert.equal(BossGymComedyRules.getPushUpWavePattern(1), "Plus")
		assert.equal(BossGymComedyRules.getPushUpWavePattern(2), "Cross")
		assert.equal(BossGymComedyRules.getPushUpWavePattern(3), "Plus")
		assert.equal(BossGymComedyRules.getPushUpWavePattern(4), "Cross")
		assert.equal(BossGymComedyRules.getPushUpWavePattern(5), "Plus")
		assert.equal(BossGymComedyRules.computePushUpBackLoadThreshold(100), 260)
		assert.equal(BossGymComedyRules.computePushUpBackLoadThreshold(0 / 0), 2.6)
	end)

	t.test("evaluatePushUpCrossHit covers 4 lanes, 45-degree safe lanes, range, and NaN", function()
		local half = 5.50
		local length = 68.0
		local function hit(pattern: BossGymComedyRules.PushUpWavePattern, x: number, z: number): boolean
			return BossGymComedyRules.evaluatePushUpCrossHit(0, 0, 0, -1, pattern, half, length, x, z)
		end
		assert.truthy(hit("Plus", 0, -10))
		assert.truthy(hit("Plus", 0, 10))
		assert.truthy(hit("Plus", 10, 0))
		assert.truthy(hit("Plus", -10, 0))
		assert.falsy(hit("Plus", 8, -8))
		assert.falsy(hit("Plus", -8, -8))
		assert.falsy(hit("Plus", 8, 8))
		assert.falsy(hit("Plus", -8, 8))
		assert.truthy(hit("Cross", 8, -8))
		assert.truthy(hit("Cross", -8, -8))
		assert.truthy(hit("Cross", 8, 8))
		assert.truthy(hit("Cross", -8, 8))
		assert.falsy(hit("Cross", 0, -10))
		assert.falsy(hit("Cross", 10, 0))
		assert.falsy(hit("Plus", 0, -80))
		assert.falsy(hit("Cross", 60, -60))
		assert.falsy(BossGymComedyRules.evaluatePushUpCrossHit(0 / 0, 0, 0, -1, "Plus", half, length, 0, -10))
		assert.falsy(BossGymComedyRules.evaluatePushUpCrossHit(0, 0, 0, -1, "Plus", 0, length, 0, -10))
		assert.falsy(BossGymComedyRules.evaluatePushUpCrossHit(0, 0, 0, -1, "Plus", half, math.huge, 0, -10))
		assert.falsy(BossGymComedyRules.evaluatePushUpCrossHit(0, 0, 0, -1, "Plus", half, length, 0 / 0, -10))
	end)

	t.test("push-up mat placement solver honors doorways, B13 braziers, and all-blocked nil", function()
		local b13 = mustPushUp(pushUpCtx({ monsterId = 113, bossScale = 1.30 }))
		assert.equal(b13.matScale, 2.60)
		assert.near(b13.matTopY, 1.118)
		assert.near(dist(b13.matX, b13.matZ, 0, 0), 18, 1e-6)
		assert.near(b13.faceX, -b13.rearX, 1e-6)
		assert.near(b13.faceZ, -b13.rearZ, 1e-6)
		local b15 = mustPushUp(pushUpCtx({ monsterId = 115, bossScale = 0.85 }))
		assert.equal(b15.matScale, 1.70)
		assert.near(b15.matTopY, 0.731)
		assert.near(dist(b15.matX, b15.matZ, 0, 0), 18, 1e-6)

		assert.equal(BossGymComedyRules.resolvePushUpPlacement(pushUpCtx({ arenaRadius = 20 })), nil)
		assert.equal(BossGymComedyRules.resolvePushUpPlacement(pushUpCtx({ arenaRadius = 0 / 0 })), nil)
		assert.equal(BossGymComedyRules.resolvePushUpPlacement(pushUpCtx({ bossX = 0 / 0 })), nil)

		local blockedDoor = BossGymComedyRules.resolvePushUpPlacement(pushUpCtx({
			doorways = {
				{ x = 18, z = 0, widthStuds = 400 },
			},
		}))
		assert.equal(blockedDoor, nil)

		local braziers = {
			{ x = 37.5, z = 0, radius = 12 },
			{ x = -18.75, z = 32.475, radius = 12 },
			{ x = -18.75, z = -32.475, radius = 12 },
		}
		local aroundBraziers = mustPushUp(pushUpCtx({ forbiddenCircles = braziers }))
		for _, brazier in braziers do
			assert.truthy(dist(aroundBraziers.matX, aroundBraziers.matZ, brazier.x, brazier.z) >= 24)
		end

		local coverAll = {}
		for i = 0, 15 do
			local angle = i * (math.pi * 2 / 16)
			table.insert(coverAll, {
				x = math.cos(angle) * 18,
				z = math.sin(angle) * 18,
				radius = 20,
			})
		end
		assert.equal(BossGymComedyRules.resolvePushUpPlacement(pushUpCtx({ forbiddenCircles = coverAll })), nil)
	end)

	t.test(
		"G05 completion walks MatDrop -> Run -> 5 alternating reps -> FinisherFlex pulse -> Exhausted -> Resolved_Completed",
		function()
			local state = startPushUp(113, 1.30)
			assert.equal(state.subPhase, "MatDrop")
			assert.equal(state.repIndex, 0)
			local events: { string }
			state, events = BossGymComedyRules.stepPushUp(state, 1.20, 0, 0)
			assert.equal(state.subPhase, "RunningToMat")
			assert.equal(countEvents(events, "PushUpRunStarted"), 1)

			state, events = BossGymComedyRules.stepPushUp(state, 0.05, state.matX, state.matZ)
			assert.equal(state.subPhase, "PushUpMadness")
			assert.equal(state.repIndex, 1)
			assert.equal(state.wavePattern, "Plus")
			assert.equal(state.repSpeedMult, 1.00)
			assert.equal(countEvents(events, "PushUpStarted"), 1)
			assert.equal(countEvents(events, "PushUpRepStarted"), 1)

			local shockwaves = 0
			for rep = 1, 5 do
				assert.equal(state.repIndex, rep)
				assert.equal(state.repSpeedMult, BossGymComedyRules.getPushUpRepSpeedMult(rep))
				assert.equal(state.wavePattern, BossGymComedyRules.getPushUpWavePattern(rep))
				local duration = state.repDurationSec
				local impactAt = duration * BossGymComedyRules.PUSHUP_IMPACT_NORMALIZED
				local bottomAt = duration * BossGymComedyRules.PUSHUP_BOTTOM_NORMALIZED
				if state.repElapsed < bottomAt then
					state, events = BossGymComedyRules.stepPushUp(
						state,
						bottomAt - state.repElapsed + 0.001,
						state.matX,
						state.matZ
					)
					assert.equal(countEvents(events, "PushUpShockwave"), 0)
				end
				local beforeImpact = impactAt - state.repElapsed - 0.001
				if beforeImpact > 0 then
					state, events = BossGymComedyRules.stepPushUp(state, beforeImpact, state.matX, state.matZ)
					assert.equal(countEvents(events, "PushUpShockwave"), 0)
				end
				state, events = BossGymComedyRules.stepPushUp(state, 0.002, state.matX, state.matZ)
				assert.equal(countEvents(events, "PushUpShockwave"), 1)
				shockwaves += 1
				state, events =
					BossGymComedyRules.stepPushUp(state, duration - state.repElapsed + 1e-6, state.matX, state.matZ)
				assert.equal(countEvents(events, "PushUpShockwave"), 0)
				if rep < 5 then
					assert.equal(countEvents(events, "PushUpRepStarted"), 1)
					assert.equal(state.subPhase, "PushUpMadness")
				else
					assert.equal(state.subPhase, "FinisherFlex")
					assert.equal(countEvents(events, "PushUpFinisherFlex"), 1)
				end
			end
			assert.equal(shockwaves, 5)
			assert.equal(state.shockwavesEmitted, 5)

			state, events = BossGymComedyRules.stepPushUp(state, 0.54, state.matX, state.matZ)
			assert.equal(countEvents(events, "PushUpFinisherPulse"), 0)
			state, events = BossGymComedyRules.stepPushUp(state, 0.02, state.matX, state.matZ)
			assert.equal(countEvents(events, "PushUpFinisherPulse"), 1)
			assert.truthy(state.finisherPulseFired)
			state, events = BossGymComedyRules.stepPushUp(state, 0.60, state.matX, state.matZ)
			assert.equal(countEvents(events, "PushUpFinisherPulse"), 0)
			assert.equal(state.subPhase, "Exhausted")
			assert.equal(countEvents(events, "PushUpExhausted"), 1)

			state, events = BossGymComedyRules.stepPushUp(state, 2.0, state.matX, state.matZ)
			assert.equal(state.subPhase, "Resolved_Completed")
			assert.truthy(state.resolved)
			assert.falsy(state.grantCrushDownReward)
			assert.equal(state.downDurationSec, 0)
			assert.equal(countEvents(events, "PushUpCompleted"), 1)
			assert.truthy(BossGymComedyRules.isTerminal(state))
		end
	)

	t.test("G05 back-plate 0->1->2->3 crush collapses into 5.0s GroggyExpose", function()
		local state = enterPushUps(startPushUp())
		assert.equal(state.backLoadThreshold, 260)
		assert.equal(state.backPlates, 0)
		local increased: boolean
		local crushed: boolean
		state, increased, crushed = BossGymComedyRules.applyPushUpBackDamage(state, 80)
		assert.falsy(increased)
		assert.falsy(crushed)
		assert.equal(state.backPlates, 0)
		state, increased, crushed = BossGymComedyRules.applyPushUpBackDamage(state, 10)
		assert.truthy(increased)
		assert.falsy(crushed)
		assert.equal(state.backPlates, 1)
		state, increased, crushed = BossGymComedyRules.applyPushUpBackDamage(state, 90)
		assert.truthy(increased)
		assert.falsy(crushed)
		assert.equal(state.backPlates, 2)
		state, increased, crushed = BossGymComedyRules.applyPushUpBackDamage(state, 90)
		assert.truthy(increased)
		assert.truthy(crushed)
		assert.equal(state.backPlates, 3)
		assert.equal(state.subPhase, "CrushCollapse")
		assert.equal(state.backLoadDamage, 260)

		local dropHit = startPushUp()
		dropHit, increased, crushed = BossGymComedyRules.applyPushUpBackDamage(dropHit, 260)
		assert.falsy(increased)
		assert.falsy(crushed)

		local events: { string }
		state, events = BossGymComedyRules.stepPushUp(state, 0.55, state.matX, state.matZ)
		assert.equal(state.subPhase, "Resolved_Crushed")
		assert.truthy(state.resolved)
		assert.truthy(state.grantCrushDownReward)
		assert.equal(state.downDurationSec, 5.0)
		assert.equal(countEvents(events, "PushUpCrushKnockdown"), 1)
		assert.truthy(BossGymComedyRules.isTerminal(state))
	end)

	t.test("Tail-break and abort cancel every G05 subPhase and never grant the crush reward", function()
		local phases: { BossGymComedyRules.PushUpState } = {}
		local drop = startPushUp()
		table.insert(phases, drop)
		local running = select(1, BossGymComedyRules.stepPushUp(drop, 1.20, 0, 0))
		table.insert(phases, running)
		local madness = enterPushUps(startPushUp())
		table.insert(phases, madness)
		local crushing = enterPushUps(startPushUp())
		crushing = select(1, BossGymComedyRules.applyPushUpBackDamage(crushing, 260))
		assert.equal(crushing.subPhase, "CrushCollapse")
		table.insert(phases, crushing)
		local flexing = enterPushUps(startPushUp())
		local clip = BossGymComedyRules.PUSHUP_CLIP_LENGTH_SEC
		for rep = 1, 5 do
			flexing = select(
				1,
				BossGymComedyRules.stepPushUp(
					flexing,
					clip / BossGymComedyRules.getPushUpRepSpeedMult(rep),
					flexing.matX,
					flexing.matZ
				)
			)
		end
		assert.equal(flexing.subPhase, "FinisherFlex")
		table.insert(phases, flexing)
		local exhausted = select(1, BossGymComedyRules.stepPushUp(flexing, 1.15, flexing.matX, flexing.matZ))
		assert.equal(exhausted.subPhase, "Exhausted")
		table.insert(phases, exhausted)

		for _, phaseState in phases do
			local cancelled: boolean
			local nextState: BossGymComedyRules.PushUpState
			nextState, cancelled = BossGymComedyRules.onPushUpBossTailBroken(phaseState)
			assert.truthy(cancelled)
			assert.equal(nextState.subPhase, "Cancelled_TailBroken")
			assert.falsy(nextState.grantCrushDownReward)
			assert.equal(nextState.downDurationSec, 0)
			assert.truthy(BossGymComedyRules.isTerminal(nextState))
		end

		local aborted = BossGymComedyRules.cancelPushUp(enterPushUps(startPushUp()))
		assert.equal(aborted.subPhase, "Cancelled_Aborted")
		assert.falsy(aborted.grantCrushDownReward)
		assert.truthy(BossGymComedyRules.isTerminal(aborted))
	end)

	t.test("G05 sanitizes NaN/Inf/negative dt and ignores back damage outside PushUpMadness", function()
		local state = startPushUp()
		local events: { string }
		state, events = BossGymComedyRules.stepPushUp(state, 0 / 0, 0, 0)
		assert.equal(state.subPhase, "MatDrop")
		assert.equal(#events, 0)
		state, events = BossGymComedyRules.stepPushUp(state, -1, 0, 0)
		assert.equal(state.subPhaseElapsed, 0)
		state, events = BossGymComedyRules.stepPushUp(state, math.huge, 0, 0)
		assert.equal(state.subPhase, "MatDrop")

		state = enterPushUps(state)
		local increased: boolean
		state, increased = BossGymComedyRules.applyPushUpBackDamage(state, 0 / 0)
		assert.falsy(increased)
		state, increased = BossGymComedyRules.applyPushUpBackDamage(state, -4)
		assert.falsy(increased)
		state = select(1, BossGymComedyRules.stepPushUp(state, 0 / 0, state.matX, state.matZ))
		assert.equal(state.subPhase, "PushUpMadness")

		local defaults = BossGymComedyRules.resolveConfig({ g05LaneLength = 0 / 0, g05CrushDownSec = 4.5 })
		assert.equal(defaults.g05LaneLength, 68.0)
		assert.equal(defaults.g05CrushDownSec, 4.5)
		assert.equal(BossGymComedyRules.resolveConfig({ g05TotalReps = math.huge }).g05TotalReps, 5)
		assert.equal(BossGymComedyRules.resolveConfig({ g05TotalReps = 9 }).g05TotalReps, 5)
	end)

	t.test("BossClipTimingConfig exposes measured Boss_Gym_Exercise_PushUp", function()
		local pushUp = BossClipTimingConfig.get("Boss_Gym_Exercise_PushUp")
		assert.truthy(pushUp ~= nil)
		assert.near((pushUp :: any).lengthSec, 1.533)
		assert.truthy((pushUp :: any).looped)
		assert.equal((pushUp :: any).hitStartSec, nil)
		assert.equal(BossGymComedyRules.PUSHUP_CLIP_NAME, "Boss_Gym_Exercise_PushUp")
	end)

	local function cheatDayCtx(overrides: { [string]: any }?): BossGymComedyRules.CheatDayPlacementContext
		local ctx: any = {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			doorways = {
				{ x = 0, z = 75, widthStuds = 16 },
				{ x = -75, z = 0, widthStuds = 16 },
				{ x = 75, z = 0, widthStuds = 16 },
			},
			forbiddenCircles = {},
			baseAngleRad = 0,
		}
		if overrides ~= nil then
			for key, value in overrides do
				ctx[key] = value
			end
		end
		return ctx
	end

	local function mustCheatDay(ctx: BossGymComedyRules.CheatDayPlacementContext): BossGymComedyRules.CheatDayPlacement
		local placement = BossGymComedyRules.resolveCheatDayPlacement(ctx)
		if placement == nil then
			error("expected cheat-day placement", 2)
		end
		return placement
	end

	local function startCheatDay(
		monsterId: number?,
		config: BossGymComedyRules.ComedyConfig?
	): BossGymComedyRules.CheatDayState
		local id = monsterId or 113
		local placement = mustCheatDay(cheatDayCtx())
		return BossGymComedyRules.createCheatDayState(17, placement, id, 12, config)
	end

	local function enterFoodRace(state: BossGymComedyRules.CheatDayState): BossGymComedyRules.CheatDayState
		return select(1, BossGymComedyRules.stepCheatDay(state, 1.20, 0, 0, {}))
	end

	local function countG07Events(events: { BossGymComedyRules.G07StepEvent }, kind: string): number
		local count = 0
		for _, event in events do
			if event.kind == kind then
				count += 1
			end
		end
		return count
	end

	local function foodBySlot(
		state: BossGymComedyRules.CheatDayState,
		slotIndex: number
	): BossGymComedyRules.CheatDayFoodSlot
		for _, food in state.foods do
			if food.slotIndex == slotIndex then
				return food
			end
		end
		error("missing food slot", 2)
	end

	t.test("G07 TASK-301 constants, tantrum trims, and food prefab names", function()
		assert.equal(BossGymComedyRules.CHEAT_DAY_TANTRUM_CLIP_NAME, "Boss_Common_Knockdown_Flail_Loop")
		assert.near(BossGymComedyRules.CHEAT_DAY_TANTRUM_CLIP_LENGTH_SEC, 0.800)
		assert.equal(BossGymComedyRules.CHEAT_DAY_TANTRUM_GROGGY_CROSSFADE_SEC, 0.35)
		assert.equal(BossGymComedyRules.CHEAT_DAY_BELLY_SLAM_CLIP_NAME, "Boss_Common_LeapSlam")
		assert.equal(BossGymComedyRules.CHEAT_DAY_BELLY_SLAM_SPEED_MULT, 2.20)
		assert.equal(BossGymComedyRules.CHEAT_DAY_BELLY_SLAM_CAST_SEC, 1.250)
		assert.near(BossGymComedyRules.CHEAT_DAY_BELLY_SLAM_IMPACT_NORMALIZED, 1.25 / 2.75)
		assert.equal(BossGymComedyRules.CHEAT_DAY_BOSS_EAT_CLIP_NAME, "Boss_Gym_Comedy_ProteinDrink")
		assert.equal(BossGymComedyRules.CHEAT_DAY_BOSS_EAT_SPEED_MULT, 2.10)
		assert.equal(BossGymComedyRules.CHEAT_DAY_BOSS_EAT_SEC, 0.857)
		assert.equal(BossGymComedyRules.CHEAT_DAY_FOOD_SCALE, 1.20)
		assert.equal(BossGymComedyRules.CHEAT_DAY_FOOD_DIST_RATIO, 24 / 75)
		assert.equal(BossGymComedyRules.CHEAT_DAY_PICKUP_RADIUS, 7.0)
		assert.equal(BossGymComedyRules.CHEAT_DAY_BOSS_RUN_SPEED, 14.0)
		assert.equal(BossGymComedyRules.getCheatDayTantrumDownwardTrim(113), 8.469599)
		assert.equal(BossGymComedyRules.getCheatDayTantrumDownwardTrim(115), 5.913044)
		assert.equal(BossGymComedyRules.getCheatDayTantrumDownwardTrim(nil), 7.20)
		assert.equal(BossGymComedyRules.getCheatDayFoodPrefabName("Burger"), "G07CheatBurger")
		assert.equal(BossGymComedyRules.getCheatDayFoodPrefabName("Pizza"), "G07CheatPizza")
		assert.equal(BossGymComedyRules.getCheatDayFoodPrefabName("Chicken"), "G07CheatChicken")
	end)

	t.test("cheat-day placement solver honors doorways, B13 braziers, and all-blocked nil", function()
		local open = mustCheatDay(cheatDayCtx())
		assert.equal(open.foodScale, 1.20)
		assert.equal(open.pickupRadius, 7.0)
		assert.equal(#open.foods, 3)
		assert.equal(open.foods[1].kind, "Burger")
		assert.equal(open.foods[2].kind, "Pizza")
		assert.equal(open.foods[3].kind, "Chicken")
		assert.equal(open.foods[1].prefabName, "G07CheatBurger")
		assert.equal(open.foods[2].prefabName, "G07CheatPizza")
		assert.equal(open.foods[3].prefabName, "G07CheatChicken")
		for _, food in open.foods do
			assert.near(dist(food.x, food.z, 0, 0), 24, 1e-6)
			assert.truthy(dist(food.x, food.z, 0, 0) >= 12)
		end

		assert.equal(BossGymComedyRules.resolveCheatDayPlacement(cheatDayCtx({ arenaRadius = 10 })), nil)
		assert.equal(BossGymComedyRules.resolveCheatDayPlacement(cheatDayCtx({ arenaRadius = 0 / 0 })), nil)
		assert.equal(BossGymComedyRules.resolveCheatDayPlacement(cheatDayCtx({ bossX = 0 / 0 })), nil)
		assert.equal(BossGymComedyRules.resolveCheatDayPlacement(cheatDayCtx({ arenaRadius = 0 })), nil)

		local blockedDoor = BossGymComedyRules.resolveCheatDayPlacement(cheatDayCtx({
			doorways = {
				{ x = 34, z = 0, widthStuds = 400 },
			},
		}))
		assert.equal(blockedDoor, nil)

		local braziers = {
			{ x = 37.5, z = 0, radius = 12 },
			{ x = -18.75, z = 32.475, radius = 12 },
			{ x = -18.75, z = -32.475, radius = 12 },
		}
		local aroundBraziers = mustCheatDay(cheatDayCtx({ forbiddenCircles = braziers }))
		for _, food in aroundBraziers.foods do
			for _, brazier in braziers do
				assert.truthy(dist(food.x, food.z, brazier.x, brazier.z) >= 22)
			end
		end

		local coverAll = {}
		for i = 0, 11 do
			local angle = i * (math.pi * 2 / 12)
			table.insert(coverAll, {
				x = math.cos(angle) * 24,
				z = math.sin(angle) * 24,
				radius = 20,
			})
		end
		assert.equal(BossGymComedyRules.resolveCheatDayPlacement(cheatDayCtx({ forbiddenCircles = coverAll })), nil)
	end)

	t.test("G07 simultaneous pickup prefers players, closer players, then lowest userId", function()
		local state = enterFoodRace(startCheatDay())
		assert.equal(state.subPhase, "FoodRace")
		local burger = foodBySlot(state, 1)
		local pizza = foodBySlot(state, 2)

		local sameFrame: { BossGymComedyRules.G07StepEvent }
		state, sameFrame = BossGymComedyRules.stepCheatDay(state, 0.05, burger.x, burger.z, {
			{ userId = 22, x = burger.x, z = burger.z, alive = true },
		})
		assert.equal(countG07Events(sameFrame, "CheatDayPlayerClaimed"), 1)
		assert.equal(countG07Events(sameFrame, "CheatDayBossClaimed"), 0)
		assert.equal(foodBySlot(state, 1).claimedBy, "Player")
		assert.equal(foodBySlot(state, 1).claimedByUserId, 22)
		assert.equal(state.playerClaimedCount, 1)
		assert.equal(state.bossClaimedCount, 0)

		state = enterFoodRace(startCheatDay())
		burger = foodBySlot(state, 1)
		local closer: { BossGymComedyRules.G07StepEvent }
		state, closer = BossGymComedyRules.stepCheatDay(state, 0.05, 0, 0, {
			{ userId = 9, x = burger.x + 3, z = burger.z, alive = true },
			{ userId = 4, x = burger.x + 1, z = burger.z, alive = true },
		})
		assert.equal(countG07Events(closer, "CheatDayPlayerClaimed"), 1)
		assert.equal(foodBySlot(state, 1).claimedByUserId, 4)

		state = enterFoodRace(startCheatDay())
		burger = foodBySlot(state, 1)
		local tied: { BossGymComedyRules.G07StepEvent }
		state, tied = BossGymComedyRules.stepCheatDay(state, 0.05, 0, 0, {
			{ userId = 30, x = burger.x, z = burger.z, alive = true },
			{ userId = 11, x = burger.x, z = burger.z, alive = true },
		})
		assert.equal(countG07Events(tied, "CheatDayPlayerClaimed"), 1)
		assert.equal(foodBySlot(state, 1).claimedByUserId, 11)

		state = enterFoodRace(startCheatDay())
		burger = foodBySlot(state, 1)
		pizza = foodBySlot(state, 2)
		local deadIgnored: { BossGymComedyRules.G07StepEvent }
		state, deadIgnored = BossGymComedyRules.stepCheatDay(state, 0.05, 0, 0, {
			{ userId = 2, x = burger.x, z = burger.z, alive = false },
			{ userId = 8, x = pizza.x, z = pizza.z },
		})
		assert.equal(foodBySlot(state, 1).claimedBy, "None")
		assert.equal(foodBySlot(state, 2).claimedBy, "Player")
		assert.equal(foodBySlot(state, 2).claimedByUserId, 8)
		assert.equal(countG07Events(deadIgnored, "CheatDayPlayerClaimed"), 1)
	end)

	t.test("G07 boss stolen pause retargets after a player steals the targeted dish", function()
		local state = enterFoodRace(startCheatDay())
		local target = state.targetSlotIndex
		assert.truthy(target ~= nil)
		local dish = foodBySlot(state, target :: number)
		local events: { BossGymComedyRules.G07StepEvent }
		state, events = BossGymComedyRules.stepCheatDay(state, 0.05, 0, 0, {
			{ userId = 5, x = dish.x, z = dish.z, alive = true },
		})
		assert.equal(countG07Events(events, "CheatDayPlayerClaimed"), 1)
		assert.equal(countG07Events(events, "CheatDayBossRetargeted"), 1)
		assert.truthy(state.targetSlotIndex ~= nil and state.targetSlotIndex ~= target)
		assert.near(state.bossStolenPauseRemaining, 1.10)

		local pausedBoss = foodBySlot(state, state.targetSlotIndex :: number)
		state, events = BossGymComedyRules.stepCheatDay(state, 0.50, pausedBoss.x, pausedBoss.z, {})
		assert.equal(countG07Events(events, "CheatDayBossClaimed"), 0)
		assert.equal(state.subPhase, "FoodRace")
		assert.truthy(state.bossStolenPauseRemaining > 0)

		state, events = BossGymComedyRules.stepCheatDay(state, 0.70, pausedBoss.x, pausedBoss.z, {})
		assert.equal(countG07Events(events, "CheatDayBossClaimed"), 1)
		assert.equal(state.subPhase, "BossEat")
		assert.equal(state.bossClaimedCount, 1)
	end)

	t.test("G07 players can claim remaining dishes by contact during FoodDrop, BossEat, and BellySlam", function()
		-- During FoodDrop
		local state = startCheatDay()
		local f1 = foodBySlot(state, 1)
		local evDrop: { BossGymComedyRules.G07StepEvent }
		state, evDrop = BossGymComedyRules.stepCheatDay(state, 0.1, 0, 0, {
			{ userId = 11, x = f1.x, z = f1.z, alive = true },
		})
		assert.equal(countG07Events(evDrop, "CheatDayPlayerClaimed"), 1)
		assert.equal(state.playerClaimedCount, 1)

		-- Enter FoodRace, boss eats dish 2 -> BossEat, player claims dish 3 during BossEat!
		state = enterFoodRace(state)
		local f2 = foodBySlot(state, 2)
		local f3 = foodBySlot(state, 3)
		state, _ = BossGymComedyRules.stepCheatDay(state, 0.1, f2.x, f2.z, {})
		assert.equal(state.subPhase, "BossEat")
		local evEat: { BossGymComedyRules.G07StepEvent }
		state, evEat = BossGymComedyRules.stepCheatDay(state, 0.1, f2.x, f2.z, {
			{ userId = 12, x = f3.x, z = f3.z, alive = true },
		})
		assert.equal(countG07Events(evEat, "CheatDayPlayerClaimed"), 1)
		assert.equal(state.playerClaimedCount, 2)
		assert.equal(state.bossClaimedCount, 1)
	end)

	t.test("G07 boss eat walks BellySlam single impact, race resume, Exhausted, and Resolved_Fed", function()
		local state = enterFoodRace(startCheatDay())
		local dish = foodBySlot(state, state.targetSlotIndex :: number)
		state = select(1, BossGymComedyRules.stepCheatDay(state, 0.05, dish.x, dish.z, {}))
		assert.equal(state.subPhase, "BossEat")
		assert.equal(state.bossClaimedCount, 1)

		state = select(1, BossGymComedyRules.stepCheatDay(state, 0.857, dish.x, dish.z, {}))
		assert.equal(state.subPhase, "BellySlam")
		assert.falsy(state.bellySlamImpactFired)

		local impactAt = 1.25 * (1.25 / 2.75)
		state = select(1, BossGymComedyRules.stepCheatDay(state, impactAt - 0.001, dish.x, dish.z, {}))
		assert.falsy(state.bellySlamImpactFired)
		local events: { BossGymComedyRules.G07StepEvent }
		state, events = BossGymComedyRules.stepCheatDay(state, 0.002, dish.x, dish.z, {})
		assert.equal(countG07Events(events, "CheatDayBellySlamImpact"), 1)
		assert.truthy(state.bellySlamImpactFired)
		assert.equal(state.bellySlamCount, 1)
		state, events = BossGymComedyRules.stepCheatDay(state, 0.05, dish.x, dish.z, {})
		assert.equal(countG07Events(events, "CheatDayBellySlamImpact"), 0)
		assert.equal(state.bellySlamCount, 1)

		state = select(1, BossGymComedyRules.stepCheatDay(state, 1.25, dish.x, dish.z, {}))
		assert.equal(state.subPhase, "FoodRace")
		assert.truthy(state.targetSlotIndex ~= nil)

		local remainingA = foodBySlot(state, state.targetSlotIndex :: number)
		state = select(1, BossGymComedyRules.stepCheatDay(state, 0.05, remainingA.x, remainingA.z, {}))
		assert.equal(state.subPhase, "BossEat")
		state = select(1, BossGymComedyRules.stepCheatDay(state, 0.857, remainingA.x, remainingA.z, {}))
		state = select(1, BossGymComedyRules.stepCheatDay(state, 1.25, remainingA.x, remainingA.z, {}))
		assert.equal(state.subPhase, "FoodRace")

		local last = foodBySlot(state, state.targetSlotIndex :: number)
		state = select(1, BossGymComedyRules.stepCheatDay(state, 0.05, last.x, last.z, {}))
		assert.equal(state.subPhase, "BossEat")
		state = select(1, BossGymComedyRules.stepCheatDay(state, 0.857, last.x, last.z, {}))
		state, events = BossGymComedyRules.stepCheatDay(state, 1.25, last.x, last.z, {})
		assert.equal(state.subPhase, "Exhausted")
		assert.equal(countG07Events(events, "CheatDayExhausted"), 1)
		state, events = BossGymComedyRules.stepCheatDay(state, 1.80, last.x, last.z, {})
		assert.equal(state.subPhase, "Resolved_Fed")
		assert.truthy(state.resolved)
		assert.falsy(state.grantTantrumDownReward)
		assert.equal(state.downDurationSec, 0)
		assert.equal(countG07Events(events, "CheatDayCompleted"), 1)
		assert.truthy(BossGymComedyRules.isTerminal(state))
	end)

	t.test("G07 3/3 all-stolen tantrum grants 5.0s Resolved_TantrumDown", function()
		local state = enterFoodRace(startCheatDay())
		for slotIndex = 1, 3 do
			local dish = foodBySlot(state, slotIndex)
			state = select(
				1,
				BossGymComedyRules.stepCheatDay(state, 0.05, 0, 0, {
					{ userId = 10 + slotIndex, x = dish.x, z = dish.z, alive = true },
				})
			)
		end
		assert.equal(state.subPhase, "Tantrum")
		assert.equal(state.playerClaimedCount, 3)
		assert.equal(state.bossClaimedCount, 0)
		local events: { BossGymComedyRules.G07StepEvent }
		state, events = BossGymComedyRules.stepCheatDay(state, 1.60, 0, 0, {})
		assert.equal(state.subPhase, "Resolved_TantrumDown")
		assert.truthy(state.resolved)
		assert.truthy(state.grantTantrumDownReward)
		assert.equal(state.downDurationSec, 5.0)
		assert.equal(countG07Events(events, "CheatDayTantrumKnockdown"), 1)
		assert.truthy(BossGymComedyRules.isTerminal(state))
	end)

	t.test("G07 race timeout exhausts remaining dishes into Resolved_Fed", function()
		local state = enterFoodRace(startCheatDay())
		state = select(1, BossGymComedyRules.stepCheatDay(state, 13.99, 0, 0, {}))
		assert.equal(state.subPhase, "FoodRace")
		local events: { BossGymComedyRules.G07StepEvent }
		state, events = BossGymComedyRules.stepCheatDay(state, 0.02, 0, 0, {})
		assert.equal(state.subPhase, "Exhausted")
		assert.equal(countG07Events(events, "CheatDayExhausted"), 1)
		state = select(1, BossGymComedyRules.stepCheatDay(state, 1.80, 0, 0, {}))
		assert.equal(state.subPhase, "Resolved_Fed")
		assert.falsy(state.grantTantrumDownReward)
	end)

	t.test("G07 player buff stacks to 2, refreshes duration, and expires", function()
		local first = BossGymComedyRules.grantCheatDayBuff(nil, 10, nil)
		assert.equal(first.stacks, 1)
		assert.equal(first.atkBonus, 0.25)
		assert.equal(first.atkMult, 1.25)
		assert.equal(first.expiresAt, 20)
		assert.equal(BossGymComedyRules.getCheatDayBuffAtkMult(first, 10), 1.25)

		local second = BossGymComedyRules.grantCheatDayBuff(first, 12, nil)
		assert.equal(second.stacks, 2)
		assert.equal(second.atkBonus, 0.50)
		assert.equal(second.atkMult, 1.50)
		assert.equal(second.expiresAt, 22)

		local capped = BossGymComedyRules.grantCheatDayBuff(second, 13, nil)
		assert.equal(capped.stacks, 2)
		assert.equal(capped.atkMult, 1.50)
		assert.equal(capped.expiresAt, 23)

		local stepped: BossGymComedyRules.CheatDayBuffState?
		local expired: boolean
		stepped, expired = BossGymComedyRules.stepCheatDayBuff(capped, 22.9)
		assert.truthy(stepped ~= nil)
		assert.falsy(expired)
		stepped, expired = BossGymComedyRules.stepCheatDayBuff(capped, 23)
		assert.equal(stepped, nil)
		assert.truthy(expired)
		assert.equal(BossGymComedyRules.getCheatDayBuffAtkMult(capped, 23), 1.0)
		stepped, expired = BossGymComedyRules.stepCheatDayBuff(nil, 23)
		assert.equal(stepped, nil)
		assert.falsy(expired)

		local refreshed = BossGymComedyRules.grantCheatDayBuff(capped, 23, nil)
		assert.equal(refreshed.stacks, 1)
		assert.equal(refreshed.expiresAt, 33)
	end)

	t.test("evaluateCheatDayBellySlamHit rejects NaN/Inf and uses radius", function()
		assert.truthy(BossGymComedyRules.evaluateCheatDayBellySlamHit(0, 0, 24, 10, 0))
		assert.truthy(BossGymComedyRules.evaluateCheatDayBellySlamHit(0, 0, 24, 24, 0))
		assert.falsy(BossGymComedyRules.evaluateCheatDayBellySlamHit(0, 0, 24, 24.01, 0))
		assert.falsy(BossGymComedyRules.evaluateCheatDayBellySlamHit(0, 0, 0, 0, 0))
		assert.falsy(BossGymComedyRules.evaluateCheatDayBellySlamHit(0 / 0, 0, 24, 0, 0))
		assert.falsy(BossGymComedyRules.evaluateCheatDayBellySlamHit(0, 0, math.huge, 0, 0))
		assert.falsy(BossGymComedyRules.evaluateCheatDayBellySlamHit(0, 0, 24, 0 / 0, 0))
	end)

	t.test("Tail-break and abort cancel every G07 subPhase and never grant the tantrum reward", function()
		local phases: { BossGymComedyRules.CheatDayState } = {}
		local drop = startCheatDay()
		table.insert(phases, drop)
		local racing = enterFoodRace(drop)
		table.insert(phases, racing)
		local dish = foodBySlot(racing, racing.targetSlotIndex :: number)
		local eating = select(1, BossGymComedyRules.stepCheatDay(racing, 0.05, dish.x, dish.z, {}))
		assert.equal(eating.subPhase, "BossEat")
		table.insert(phases, eating)
		local slamming = select(1, BossGymComedyRules.stepCheatDay(eating, 0.857, dish.x, dish.z, {}))
		assert.equal(slamming.subPhase, "BellySlam")
		table.insert(phases, slamming)

		local tantrum = enterFoodRace(startCheatDay())
		for slotIndex = 1, 3 do
			local food = foodBySlot(tantrum, slotIndex)
			tantrum = select(
				1,
				BossGymComedyRules.stepCheatDay(tantrum, 0.05, 0, 0, {
					{ userId = slotIndex, x = food.x, z = food.z, alive = true },
				})
			)
		end
		assert.equal(tantrum.subPhase, "Tantrum")
		table.insert(phases, tantrum)

		local exhausted = enterFoodRace(startCheatDay())
		exhausted = select(1, BossGymComedyRules.stepCheatDay(exhausted, 14.0, 0, 0, {}))
		assert.equal(exhausted.subPhase, "Exhausted")
		table.insert(phases, exhausted)

		for _, phaseState in phases do
			local cancelled: boolean
			local nextState: BossGymComedyRules.CheatDayState
			nextState, cancelled = BossGymComedyRules.onCheatDayBossTailBroken(phaseState)
			assert.truthy(cancelled)
			assert.equal(nextState.subPhase, "Cancelled_TailBroken")
			assert.falsy(nextState.grantTantrumDownReward)
			assert.equal(nextState.downDurationSec, 0)
			assert.truthy(BossGymComedyRules.isTerminal(nextState))
		end

		local aborted = BossGymComedyRules.cancelCheatDay(enterFoodRace(startCheatDay()))
		assert.equal(aborted.subPhase, "Cancelled_Aborted")
		assert.falsy(aborted.grantTantrumDownReward)
		assert.truthy(BossGymComedyRules.isTerminal(aborted))
	end)

	t.test("G07 sanitizes NaN/Inf/negative dt and loads BossG07 consts", function()
		local state = startCheatDay()
		local events: { BossGymComedyRules.G07StepEvent }
		state, events = BossGymComedyRules.stepCheatDay(state, 0 / 0, 0, 0, {})
		assert.equal(state.subPhase, "FoodDrop")
		assert.equal(#events, 0)
		state, events = BossGymComedyRules.stepCheatDay(state, -1, 0, 0, {})
		assert.equal(state.subPhaseElapsed, 0)
		state, events = BossGymComedyRules.stepCheatDay(state, math.huge, 0, 0, {})
		assert.equal(state.subPhase, "FoodDrop")

		local defaults = BossGymComedyRules.resolveConfig({ g07PickupRadius = 0 / 0, g07TantrumDownSec = 4.5 })
		assert.equal(defaults.g07PickupRadius, 7.0)
		assert.equal(defaults.g07TantrumDownSec, 4.5)
		assert.equal(BossGymComedyRules.resolveConfig({ g07RaceTimeoutSec = math.huge }).g07RaceTimeoutSec, 14.0)

		local loaded = DungeonTableLoader.build(loadTables())
		local comedy = loaded.bossComedyConfig
		assert.truthy(comedy ~= nil)
		assert.equal((comedy :: any).g07RaceTimeoutSec, 14)
		assert.equal((comedy :: any).g07PickupRadius, 7)
		assert.equal((comedy :: any).g07BellySlamRadius, 24)
		assert.equal((comedy :: any).g07BellySlamDamageMult, 1.15)
		assert.equal((comedy :: any).g07PlayerHealRatio, 0.25)
		assert.equal((comedy :: any).g07PlayerAtkBonusPerStack, 0.25)
		assert.equal((comedy :: any).g07PlayerBuffDurationSec, 10)
		assert.equal((comedy :: any).g07TantrumDownSec, 5)
	end)

	local function flexBattleCtx(overrides: { [string]: any }?): BossGymComedyRules.FlexBattlePlacementContext
		local ctx: any = {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			monsterId = 113,
			doorways = {
				{ x = 0, z = 75, widthStuds = 16 },
				{ x = -75, z = 0, widthStuds = 16 },
				{ x = 75, z = 0, widthStuds = 16 },
			},
			forbiddenCircles = {},
			baseAngleRad = 0,
		}
		if overrides ~= nil then
			for key, value in overrides do
				ctx[key] = value
			end
		end
		return ctx
	end

	local function mustFlexBattle(
		ctx: BossGymComedyRules.FlexBattlePlacementContext
	): BossGymComedyRules.FlexBattlePlacement
		local placement = BossGymComedyRules.resolveFlexBattlePlacement(ctx)
		if placement == nil then
			error("expected flex-battle placement", 2)
		end
		return placement
	end

	local function startFlexBattle(
		monsterId: number?,
		config: BossGymComedyRules.ComedyConfig?
	): BossGymComedyRules.FlexBattleState
		local id = monsterId or 113
		local placement = mustFlexBattle(flexBattleCtx({ monsterId = id }))
		return BossGymComedyRules.createFlexBattleState(21, placement, id, 12, config)
	end

	local function enterFlexBattleTelegraph(
		state: BossGymComedyRules.FlexBattleState
	): BossGymComedyRules.FlexBattleState
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 1.20, state.podiumX, state.podiumZ))
		return select(1, BossGymComedyRules.stepFlexBattle(state, 0.05, state.podiumX, state.podiumZ))
	end

	local function enterFlexBattleWindow(state: BossGymComedyRules.FlexBattleState): BossGymComedyRules.FlexBattleState
		state = enterFlexBattleTelegraph(state)
		return select(
			1,
			BossGymComedyRules.stepFlexBattle(state, state.roundTelegraphSec, state.podiumX, state.podiumZ)
		)
	end

	local function countG08Events(events: { BossGymComedyRules.G08StepEvent }, kind: string): number
		local count = 0
		for _, event in events do
			if event.kind == kind then
				count += 1
			end
		end
		return count
	end

	t.test("G08 TASK-305 constants and B13/B15 helpers", function()
		assert.equal(BossGymComedyRules.FLEX_BATTLE_PODIUM_PREFAB_NAME, "G08FlexPodium")
		assert.equal(BossGymComedyRules.FLEX_BATTLE_POSE_CLIP_NAME, "Boss_Gym_Intro_Flex")
		assert.near(BossGymComedyRules.FLEX_BATTLE_POSE_CLIP_LENGTH_SEC, 1.967)
		assert.equal(BossGymComedyRules.FLEX_BATTLE_POSE_SPEED_MULT, 1.0)
		assert.truthy(BossGymComedyRules.FLEX_BATTLE_POSE_LOOPED)
		assert.equal(BossGymComedyRules.FLEX_BATTLE_FLINCH_CLIP_NAME, "Boss_Common_HitFlinch")
		assert.near(BossGymComedyRules.FLEX_BATTLE_FLINCH_CLIP_LENGTH_SEC, 0.320)
		assert.equal(BossGymComedyRules.FLEX_BATTLE_FLINCH_SPEED_MULT, 0.58181818)
		assert.equal(BossGymComedyRules.FLEX_BATTLE_COLLAPSE_CLIP_NAME, "Boss_Gym_Defeat_FallBack")
		assert.near(BossGymComedyRules.FLEX_BATTLE_COLLAPSE_CLIP_LENGTH_SEC, 1.967)
		assert.equal(BossGymComedyRules.FLEX_BATTLE_COLLAPSE_GROGGY_CROSSFADE_SEC, 0.35)
		assert.equal(BossGymComedyRules.FLEX_BATTLE_SHOCKWAVE_CLIP_NAME, "Boss_Common_StompWave")
		assert.near(BossGymComedyRules.FLEX_BATTLE_SHOCKWAVE_CLIP_LENGTH_SEC, 1.867)
		assert.equal(BossGymComedyRules.FLEX_BATTLE_SHOCKWAVE_SPEED_MULT, 1.77777778)
		assert.equal(BossGymComedyRules.FLEX_BATTLE_SHOCKWAVE_IMPACT_NORMALIZED, 0.39285715)
		assert.equal(BossGymComedyRules.getFlexBattlePodiumScale(113), 1.22)
		assert.equal(BossGymComedyRules.getFlexBattlePodiumScale(115), 1.00)
		assert.equal(BossGymComedyRules.getFlexBattlePodiumScale(nil), 1.00)
		assert.equal(BossGymComedyRules.getFlexBattleDeckTopY(113), 1.0004)
		assert.equal(BossGymComedyRules.getFlexBattleDeckTopY(115), 0.82)
		assert.equal(BossGymComedyRules.getFlexBattleDeckTopY(nil), 0.82)
		assert.deepEqual(BossGymComedyRules.getFlexBattleTimingRadii(113), { outerRadius = 22, innerRadius = 12 })
		assert.deepEqual(BossGymComedyRules.getFlexBattleTimingRadii(115), { outerRadius = 22, innerRadius = 11 })
		assert.deepEqual(BossGymComedyRules.getFlexBattleTimingRadii(nil), { outerRadius = 22, innerRadius = 11 })
		assert.equal(BossGymComedyRules.getFlexBattleCollapseBaselineLift(113), 0.10)
		assert.equal(BossGymComedyRules.getFlexBattleCollapseBaselineLift(115), 0.20)
		assert.equal(BossGymComedyRules.getFlexBattleCollapseBaselineLift(nil), 0.15)
		local t1, w1 = BossGymComedyRules.getFlexBattleRoundDurations(1)
		local t2, w2 = BossGymComedyRules.getFlexBattleRoundDurations(2)
		local t3, w3 = BossGymComedyRules.getFlexBattleRoundDurations(3)
		assert.near(t1, 1.15)
		assert.near(w1, 0.65)
		assert.near(t2, 1.00)
		assert.near(w2, 0.58)
		assert.near(t3, 0.85)
		assert.near(w3, 0.51)
	end)

	t.test("flex-battle placement prefers center and honors doorways, B13 braziers, and all-blocked nil", function()
		local open = mustFlexBattle(flexBattleCtx({ doorways = {}, forbiddenCircles = {} }))
		assert.equal(open.podiumX, 0)
		assert.equal(open.podiumZ, 0)
		assert.equal(open.facingYawRad, 0)
		assert.equal(open.podiumScale, 1.22)
		assert.equal(open.deckTopY, 1.0004)
		assert.equal(open.outerRingRadius, 22)
		assert.equal(open.innerRingRadius, 12)

		local withDoors = mustFlexBattle(flexBattleCtx())
		assert.truthy(dist(withDoors.podiumX, withDoors.podiumZ, 0, 0) + 14 <= 75)
		assert.truthy(dist(withDoors.podiumX, withDoors.podiumZ, 0, 75) >= 20)
		assert.truthy(dist(withDoors.podiumX, withDoors.podiumZ, -75, 0) >= 20)
		assert.truthy(dist(withDoors.podiumX, withDoors.podiumZ, 75, 0) >= 20)

		local b15 = mustFlexBattle(flexBattleCtx({ monsterId = 115 }))
		assert.equal(b15.podiumScale, 1.00)
		assert.equal(b15.deckTopY, 0.82)
		assert.equal(b15.innerRingRadius, 11)

		assert.equal(BossGymComedyRules.resolveFlexBattlePlacement(flexBattleCtx({ arenaRadius = 0 })), nil)
		assert.equal(BossGymComedyRules.resolveFlexBattlePlacement(flexBattleCtx({ arenaRadius = 0 / 0 })), nil)
		assert.equal(BossGymComedyRules.resolveFlexBattlePlacement(flexBattleCtx({ bossX = 0 / 0 })), nil)
		assert.equal(BossGymComedyRules.resolveFlexBattlePlacement(flexBattleCtx({ arenaRadius = -4 })), nil)

		local blockedCenter = mustFlexBattle(flexBattleCtx({
			forbiddenCircles = {
				{ x = 0, z = 0, radius = 4 },
			},
		}))
		assert.truthy(dist(blockedCenter.podiumX, blockedCenter.podiumZ, 0, 0) > 1)
		assert.truthy(dist(blockedCenter.podiumX, blockedCenter.podiumZ, 0, 0) + 14 <= 75)

		local braziers = {
			{ x = 37.5, z = 0, radius = 12 },
			{ x = -18.75, z = 32.475, radius = 12 },
			{ x = -18.75, z = -32.475, radius = 12 },
		}
		local aroundBraziers = mustFlexBattle(flexBattleCtx({ forbiddenCircles = braziers }))
		for _, brazier in braziers do
			assert.truthy(dist(aroundBraziers.podiumX, aroundBraziers.podiumZ, brazier.x, brazier.z) >= 24)
		end

		local blockedDoor = BossGymComedyRules.resolveFlexBattlePlacement(flexBattleCtx({
			doorways = {
				{ x = 0, z = 0, widthStuds = 400 },
			},
		}))
		assert.equal(blockedDoor, nil)

		assert.equal(
			BossGymComedyRules.resolveFlexBattlePlacement(flexBattleCtx({
				forbiddenCircles = {
					{ x = 0, z = 0, radius = 80 },
				},
			})),
			nil
		)
	end)

	t.test("G08 PodiumDrop to RunToPodium arrival and timeout fallback", function()
		local state = startFlexBattle(113)
		assert.equal(state.subPhase, "PodiumDrop")
		local events: { BossGymComedyRules.G08StepEvent }
		state, events = BossGymComedyRules.stepFlexBattle(state, 1.19, 40, 0)
		assert.equal(state.subPhase, "PodiumDrop")
		assert.equal(#events, 0)
		state, events = BossGymComedyRules.stepFlexBattle(state, 0.02, 40, 0)
		assert.equal(state.subPhase, "RunToPodium")
		assert.equal(countG08Events(events, "FlexBattleRunStarted"), 1)

		local arrived = select(1, BossGymComedyRules.stepFlexBattle(state, 0.05, state.podiumX, state.podiumZ))
		assert.equal(arrived.subPhase, "RoundTelegraph")
		assert.equal(arrived.roundIndex, 1)
		assert.near(arrived.roundTelegraphSec, 1.15)
		assert.near(arrived.roundWindowSec, 0.65)

		local timedOut = select(1, BossGymComedyRules.stepFlexBattle(state, 4.0, 40, 0))
		assert.equal(timedOut.subPhase, "RoundTelegraph")
		assert.equal(timedOut.roundIndex, 1)
	end)

	t.test("G08 round telegraph and window shorten across rounds 1..3", function()
		local state = enterFlexBattleTelegraph(startFlexBattle(113))
		assert.equal(state.subPhase, "RoundTelegraph")
		assert.near(state.roundTelegraphSec, 1.15)
		assert.near(state.roundWindowSec, 0.65)
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 1.15, state.podiumX, state.podiumZ))
		assert.equal(state.subPhase, "FlexWindow")
		state = select(1, BossGymComedyRules.onFlexBattleBossHit(state, 11))
		assert.equal(state.subPhase, "RoundResult")
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 0.55, state.podiumX, state.podiumZ))
		assert.equal(state.subPhase, "RoundTelegraph")
		assert.equal(state.roundIndex, 2)
		assert.near(state.roundTelegraphSec, 1.00)
		assert.near(state.roundWindowSec, 0.58)
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 1.00, state.podiumX, state.podiumZ))
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 0.58, state.podiumX, state.podiumZ))
		assert.equal(state.subPhase, "RoundResult")
		assert.equal(state.lastRoundWinner, "Boss")
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 1.05, state.podiumX, state.podiumZ))
		assert.equal(state.subPhase, "RoundTelegraph")
		assert.equal(state.roundIndex, 3)
		assert.near(state.roundTelegraphSec, 0.85)
		assert.near(state.roundWindowSec, 0.51)
	end)

	t.test("G08 FlexWindow counter walks RoundResult, PrideCollapse, and 5.5s Resolved_PlayerWin", function()
		local state = enterFlexBattleWindow(startFlexBattle(113))
		assert.equal(state.subPhase, "FlexWindow")
		local outcome: BossGymComedyRules.FlexBattleHitOutcome
		local events: { BossGymComedyRules.G08StepEvent }
		state, outcome, events = BossGymComedyRules.onFlexBattleBossHit(state, 11)
		assert.equal(outcome, "PlayerRoundWon")
		assert.equal(countG08Events(events, "FlexBattleRoundWonByPlayer"), 1)
		assert.equal(state.playerWins, 1)
		assert.equal(state.lastWinnerUserId, 11)
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 0.55, state.podiumX, state.podiumZ))
		assert.equal(state.subPhase, "RoundTelegraph")
		assert.equal(state.roundIndex, 2)
		state =
			select(1, BossGymComedyRules.stepFlexBattle(state, state.roundTelegraphSec, state.podiumX, state.podiumZ))
		state = select(1, BossGymComedyRules.onFlexBattleBossHit(state, 11))
		assert.equal(state.playerWins, 2)
		state, events = BossGymComedyRules.stepFlexBattle(state, 0.55, state.podiumX, state.podiumZ)
		assert.equal(state.subPhase, "PrideCollapse")
		assert.equal(countG08Events(events, "FlexBattlePrideCollapseStarted"), 1)
		state, events = BossGymComedyRules.stepFlexBattle(state, 1.90, state.podiumX, state.podiumZ)
		assert.equal(state.subPhase, "Resolved_PlayerWin")
		assert.equal(countG08Events(events, "FlexBattleCollapseKnockdown"), 1)
		assert.truthy(state.grantCollapseDownReward)
		assert.equal(state.downDurationSec, 5.5)
		assert.truthy(BossGymComedyRules.isTerminal(state))
	end)

	t.test("G08 2-1 player victory still grants PrideCollapse after a boss round win", function()
		local state = enterFlexBattleWindow(startFlexBattle(115))
		state = select(1, BossGymComedyRules.onFlexBattleBossHit(state, 21))
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 0.55, state.podiumX, state.podiumZ))
		state =
			select(1, BossGymComedyRules.stepFlexBattle(state, state.roundTelegraphSec, state.podiumX, state.podiumZ))
		state = select(1, BossGymComedyRules.stepFlexBattle(state, state.roundWindowSec, state.podiumX, state.podiumZ))
		assert.equal(state.bossWins, 1)
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 1.05, state.podiumX, state.podiumZ))
		assert.equal(state.roundIndex, 3)
		state =
			select(1, BossGymComedyRules.stepFlexBattle(state, state.roundTelegraphSec, state.podiumX, state.podiumZ))
		state = select(1, BossGymComedyRules.onFlexBattleBossHit(state, 21))
		assert.equal(state.playerWins, 2)
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 0.55, state.podiumX, state.podiumZ))
		assert.equal(state.subPhase, "PrideCollapse")
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 1.90, state.podiumX, state.podiumZ))
		assert.equal(state.subPhase, "Resolved_PlayerWin")
		assert.equal(state.downDurationSec, 5.5)
	end)

	t.test("G08 early grace ignores trailing swings; per-userId lockout blocks the spammer only", function()
		local state = enterFlexBattleTelegraph(startFlexBattle(113))
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 0.19, state.podiumX, state.podiumZ))
		local outcome: BossGymComedyRules.FlexBattleHitOutcome
		local events: { BossGymComedyRules.G08StepEvent }
		state, outcome, events = BossGymComedyRules.onFlexBattleBossHit(state, 11)
		assert.equal(outcome, "Ignored")
		assert.equal(#events, 0)
		assert.equal(state.earlyLockoutUntil[11], nil)

		state = select(1, BossGymComedyRules.stepFlexBattle(state, 0.90, state.podiumX, state.podiumZ))
		assert.equal(state.subPhase, "RoundTelegraph")
		state, outcome, events = BossGymComedyRules.onFlexBattleBossHit(state, 11)
		assert.equal(outcome, "EarlyLockedOut")
		assert.equal(countG08Events(events, "FlexBattleEarlyMiss"), 1)
		assert.truthy(state.earlyLockoutUntil[11] ~= nil)

		state = select(1, BossGymComedyRules.stepFlexBattle(state, 0.06, state.podiumX, state.podiumZ))
		assert.equal(state.subPhase, "FlexWindow")
		state, outcome, events = BossGymComedyRules.onFlexBattleBossHit(state, 11)
		assert.equal(outcome, "LockedOut")
		assert.equal(#events, 0)
		assert.equal(state.subPhase, "FlexWindow")

		state, outcome, events = BossGymComedyRules.onFlexBattleBossHit(state, 22)
		assert.equal(outcome, "PlayerRoundWon")
		assert.equal(state.lastWinnerUserId, 22)
		assert.equal(state.playerWins, 1)
	end)

	t.test("G08 boss 2-0 win fires one round shockwave then champion shockwave into Resolved_BossWin", function()
		local state = enterFlexBattleWindow(startFlexBattle(113))
		state = select(1, BossGymComedyRules.stepFlexBattle(state, state.roundWindowSec, state.podiumX, state.podiumZ))
		assert.equal(state.subPhase, "RoundResult")
		assert.equal(state.bossWins, 1)
		local events: { BossGymComedyRules.G08StepEvent }
		state, events = BossGymComedyRules.stepFlexBattle(state, 0.40, state.podiumX, state.podiumZ)
		assert.equal(countG08Events(events, "FlexBattleShockwaveImpact"), 0)
		state, events = BossGymComedyRules.stepFlexBattle(state, 0.02, state.podiumX, state.podiumZ)
		assert.equal(countG08Events(events, "FlexBattleShockwaveImpact"), 1)
		assert.equal(events[1].radius, 22)
		assert.equal(events[1].damageMult, 1.00)
		assert.falsy(events[1].isChampion)
		state, events = BossGymComedyRules.stepFlexBattle(state, 0.20, state.podiumX, state.podiumZ)
		assert.equal(countG08Events(events, "FlexBattleShockwaveImpact"), 0)
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 0.43, state.podiumX, state.podiumZ))
		assert.equal(state.subPhase, "RoundTelegraph")
		assert.equal(state.roundIndex, 2)
		assert.equal(state.shockwaveCount, 1)

		state =
			select(1, BossGymComedyRules.stepFlexBattle(state, state.roundTelegraphSec, state.podiumX, state.podiumZ))
		state = select(1, BossGymComedyRules.stepFlexBattle(state, state.roundWindowSec, state.podiumX, state.podiumZ))
		assert.equal(state.bossWins, 2)
		state, events = BossGymComedyRules.stepFlexBattle(state, 1.05, state.podiumX, state.podiumZ)
		assert.equal(countG08Events(events, "FlexBattleShockwaveImpact"), 1)
		assert.equal(state.subPhase, "ChampionPose")
		assert.equal(state.shockwaveCount, 2)
		state, events = BossGymComedyRules.stepFlexBattle(state, 0.42, state.podiumX, state.podiumZ)
		assert.equal(countG08Events(events, "FlexBattleShockwaveImpact"), 1)
		assert.equal(events[1].radius, 26)
		assert.equal(events[1].damageMult, 1.25)
		assert.truthy(events[1].isChampion)
		state, events = BossGymComedyRules.stepFlexBattle(state, 0.20, state.podiumX, state.podiumZ)
		assert.equal(countG08Events(events, "FlexBattleShockwaveImpact"), 0)
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 0.43, state.podiumX, state.podiumZ))
		assert.equal(state.subPhase, "Exhausted")
		assert.equal(state.shockwaveCount, 3)
		state, events = BossGymComedyRules.stepFlexBattle(state, 1.80, state.podiumX, state.podiumZ)
		assert.equal(state.subPhase, "Resolved_BossWin")
		assert.equal(countG08Events(events, "FlexBattleCompleted"), 1)
		assert.falsy(state.grantCollapseDownReward)
		assert.equal(state.downDurationSec, 0)
	end)

	t.test("evaluateFlexBattleShockwaveHit rejects NaN/Inf and uses radius", function()
		assert.truthy(BossGymComedyRules.evaluateFlexBattleShockwaveHit(0, 0, 22, 10, 0))
		assert.truthy(BossGymComedyRules.evaluateFlexBattleShockwaveHit(0, 0, 22, 22, 0))
		assert.falsy(BossGymComedyRules.evaluateFlexBattleShockwaveHit(0, 0, 22, 22.01, 0))
		assert.falsy(BossGymComedyRules.evaluateFlexBattleShockwaveHit(0, 0, 0, 0, 0))
		assert.falsy(BossGymComedyRules.evaluateFlexBattleShockwaveHit(0 / 0, 0, 22, 0, 0))
		assert.falsy(BossGymComedyRules.evaluateFlexBattleShockwaveHit(0, 0, math.huge, 0, 0))
		assert.falsy(BossGymComedyRules.evaluateFlexBattleShockwaveHit(0, 0, 22, 0 / 0, 0))
	end)

	t.test("Tail-break and abort cancel every G08 subPhase and never grant the collapse reward", function()
		local phases: { BossGymComedyRules.FlexBattleState } = {}
		local drop = startFlexBattle(113)
		table.insert(phases, drop)
		local running = select(1, BossGymComedyRules.stepFlexBattle(drop, 1.20, 40, 0))
		assert.equal(running.subPhase, "RunToPodium")
		table.insert(phases, running)
		local telegraph = enterFlexBattleTelegraph(startFlexBattle(113))
		table.insert(phases, telegraph)
		local window = enterFlexBattleWindow(startFlexBattle(113))
		table.insert(phases, window)
		local playerResult = select(1, BossGymComedyRules.onFlexBattleBossHit(window, 11))
		table.insert(phases, playerResult)
		local collapse = playerResult
		collapse = select(1, BossGymComedyRules.stepFlexBattle(collapse, 0.55, collapse.podiumX, collapse.podiumZ))
		collapse = select(
			1,
			BossGymComedyRules.stepFlexBattle(collapse, collapse.roundTelegraphSec, collapse.podiumX, collapse.podiumZ)
		)
		collapse = select(1, BossGymComedyRules.onFlexBattleBossHit(collapse, 11))
		collapse = select(1, BossGymComedyRules.stepFlexBattle(collapse, 0.55, collapse.podiumX, collapse.podiumZ))
		assert.equal(collapse.subPhase, "PrideCollapse")
		table.insert(phases, collapse)

		local bossWindow = enterFlexBattleWindow(startFlexBattle(115))
		local bossResult = select(
			1,
			BossGymComedyRules.stepFlexBattle(
				bossWindow,
				bossWindow.roundWindowSec,
				bossWindow.podiumX,
				bossWindow.podiumZ
			)
		)
		table.insert(phases, bossResult)
		local champion = bossResult
		champion = select(1, BossGymComedyRules.stepFlexBattle(champion, 1.05, champion.podiumX, champion.podiumZ))
		champion = select(
			1,
			BossGymComedyRules.stepFlexBattle(champion, champion.roundTelegraphSec, champion.podiumX, champion.podiumZ)
		)
		champion = select(
			1,
			BossGymComedyRules.stepFlexBattle(champion, champion.roundWindowSec, champion.podiumX, champion.podiumZ)
		)
		champion = select(1, BossGymComedyRules.stepFlexBattle(champion, 1.05, champion.podiumX, champion.podiumZ))
		assert.equal(champion.subPhase, "ChampionPose")
		table.insert(phases, champion)
		local exhausted =
			select(1, BossGymComedyRules.stepFlexBattle(champion, 1.05, champion.podiumX, champion.podiumZ))
		assert.equal(exhausted.subPhase, "Exhausted")
		table.insert(phases, exhausted)

		for _, phaseState in phases do
			local cancelled: boolean
			local nextState: BossGymComedyRules.FlexBattleState
			nextState, cancelled = BossGymComedyRules.onFlexBattleBossTailBroken(phaseState)
			assert.truthy(cancelled)
			assert.equal(nextState.subPhase, "Cancelled_TailBroken")
			assert.falsy(nextState.grantCollapseDownReward)
			assert.equal(nextState.downDurationSec, 0)
			assert.truthy(BossGymComedyRules.isTerminal(nextState))
		end

		local aborted = BossGymComedyRules.cancelFlexBattle(enterFlexBattleWindow(startFlexBattle(113)))
		assert.equal(aborted.subPhase, "Cancelled_Aborted")
		assert.falsy(aborted.grantCollapseDownReward)
		assert.truthy(BossGymComedyRules.isTerminal(aborted))
	end)

	t.test("G08 sanitizes NaN/Inf/negative dt and loads BossG08 consts", function()
		local state = startFlexBattle(113)
		local events: { BossGymComedyRules.G08StepEvent }
		state, events = BossGymComedyRules.stepFlexBattle(state, 0 / 0, 0, 0)
		assert.equal(state.subPhase, "PodiumDrop")
		assert.equal(#events, 0)
		state, events = BossGymComedyRules.stepFlexBattle(state, -1, 0, 0)
		assert.equal(state.subPhaseElapsed, 0)
		state, events = BossGymComedyRules.stepFlexBattle(state, math.huge, 0, 0)
		assert.equal(state.subPhase, "PodiumDrop")

		local ignored: BossGymComedyRules.FlexBattleHitOutcome
		state, ignored = BossGymComedyRules.onFlexBattleBossHit(state, 0 / 0)
		assert.equal(ignored, "Ignored")

		local defaults = BossGymComedyRules.resolveConfig({ g08WinsRequired = 0 / 0, g08CollapseDownSec = 4.5 })
		assert.equal(defaults.g08WinsRequired, 2)
		assert.equal(defaults.g08CollapseDownSec, 4.5)
		assert.equal(BossGymComedyRules.resolveConfig({ g08TelegraphBaseSec = math.huge }).g08TelegraphBaseSec, 1.15)

		local loaded = DungeonTableLoader.build(loadTables())
		local comedy = loaded.bossComedyConfig
		assert.truthy(comedy ~= nil)
		assert.equal((comedy :: any).g08WinsRequired, 2)
		assert.equal((comedy :: any).g08TelegraphBaseSec, 1.15)
		assert.equal((comedy :: any).g08WindowBaseSec, 0.65)
		assert.equal((comedy :: any).g08EarlyLockoutSec, 0.4)
		assert.equal((comedy :: any).g08RoundShockwaveRadius, 22)
		assert.equal((comedy :: any).g08ChampionShockwaveRadius, 26)
		assert.equal((comedy :: any).g08ChampionShockwaveDamageMult, 1.25)
		assert.equal((comedy :: any).g08CollapseDownSec, 5.5)
	end)

	t.test("TASK-310 unified 1.20s intro flow, pattern emote profiles, and 150% presentation scale", function()
		assert.near(BossGymComedyRules.EMOTE_NOTICE_DELAY_SEC, 0.20)
		assert.near(BossGymComedyRules.EMOTE_DURATION_SEC, 1.00)
		assert.near(BossGymComedyRules.EMOTE_TOTAL_INTRO_SEC, 1.20)
		assert.near(BossGymComedyRules.PRESENTATION_SCALE_MULT, 1.50)

		local cfg = BossGymComedyRules.getDefaultConfig()
		assert.near(cfg.g01SpottedSec, 1.20)
		assert.near(cfg.g02SpottedSec, 1.20)
		assert.near(cfg.g03DropSec, 1.20)
		assert.near(cfg.g04DropSec, 1.20)
		assert.near(cfg.g05DropSec, 1.20)
		assert.near(cfg.g06DropSec, 1.20)
		assert.near(cfg.g07DropSec, 1.20)
		assert.near(cfg.g08DropSec, 1.20)

		-- Verify G03 Barbell stays in BarbellDrop at 1.00s (no premature run) and transitions at 1.20s
		local barbellPlacement = BossGymComedyRules.resolveBarbellPlacement({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossScale = 1.30,
			monsterId = 113,
		})
		assert.truthy(barbellPlacement ~= nil)
		local g03 = BossGymComedyRules.createSquatState(1, barbellPlacement :: any, 1000, 0)
		local g03At1s, g03Ev1 = BossGymComedyRules.stepSquat(g03, 1.00, 0, 0)
		assert.equal(g03At1s.subPhase, "BarbellDrop")
		assert.equal(#g03Ev1, 0)
		local g03At12s, g03Ev2 = BossGymComedyRules.stepSquat(g03At1s, 0.20, 0, 0)
		assert.equal(g03At12s.subPhase, "RunningToBarbell")
		assert.equal(#g03Ev2, 1)

		local patterns: { BossGymComedyRules.ComedyPatternId } =
			{ "G01", "G02", "G03", "G04", "G05", "G06", "G07", "G08" }
		for _, pid in ipairs(patterns) do
			local profile = BossGymComedyRules.getPatternEmoteProfile(pid)
			assert.equal(profile.patternId, pid)
			assert.equal(profile.initialEmote, "Surprised")
			assert.near(profile.noticeDelaySec, 0.20)
			assert.near(profile.durationSec, 1.00)
			assert.truthy(profile.flipAtSec > 0 and profile.flipAtSec < profile.durationSec)
			assert.truthy(type(profile.sfxCue) == "string" and #profile.sfxCue > 0)
		end

		local sw, sh = BossGymComedyRules.scalePresentationSize(4.6, 1.8)
		assert.near(sw, 6.9)
		assert.near(sh, 2.7)
		local zw, zh = BossGymComedyRules.scalePresentationSize(-2, 0 / 0)
		assert.equal(zw, 0)
		assert.equal(zh, 0)
	end)

	t.test("rules module stays pure Luau with strict mode and zero engine globals", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau") :: string
		assert.equal(string.sub(source, 1, 9), "--!strict")
		local code = string.gsub(source, "%-%-[^\n]*", "")
		for _, banned in ipairs({
			"game",
			"workspace",
			"RunService",
			"Players",
			"Instance",
			"task",
			"tick",
			"os",
			"Random",
			"Enum",
			"Vector3",
			"CFrame",
		}) do
			assert.falsy(string.find(code, "%f[%w_]" .. banned .. "%f[^%w_]"), "forbidden global " .. banned)
		end
	end)
end
