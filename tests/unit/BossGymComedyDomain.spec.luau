--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local BossCombatFSM = require("../../src/ReplicatedStorage/Shared/Rules/BossCombatFSM")
local BossGymComedyRules = require("../../src/ReplicatedStorage/Shared/Rules/BossGymComedyRules")
local BossHazardRules = require("../../src/ReplicatedStorage/Shared/Rules/BossHazardRules")
local DungeonRuntimeDomain = require("../../src/ServerScriptService/Server/Domain/DungeonRuntimeDomain")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadData()
	return DungeonTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	})
end

local function zeroRng(): number
	return 0
end

local function makeContext(
	bossX: number,
	bossZ: number,
	bossScale: number?,
	forbidden: { any }?
): DungeonRuntimeDomain.ComedyStepContext
	return {
		bossX = bossX,
		bossZ = bossZ,
		arenaCenterX = 0,
		arenaCenterZ = 0,
		arenaRadius = 75,
		bossScale = bossScale,
		doorways = {
			{ x = 0, z = 75, widthStuds = 16 },
			{ x = -75, z = 0, widthStuds = 16 },
			{ x = 75, z = 0, widthStuds = 16 },
		},
		forbiddenCircles = forbidden,
		baseAngleRad = 0,
	}
end

local function setupBossEncounter(
	data: DungeonTableLoader.LoadedDungeonData,
	floorNumber: number,
	userIds: { number },
	fixturePatternId: BossGymComedyRules.ComedyPatternId?
)
	if fixturePatternId ~= nil then
		local floorCfg = data.floorsByNumber[floorNumber]
		if floorCfg ~= nil then
			floorCfg.bossComedyPool = { fixturePatternId }
		end
	end
	local world = DungeonRuntimeDomain.createWorld(data)
	local ownerId = userIds[1]
	local okCreate, created =
		DungeonRuntimeDomain.createInstance(world, data, ownerId, 1, floorNumber, 99, 0, "Party", 15)
	if not okCreate then
		error("createInstance failed: " .. tostring(created))
	end
	world = created :: DungeonRuntimeDomain.DungeonWorldState
	for i = 2, #userIds do
		local okJoin, joined = DungeonRuntimeDomain.joinInstance(world, data, userIds[i], ownerId, 99, 0, 15)
		if not okJoin then
			error("joinInstance failed: " .. tostring(joined))
		end
		world = joined :: DungeonRuntimeDomain.DungeonWorldState
	end
	for _, uid in userIds do
		local okZone, zoned = DungeonRuntimeDomain.enterBossZone(world, data, uid, 0)
		if not okZone then
			error("enterBossZone failed: " .. tostring(zoned))
		end
		world = zoned :: DungeonRuntimeDomain.DungeonWorldState
	end
	-- Clear intro freeze and engage boss.
	local now = 10
	local candidates = {}
	for _, uid in userIds do
		table.insert(candidates, { userId = uid, distance = 12, alive = true })
	end
	local stepped, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now, 0.1, candidates, zeroRng)
	return stepped, ownerId, candidates, now
end

local function hasEvent(
	events: { DungeonRuntimeDomain.FloorStepEvent },
	kind: string
): DungeonRuntimeDomain.FloorStepEvent?
	for _, event in events do
		if event.kind == kind then
			return event
		end
	end
	return nil
end

return function(t: any)
	local assert = t.assert
	local data = loadData()

	t.test("authored floor pools drive first-clear comedy; missing pool and tutorial stay disabled", function()
		local authored = loadData()
		assert.deepEqual(authored.floorsByNumber[1].bossComedyPool, { "G02" })
		assert.deepEqual(authored.floorsByNumber[13].bossComedyPool, { "G05", "G07", "G06" })

		local world, ownerId, candidates, now = setupBossEncounter(authored, 1, { 1101 })
		world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
		world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
		world.floors[ownerId].bossEncounterElapsedSec = 20
		world.floors[ownerId].boss.phase = "Idle"
		world.floors[ownerId].nextPatternAllowedAt = nil
		local afterB1, b1Events = DungeonRuntimeDomain.stepFloor(
			world,
			authored,
			ownerId,
			now + 1,
			0.1,
			candidates,
			zeroRng,
			makeContext(0, 0, 1.0)
		)
		assert.truthy(hasEvent(b1Events, "ComedyMirrorSpawned") ~= nil)
		assert.equal(afterB1.floors[ownerId].activeComedy.patternId, "G02")

		local b13World, b13Owner, b13Candidates, b13Now = setupBossEncounter(authored, 13, { 1102 })
		b13World.floors[b13Owner].boss.hp = b13World.floors[b13Owner].boss.maxHp * 0.60
		b13World.floors[b13Owner].signatureBudget.triggeredSlots[1] = true
		b13World.floors[b13Owner].bossEncounterElapsedSec = 20
		b13World.floors[b13Owner].boss.phase = "Idle"
		b13World.floors[b13Owner].nextPatternAllowedAt = nil
		local afterB13, b13Events = DungeonRuntimeDomain.stepFloor(
			b13World,
			authored,
			b13Owner,
			b13Now + 1,
			0.1,
			b13Candidates,
			zeroRng,
			makeContext(0, 0, 1.3)
		)
		assert.truthy(hasEvent(b13Events, "ComedyPushUpSpawned") ~= nil)
		assert.equal(afterB13.floors[b13Owner].activeComedy.patternId, "G05")

		authored.floorsByNumber[13].bossComedyPool = nil
		local missingWorld, missingOwner, missingCandidates, missingNow = setupBossEncounter(authored, 13, { 1103 })
		missingWorld.floors[missingOwner].boss.hp = missingWorld.floors[missingOwner].boss.maxHp * 0.60
		missingWorld.floors[missingOwner].signatureBudget.triggeredSlots[1] = true
		missingWorld.floors[missingOwner].bossEncounterElapsedSec = 20
		missingWorld.floors[missingOwner].boss.phase = "Idle"
		missingWorld.floors[missingOwner].nextPatternAllowedAt = nil
		local afterMissing, _ = DungeonRuntimeDomain.stepFloor(
			missingWorld,
			authored,
			missingOwner,
			missingNow + 1,
			0.1,
			missingCandidates,
			zeroRng,
			makeContext(0, 0, 1.3)
		)
		assert.equal(afterMissing.floors[missingOwner].activeComedy, nil)

		local tutorialWorld = DungeonRuntimeDomain.createWorld(authored)
		local okTutorial, createdTutorial =
			DungeonRuntimeDomain.createTutorialInstance(tutorialWorld, authored, 1104, 1, 0)
		assert.truthy(okTutorial)
		tutorialWorld = createdTutorial :: DungeonRuntimeDomain.DungeonWorldState
		local okZone, zoned = DungeonRuntimeDomain.enterBossZone(tutorialWorld, authored, 1104, 0)
		assert.truthy(okZone)
		tutorialWorld = zoned :: DungeonRuntimeDomain.DungeonWorldState
		tutorialWorld.floors[1104].boss.hp = tutorialWorld.floors[1104].boss.maxHp * 0.50
		tutorialWorld.floors[1104].bossEncounterElapsedSec = 20
		tutorialWorld.floors[1104].boss.phase = "Idle"
		tutorialWorld.floors[1104].nextPatternAllowedAt = nil
		local afterTutorial, _ = DungeonRuntimeDomain.stepFloor(
			tutorialWorld,
			authored,
			1104,
			12,
			0.1,
			{ { userId = 1104, distance = 12, alive = true } },
			zeroRng,
			makeContext(0, 0, 1.0)
		)
		assert.equal(afterTutorial.floors[1104].activeComedy, nil)
	end)

	t.test("BossCombatFSM.applyComedyKnockdown grants GroggyExpose without changing threshold", function()
		local boss = BossCombatFSM.createInitial(1000, 200, 300, {})
		boss.knockdownAccum = 120
		local downed, ok = BossCombatFSM.applyComedyKnockdown(boss, 5.5)
		assert.equal(ok, true)
		assert.equal(downed.phase, "KnockedDown")
		assert.equal(downed.statusDuration, 5.5)
		assert.equal(BossCombatFSM.resolveDamageState(downed), "GroggyExpose")
		assert.equal(downed.knockdownAccum, 120)
		assert.equal(downed.knockdownThreshold, 300)

		local again, okAgain = BossCombatFSM.applyComedyKnockdown(downed, 5.5)
		assert.equal(okAgain, false)
		assert.equal(again.phase, "KnockedDown")
	end)

	t.test("B13 spawns G02 after P022 signature, scales mirror HP once for 2P, and avoids braziers", function()
		local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 101, 102 }, "G02")
		local floor = world.floors[ownerId]
		-- Drop HP to 60% (crosses P022 at 0.75) and set elapsed >= 12s.
		local hitOut = DungeonRuntimeDomain.applyBossHit(world, data, {
			userId = 101,
			damage = floor.boss.maxHp * 0.40,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, now)
		world = hitOut.nextWorld
		world.floors[ownerId].bossEncounterElapsedSec = 15
		world.floors[ownerId].boss.phase = "Idle"
		world.floors[ownerId].nextPatternAllowedAt = nil

		-- Step 1: signature P022 MUST fire first (higher priority than G02).
		local ctx = makeContext(0, 0, 1.3, {
			{ x = 54, z = 0, radius = 12 }, -- brazier blocking angle 0
		})
		local afterSig, sigEvents =
			DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
		local pStart = hasEvent(sigEvents, "PatternStarted")
		assert.truthy(pStart ~= nil and pStart.patternCode == "P022", "P022 signature must precede G02")
		assert.equal(afterSig.floors[ownerId].activeComedy, nil)

		-- Return boss to Idle after signature finishes; now G02 should trigger.
		afterSig.floors[ownerId].boss.phase = "Idle"
		afterSig.floors[ownerId].boss.activePattern = nil
		afterSig.floors[ownerId].nextPatternAllowedAt = nil
		local afterG02, g02Events =
			DungeonRuntimeDomain.stepFloor(afterSig, data, ownerId, now + 6, 0.1, candidates, zeroRng, ctx)
		local spawned = hasEvent(g02Events, "ComedyMirrorSpawned")
		assert.truthy(spawned ~= nil, "G02 should spawn once signature slot is consumed")
		local mirror = afterG02.floors[ownerId].activeComedy
		assert.truthy(mirror ~= nil)
		-- 2P boss maxHp = 980,000 * 1.7 = 1,666,000; mirror = 4% = 66,640 (no double party scaling).
		local expectedMirrorHp =
			BossGymComedyRules.computeMirrorMaxHp(afterG02.floors[ownerId].boss.maxHp, data.bossComedyConfig)
		assert.equal(mirror.mirrorMaxHp, expectedMirrorHp)
		assert.equal(mirror.mirrorScale, 2.0)
		-- Mirror must avoid brazier at (54, 0) with radius 12 + pad 10 = 22.
		local dx = mirror.mirrorX - 54
		local dz = mirror.mirrorZ
		assert.truthy(math.sqrt(dx * dx + dz * dz) >= 22, "Mirror must clear B13 brazier")
	end)

	t.test(
		"G02 Flexing applies 3x Tail partBreakDamage ONLY while HP damage remains 1x, and disables when tail broken",
		function()
			local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 201 }, "G02")
			-- Pre-consume P022 so G02 can spawn directly at 60% HP.
			world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
			world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
			world.floors[ownerId].bossEncounterElapsedSec = 20
			world.floors[ownerId].boss.phase = "Idle"
			world.floors[ownerId].nextPatternAllowedAt = nil

			local ctx = makeContext(0, 0, 1.3)
			local w1, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
			local mirror = w1.floors[ownerId].activeComedy
			assert.truthy(mirror ~= nil)
			-- Advance through Spotted (1.20s) -> RunningToMirror -> arrive at standPos -> Flexing.
			local w2, _ = DungeonRuntimeDomain.stepFloor(w1, data, ownerId, now + 2.3, 1.25, candidates, zeroRng, ctx)
			assert.equal(w2.floors[ownerId].activeComedy.subPhase, "RunningToMirror")
			local standCtx = makeContext(mirror.standX, mirror.standZ, 1.3)
			local w3, flexEvents =
				DungeonRuntimeDomain.stepFloor(w2, data, ownerId, now + 3, 0.1, candidates, zeroRng, standCtx)
			assert.equal(w3.floors[ownerId].activeComedy.subPhase, "Flexing")
			assert.truthy(hasEvent(flexEvents, "ComedyMirrorFlexStarted") ~= nil)

			-- Hit Tail during Flexing: HP damage uses normal 1.45x hitZoneMult (NOT 3x), partBreakDamage uses 3x.
			local tailBefore = w3.floors[ownerId].boss.parts.Tail.accumulated
			local hpBefore = w3.floors[ownerId].boss.hp
			local hitOut = DungeonRuntimeDomain.applyBossHit(w3, data, {
				userId = 201,
				damage = 1000,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 1000,
				partId = "Tail",
			}, now + 3.2)
			assert.equal(hitOut.accepted, true)
			assert.truthy(math.abs((hpBefore - hitOut.nextWorld.floors[ownerId].boss.hp) - 1450) <= 1)
			assert.truthy(
				math.abs((hitOut.nextWorld.floors[ownerId].boss.parts.Tail.accumulated - tailBefore) - 3000) <= 1
			)

			-- If Tail was already broken before G02 starts, showTailHint is false and multiplier is 1x.
			local wBroken, owner2, cand2, now2 = setupBossEncounter(data, 13, { 202 }, "G02")
			wBroken.floors[owner2].boss.hp = wBroken.floors[owner2].boss.maxHp * 0.60
			wBroken.floors[owner2].boss.parts.Tail.broken = true
			wBroken.floors[owner2].signatureBudget.triggeredSlots[1] = true
			wBroken.floors[owner2].bossEncounterElapsedSec = 20
			wBroken.floors[owner2].boss.phase = "Idle"
			wBroken.floors[owner2].nextPatternAllowedAt = nil
			local wb1, _ = DungeonRuntimeDomain.stepFloor(wBroken, data, owner2, now2 + 1, 0.1, cand2, zeroRng, ctx)
			assert.equal(wb1.floors[owner2].activeComedy.showTailHint, false)
			assert.equal(BossGymComedyRules.getTailBreakMultiplier(wb1.floors[owner2].activeComedy, true), 1)
		end
	)

	t.test(
		"Mirror shatter confirms once, pauses 0.55s in ShockFreeze, then grants KnockedDown + GroggyExpose",
		function()
			local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 301 }, "G02")
			world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
			world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
			world.floors[ownerId].bossEncounterElapsedSec = 20
			world.floors[ownerId].boss.phase = "Idle"
			world.floors[ownerId].nextPatternAllowedAt = nil

			local ctx = makeContext(0, 0, 1.3)
			local w1, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
			local mirrorMaxHp = w1.floors[ownerId].activeComedy.mirrorMaxHp

			local hit1 = DungeonRuntimeDomain.applyComedyMirrorHit(w1, data, 301, mirrorMaxHp + 500, now + 1.2)
			assert.equal(hit1.accepted, true)
			assert.equal(hit1.shatteredNow, true)
			assert.equal(hit1.nextWorld.floors[ownerId].activeComedy.subPhase, "ShockFreeze")

			-- Duplicate lethal hit during ShockFreeze must be rejected.
			local hit2 = DungeonRuntimeDomain.applyComedyMirrorHit(hit1.nextWorld, data, 301, 5000, now + 1.3)
			assert.equal(hit2.accepted, false)
			assert.equal(hit2.shatteredNow, false)

			-- Advance 0.60s (> 0.55s ShockFreeze) -> Boss knocked down with GroggyExpose.
			local wDown, downEvents =
				DungeonRuntimeDomain.stepFloor(hit1.nextWorld, data, ownerId, now + 1.8, 0.60, candidates, zeroRng, ctx)
			assert.truthy(hasEvent(downEvents, "ComedyMirrorShatterDown") ~= nil)
			local ended = hasEvent(downEvents, "ComedyMirrorEnded")
			assert.truthy(ended ~= nil and ended.comedyReason == "MirrorShattered")
			assert.equal(wDown.floors[ownerId].activeComedy, nil)
			assert.equal(wDown.floors[ownerId].boss.phase, "KnockedDown")
			assert.equal(BossCombatFSM.resolveDamageState(wDown.floors[ownerId].boss), "GroggyExpose")
		end
	)

	local function flexB13()
		local world, owner, candidates, now = setupBossEncounter(data, 13, { 350 }, "G02")
		local floor = world.floors[owner]
		floor.boss.hp = floor.boss.maxHp * 0.6
		floor.signatureBudget.triggeredSlots[1] = true
		floor.bossEncounterElapsedSec = 20
		floor.boss.phase = "Idle"
		floor.nextPatternAllowedAt = nil
		local ctx = makeContext(0, 0, 1.3)
		local spotted = DungeonRuntimeDomain.stepFloor(world, data, owner, now + 1, 0.1, candidates, zeroRng, ctx)
		local mirror = spotted.floors[owner].activeComedy
		local running = DungeonRuntimeDomain.stepFloor(spotted, data, owner, now + 2.25, 1.25, candidates, zeroRng, ctx)
		local stand = makeContext(mirror.standX, mirror.standZ, 1.3)
		local flex = DungeonRuntimeDomain.stepFloor(running, data, owner, now + 2.35, 0.1, candidates, zeroRng, stand)
		assert.equal(flex.floors[owner].activeComedy.subPhase, "Flexing")
		local boss = flex.floors[owner].boss
		boss.flinchDamageRatio = 0.01
		boss.flinchAccum = boss.maxHp * boss.flinchDamageRatio
		return flex, owner, candidates, now + 2, stand
	end

	local function bodyHit(stun: number)
		return { userId = 350, damage = 100, stunDamage = stun, knockdownDamage = 0, partBreakDamage = 0 }
	end

	t.test("B13 same swing crosses Flinch threshold then shatters G02 for a full 5.5s GroggyExpose", function()
		local flex, owner, candidates, now, ctx = flexB13()
		local floor = flex.floors[owner]
		local hit = DungeonRuntimeDomain.applyBossHit(flex, data, bodyHit(0), now)
		assert.equal(hit.triggeredFlinch, false)
		assert.equal(hit.comedyCancelledReason, nil)
		assert.truthy(hit.appliedHpDamage > 0)
		assert.equal(hit.nextWorld.floors[owner].boss.flinchAccum, floor.boss.flinchAccum)
		local shatter =
			DungeonRuntimeDomain.applyComedyMirrorHit(hit.nextWorld, data, 350, floor.activeComedy.mirrorHp, now)
		assert.equal(shatter.shatteredNow, true)
		local freeze =
			DungeonRuntimeDomain.stepFloor(shatter.nextWorld, data, owner, now + 0.54, 0.54, candidates, zeroRng, ctx)
		assert.equal(freeze.floors[owner].activeComedy.subPhase, "ShockFreeze")
		local down, events =
			DungeonRuntimeDomain.stepFloor(freeze, data, owner, now + 0.55, 0.01, candidates, zeroRng, ctx)
		local boss = down.floors[owner].boss
		assert.truthy(hasEvent(events, "ComedyMirrorShatterDown") ~= nil)
		assert.equal(down.floors[owner].activeComedy, nil)
		assert.equal(boss.phase, "KnockedDown")
		assert.equal(boss.statusDuration, 5.5)
		assert.truthy(boss.phaseElapsed < 1e-6)
		assert.equal(BossCombatFSM.resolveDamageState(boss), "GroggyExpose")
		floor.activeComedy = nil
		assert.equal(DungeonRuntimeDomain.applyBossHit(flex, data, bodyHit(0), now).triggeredFlinch, true)
	end)

	t.test("B13 ShockFreeze survives threshold hits, external Flinch, PartBreak and Stunned", function()
		local flex, owner, candidates, now, ctx = flexB13()
		local mirror = flex.floors[owner].activeComedy
		local shatter = DungeonRuntimeDomain.applyComedyMirrorHit(flex, data, 350, mirror.mirrorHp, now)
		local hit = DungeonRuntimeDomain.applyBossHit(shatter.nextWorld, data, bodyHit(0), now + 0.01)
		assert.equal(hit.triggeredFlinch, false)
		assert.equal(hit.nextWorld.floors[owner].activeComedy.subPhase, "ShockFreeze")
		local stun = DungeonRuntimeDomain.applyBossHit(hit.nextWorld, data, bodyHit(1e12), now + 0.02)
		assert.equal(stun.triggeredStun, true)
		assert.equal(stun.comedyCancelledReason, nil)
		local floor = stun.nextWorld.floors[owner]
		for _, phase in { "Stunned", "Flinch", "PartBreak" } do
			floor.boss.phase = phase
			local down, events =
				DungeonRuntimeDomain.stepFloor(stun.nextWorld, data, owner, now + 0.60, 0.60, candidates, zeroRng, ctx)
			local boss = down.floors[owner].boss
			assert.truthy(hasEvent(events, "ComedyMirrorShatterDown") ~= nil)
			assert.equal(boss.phase, "KnockedDown")
			assert.truthy(math.abs(boss.phaseElapsed - 0.05) < 1e-6)
			assert.equal(BossCombatFSM.resolveDamageState(boss), "GroggyExpose")
		end
	end)

	t.test("B13 stun interrupts Flexing, while Tail break still takes priority during ShockFreeze", function()
		local flex, owner, candidates, now, ctx = flexB13()
		local stun = DungeonRuntimeDomain.applyBossHit(flex, data, bodyHit(1e12), now)
		assert.equal(stun.comedyCancelledReason, "Interrupted")
		local mirror = flex.floors[owner].activeComedy
		local shatter = DungeonRuntimeDomain.applyComedyMirrorHit(flex, data, 350, mirror.mirrorHp, now)
		local tail = DungeonRuntimeDomain.applyBossHit(shatter.nextWorld, data, {
			userId = 350,
			damage = 100,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = flex.floors[owner].boss.parts.Tail.threshold + 1,
			partId = "Tail",
		}, now + 0.1)
		assert.equal(tail.comedyCancelledReason, "TailBroken")
		assert.equal(tail.nextWorld.floors[owner].activeComedy, nil)
		local _, events =
			DungeonRuntimeDomain.stepFloor(tail.nextWorld, data, owner, now + 0.7, 0.6, candidates, zeroRng, ctx)
		assert.equal(hasEvent(events, "ComedyMirrorShatterDown"), nil)
	end)

	t.test("Tail break during G02 cancels mirror without double reward and rejects same-tick mirror hit", function()
		local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 401 }, "G02")
		world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
		world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
		world.floors[ownerId].bossEncounterElapsedSec = 20
		world.floors[ownerId].boss.phase = "Idle"
		world.floors[ownerId].nextPatternAllowedAt = nil

		local ctx = makeContext(0, 0, 1.3)
		local w1, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
		local tailThresh = w1.floors[ownerId].boss.parts.Tail.threshold

		-- Break Tail while mirror is active.
		local breakOut = DungeonRuntimeDomain.applyBossHit(w1, data, {
			userId = 401,
			damage = 500,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = tailThresh + 100,
			partId = "Tail",
		}, now + 1.5)
		assert.equal(breakOut.brokenPartId, "Tail")
		assert.equal(breakOut.comedyCancelledReason, "TailBroken")
		assert.equal(breakOut.nextWorld.floors[ownerId].activeComedy, nil)
		assert.equal(breakOut.nextWorld.floors[ownerId].boss.phase, "KnockedDown")
		assert.equal(BossCombatFSM.resolveDamageState(breakOut.nextWorld.floors[ownerId].boss), "GroggyExpose")

		-- Same-swing mirror hit right after Tail break must be rejected (no double reward).
		local mirrorHit = DungeonRuntimeDomain.applyComedyMirrorHit(breakOut.nextWorld, data, 401, 999999, now + 1.5)
		assert.equal(mirrorHit.accepted, false)
		assert.equal(mirrorHit.shatteredNow, false)
	end)

	t.test("B15 preserves P035 at HP <= 30% and suppresses G02 at HP <= 15%", function()
		local world, ownerId, candidates, now = setupBossEncounter(data, 15, { 501 })
		-- Simulate P044_Hyper already consumed, HP at 28%, P035 NOT yet consumed.
		world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.28
		world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
		world.floors[ownerId].bossEncounterElapsedSec = 25
		world.floors[ownerId].boss.phase = "Idle"
		world.floors[ownerId].nextPatternAllowedAt = nil

		local ctx = makeContext(0, 0, 0.85)
		local w1, ev1 = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
		assert.equal(w1.floors[ownerId].activeComedy, nil, "G02 must not steal B15 P035 opportunity")
		-- Now mark P035 consumed, drop HP to 14% (<= 15% floor) -> still suppressed.
		w1.floors[ownerId].signatureBudget.triggeredSlots[2] = true
		w1.floors[ownerId].signatureBudget.pendingSlot = nil
		w1.floors[ownerId].boss.hp = w1.floors[ownerId].boss.maxHp * 0.14
		w1.floors[ownerId].boss.phase = "Idle"
		w1.floors[ownerId].boss.activePattern = nil
		w1.floors[ownerId].nextPatternAllowedAt = nil
		local w2, _ = DungeonRuntimeDomain.stepFloor(w1, data, ownerId, now + 5, 0.1, candidates, zeroRng, ctx)
		assert.equal(w2.floors[ownerId].activeComedy, nil, "G02 must be suppressed at HP <= 15%")
		assert.truthy(#ev1 >= 0)
	end)

	t.test("Encounter timeout, boss death, and zone exit cleanly reset comedy state", function()
		local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 601 }, "G02")
		world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
		world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
		world.floors[ownerId].bossEncounterElapsedSec = 20
		world.floors[ownerId].boss.phase = "Idle"
		world.floors[ownerId].nextPatternAllowedAt = nil

		local ctx = makeContext(0, 0, 1.3)
		local w1, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
		assert.truthy(w1.floors[ownerId].activeComedy ~= nil)

		-- Timeout reset
		local expiresAt = w1.floors[ownerId].bossTimerExpiresAt :: number
		local wTimeout, timeoutEvents =
			DungeonRuntimeDomain.stepFloor(w1, data, ownerId, expiresAt + 1, 0.1, candidates, zeroRng, ctx)
		assert.truthy(hasEvent(timeoutEvents, "BossTimerExpired") ~= nil)
		assert.equal(wTimeout.floors[ownerId].activeComedy, nil)
		assert.equal(wTimeout.floors[ownerId].bossEncounterElapsedSec, 0)
		assert.equal(wTimeout.floors[ownerId].comedyScheduler.usedCount, 0)

		-- Boss death cancel
		local killOut = DungeonRuntimeDomain.applyBossHit(w1, data, {
			userId = 601,
			damage = w1.floors[ownerId].boss.hp + 99999,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, now + 2)
		assert.equal(killOut.bossKilled, true)
		assert.equal(killOut.comedyCancelledReason, "BossDead")
		assert.equal(killOut.comedyCancelledPattern, "G02")
		assert.equal(killOut.nextWorld.floors[ownerId].activeComedy, nil)
	end)

	t.test(
		"G03 5-rep server timeline emits 4 waves + 1 finisher (no duplicate) + Exhausted -> Completed on B13/B15",
		function()
			local function runFullG03(floorNumber: number, bossScale: number, expectedBarScale: number, uid: number)
				local world, ownerId, candidates, now = setupBossEncounter(data, floorNumber, { uid }, "G03")
				world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
				world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
				world.floors[ownerId].bossEncounterElapsedSec = 20
				world.floors[ownerId].boss.phase = "Idle"
				world.floors[ownerId].nextPatternAllowedAt = nil

				local ctx = makeContext(0, 0, bossScale)
				ctx.candidateRoll = 0.18
				local w, spawnEvs =
					DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
				assert.truthy(hasEvent(spawnEvs, "ComedySquatSpawned") ~= nil)
				local active = w.floors[ownerId].activeComedy :: BossGymComedyRules.SquatState
				assert.equal(active.patternId, "G03")
				assert.near(active.barbellScale, expectedBarScale, 1e-4)

				-- Mirror hits must reject cleanly while G03 is active.
				local badMirror = DungeonRuntimeDomain.applyComedyMirrorHit(w, data, uid, 500, now + 1.1)
				assert.equal(badMirror.accepted, false)
				assert.equal(badMirror.reason, "NoActiveMirror")

				-- Walk BarbellDrop -> RunningToBarbell -> arrive at stand -> 5 reps + Exhausted -> Completed.
				local tNow = now + 1
				local repStarts = 0
				local shockwaves = 0
				local finishers = 0
				local exhaustedCount = 0
				local endedReason: string? = nil
				local tiers: { string } = {}
				for _ = 1, 220 do
					tNow += 0.1
					local curActive = w.floors[ownerId].activeComedy
					local stepCtx = makeContext(0, 0, bossScale)
					if curActive ~= nil and curActive.patternId == "G03" then
						local sq = curActive :: BossGymComedyRules.SquatState
						if sq.subPhase == "RunningToBarbell" or sq.subPhase == "Squatting" then
							stepCtx.bossX = sq.standX
							stepCtx.bossZ = sq.standZ
						end
					end
					local nextW, evs =
						DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, candidates, zeroRng, stepCtx)
					w = nextW
					for _, ev in evs do
						if ev.kind == "ComedySquatRepStarted" then
							repStarts += 1
						elseif ev.kind == "ComedySquatShockwave" then
							shockwaves += 1
							table.insert(tiers, ev.waveTier or "")
						elseif ev.kind == "ComedySquatFinisherSlam" then
							finishers += 1
							table.insert(tiers, ev.waveTier or "")
						elseif ev.kind == "ComedySquatExhausted" then
							exhaustedCount += 1
						elseif ev.kind == "ComedySquatEnded" then
							endedReason = ev.comedyReason
						end
					end
					if endedReason ~= nil then
						break
					end
				end
				assert.equal(repStarts, 5)
				assert.equal(shockwaves, 4)
				assert.equal(finishers, 1)
				assert.equal(exhaustedCount, 1)
				assert.equal(endedReason, "Completed")
				assert.deepEqual(tiers, { "Slow", "Slow", "Fast", "Fast", "Finisher" })
				assert.equal(w.floors[ownerId].activeComedy, nil)
			end

			runFullG03(13, 1.30, 1.24, 701)
			runFullG03(15, 0.85, 0.78, 702)
		end
	)

	t.test(
		"G03 3x leg-knockdown topples into ToppleFall (1.15s) -> 5.0s GroggyExpose without threshold escalation",
		function()
			local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 711 }, "G03")
			world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
			world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
			world.floors[ownerId].bossEncounterElapsedSec = 20
			world.floors[ownerId].boss.phase = "Idle"
			world.floors[ownerId].nextPatternAllowedAt = nil
			local baseKdThreshold = world.floors[ownerId].boss.knockdownThreshold

			local ctx = makeContext(0, 0, 1.30)
			ctx.candidateRoll = 0.18
			local w, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
			-- Advance through BarbellDrop (1.20s) and arrive immediately in RunningToBarbell.
			local squat0 = w.floors[ownerId].activeComedy :: BossGymComedyRules.SquatState
			local standCtx = makeContext(squat0.standX, squat0.standZ, 1.30)
			w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 2.25, 1.25, candidates, zeroRng, standCtx)
			local squatting = w.floors[ownerId].activeComedy :: BossGymComedyRules.SquatState
			assert.equal(squatting.subPhase, "Squatting")
			assert.truthy(BossGymComedyRules.isInSquatVulnerabilityWindow(squatting))

			-- Single hit with 1/3 threshold raw knockdown topples immediately via 3x window mult.
			local neededRaw = math.ceil(squatting.legToppleThreshold / 3)
			local hitOut = DungeonRuntimeDomain.applyBossHit(w, data, {
				userId = 711,
				damage = 50,
				stunDamage = 0,
				knockdownDamage = neededRaw,
				partBreakDamage = 0,
				partId = "Body",
			}, now + 2.1)
			assert.equal(hitOut.accepted, true)
			assert.equal(hitOut.comedySquatToppled, true)
			assert.equal(hitOut.comedySquatPlatePairs, 1)
			local falling = hitOut.nextWorld.floors[ownerId].activeComedy :: BossGymComedyRules.SquatState
			assert.equal(falling.subPhase, "ToppleFall")

			-- Advance 1.15s ToppleFall -> enters 5.0s GroggyExpose knockdown without escalating normal threshold.
			local wDown, downEvs = DungeonRuntimeDomain.stepFloor(
				hitOut.nextWorld,
				data,
				ownerId,
				now + 3.25,
				1.15,
				candidates,
				zeroRng,
				standCtx
			)
			assert.truthy(hasEvent(downEvs, "ComedySquatToppleDown") ~= nil)
			local ended = hasEvent(downEvs, "ComedySquatEnded")
			assert.truthy(ended ~= nil and (ended :: any).comedyReason == "Toppled")
			assert.equal(wDown.floors[ownerId].activeComedy, nil)
			assert.equal(wDown.floors[ownerId].boss.phase, "KnockedDown")
			assert.equal(wDown.floors[ownerId].boss.damageStateOverride, "GroggyExpose")
			assert.near(wDown.floors[ownerId].boss.statusDuration, 5.0, 1e-4)
			assert.equal(wDown.floors[ownerId].boss.knockdownThreshold, baseKdThreshold)
		end
	)

	t.test(
		"G03 Tail-break and lethal death during ToppleFall take exclusive priority with zero double reward",
		function()
			local function setupToppleFall(uid: number)
				local world, ownerId, candidates, now = setupBossEncounter(data, 13, { uid }, "G03")
				world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
				world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
				world.floors[ownerId].bossEncounterElapsedSec = 20
				world.floors[ownerId].boss.phase = "Idle"
				world.floors[ownerId].nextPatternAllowedAt = nil
				local ctx = makeContext(0, 0, 1.30)
				ctx.candidateRoll = 0.18
				local w, _ =
					DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
				local sq = w.floors[ownerId].activeComedy :: BossGymComedyRules.SquatState
				local standCtx = makeContext(sq.standX, sq.standZ, 1.30)
				w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 2.0, 1.0, candidates, zeroRng, standCtx)
				local squatting = w.floors[ownerId].activeComedy :: BossGymComedyRules.SquatState
				local hitOut = DungeonRuntimeDomain.applyBossHit(w, data, {
					userId = uid,
					damage = 20,
					stunDamage = 0,
					knockdownDamage = math.ceil(squatting.legToppleThreshold / 3),
					partBreakDamage = 0,
					partId = "Body",
				}, now + 2.1)
				return hitOut.nextWorld, ownerId, candidates, now + 2.1, standCtx
			end

			-- Case A: Tail break during ToppleFall cancels G03 cleanly (no ComedySquatToppleDown later).
			local wA, ownerA, candA, nowA, ctxA = setupToppleFall(721)
			local tailBreakOut = DungeonRuntimeDomain.applyBossHit(wA, data, {
				userId = 721,
				damage = 20,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 999999,
				partId = "Tail",
			}, nowA + 0.2)
			assert.equal(tailBreakOut.brokenPartId, "Tail")
			assert.equal(tailBreakOut.comedyCancelledReason, "TailBroken")
			assert.equal(tailBreakOut.comedyCancelledPattern, "G03")
			assert.equal(tailBreakOut.nextWorld.floors[ownerA].activeComedy, nil)
			local _, afterEvs = DungeonRuntimeDomain.stepFloor(
				tailBreakOut.nextWorld,
				data,
				ownerA,
				nowA + 1.5,
				1.3,
				candA,
				zeroRng,
				ctxA
			)
			assert.equal(hasEvent(afterEvs, "ComedySquatToppleDown"), nil)

			-- Case B: Lethal hit during ToppleFall cancels G03 cleanly and keeps boss Dead.
			local wB, ownerB, _, nowB, _ = setupToppleFall(722)
			local killOut = DungeonRuntimeDomain.applyBossHit(wB, data, {
				userId = 722,
				damage = wB.floors[ownerB].boss.hp + 99999,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = "Body",
			}, nowB + 0.2)
			assert.equal(killOut.bossKilled, true)
			assert.equal(killOut.comedyCancelledReason, "BossDead")
			assert.equal(killOut.comedyCancelledPattern, "G03")
			assert.equal(killOut.nextWorld.floors[ownerB].activeComedy, nil)
			assert.equal(killOut.nextWorld.floors[ownerB].boss.phase, "Dead")
		end
	)

	t.test("G03 ExpandingJumpRing shockwave evaded by Jump and cancelled immediately on topple", function()
		local hWorld = BossHazardRules.createWorld(1)
		local castId = 900001
		local ok, reservedWorld, _ = BossHazardRules.reserveGroup(hWorld, {
			{
				hazardId = 0,
				resetSeq = 1,
				castId = castId,
				groupId = "G03_1",
				dedupeGroup = "G03Wave_1_1",
				hitMode = "Swept",
				defenseTag = "Jump",
				geometry = {
					shape = "ExpandingJumpRing",
					radius = 75,
					ringThickness = 4.5,
					waveHeight = 4.0,
				},
				originX = 0,
				originZ = 0,
				dirX = 0,
				dirZ = 1,
				floorY = 0,
				damage = 120,
				startTime = 10,
				hitStartTime = 10,
				expiresAt = 13,
				ringStartR = 4.5,
				ringSpeed = 24,
				ringMaxR = 75,
				persistOnCancel = false,
			},
		})
		assert.equal(ok, true)

		-- At dt = 0.5s, ring expands 4.5 -> 16.5: grounded user 1 at r=12 is hit; jumping user 2 (footY=4.5) evades!
		local stepped, hits = BossHazardRules.step(reservedWorld, 10.5, 0.5, {
			{ userId = 1, prevX = 12, prevZ = 0, x = 12, z = 0, footY = 0 },
			{ userId = 2, prevX = 12, prevZ = 0, x = 12, z = 0, footY = 4.5 },
			{ userId = 3, prevX = 35, prevZ = 0, x = 35, z = 0, footY = 0 },
		})
		assert.equal(#hits, 1)
		assert.equal(hits[1].userId, 1)
		assert.equal(hits[1].defenseTag, "Jump")

		-- Boss topples mid-wave: cancelUnfired(castId) immediately cancels the active ring before it reaches user 3 at r=35.
		local cancelled = BossHazardRules.cancelUnfired(stepped, castId)
		assert.equal(#cancelled.hazards, 0)
		local _, afterCancelHits = BossHazardRules.step(cancelled, 12.0, 1.5, {
			{ userId = 3, prevX = 35, prevZ = 0, x = 35, z = 0, footY = 0 },
		})
		assert.equal(#afterCancelHits, 0)
	end)

	t.test(
		"G01 full server timeline drains 4->0 liquid, tosses bottle, grants 8s ProteinRage (+40% dmg / capped speed) -> 2s Exhausted on B13/B15",
		function()
			local function runFullG01(floorNumber: number, bossScale: number, expectedShakerScale: number, uid: number)
				local world, ownerId, candidates, now = setupBossEncounter(data, floorNumber, { uid }, "G01")
				world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
				world.floors[ownerId].bossEncounterElapsedSec = 20
				world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
				world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
				world.floors[ownerId].boss.phase = "Idle"
				world.floors[ownerId].nextPatternAllowedAt = nil
				local ctx = makeContext(0, 0, bossScale)
				ctx.candidateRoll = 0.31
				local w, spawnEvs =
					DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
				assert.truthy(hasEvent(spawnEvs, "ComedyProteinSpawned") ~= nil, "G01 should spawn")
				local active = w.floors[ownerId].activeComedy :: BossGymComedyRules.ProteinState
				assert.equal(active.patternId, "G01")
				assert.near(active.shakerScale, expectedShakerScale, 1e-4)
				assert.equal(active.liquidStage, 4)

				-- Step through Spotted -> RunningToShaker; hitting during RunningToShaker damages HP but MUST NOT fill interrupt bar.
				local tNow = now + 1
				for _ = 1, 12 do
					tNow += 0.1
					w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, candidates, zeroRng, ctx)
				end
				assert.equal(
					(w.floors[ownerId].activeComedy :: BossGymComedyRules.ProteinState).subPhase,
					"RunningToShaker"
				)
				local hpBeforeChaseHit = w.floors[ownerId].boss.hp
				local chaseHit = DungeonRuntimeDomain.applyBossHit(w, data, {
					userId = uid,
					damage = 5000,
					stunDamage = 0,
					knockdownDamage = 0,
					partBreakDamage = 0,
					partId = "Body",
				}, tNow)
				assert.equal(chaseHit.accepted, true)
				assert.truthy(chaseHit.appliedHpDamage > 0)
				w = chaseHit.nextWorld
				assert.truthy(
					w.floors[ownerId].boss.hp < hpBeforeChaseHit,
					"boss must still take HP damage during chase"
				)
				assert.equal((w.floors[ownerId].activeComedy :: BossGymComedyRules.ProteinState).damageDealt, 0)

				-- Arrive at shaker and run 5.0s Drinking + 1.65s TossAndFlex to completion.
				local drainedStages: { number } = {}
				local gulpCount = 0
				local tossCount = 0
				local rageStarted = false
				local endedReason: string? = nil
				for _ = 1, 90 do
					tNow += 0.1
					local cur = w.floors[ownerId].activeComedy
					local stepCtx = makeContext(0, 0, bossScale)
					if cur ~= nil and cur.patternId == "G01" then
						local pr = cur :: BossGymComedyRules.ProteinState
						stepCtx.bossX = pr.standX
						stepCtx.bossZ = pr.standZ
					end
					local evs
					w, evs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, candidates, zeroRng, stepCtx)
					for _, ev in evs do
						if ev.kind == "ComedyProteinLiquidDrained" and ev.liquidStage ~= nil then
							table.insert(drainedStages, ev.liquidStage)
						elseif ev.kind == "ComedyProteinGulpBeat" then
							gulpCount += 1
						elseif ev.kind == "ComedyProteinBottleTossed" then
							tossCount += 1
						elseif ev.kind == "ComedyProteinRageStarted" then
							rageStarted = true
						elseif ev.kind == "ComedyProteinEnded" then
							endedReason = ev.comedyReason
						end
					end
					if endedReason ~= nil then
						break
					end
				end
				assert.equal(endedReason, "Enraged")
				assert.equal(rageStarted, true)
				assert.equal(tossCount, 1, "empty bottle must toss exactly once")
				assert.truthy(gulpCount >= 4, "5s drink must emit gulp beats")
				assert.equal(#drainedStages >= 3, true, "liquid must drain progressively")
				assert.equal(w.floors[ownerId].activeComedy, nil)
				assert.truthy(w.floors[ownerId].proteinBuff ~= nil)
				assert.equal((w.floors[ownerId].proteinBuff :: BossGymComedyRules.ProteinBuffState).phase, "Rage")

				-- Boss still takes HP damage during ProteinRage.
				local hpBeforeRageHit = w.floors[ownerId].boss.hp
				local rageHit = DungeonRuntimeDomain.applyBossHit(w, data, {
					userId = uid,
					damage = 4000,
					stunDamage = 0,
					knockdownDamage = 0,
					partBreakDamage = 0,
					partId = "Body",
				}, tNow)
				assert.equal(rageHit.accepted, true)
				w = rageHit.nextWorld
				assert.truthy(
					w.floors[ownerId].boss.hp < hpBeforeRageHit,
					"boss must still take damage during ProteinRage"
				)

				-- Verify BossHitStart damage (+40% * Enrage) and capped speed (1.45x when overlapping Enrage).
				local monster = data.monstersById[data.floorsByNumber[floorNumber].bossMonsterId]
				local pattern = data.bossPatternsByMonsterId[monster.id][1]
				w.floors[ownerId].boss.isEnraged = true
				w.floors[ownerId].boss = BossCombatFSM.startPattern(w.floors[ownerId].boss, pattern)
				local stepDt = 0.05
				local wSpeed, _ =
					DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow + stepDt, stepDt, candidates, zeroRng, ctx)
				local expectedCappedSpeed = math.min(1.45, w.floors[ownerId].boss.enrageSpeedMult * 1.3)
				assert.near(wSpeed.floors[ownerId].boss.phaseElapsed, stepDt * expectedCappedSpeed, 1e-4)

				-- Cross HitStart and verify amplified damage (+40% * EnrageDamageMult).
				local hitStartDamage: number? = nil
				local wHit = w
				for _ = 1, 80 do
					tNow += 0.05
					local evs
					wHit, evs =
						DungeonRuntimeDomain.stepFloor(wHit, data, ownerId, tNow, 0.05, candidates, zeroRng, ctx)
					local hs = hasEvent(evs, "BossHitStart")
					if hs ~= nil then
						hitStartDamage = hs.damage
						break
					end
				end
				assert.truthy(hitStartDamage ~= nil, "ProteinRage pattern should emit BossHitStart")
				local effective = BossCombatFSM.resolvePatternEffectiveStats(pattern, {})
				local expectedDamage = monster.baseDamage
					* effective.damageMult
					* w.floors[ownerId].boss.enrageDamageMult
					* 1.4
				assert.near(hitStartDamage :: number, expectedDamage, 1e-3)

				-- Advance through remaining 8s Rage -> 2s Exhausted (suppresses new pattern starts) -> Ended.
				local exhaustedStarted = false
				local buffEnded = false
				local wBuff = w
				wBuff.floors[ownerId].boss.phase = "Idle"
				wBuff.floors[ownerId].boss.activePattern = nil
				wBuff.floors[ownerId].nextPatternAllowedAt = nil
				for _ = 1, 130 do
					tNow += 0.1
					local evs
					wBuff, evs =
						DungeonRuntimeDomain.stepFloor(wBuff, data, ownerId, tNow, 0.1, candidates, zeroRng, ctx)
					if hasEvent(evs, "ComedyProteinExhaustedStarted") ~= nil then
						exhaustedStarted = true
					end
					if
						wBuff.floors[ownerId].proteinBuff ~= nil
						and (wBuff.floors[ownerId].proteinBuff :: BossGymComedyRules.ProteinBuffState).phase
							== "Exhausted"
					then
						assert.equal(
							hasEvent(evs, "PatternStarted"),
							nil,
							"Exhausted post-rage window must suppress new pattern starts"
						)
					end
					if hasEvent(evs, "ComedyProteinBuffEnded") ~= nil then
						buffEnded = true
						break
					end
				end
				assert.equal(exhaustedStarted, true)
				assert.equal(buffEnded, true)
				assert.equal(wBuff.floors[ownerId].proteinBuff, nil)
			end

			runFullG01(13, 1.30, 1.29, 801)
			runFullG01(15, 0.85, 0.92, 802)
		end
	)

	t.test(
		"G01 freezes 2P party DPS interrupt threshold at spawn even if ally leaves mid-drink, then SpitTake -> 5.0s GroggyExpose",
		function()
			local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 811, 812 }, "G01")
			world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
			world.floors[ownerId].bossEncounterElapsedSec = 20
			world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
			world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
			world.floors[ownerId].boss.phase = "Idle"
			world.floors[ownerId].nextPatternAllowedAt = nil
			local ctx = makeContext(0, 0, 1.30)
			ctx.candidateRoll = 0.31
			local w, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
			local spawned = w.floors[ownerId].activeComedy :: BossGymComedyRules.ProteinState
			assert.equal(spawned.patternId, "G01")
			local expectedThreshold =
				BossGymComedyRules.computeProteinInterruptThreshold(w.floors[ownerId].boss.maxHp, data.bossComedyConfig)
			assert.equal(spawned.interruptThreshold, expectedThreshold)

			-- Advance to Drinking.
			local tNow = now + 1
			for _ = 1, 15 do
				tNow += 0.1
				local cur = w.floors[ownerId].activeComedy :: BossGymComedyRules.ProteinState
				local stepCtx = makeContext(cur.standX, cur.standZ, 1.30)
				w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, candidates, zeroRng, stepCtx)
				if (w.floors[ownerId].activeComedy :: BossGymComedyRules.ProteinState).subPhase == "Drinking" then
					break
				end
			end
			assert.equal((w.floors[ownerId].activeComedy :: BossGymComedyRules.ProteinState).subPhase, "Drinking")

			-- Simulate ally leaving mid-drink (boss maxHp scales down) -> interruptThreshold MUST stay frozen!
			local soloCandidates = { { userId = 811, distance = 8, alive = true } }
			w.floors[ownerId].boss.maxHp = math.floor(w.floors[ownerId].boss.maxHp / 1.7)
			w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow + 0.1, 0.1, soloCandidates, zeroRng, ctx)
			local drinking = w.floors[ownerId].activeComedy :: BossGymComedyRules.ProteinState
			assert.equal(drinking.interruptThreshold, expectedThreshold)

			-- Deal threshold damage during Drinking -> SpitTake!
			local hit1 = DungeonRuntimeDomain.applyBossHit(w, data, {
				userId = 811,
				damage = expectedThreshold + 50,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = "Body",
			}, tNow + 0.2)
			assert.equal(hit1.accepted, true)
			assert.equal(hit1.comedyProteinInterrupted, true)
			w = hit1.nextWorld
			assert.equal((w.floors[ownerId].activeComedy :: BossGymComedyRules.ProteinState).subPhase, "SpitTake")

			-- Finish 0.65s SpitTake -> 5.0s KnockedDown GroggyExpose!
			local downEvent = nil
			for _ = 1, 10 do
				tNow += 0.1
				local evs
				w, evs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, soloCandidates, zeroRng, ctx)
				if hasEvent(evs, "ComedyProteinInterruptDown") ~= nil then
					downEvent = hasEvent(evs, "ComedyProteinInterruptDown")
					break
				end
			end
			assert.truthy(downEvent ~= nil)
			assert.equal(w.floors[ownerId].activeComedy, nil)
			assert.equal(w.floors[ownerId].proteinBuff, nil)
			assert.equal(w.floors[ownerId].boss.phase, "KnockedDown")
			assert.equal(w.floors[ownerId].boss.damageStateOverride, "GroggyExpose")
			assert.near(w.floors[ownerId].boss.statusDuration, 5.0, 1e-4)
		end
	)

	t.test(
		"G01 Tail-break during TossAndFlex cancels rage buff and lethal hit / reset cleans up activeComedy and proteinBuff",
		function()
			local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 821 }, "G01")
			world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
			world.floors[ownerId].bossEncounterElapsedSec = 20
			world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
			world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
			world.floors[ownerId].boss.phase = "Idle"
			world.floors[ownerId].nextPatternAllowedAt = nil
			local ctx = makeContext(0, 0, 1.30)
			ctx.candidateRoll = 0.31
			local w, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)

			-- Advance into TossAndFlex (drink finished, rage NOT granted yet).
			local tNow = now + 1
			for _ = 1, 75 do
				tNow += 0.1
				local cur = w.floors[ownerId].activeComedy :: BossGymComedyRules.ProteinState
				local stepCtx = makeContext(cur.standX, cur.standZ, 1.30)
				w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, candidates, zeroRng, stepCtx)
				if (w.floors[ownerId].activeComedy :: BossGymComedyRules.ProteinState).subPhase == "TossAndFlex" then
					break
				end
			end
			assert.equal((w.floors[ownerId].activeComedy :: BossGymComedyRules.ProteinState).subPhase, "TossAndFlex")

			-- Tail break during TossAndFlex cancels G01 cleanly and grants ZERO ProteinRage buff.
			local tailOut = DungeonRuntimeDomain.applyBossHit(w, data, {
				userId = 821,
				damage = 1000,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 1e9,
				partId = "Tail",
			}, tNow + 0.1)
			assert.equal(tailOut.brokenPartId, "Tail")
			assert.equal(tailOut.comedyCancelledPattern, "G01")
			assert.equal(tailOut.comedyCancelledReason, "TailBroken")
			assert.equal(tailOut.nextWorld.floors[ownerId].activeComedy, nil)
			assert.equal(tailOut.nextWorld.floors[ownerId].proteinBuff, nil)

			-- Encounter reset / lethal hit clears active ProteinBuff as well.
			local w2 = tailOut.nextWorld
			w2.floors[ownerId].proteinBuff = BossGymComedyRules.createProteinBuffState(data.bossComedyConfig)
			local killOut = DungeonRuntimeDomain.applyBossHit(w2, data, {
				userId = 821,
				damage = w2.floors[ownerId].boss.hp + 5000,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = "Body",
			}, tNow + 0.2)
			assert.equal(killOut.bossKilled, true)
			assert.equal(killOut.nextWorld.floors[ownerId].proteinBuff, nil)
		end
	)

	t.test(
		"G04 full server timeline runs 3 swings -> aim lock -> slip launch -> wall bounce -> landing -> safe recovery on B13/B15",
		function()
			local function runFullG04(floorNumber: number, bossScale: number, uid: number)
				local world, ownerId, candidates, now = setupBossEncounter(data, floorNumber, { uid }, "G04")
				world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
				world.floors[ownerId].bossEncounterElapsedSec = 20
				world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
				world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
				world.floors[ownerId].boss.phase = "Idle"
				world.floors[ownerId].nextPatternAllowedAt = nil
				local ctx = makeContext(0, 0, bossScale)
				ctx.candidateRoll = 0.43
				ctx.aimTargetX = 25
				ctx.aimTargetZ = -18
				local w, spawnEvs =
					DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
				assert.truthy(hasEvent(spawnEvs, "ComedyKettlebellSpawned") ~= nil, "G04 should spawn")
				local active = w.floors[ownerId].activeComedy :: BossGymComedyRules.KettlebellState
				assert.equal(active.patternId, "G04")
				assert.near(active.kettlebellScale, bossScale, 1e-4)

				local sawRun = false
				local sawPickup = false
				local swingCount = 0
				local sawAimLock = false
				local launchEvent = nil
				local sawWallBounce = false
				local landEvent = nil
				local sawOffBalance = false
				local endEvent = nil

				local tNow = now + 1
				for _ = 1, 140 do
					tNow += 0.1
					local cur = w.floors[ownerId].activeComedy
					local stepCtx = if cur ~= nil and cur.patternId == "G04"
						then makeContext(
							(cur :: BossGymComedyRules.KettlebellState).standX,
							(cur :: BossGymComedyRules.KettlebellState).standZ,
							bossScale
						)
						else makeContext(0, 0, bossScale)
					stepCtx.aimTargetX = 25
					stepCtx.aimTargetZ = -18
					local evs
					w, evs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, candidates, zeroRng, stepCtx)
					for _, ev in evs do
						if ev.kind == "ComedyKettlebellRunStarted" then
							sawRun = true
						elseif ev.kind == "ComedyKettlebellPickupStarted" then
							sawPickup = true
						elseif ev.kind == "ComedyKettlebellSwingStarted" then
							swingCount += 1
						elseif ev.kind == "ComedyKettlebellAimLocked" then
							sawAimLock = true
						elseif ev.kind == "ComedyKettlebellSlipLaunched" then
							launchEvent = ev
						elseif ev.kind == "ComedyKettlebellWallBounced" then
							sawWallBounce = true
						elseif ev.kind == "ComedyKettlebellBounceLanded" then
							landEvent = ev
						elseif ev.kind == "ComedyKettlebellOffBalanceStarted" then
							sawOffBalance = true
						elseif ev.kind == "ComedyKettlebellEnded" then
							endEvent = ev
						end
					end
					if endEvent ~= nil then
						break
					end
				end

				assert.equal(sawRun, true)
				assert.equal(sawPickup, true)
				assert.equal(swingCount, 3)
				assert.equal(sawAimLock, true)
				assert.truthy(launchEvent ~= nil and (launchEvent :: any).flightDamage > 0)
				assert.truthy((launchEvent :: any).trajectory ~= nil)
				assert.equal(sawWallBounce, true)
				assert.truthy(landEvent ~= nil and (landEvent :: any).bounceDamage > 0)
				assert.equal(sawOffBalance, true)
				assert.truthy(endEvent ~= nil and (endEvent :: any).comedyReason == "Recovered")
				assert.equal(w.floors[ownerId].activeComedy, nil)
				assert.equal(w.floors[ownerId].proteinBuff, nil)
			end

			runFullG04(13, 1.30, 901)
			runFullG04(15, 0.85, 902)
		end
	)

	t.test(
		"G04 ignores Swinging damage for counter buildup, then topples during SlipRecoil (cancelling flying projectile) -> 5.0s GroggyExpose",
		function()
			local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 911 }, "G04")
			world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
			world.floors[ownerId].bossEncounterElapsedSec = 20
			world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
			world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
			world.floors[ownerId].boss.phase = "Idle"
			world.floors[ownerId].nextPatternAllowedAt = nil
			local ctx = makeContext(0, 0, 1.30)
			ctx.candidateRoll = 0.43
			ctx.aimTargetX = 30
			ctx.aimTargetZ = 10
			local w, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
			local tNow = now + 1

			-- Advance into Swinging.
			for _ = 1, 20 do
				tNow += 0.1
				local cur = w.floors[ownerId].activeComedy :: BossGymComedyRules.KettlebellState
				local stepCtx = makeContext(cur.standX, cur.standZ, 1.30)
				stepCtx.aimTargetX = 30
				stepCtx.aimTargetZ = 10
				w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, candidates, zeroRng, stepCtx)
				if (w.floors[ownerId].activeComedy :: BossGymComedyRules.KettlebellState).subPhase == "Swinging" then
					break
				end
			end
			local swingState = w.floors[ownerId].activeComedy :: BossGymComedyRules.KettlebellState
			assert.equal(swingState.subPhase, "Swinging")

			-- Damage during Swinging deals HP damage but does NOT fill counter buildup.
			local swingHit = DungeonRuntimeDomain.applyBossHit(w, data, {
				userId = 911,
				damage = swingState.counterThreshold * 2,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = "Body",
			}, tNow + 0.05)
			assert.equal(swingHit.accepted, true)
			assert.equal(swingHit.comedyKettlebellToppled, false)
			w = swingHit.nextWorld
			assert.equal((w.floors[ownerId].activeComedy :: BossGymComedyRules.KettlebellState).counterDamageDealt, 0)

			-- Advance until SlipRecoil (kettlebell is mid-flight).
			for _ = 1, 60 do
				tNow += 0.1
				local cur = w.floors[ownerId].activeComedy :: BossGymComedyRules.KettlebellState
				local stepCtx = makeContext(cur.standX, cur.standZ, 1.30)
				stepCtx.aimTargetX = 30
				stepCtx.aimTargetZ = 10
				w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, candidates, zeroRng, stepCtx)
				if (w.floors[ownerId].activeComedy :: BossGymComedyRules.KettlebellState).subPhase == "SlipRecoil" then
					break
				end
			end
			local recoilState = w.floors[ownerId].activeComedy :: BossGymComedyRules.KettlebellState
			assert.equal(recoilState.subPhase, "SlipRecoil")
			assert.equal(recoilState.projectilePhase, "Flying")

			-- Counter damage >= threshold during SlipRecoil topples boss and cancels flying hazard immediately.
			local counterHit = DungeonRuntimeDomain.applyBossHit(w, data, {
				userId = 911,
				damage = recoilState.counterThreshold + 100,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = "Body",
			}, tNow + 0.05)
			assert.equal(counterHit.accepted, true)
			assert.equal(counterHit.comedyKettlebellToppled, true)
			w = counterHit.nextWorld
			local fallState = w.floors[ownerId].activeComedy :: BossGymComedyRules.KettlebellState
			assert.equal(fallState.subPhase, "ToppleFall")
			assert.equal(fallState.projectilePhase, "Cancelled")

			-- Finish 1.15s ToppleFall -> 5.0s KnockedDown GroggyExpose.
			local downEvent = nil
			for _ = 1, 20 do
				tNow += 0.1
				local evs
				w, evs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, candidates, zeroRng, ctx)
				if hasEvent(evs, "ComedyKettlebellToppleDown") ~= nil then
					downEvent = hasEvent(evs, "ComedyKettlebellToppleDown")
					break
				end
			end
			assert.truthy(downEvent ~= nil)
			assert.equal(w.floors[ownerId].activeComedy, nil)
			assert.equal(w.floors[ownerId].boss.phase, "KnockedDown")
			assert.equal(w.floors[ownerId].boss.damageStateOverride, "GroggyExpose")
			assert.near(w.floors[ownerId].boss.statusDuration, 5.0, 1e-4)
		end
	)

	t.test(
		"G04 Tail-break during OffBalance and lethal hit during Swinging take exclusive priority and clean up activeComedy",
		function()
			local world, ownerId, candidates, now = setupBossEncounter(data, 15, { 921 }, "G04")
			world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
			world.floors[ownerId].bossEncounterElapsedSec = 20
			world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
			world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
			world.floors[ownerId].boss.phase = "Idle"
			world.floors[ownerId].nextPatternAllowedAt = nil
			local ctx = makeContext(0, 0, 0.85)
			ctx.candidateRoll = 0.43
			ctx.aimTargetX = -20
			ctx.aimTargetZ = 15
			local w, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
			local tNow = now + 1

			for _ = 1, 80 do
				tNow += 0.1
				local cur = w.floors[ownerId].activeComedy :: BossGymComedyRules.KettlebellState
				local stepCtx = makeContext(cur.standX, cur.standZ, 0.85)
				stepCtx.aimTargetX = -20
				stepCtx.aimTargetZ = 15
				w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, candidates, zeroRng, stepCtx)
				if (w.floors[ownerId].activeComedy :: BossGymComedyRules.KettlebellState).subPhase == "OffBalance" then
					break
				end
			end
			assert.equal((w.floors[ownerId].activeComedy :: BossGymComedyRules.KettlebellState).subPhase, "OffBalance")

			local tailOut = DungeonRuntimeDomain.applyBossHit(w, data, {
				userId = 921,
				damage = 1000,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 1e9,
				partId = "Tail",
			}, tNow + 0.05)
			assert.equal(tailOut.brokenPartId, "Tail")
			assert.equal(tailOut.comedyCancelledPattern, "G04")
			assert.equal(tailOut.comedyCancelledReason, "TailBroken")
			assert.equal(tailOut.comedyKettlebellToppled, false)
			assert.equal(tailOut.nextWorld.floors[ownerId].activeComedy, nil)

			-- Lethal hit during Swinging cleanly cancels G04 with BossDead.
			local world2, ownerId2, candidates2, now2 = setupBossEncounter(data, 13, { 922 }, "G04")
			world2.floors[ownerId2].boss.hp = world2.floors[ownerId2].boss.maxHp * 0.60
			world2.floors[ownerId2].bossEncounterElapsedSec = 20
			world2.floors[ownerId2].signatureBudget.triggeredSlots[1] = true
			world2.floors[ownerId2].signatureBudget.triggeredSlots[2] = true
			world2.floors[ownerId2].boss.phase = "Idle"
			world2.floors[ownerId2].nextPatternAllowedAt = nil
			local ctx2 = makeContext(0, 0, 1.30)
			ctx2.candidateRoll = 0.43
			local w2, _ =
				DungeonRuntimeDomain.stepFloor(world2, data, ownerId2, now2 + 1, 0.1, candidates2, zeroRng, ctx2)
			local killOut = DungeonRuntimeDomain.applyBossHit(w2, data, {
				userId = 922,
				damage = w2.floors[ownerId2].boss.hp + 5000,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = "Body",
			}, now2 + 1.1)
			assert.equal(killOut.bossKilled, true)
			assert.equal(killOut.comedyCancelledPattern, "G04")
			assert.equal(killOut.comedyCancelledReason, "BossDead")
			assert.equal(killOut.nextWorld.floors[ownerId2].activeComedy, nil)
		end
	)

	t.test(
		"G06 Treadmill Overdrive full 4-hit speed escalation (10->20->40->80->999) with cooldown debounce -> launch -> wall crash -> 5.0s GroggyExpose",
		function()
			local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 931 }, "G06")
			world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
			world.floors[ownerId].bossEncounterElapsedSec = 20
			world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
			world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
			world.floors[ownerId].boss.phase = "Idle"
			world.floors[ownerId].nextPatternAllowedAt = nil

			local ctx = makeContext(0, 0, 1.30)
			ctx.candidateRoll = 0.56
			local w, spawnEvents =
				DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
			assert.equal(hasEvent(spawnEvents, "ComedyTreadmillSpawned") ~= nil, true)
			local tm0 = w.floors[ownerId].activeComedy :: BossGymComedyRules.TreadmillState
			assert.equal(tm0.patternId, "G06")
			assert.equal(tm0.subPhase, "TreadmillDrop")

			-- Button hits before RunningOnBelt are rejected.
			local earlyHit = DungeonRuntimeDomain.applyComedyTreadmillHit(w, data, 931, now + 1.1)
			assert.equal(earlyHit.accepted, false)
			assert.equal(earlyHit.reason, "NoActiveTreadmill")

			-- Advance to RunningOnBelt.
			local tNow = now + 1
			local mounted = false
			for _ = 1, 20 do
				tNow += 0.1
				local cur = w.floors[ownerId].activeComedy :: BossGymComedyRules.TreadmillState
				local stepCtx = makeContext(cur.bossDeckX, cur.bossDeckZ, 1.30)
				local evs
				w, evs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, candidates, zeroRng, stepCtx)
				if hasEvent(evs, "ComedyTreadmillMounted") ~= nil then
					mounted = true
					break
				end
			end
			assert.equal(mounted, true)
			assert.equal(
				(w.floors[ownerId].activeComedy :: BossGymComedyRules.TreadmillState).subPhase,
				"RunningOnBelt"
			)

			-- Hit 1 -> 20, immediate second hit rejected by cooldown.
			local h1 = DungeonRuntimeDomain.applyComedyTreadmillHit(w, data, 931, tNow)
			assert.equal(h1.accepted, true)
			assert.equal(h1.speedTier, 2)
			assert.equal(h1.speedValue, 20)
			assert.equal(h1.reachedOverdrive999, false)
			w = h1.nextWorld

			local spamHit = DungeonRuntimeDomain.applyComedyTreadmillHit(w, data, 931, tNow + 0.05)
			assert.equal(spamHit.accepted, false)
			assert.equal(spamHit.reason, "ButtonOnCooldown")

			-- Remaining 3 hits spaced by 0.5s -> 40 -> 80 -> 999.
			local expectedSpeeds = { 40, 80, 999 }
			for i, expectedSpeed in expectedSpeeds do
				tNow += 0.5
				local cur = w.floors[ownerId].activeComedy :: BossGymComedyRules.TreadmillState
				w, _ = DungeonRuntimeDomain.stepFloor(
					w,
					data,
					ownerId,
					tNow,
					0.5,
					candidates,
					zeroRng,
					makeContext(cur.bossDeckX, cur.bossDeckZ, 1.30)
				)
				local hitOut = DungeonRuntimeDomain.applyComedyTreadmillHit(w, data, 931, tNow)
				assert.equal(hitOut.accepted, true)
				assert.equal(hitOut.speedValue, expectedSpeed)
				assert.equal(hitOut.reachedOverdrive999, i == 3)
				w = hitOut.nextWorld
			end
			assert.equal(
				(w.floors[ownerId].activeComedy :: BossGymComedyRules.TreadmillState).subPhase,
				"OverdriveSpin"
			)

			-- Step through OverdriveSpin -> LaunchingBackward -> WallCrashFall -> GroggyExpose.
			local sawLaunch = false
			local sawWallImpact = false
			local sawCrashDown = false
			local endEv = nil
			for _ = 1, 40 do
				tNow += 0.1
				local cur = w.floors[ownerId].activeComedy
				local bx = if cur ~= nil then (cur :: BossGymComedyRules.TreadmillState).bossDeckX else 0
				local bz = if cur ~= nil then (cur :: BossGymComedyRules.TreadmillState).bossDeckZ else 0
				local evs
				w, evs = DungeonRuntimeDomain.stepFloor(
					w,
					data,
					ownerId,
					tNow,
					0.1,
					candidates,
					zeroRng,
					makeContext(bx, bz, 1.30)
				)
				if hasEvent(evs, "ComedyTreadmillLaunched") ~= nil then
					sawLaunch = true
				end
				if hasEvent(evs, "ComedyTreadmillWallImpact") ~= nil then
					sawWallImpact = true
				end
				if hasEvent(evs, "ComedyTreadmillCrashDown") ~= nil then
					sawCrashDown = true
				end
				local maybeEnd = hasEvent(evs, "ComedyTreadmillEnded")
				if maybeEnd ~= nil then
					endEv = maybeEnd
					break
				end
			end
			assert.equal(sawLaunch, true)
			assert.equal(sawWallImpact, true)
			assert.equal(sawCrashDown, true)
			assert.equal(endEv ~= nil and endEv.comedyReason == "WallCrashed", true)
			assert.equal(w.floors[ownerId].activeComedy, nil)
			assert.equal(w.floors[ownerId].boss.phase, "KnockedDown")
			assert.equal(w.floors[ownerId].boss.statusDuration >= 4.8, true)
		end
	)

	t.test("G06 ignored treadmill resolves cleanly as Finished with zero rage buff on B15", function()
		local world, ownerId, candidates, now = setupBossEncounter(data, 15, { 932 }, "G06")
		world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
		world.floors[ownerId].bossEncounterElapsedSec = 20
		world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
		world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
		world.floors[ownerId].boss.phase = "Idle"
		world.floors[ownerId].nextPatternAllowedAt = nil

		local ctx = makeContext(0, 0, 0.85)
		ctx.candidateRoll = 0.56
		local w, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
		local tNow = now + 1
		local finishedEv = nil
		for _ = 1, 140 do
			tNow += 0.1
			local cur = w.floors[ownerId].activeComedy
			local bx = if cur ~= nil then (cur :: BossGymComedyRules.TreadmillState).bossDeckX else 0
			local bz = if cur ~= nil then (cur :: BossGymComedyRules.TreadmillState).bossDeckZ else 0
			local evs
			w, evs = DungeonRuntimeDomain.stepFloor(
				w,
				data,
				ownerId,
				tNow,
				0.1,
				candidates,
				zeroRng,
				makeContext(bx, bz, 0.85)
			)
			local maybeEnd = hasEvent(evs, "ComedyTreadmillEnded")
			if maybeEnd ~= nil then
				finishedEv = maybeEnd
				break
			end
		end
		assert.equal(finishedEv ~= nil and finishedEv.comedyReason == "Finished", true)
		assert.equal(w.floors[ownerId].activeComedy, nil)
		assert.equal(w.floors[ownerId].proteinBuff, nil)
		assert.equal(w.floors[ownerId].boss.phase, "Idle")
	end)

	t.test("G06 Tail-break during RunningOnBelt and lethal hit during OverdriveSpin take exclusive priority", function()
		local world, ownerId, candidates, now = setupBossEncounter(data, 15, { 933 }, "G06")
		world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp * 0.60
		world.floors[ownerId].bossEncounterElapsedSec = 20
		world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
		world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
		world.floors[ownerId].boss.phase = "Idle"
		world.floors[ownerId].nextPatternAllowedAt = nil
		local ctx = makeContext(0, 0, 0.85)
		ctx.candidateRoll = 0.56
		local w, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
		local tNow = now + 1
		for _ = 1, 20 do
			tNow += 0.1
			local cur = w.floors[ownerId].activeComedy :: BossGymComedyRules.TreadmillState
			w, _ = DungeonRuntimeDomain.stepFloor(
				w,
				data,
				ownerId,
				tNow,
				0.1,
				candidates,
				zeroRng,
				makeContext(cur.bossDeckX, cur.bossDeckZ, 0.85)
			)
			if (w.floors[ownerId].activeComedy :: BossGymComedyRules.TreadmillState).subPhase == "RunningOnBelt" then
				break
			end
		end
		local tailOut = DungeonRuntimeDomain.applyBossHit(w, data, {
			userId = 933,
			damage = 1000,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 1e9,
			partId = "Tail",
		}, tNow + 0.05)
		assert.equal(tailOut.brokenPartId, "Tail")
		assert.equal(tailOut.comedyCancelledPattern, "G06")
		assert.equal(tailOut.comedyCancelledReason, "TailBroken")
		assert.equal(tailOut.nextWorld.floors[ownerId].activeComedy, nil)

		local world2, ownerId2, candidates2, now2 = setupBossEncounter(data, 13, { 934 }, "G06")
		world2.floors[ownerId2].boss.hp = world2.floors[ownerId2].boss.maxHp * 0.60
		world2.floors[ownerId2].bossEncounterElapsedSec = 20
		world2.floors[ownerId2].signatureBudget.triggeredSlots[1] = true
		world2.floors[ownerId2].signatureBudget.triggeredSlots[2] = true
		world2.floors[ownerId2].boss.phase = "Idle"
		world2.floors[ownerId2].nextPatternAllowedAt = nil
		local ctx2 = makeContext(0, 0, 1.30)
		ctx2.candidateRoll = 0.56
		local w2, _ = DungeonRuntimeDomain.stepFloor(world2, data, ownerId2, now2 + 1, 0.1, candidates2, zeroRng, ctx2)
		local killOut = DungeonRuntimeDomain.applyBossHit(w2, data, {
			userId = 934,
			damage = w2.floors[ownerId2].boss.hp + 5000,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			partId = "Body",
		}, now2 + 1.1)
		assert.equal(killOut.bossKilled, true)
		assert.equal(killOut.comedyCancelledPattern, "G06")
		assert.equal(killOut.comedyCancelledReason, "BossDead")
		assert.equal(killOut.nextWorld.floors[ownerId2].activeComedy, nil)
	end)

	t.test(
		"G05 push-up madness full 5-rep alternating cross completion, finisher pulse, and exhausted finish",
		function()
			local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 940 }, "G05")
			world.floors[ownerId].bossEncounterElapsedSec = 20
			world.floors[ownerId].boss.hp = math.floor(world.floors[ownerId].boss.maxHp * 0.55)
			world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
			world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
			world.floors[ownerId].boss.phase = "Idle"
			world.floors[ownerId].nextPatternAllowedAt = nil
			local ctx = makeContext(0, 0, 1.3)
			ctx.candidateRoll = 0.68 -- index 6 -> G05

			local w, events =
				DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
			local spawned = hasEvent(events, "ComedyPushUpSpawned")
			assert.truthy(spawned ~= nil, "should spawn G05 push-up mat on B13")
			assert.equal(w.floors[ownerId].activeComedy.patternId, "G05")
			assert.equal(w.floors[ownerId].activeComedy.subPhase, "MatDrop")

			local pu = w.floors[ownerId].activeComedy :: BossGymComedyRules.PushUpState
			-- Advance MatDrop (1.20s) -> RunningToMat
			w, events = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 2.25, 1.25, candidates, zeroRng, ctx)
			assert.truthy(hasEvent(events, "ComedyPushUpRunStarted") ~= nil)
			assert.equal(w.floors[ownerId].activeComedy.subPhase, "RunningToMat")

			-- Boss arrives at mat -> PushUpMadness Rep 1 ("Plus")
			local matCtx = makeContext(pu.matX, pu.matZ, 1.3)
			w, events = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 1.90, 0.1, candidates, zeroRng, matCtx)
			assert.truthy(hasEvent(events, "ComedyPushUpStarted") ~= nil)
			local rep1 = hasEvent(events, "ComedyPushUpRepStarted")
			assert.truthy(rep1 ~= nil)
			assert.equal(rep1.repIndex, 1)
			assert.equal(rep1.wavePattern, "Plus")

			-- Step through all 5 reps collecting shockwaves and verifying Plus/Cross alternation
			local wavePatterns: { string } = {}
			local sawFinisherFlex = false
			local sawFinisherPulse = false
			local sawExhausted = false
			local endedReason: string? = nil
			local tNow = now + 1.90
			for _ = 1, 200 do
				tNow += 0.10
				w, events = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.10, candidates, zeroRng, matCtx)
				for _, ev in events do
					if ev.kind == "ComedyPushUpShockwave" then
						table.insert(wavePatterns, ev.wavePattern :: string)
						assert.truthy((ev.shockwaveDamage or 0) > 0)
					elseif ev.kind == "ComedyPushUpFinisherFlex" then
						sawFinisherFlex = true
					elseif ev.kind == "ComedyPushUpFinisherPulse" then
						sawFinisherPulse = true
						assert.truthy((ev.finisherDamage or 0) > 0)
					elseif ev.kind == "ComedyPushUpExhausted" then
						sawExhausted = true
					elseif ev.kind == "ComedyPushUpEnded" then
						endedReason = ev.comedyReason
					end
				end
				if endedReason ~= nil then
					break
				end
			end
			assert.deepEqual(wavePatterns, { "Plus", "Cross", "Plus", "Cross", "Plus" })
			assert.equal(sawFinisherFlex, true)
			assert.equal(sawFinisherPulse, true)
			assert.equal(sawExhausted, true)
			assert.equal(endedReason, "Completed")
			assert.equal(w.floors[ownerId].activeComedy, nil)
			assert.truthy(w.floors[ownerId].boss.phase ~= "KnockedDown")
		end
	)

	t.test("G05 1->2->3 back-plate overload crush triggers CrushCollapse and 5.0s GroggyExpose knockdown", function()
		local world, ownerId, candidates, now = setupBossEncounter(data, 15, { 941 }, "G05")
		world.floors[ownerId].bossEncounterElapsedSec = 20
		world.floors[ownerId].boss.hp = math.floor(world.floors[ownerId].boss.maxHp * 0.55)
		world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
		world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
		world.floors[ownerId].boss.phase = "Idle"
		world.floors[ownerId].nextPatternAllowedAt = nil
		local ctx = makeContext(0, 0, 0.85)
		ctx.candidateRoll = 0.68

		local w, _ = DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
		local pu = w.floors[ownerId].activeComedy :: BossGymComedyRules.PushUpState
		w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 2.25, 1.25, candidates, zeroRng, ctx)
		local matCtx = makeContext(pu.matX, pu.matZ, 0.85)
		w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 2.35, 0.10, candidates, zeroRng, matCtx)
		assert.equal(w.floors[ownerId].activeComedy.subPhase, "PushUpMadness")

		local threshold = (w.floors[ownerId].activeComedy :: BossGymComedyRules.PushUpState).backLoadThreshold
		local chunk = math.ceil(threshold * 0.36)

		-- Hit 1 -> 1 plate
		local h1 = DungeonRuntimeDomain.applyBossHit(w, data, {
			userId = 941,
			damage = chunk,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			partId = "Body",
		}, now + 2.0)
		assert.equal(h1.comedyPushUpPlateIncreased, true)
		assert.equal(h1.comedyPushUpCrushed, false)
		assert.equal(h1.comedyPushUpBackPlates, 1)
		w = h1.nextWorld

		-- Hit 2 -> 2 plates
		local h2 = DungeonRuntimeDomain.applyBossHit(w, data, {
			userId = 941,
			damage = chunk,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			partId = "Body",
		}, now + 2.1)
		assert.equal(h2.comedyPushUpPlateIncreased, true)
		assert.equal(h2.comedyPushUpCrushed, false)
		assert.equal(h2.comedyPushUpBackPlates, 2)
		w = h2.nextWorld

		-- Hit 3 -> 3 plates -> CrushCollapse
		local h3 = DungeonRuntimeDomain.applyBossHit(w, data, {
			userId = 941,
			damage = chunk,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			partId = "Body",
		}, now + 2.2)
		assert.equal(h3.comedyPushUpPlateIncreased, true)
		assert.equal(h3.comedyPushUpCrushed, true)
		assert.equal(h3.comedyPushUpBackPlates, 3)
		w = h3.nextWorld
		assert.equal(w.floors[ownerId].activeComedy.subPhase, "CrushCollapse")

		-- Step CrushCollapse -> 5.0s KnockedDown GroggyExpose
		local events
		w, events = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 2.80, 0.60, candidates, zeroRng, matCtx)
		local downEv = hasEvent(events, "ComedyPushUpCrushKnockdown")
		local endEv = hasEvent(events, "ComedyPushUpEnded")
		assert.truthy(downEv ~= nil)
		assert.equal(downEv.downDurationSec, 5.0)
		assert.truthy(endEv ~= nil and endEv.comedyReason == "Crushed")
		assert.equal(w.floors[ownerId].activeComedy, nil)
		assert.equal(w.floors[ownerId].boss.phase, "KnockedDown")
		assert.equal(w.floors[ownerId].boss.damageStateOverride, "GroggyExpose")
	end)

	t.test("G05 respects TailBreak and BossDead priority over CrushCollapse and PushUpMadness", function()
		-- Tail break cancels G05 cleanly with zero crush knockdown
		local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 942 }, "G05")
		local ctx = makeContext(0, 0, 1.3)
		local okTrig, _, w, _ = DungeonRuntimeDomain.forceTriggerGymComedy(world, data, 942, "G05", now, ctx)
		assert.equal(okTrig, true)
		local pu = w.floors[ownerId].activeComedy :: BossGymComedyRules.PushUpState
		w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 1.25, 1.25, candidates, zeroRng, ctx)
		w, _ = DungeonRuntimeDomain.stepFloor(
			w,
			data,
			ownerId,
			now + 1.35,
			0.10,
			candidates,
			zeroRng,
			makeContext(pu.matX, pu.matZ, 1.3)
		)
		assert.equal(w.floors[ownerId].activeComedy.subPhase, "PushUpMadness")

		local tailOut = DungeonRuntimeDomain.applyBossHit(w, data, {
			userId = 942,
			damage = 10,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 999999,
			partId = "Tail",
		}, now + 1.0)
		assert.equal(tailOut.brokenPartId, "Tail")
		assert.equal(tailOut.comedyCancelledPattern, "G05")
		assert.equal(tailOut.comedyCancelledReason, "TailBroken")
		assert.equal(tailOut.nextWorld.floors[ownerId].activeComedy, nil)

		-- Boss death cancels G05 cleanly
		local world2, ownerId2, _, now2 = setupBossEncounter(data, 13, { 943 }, "G05")
		local okTrig2, _, w2, _ = DungeonRuntimeDomain.forceTriggerGymComedy(world2, data, 943, "G05", now2, ctx)
		assert.equal(okTrig2, true)
		local killOut = DungeonRuntimeDomain.applyBossHit(w2, data, {
			userId = 943,
			damage = w2.floors[ownerId2].boss.hp + 5000,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			partId = "Body",
		}, now2 + 0.2)
		assert.equal(killOut.bossKilled, true)
		assert.equal(killOut.comedyCancelledPattern, "G05")
		assert.equal(killOut.comedyCancelledReason, "BossDead")
		assert.equal(killOut.nextWorld.floors[ownerId2].activeComedy, nil)
	end)

	t.test("forceTriggerGymComedy spawns all six patterns at elapsed 0 and 100% HP including B1F", function()
		local spawnCases = {
			{ patternId = "G02", floor = 1, userId = 960, eventKind = "ComedyMirrorSpawned" },
			{ patternId = "G03", floor = 1, userId = 961, eventKind = "ComedySquatSpawned" },
			{ patternId = "G01", floor = 13, userId = 962, eventKind = "ComedyProteinSpawned" },
			{ patternId = "G04", floor = 13, userId = 963, eventKind = "ComedyKettlebellSpawned" },
			{ patternId = "G06", floor = 1, userId = 964, eventKind = "ComedyTreadmillSpawned" },
			{ patternId = "G05", floor = 1, userId = 965, eventKind = "ComedyPushUpSpawned" },
		}
		for _, case in spawnCases do
			local world, ownerId, _, now = setupBossEncounter(data, case.floor, { case.userId })
			world.floors[ownerId].bossEncounterElapsedSec = 0
			world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp
			world.floors[ownerId].boss.phase = "Idle"
			world.floors[ownerId].nextPatternAllowedAt = nil
			local ctx = makeContext(0, 0, 1.0)
			local ok, code, nextWorld, events = DungeonRuntimeDomain.forceTriggerGymComedy(
				world,
				data,
				case.userId,
				case.patternId :: BossGymComedyRules.ComedyPatternId,
				now,
				ctx
			)
			assert.equal(ok, true, case.patternId)
			assert.equal(code, "GymComedyTriggered")
			assert.equal(nextWorld.floors[ownerId].bossEncounterElapsedSec, 0)
			assert.equal(nextWorld.floors[ownerId].boss.hp, nextWorld.floors[ownerId].boss.maxHp)
			local comedy = nextWorld.floors[ownerId].activeComedy
			assert.truthy(comedy ~= nil, case.patternId)
			assert.equal(comedy.patternId, case.patternId)
			assert.truthy(hasEvent(events, case.eventKind) ~= nil, case.eventKind)
			assert.equal(world.floors[ownerId].activeComedy, nil, "input world is never mutated")
		end
	end)

	t.test("forceTriggerGymComedy replaces an active comedy with an Interrupted cancel event", function()
		local world, ownerId, _, now = setupBossEncounter(data, 13, { 970 })
		world.floors[ownerId].bossEncounterElapsedSec = 0
		world.floors[ownerId].boss.hp = world.floors[ownerId].boss.maxHp
		world.floors[ownerId].boss.phase = "Idle"
		local ctx = makeContext(0, 0, 1.3)
		local okFirst, _, withMirror, _ = DungeonRuntimeDomain.forceTriggerGymComedy(world, data, 970, "G02", now, ctx)
		assert.equal(okFirst, true)
		assert.equal(withMirror.floors[ownerId].activeComedy.patternId, "G02")

		local okSecond, code, replaced, events =
			DungeonRuntimeDomain.forceTriggerGymComedy(withMirror, data, 970, "G06", now + 0.1, ctx)
		assert.equal(okSecond, true)
		assert.equal(code, "GymComedyTriggered")
		local ended = hasEvent(events, "ComedyMirrorEnded")
		assert.truthy(ended ~= nil and ended.comedyReason == "Interrupted")
		assert.truthy(hasEvent(events, "ComedyTreadmillSpawned") ~= nil)
		assert.equal(replaced.floors[ownerId].activeComedy.patternId, "G06")
	end)

	t.test("forceTriggerGymComedy rejects when not in a boss fight or the boss is dead", function()
		local lobbyWorld = DungeonRuntimeDomain.createWorld(data)
		local okCreate, created = DungeonRuntimeDomain.createInstance(lobbyWorld, data, 980, 1, 1, 99, 0, "Party", 15)
		assert.truthy(okCreate)
		local notFightOk, notFightCode, notFightWorld, notFightEvents = DungeonRuntimeDomain.forceTriggerGymComedy(
			created :: DungeonRuntimeDomain.DungeonWorldState,
			data,
			980,
			"G06",
			10,
			makeContext(0, 0, 1.0)
		)
		assert.equal(notFightOk, false)
		assert.equal(notFightCode, "NotInBossFight")
		assert.equal(#notFightEvents, 0)
		assert.equal((notFightWorld.floors[980] :: any).activeComedy, nil)

		local world, ownerId, _, now = setupBossEncounter(data, 13, { 981 })
		world.floors[ownerId].boss.phase = "Dead"
		local deadOk, deadCode, deadWorld, deadEvents =
			DungeonRuntimeDomain.forceTriggerGymComedy(world, data, 981, "G02", now, makeContext(0, 0, 1.3))
		assert.equal(deadOk, false)
		assert.equal(deadCode, "BossDead")
		assert.equal(#deadEvents, 0)
		assert.equal(deadWorld.floors[ownerId].activeComedy, nil)
	end)

	t.test(
		"G07 party 3/3 all-stolen grants heal + stackable ATK buff in applyBossHit and triggers Tantrum -> 5.0s GroggyExpose",
		function()
			local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 991, 992, 993 }, "G07")
			world.floors[ownerId].bossEncounterElapsedSec = 20
			world.floors[ownerId].boss.hp = math.floor(world.floors[ownerId].boss.maxHp * 0.55)
			world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
			world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
			world.floors[ownerId].boss.phase = "Idle"
			world.floors[ownerId].nextPatternAllowedAt = nil
			local ctx = makeContext(0, 0, 1.3)
			ctx.candidateRoll = 0.81 -- index 7 -> G07

			local w, spawnEvents =
				DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
			assert.truthy(hasEvent(spawnEvents, "ComedyCheatDaySpawned") ~= nil)
			assert.equal(w.floors[ownerId].activeComedy.patternId, "G07")
			local cd = w.floors[ownerId].activeComedy :: BossGymComedyRules.CheatDayState
			assert.equal(#cd.foods, 3)

			-- Advance past FoodDrop (1.20s) -> FoodRace
			local raceEvents
			w, raceEvents = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 2.25, 1.25, candidates, zeroRng, ctx)
			assert.truthy(hasEvent(raceEvents, "ComedyCheatDayRaceStarted") ~= nil)
			assert.equal(w.floors[ownerId].activeComedy.subPhase, "FoodRace")

			-- Simultaneous tie-break: player 991 & player 992 both equidistant on food 1, plus boss on food 1 -> lowest userId (991) wins!
			local f1, f2, f3 = cd.foods[1], cd.foods[2], cd.foods[3]
			local claimCtx1 = makeContext(f1.x, f1.z, 1.3)
			claimCtx1.players = {
				{ userId = 992, x = f1.x, z = f1.z, alive = true },
				{ userId = 991, x = f1.x, z = f1.z, alive = true },
				{ userId = 993, x = f2.x, z = f2.z, alive = true },
			}
			local claimEvents1
			w, claimEvents1 =
				DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 2.1, 0.1, candidates, zeroRng, claimCtx1)
			local claimed1, claimed2 = false, false
			for _, ev in claimEvents1 do
				if ev.kind == "ComedyCheatDayPlayerClaimed" then
					if ev.foodSlotIndex == 1 then
						assert.equal(ev.targetUserId, 991)
						assert.equal(ev.healRatio, 0.25)
						assert.equal(ev.cheatDayBuffStacks, 1)
						claimed1 = true
					elseif ev.foodSlotIndex == 2 then
						assert.equal(ev.targetUserId, 993)
						assert.equal(ev.cheatDayBuffStacks, 1)
						claimed2 = true
					end
				end
			end
			assert.equal(claimed1, true)
			assert.equal(claimed2, true)
			assert.equal(DungeonRuntimeDomain.getPlayerCheatDayAtkMult(w, 991, now + 2.1), 1.25)
			assert.equal(DungeonRuntimeDomain.getPlayerCheatDayAtkMult(w, 992, now + 2.1), 1.0)

			-- Player 991 claims dish 3 as well -> 2 stacks (+50% ATK) and 3/3 all-stolen -> Tantrum!
			local claimCtx2 = makeContext(0, 0, 1.3)
			claimCtx2.players = {
				{ userId = 991, x = f3.x, z = f3.z, alive = true },
			}
			local claimEvents2
			w, claimEvents2 =
				DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 2.2, 0.1, candidates, zeroRng, claimCtx2)
			assert.truthy(hasEvent(claimEvents2, "ComedyCheatDayTantrumStarted") ~= nil)
			assert.equal(w.floors[ownerId].activeComedy.subPhase, "Tantrum")
			assert.equal(DungeonRuntimeDomain.getPlayerCheatDayAtkMult(w, 991, now + 2.2), 1.50)

			-- Verify applyBossHit applies the 1.50x Cheat Day ATK multiplier for player 991 vs 1.0x for player 992
			local hit991 = DungeonRuntimeDomain.applyBossHit(w, data, {
				userId = 991,
				damage = 100,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = "Body",
			}, now + 2.3)
			local hit992 = DungeonRuntimeDomain.applyBossHit(hit991.nextWorld, data, {
				userId = 992,
				damage = 100,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = "Body",
			}, now + 2.3)
			assert.truthy(hit991.appliedHpDamage > hit992.appliedHpDamage)
			w = hit992.nextWorld

			-- Step through Tantrum (1.60s) -> 5.0s GroggyExpose knockdown
			local downEvents
			w, downEvents = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 4.0, 1.7, candidates, zeroRng, ctx)
			local downEv = hasEvent(downEvents, "ComedyCheatDayTantrumKnockdown")
			local endEv = hasEvent(downEvents, "ComedyCheatDayEnded")
			assert.truthy(downEv ~= nil and downEv.downDurationSec == 5.0)
			assert.truthy(endEv ~= nil and endEv.comedyReason == "TantrumDown")
			assert.equal(w.floors[ownerId].activeComedy, nil)
			assert.equal(w.floors[ownerId].boss.phase, "KnockedDown")
			assert.equal(w.floors[ownerId].boss.damageStateOverride, "GroggyExpose")

			-- Leaving floor clears player's Cheat Day buff cleanly
			local afterLeave = DungeonRuntimeDomain.leaveFloor(w, data, 991, now + 4.1)
			assert.equal(DungeonRuntimeDomain.getPlayerCheatDayAtkMult(afterLeave, 991, now + 4.1), 1.0)
		end
	)

	t.test("G07 boss eats a dish -> BellySlam impact -> race resumes -> Exhausted -> Resolved_Fed", function()
		local world, ownerId, candidates, now = setupBossEncounter(data, 15, { 994 }, "G07")
		local ctx = makeContext(0, 0, 0.85)
		local okTrig, _, w, spawnEvents = DungeonRuntimeDomain.forceTriggerGymComedy(world, data, 994, "G07", now, ctx)
		assert.equal(okTrig, true)
		assert.truthy(hasEvent(spawnEvents, "ComedyCheatDaySpawned") ~= nil)
		local cd = w.floors[ownerId].activeComedy :: BossGymComedyRules.CheatDayState
		local f1, f2, f3 = cd.foods[1], cd.foods[2], cd.foods[3]

		-- Drop (1.20s) -> Race
		w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 1.25, 1.25, candidates, zeroRng, ctx)
		assert.equal(w.floors[ownerId].activeComedy.subPhase, "FoodRace")

		-- Boss reaches dish 1 -> BossClaimed -> BossEat
		local bossOnF1 = makeContext(f1.x, f1.z, 0.85)
		local eatEvents
		w, eatEvents = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 1.0, 0.1, candidates, zeroRng, bossOnF1)
		assert.truthy(hasEvent(eatEvents, "ComedyCheatDayBossClaimed") ~= nil)
		assert.equal(w.floors[ownerId].activeComedy.subPhase, "BossEat")

		-- BossEat (0.857s) -> BellySlam -> Impact (once) -> RaceResumed
		local slamEvents1
		w, slamEvents1 = DungeonRuntimeDomain.stepFloor(w, data, ownerId, now + 1.9, 0.9, candidates, zeroRng, bossOnF1)
		assert.truthy(hasEvent(slamEvents1, "ComedyCheatDayBellySlamStarted") ~= nil)
		assert.equal(w.floors[ownerId].activeComedy.subPhase, "BellySlam")

		local impactCount = 0
		local resumed = false
		local tNow = now + 1.9
		for _ = 1, 20 do
			tNow += 0.1
			local evs
			w, evs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.1, candidates, zeroRng, bossOnF1)
			for _, ev in evs do
				if ev.kind == "ComedyCheatDayBellySlamImpact" then
					impactCount += 1
					assert.truthy((ev.bellySlamDamage or 0) > 0)
				elseif ev.kind == "ComedyCheatDayRaceResumed" then
					resumed = true
				end
			end
			if resumed then
				break
			end
		end
		assert.equal(impactCount, 1)
		assert.equal(resumed, true)
		assert.equal(w.floors[ownerId].activeComedy.subPhase, "FoodRace")

		-- Player claims remaining 2 dishes -> Exhausted (not Tantrum, since boss ate 1) -> Resolved_Fed
		local claimRest = makeContext(0, 0, 0.85)
		claimRest.players = {
			{ userId = 994, x = f2.x, z = f2.z, alive = true },
		}
		w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow + 0.1, 0.1, candidates, zeroRng, claimRest)
		claimRest.players = {
			{ userId = 994, x = f3.x, z = f3.z, alive = true },
		}
		local exEvents
		w, exEvents = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow + 0.2, 0.1, candidates, zeroRng, claimRest)
		assert.truthy(hasEvent(exEvents, "ComedyCheatDayExhausted") ~= nil)
		assert.equal(w.floors[ownerId].activeComedy.subPhase, "Exhausted")

		local endEvents
		w, endEvents = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow + 2.2, 2.0, candidates, zeroRng, ctx)
		local endEv = hasEvent(endEvents, "ComedyCheatDayEnded")
		assert.truthy(endEv ~= nil and endEv.comedyReason == "Fed")
		assert.equal(w.floors[ownerId].activeComedy, nil)
		assert.truthy(w.floors[ownerId].boss.phase ~= "KnockedDown")
	end)

	t.test("G07 respects TailBreak and BossDead cancellation priority", function()
		local world, ownerId, _, now = setupBossEncounter(data, 13, { 995 }, "G07")
		local ctx = makeContext(0, 0, 1.3)
		local okTrig, _, w, _ = DungeonRuntimeDomain.forceTriggerGymComedy(world, data, 995, "G07", now, ctx)
		assert.equal(okTrig, true)

		local tailOut = DungeonRuntimeDomain.applyBossHit(w, data, {
			userId = 995,
			damage = 10,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 999999,
			partId = "Tail",
		}, now + 0.2)
		assert.equal(tailOut.brokenPartId, "Tail")
		assert.equal(tailOut.comedyCancelledPattern, "G07")
		assert.equal(tailOut.comedyCancelledReason, "TailBroken")
		assert.equal(tailOut.nextWorld.floors[ownerId].activeComedy, nil)

		local world2, ownerId2, _, now2 = setupBossEncounter(data, 13, { 996 }, "G07")
		local okTrig2, _, w2, _ = DungeonRuntimeDomain.forceTriggerGymComedy(world2, data, 996, "G07", now2, ctx)
		assert.equal(okTrig2, true)
		local killOut = DungeonRuntimeDomain.applyBossHit(w2, data, {
			userId = 996,
			damage = 999999999,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			partId = "Body",
		}, now2 + 0.2)
		assert.equal(killOut.bossKilled, true)
		assert.equal(killOut.comedyCancelledPattern, "G07")
		assert.equal(killOut.comedyCancelledReason, "BossDead")
		assert.equal(killOut.nextWorld.floors[ownerId2].activeComedy, nil)
	end)

	t.test(
		"G08 Flex Battle spawns, handles per-userId early lockout + teammate counter, and 2 wins trigger 5.5s GroggyExpose",
		function()
			local world, ownerId, candidates, now = setupBossEncounter(data, 13, { 997, 998 }, "G08")
			world.floors[ownerId].bossEncounterElapsedSec = 20
			world.floors[ownerId].boss.hp = math.floor(world.floors[ownerId].boss.maxHp * 0.55)
			world.floors[ownerId].signatureBudget.triggeredSlots[1] = true
			world.floors[ownerId].signatureBudget.triggeredSlots[2] = true
			world.floors[ownerId].boss.phase = "Idle"
			world.floors[ownerId].nextPatternAllowedAt = nil

			local ctx = makeContext(0, 0, 1.3)
			ctx.candidateRoll = 0.94 -- index 8 -> G08
			local w, spawnEvents =
				DungeonRuntimeDomain.stepFloor(world, data, ownerId, now + 1, 0.1, candidates, zeroRng, ctx)
			local spawnEv = hasEvent(spawnEvents, "ComedyFlexBattleSpawned")
			assert.truthy(spawnEv ~= nil)
			assert.equal(w.floors[ownerId].activeComedy.patternId, "G08")
			assert.equal(w.floors[ownerId].activeComedy.subPhase, "PodiumDrop")

			-- Advance through PodiumDrop (1.20s) -> RunToPodium -> arrive at podium -> RoundTelegraph (R1)
			local tNow = now + 2.25
			local runEvs
			w, runEvs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 1.25, candidates, zeroRng, ctx)
			assert.truthy(hasEvent(runEvs, "ComedyFlexBattleRunStarted") ~= nil)
			local flex = w.floors[ownerId].activeComedy :: BossGymComedyRules.FlexBattleState
			ctx.bossX = flex.podiumX
			ctx.bossZ = flex.podiumZ

			local r1Evs
			tNow += 0.2
			w, r1Evs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.2, candidates, zeroRng, ctx)
			assert.truthy(hasEvent(r1Evs, "ComedyFlexBattleRoundStarted") ~= nil)
			assert.equal(w.floors[ownerId].activeComedy.subPhase, "RoundTelegraph")

			-- Advance into RoundTelegraph past 0.20s grace (to 1.00s): player 997 spams early -> EarlyLockedOut
			tNow += 1.00
			w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 1.00, candidates, zeroRng, ctx)
			local earlyOut = DungeonRuntimeDomain.applyBossHit(w, data, {
				userId = 997,
				damage = 50,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = "Body",
			}, tNow)
			assert.truthy(earlyOut.comedyFlexBattleHit ~= nil)
			assert.equal(earlyOut.comedyFlexBattleHit.outcome, "EarlyLockedOut")
			w = earlyOut.nextWorld

			-- Open FlexWindow (0.20s later: 997 is still locked out for 0.40s, but teammate 998 is not!)
			tNow += 0.20
			local winOpenEvs
			w, winOpenEvs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.20, candidates, zeroRng, ctx)
			assert.truthy(hasEvent(winOpenEvs, "ComedyFlexBattleWindowOpened") ~= nil)
			assert.equal(w.floors[ownerId].activeComedy.subPhase, "FlexWindow")

			local spamOut = DungeonRuntimeDomain.applyBossHit(w, data, {
				userId = 997,
				damage = 50,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = "Body",
			}, tNow)
			assert.equal(spamOut.comedyFlexBattleHit, nil)
			assert.equal(spamOut.nextWorld.floors[ownerId].activeComedy.subPhase, "FlexWindow")
			w = spamOut.nextWorld

			local mateOut = DungeonRuntimeDomain.applyBossHit(w, data, {
				userId = 998,
				damage = 50,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = "Body",
			}, tNow)
			assert.truthy(mateOut.comedyFlexBattleHit ~= nil)
			assert.equal(mateOut.comedyFlexBattleHit.outcome, "PlayerRoundWon")
			assert.equal(mateOut.comedyFlexBattleHit.playerWins, 1)
			w = mateOut.nextWorld
			assert.equal(w.floors[ownerId].activeComedy.subPhase, "RoundResult")

			-- Advance through RoundResult (0.55s) -> R2 RoundTelegraph (1.00s) -> R2 FlexWindow
			tNow += 0.60
			local r2Evs
			w, r2Evs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.60, candidates, zeroRng, ctx)
			assert.truthy(hasEvent(r2Evs, "ComedyFlexBattleRoundStarted") ~= nil)
			tNow += 1.05
			w, _ = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 1.05, candidates, zeroRng, ctx)
			assert.equal(w.floors[ownerId].activeComedy.subPhase, "FlexWindow")

			-- Player 997's lockout has expired; 997 counters cleanly for win #2!
			local win2Out = DungeonRuntimeDomain.applyBossHit(w, data, {
				userId = 997,
				damage = 50,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = "Body",
			}, tNow)
			assert.truthy(win2Out.comedyFlexBattleHit ~= nil)
			assert.equal(win2Out.comedyFlexBattleHit.playerWins, 2)
			w = win2Out.nextWorld

			-- RoundResult (0.55s) -> PrideCollapse (1.90s) -> CollapseKnockdown (5.5s GroggyExpose)
			tNow += 0.60
			local colStartEvs
			w, colStartEvs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.60, candidates, zeroRng, ctx)
			assert.truthy(hasEvent(colStartEvs, "ComedyFlexBattlePrideCollapseStarted") ~= nil)
			assert.equal(w.floors[ownerId].activeComedy.subPhase, "PrideCollapse")

			tNow += 1.95
			local kdEvs
			w, kdEvs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 1.95, candidates, zeroRng, ctx)
			local kdEv = hasEvent(kdEvs, "ComedyFlexBattleCollapseKnockdown")
			local endEv = hasEvent(kdEvs, "ComedyFlexBattleEnded")
			assert.truthy(kdEv ~= nil and kdEv.downDurationSec == 5.5)
			assert.truthy(endEv ~= nil and endEv.comedyReason == "PlayerWin")
			assert.equal(w.floors[ownerId].activeComedy, nil)
			assert.equal(w.floors[ownerId].boss.phase, "KnockedDown")
		end
	)

	t.test(
		"G08 Flex Battle boss 2-0 win fires round + champion shockwaves and ends as BossWin without knockdown",
		function()
			local world, ownerId, candidates, now = setupBossEncounter(data, 15, { 999 }, "G08")
			local ctx = makeContext(0, 0, 0.85)
			local okTrig, _, w, _ = DungeonRuntimeDomain.forceTriggerGymComedy(world, data, 999, "G08", now, ctx)
			assert.equal(okTrig, true)

			local flex = w.floors[ownerId].activeComedy :: BossGymComedyRules.FlexBattleState
			ctx.bossX = flex.podiumX
			ctx.bossZ = flex.podiumZ

			-- Step in 0.2s increments with zero player attacks until G08 finishes as BossWin
			local tNow = now
			local roundImpactCount = 0
			local championImpactCount = 0
			local endedReason: string? = nil
			for _ = 1, 80 do
				tNow += 0.2
				local evs
				w, evs = DungeonRuntimeDomain.stepFloor(w, data, ownerId, tNow, 0.2, candidates, zeroRng, ctx)
				for _, ev in evs do
					if ev.kind == "ComedyFlexBattleShockwaveImpact" then
						if ev.isChampion == true then
							championImpactCount += 1
						else
							roundImpactCount += 1
						end
					elseif ev.kind == "ComedyFlexBattleEnded" then
						endedReason = ev.comedyReason
					end
				end
				if endedReason ~= nil then
					break
				end
			end
			assert.equal(roundImpactCount, 2)
			assert.equal(championImpactCount, 1)
			assert.equal(endedReason, "BossWin")
			assert.equal(w.floors[ownerId].activeComedy, nil)
			assert.truthy(w.floors[ownerId].boss.phase ~= "KnockedDown")
		end
	)

	t.test("G08 respects TailBreak and BossDead cancellation priority", function()
		local world, ownerId, _, now = setupBossEncounter(data, 13, { 1001 }, "G08")
		local ctx = makeContext(0, 0, 1.3)
		local okTrig, _, w, _ = DungeonRuntimeDomain.forceTriggerGymComedy(world, data, 1001, "G08", now, ctx)
		assert.equal(okTrig, true)

		local tailOut = DungeonRuntimeDomain.applyBossHit(w, data, {
			userId = 1001,
			damage = 10,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 999999,
			partId = "Tail",
		}, now + 0.2)
		assert.equal(tailOut.brokenPartId, "Tail")
		assert.equal(tailOut.comedyCancelledPattern, "G08")
		assert.equal(tailOut.comedyCancelledReason, "TailBroken")
		assert.equal(tailOut.nextWorld.floors[ownerId].activeComedy, nil)

		local world2, ownerId2, _, now2 = setupBossEncounter(data, 13, { 1002 }, "G08")
		local okTrig2, _, w2, _ = DungeonRuntimeDomain.forceTriggerGymComedy(world2, data, 1002, "G08", now2, ctx)
		assert.equal(okTrig2, true)
		local killOut = DungeonRuntimeDomain.applyBossHit(w2, data, {
			userId = 1002,
			damage = 999999999,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			partId = "Body",
		}, now2 + 0.2)
		assert.equal(killOut.bossKilled, true)
		assert.equal(killOut.comedyCancelledPattern, "G08")
		assert.equal(killOut.comedyCancelledReason, "BossDead")
		assert.equal(killOut.nextWorld.floors[ownerId2].activeComedy, nil)
	end)

	-- TASK-313: Freeze party first-clear status at boss encounter start.
	local function setupPartyOnFloor(
		authored: DungeonTableLoader.LoadedDungeonData,
		floorNumber: number,
		members: { { userId: number, cleared: number? } },
		enterZoneMask: { [number]: boolean }?
	)
		local world = DungeonRuntimeDomain.createWorld(authored)
		local ownerId = members[1].userId
		local okCreate, created = DungeonRuntimeDomain.createInstance(
			world,
			authored,
			ownerId,
			1,
			floorNumber,
			99,
			0,
			"Party",
			members[1].cleared
		)
		assert.equal(okCreate, true)
		world = created :: DungeonRuntimeDomain.DungeonWorldState
		for i = 2, #members do
			local okJoin, joined = DungeonRuntimeDomain.joinInstance(
				world,
				authored,
				members[i].userId,
				ownerId,
				99,
				0,
				members[i].cleared
			)
			assert.equal(okJoin, true)
			world = joined :: DungeonRuntimeDomain.DungeonWorldState
		end
		for _, member in members do
			if enterZoneMask == nil or enterZoneMask[member.userId] == true then
				local okZone, zoned = DungeonRuntimeDomain.enterBossZone(world, authored, member.userId, 0)
				assert.equal(okZone, true)
				world = zoned :: DungeonRuntimeDomain.DungeonWorldState
			end
		end
		return world, ownerId
	end

	local function makeCandidates(userIds: { number }): { DungeonRuntimeDomain.PlayerCandidateInput }
		local list: { DungeonRuntimeDomain.PlayerCandidateInput } = {}
		for _, uid in userIds do
			table.insert(list, { userId = uid, distance = 12, alive = true })
		end
		return list
	end

	local function primeFloorForComedy(world: DungeonRuntimeDomain.DungeonWorldState, ownerId: number)
		local floor = world.floors[ownerId]
		floor.boss.hp = floor.boss.maxHp * 0.60
		floor.signatureBudget.triggeredSlots[1] = true
		floor.signatureBudget.pendingSlot = nil
		floor.signatureBudget.queuedSlots = {}
		floor.bossEncounterElapsedSec = 20
		floor.boss.phase = "Idle"
		floor.boss.activePattern = nil
		floor.bossIntroFreezeUntil = nil
		floor.nextPatternAllowedAt = nil
		floor.activeComedy = nil
	end

	local function triggerComedyWithRoll(
		world: DungeonRuntimeDomain.DungeonWorldState,
		authored: DungeonTableLoader.LoadedDungeonData,
		ownerId: number,
		now: number,
		userIds: { number },
		roll: number
	): (DungeonRuntimeDomain.DungeonWorldState, BossGymComedyRules.ComedyPatternId?)
		primeFloorForComedy(world, ownerId)
		local ctx = makeContext(0, 0, 1.25)
		ctx.candidateRoll = roll
		local nextWorld = DungeonRuntimeDomain.stepFloor(
			world,
			authored,
			ownerId,
			now,
			0.1,
			makeCandidates(userIds),
			function()
				return roll
			end,
			ctx
		)
		local active = nextWorld.floors[ownerId].activeComedy
		return nextWorld, if active ~= nil then active.patternId else nil
	end

	t.test(
		"TASK-313: B6 roll 0.95 freezes [6,5] as first-clear (G03) and [6,6] as repeat (G01) on both start paths",
		function()
			local authored = loadData()
			assert.deepEqual(authored.floorsByNumber[6].bossComedyPool, { "G03", "G05", "G01" })

			-- Start path 1: tick (stepFloor) with [6,5], then novice leaves before comedy rolls.
			local wTickMixed, owner1 = setupPartyOnFloor(authored, 6, {
				{ userId = 1201, cleared = 6 },
				{ userId = 1202, cleared = 5 },
			})
			assert.equal(wTickMixed.floors[owner1].comedyRepeatClear, nil)
			wTickMixed = DungeonRuntimeDomain.stepFloor(
				wTickMixed,
				authored,
				owner1,
				10,
				0.1,
				makeCandidates({ 1201, 1202 }),
				zeroRng
			)
			assert.equal(wTickMixed.floors[owner1].session.bossEncounterActive, true)
			assert.equal(wTickMixed.floors[owner1].comedyRepeatClear, false)
			wTickMixed = DungeonRuntimeDomain.leaveFloor(wTickMixed, authored, 1202, 10.5)
			assert.equal(wTickMixed.floors[owner1].comedyClearsByUser[1202], nil)
			assert.equal(wTickMixed.floors[owner1].comedyRepeatClear, false)
			local _, patTickMixed = triggerComedyWithRoll(wTickMixed, authored, owner1, 11, { 1201 }, 0.95)
			assert.equal(patTickMixed, "G03")

			-- Start path 2: applyBossHit with [6,5], then novice leaves before comedy rolls.
			local wHitMixed, owner2 = setupPartyOnFloor(authored, 6, {
				{ userId = 1211, cleared = 6 },
				{ userId = 1212, cleared = 5 },
			})
			local hitStart = DungeonRuntimeDomain.applyBossHit(wHitMixed, authored, {
				userId = 1211,
				damage = 100,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
			}, 10)
			assert.equal(hitStart.accepted, true)
			wHitMixed = hitStart.nextWorld
			assert.equal(wHitMixed.floors[owner2].session.bossEncounterActive, true)
			assert.equal(wHitMixed.floors[owner2].comedyRepeatClear, false)
			wHitMixed = DungeonRuntimeDomain.leaveFloor(wHitMixed, authored, 1212, 10.5)
			assert.equal(wHitMixed.floors[owner2].comedyRepeatClear, false)
			local _, patHitMixed = triggerComedyWithRoll(wHitMixed, authored, owner2, 11, { 1211 }, 0.95)
			assert.equal(patHitMixed, "G03")

			-- Both start paths with [6,6] yield repeat-clear G01 at roll 0.95.
			local wTickRepeat, owner3 = setupPartyOnFloor(authored, 6, {
				{ userId = 1221, cleared = 6 },
				{ userId = 1222, cleared = 6 },
			})
			wTickRepeat = DungeonRuntimeDomain.stepFloor(
				wTickRepeat,
				authored,
				owner3,
				10,
				0.1,
				makeCandidates({ 1221, 1222 }),
				zeroRng
			)
			assert.equal(wTickRepeat.floors[owner3].comedyRepeatClear, true)
			local _, patTickRepeat = triggerComedyWithRoll(wTickRepeat, authored, owner3, 11, { 1221, 1222 }, 0.95)
			assert.equal(patTickRepeat, "G01")

			local wHitRepeat, owner4 = setupPartyOnFloor(authored, 6, {
				{ userId = 1231, cleared = 6 },
				{ userId = 1232, cleared = 6 },
			})
			local hitStartRepeat = DungeonRuntimeDomain.applyBossHit(wHitRepeat, authored, {
				userId = 1231,
				damage = 100,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
			}, 10)
			wHitRepeat = hitStartRepeat.nextWorld
			assert.equal(wHitRepeat.floors[owner4].comedyRepeatClear, true)
			local _, patHitRepeat = triggerComedyWithRoll(wHitRepeat, authored, owner4, 11, { 1231, 1232 }, 0.95)
			assert.equal(patHitRepeat, "G01")
		end
	)

	t.test("TASK-313: solo, four-member, missing/nonfinite/non-integral, and downed-at-start rosters", function()
		local authored = loadData()

		-- Solo first-clear [5] -> G03, solo repeat [6] -> G01.
		local wSoloFirst, oSolo1 = setupPartyOnFloor(authored, 6, { { userId = 1301, cleared = 5 } })
		wSoloFirst =
			DungeonRuntimeDomain.stepFloor(wSoloFirst, authored, oSolo1, 10, 0.1, makeCandidates({ 1301 }), zeroRng)
		assert.equal(wSoloFirst.floors[oSolo1].comedyRepeatClear, false)
		assert.equal(select(2, triggerComedyWithRoll(wSoloFirst, authored, oSolo1, 11, { 1301 }, 0.95)), "G03")

		local wSoloRepeat, oSolo2 = setupPartyOnFloor(authored, 6, { { userId = 1302, cleared = 6 } })
		wSoloRepeat =
			DungeonRuntimeDomain.stepFloor(wSoloRepeat, authored, oSolo2, 10, 0.1, makeCandidates({ 1302 }), zeroRng)
		assert.equal(wSoloRepeat.floors[oSolo2].comedyRepeatClear, true)
		assert.equal(select(2, triggerComedyWithRoll(wSoloRepeat, authored, oSolo2, 11, { 1302 }, 0.95)), "G01")

		-- Four members: [6,7,8,9] -> G01; [6,7,8,5] -> G03.
		local wFourAll, oFour1 = setupPartyOnFloor(authored, 6, {
			{ userId = 1311, cleared = 6 },
			{ userId = 1312, cleared = 7 },
			{ userId = 1313, cleared = 8 },
			{ userId = 1314, cleared = 9 },
		})
		wFourAll = DungeonRuntimeDomain.stepFloor(
			wFourAll,
			authored,
			oFour1,
			10,
			0.1,
			makeCandidates({ 1311, 1312, 1313, 1314 }),
			zeroRng
		)
		assert.equal(wFourAll.floors[oFour1].comedyRepeatClear, true)
		assert.equal(
			select(2, triggerComedyWithRoll(wFourAll, authored, oFour1, 11, { 1311, 1312, 1313, 1314 }, 0.95)),
			"G01"
		)

		local wFourMixed, oFour2 = setupPartyOnFloor(authored, 6, {
			{ userId = 1321, cleared = 6 },
			{ userId = 1322, cleared = 7 },
			{ userId = 1323, cleared = 8 },
			{ userId = 1324, cleared = 5 },
		})
		wFourMixed = DungeonRuntimeDomain.stepFloor(
			wFourMixed,
			authored,
			oFour2,
			10,
			0.1,
			makeCandidates({ 1321, 1322, 1323, 1324 }),
			zeroRng
		)
		assert.equal(wFourMixed.floors[oFour2].comedyRepeatClear, false)
		assert.equal(
			select(2, triggerComedyWithRoll(wFourMixed, authored, oFour2, 11, { 1321, 1322, 1323, 1324 }, 0.95)),
			"G03"
		)

		-- Missing (nil) highestClearedFloor is allowed by accessibility default but treated as first clear.
		local wMissing, oMissing = setupPartyOnFloor(authored, 6, {
			{ userId = 1331, cleared = 6 },
			{ userId = 1332, cleared = nil },
		})
		assert.equal(wMissing.floors[oMissing].comedyClearsByUser[1332], nil)
		wMissing = DungeonRuntimeDomain.stepFloor(
			wMissing,
			authored,
			oMissing,
			10,
			0.1,
			makeCandidates({ 1331, 1332 }),
			zeroRng
		)
		assert.equal(wMissing.floors[oMissing].comedyRepeatClear, false)
		assert.equal(select(2, triggerComedyWithRoll(wMissing, authored, oMissing, 11, { 1331, 1332 }, 0.95)), "G03")

		-- Non-integral (6.5) and nonfinite (NaN / +inf / -inf) progress values are treated as first clear.
		local wFrac, oFrac = setupPartyOnFloor(authored, 6, { { userId = 1341, cleared = 6.5 } })
		wFrac = DungeonRuntimeDomain.stepFloor(wFrac, authored, oFrac, 10, 0.1, makeCandidates({ 1341 }), zeroRng)
		assert.equal(wFrac.floors[oFrac].comedyRepeatClear, false)
		assert.equal(select(2, triggerComedyWithRoll(wFrac, authored, oFrac, 11, { 1341 }, 0.95)), "G03")

		for idx, badCleared in { 0 / 0, math.huge, -math.huge } do
			local uid = 1350 + idx
			local wBad, oBad = setupPartyOnFloor(authored, 1, { { userId = uid, cleared = badCleared } })
			wBad = DungeonRuntimeDomain.stepFloor(wBad, authored, oBad, 10, 0.1, makeCandidates({ uid }), zeroRng)
			assert.equal(wBad.floors[oBad].comedyRepeatClear, false)
		end

		-- Downed novice still in bossZonePlayers at encounter start counts in the frozen roster.
		local wDownedStart, oDown = setupPartyOnFloor(authored, 6, {
			{ userId = 1361, cleared = 6 },
			{ userId = 1362, cleared = 5 },
		})
		local okDown, downedWorld = DungeonRuntimeDomain.markPlayerDownedInBoss(wDownedStart, authored, 1362, 5)
		assert.equal(okDown, true)
		wDownedStart = downedWorld :: DungeonRuntimeDomain.DungeonWorldState
		wDownedStart = DungeonRuntimeDomain.stepFloor(
			wDownedStart,
			authored,
			oDown,
			10,
			0.1,
			makeCandidates({ 1361, 1362 }),
			zeroRng
		)
		assert.equal(wDownedStart.floors[oDown].comedyRepeatClear, false)
		assert.equal(select(2, triggerComedyWithRoll(wDownedStart, authored, oDown, 11, { 1361 }, 0.95)), "G03")
	end)

	t.test(
		"TASK-313: departure before start, late join freeze, down/revive freeze, teardown reset, and retry recompute",
		function()
			local authored = loadData()

			-- Departure before encounter start excludes the novice so remaining [6] starts as repeat clear.
			local wBefore, oBefore = setupPartyOnFloor(authored, 6, {
				{ userId = 1401, cleared = 6 },
				{ userId = 1402, cleared = 5 },
			})
			wBefore = DungeonRuntimeDomain.leaveFloor(wBefore, authored, 1402, 2)
			assert.equal(wBefore.floors[oBefore].comedyClearsByUser[1402], nil)
			wBefore =
				DungeonRuntimeDomain.stepFloor(wBefore, authored, oBefore, 10, 0.1, makeCandidates({ 1401 }), zeroRng)
			assert.equal(wBefore.floors[oBefore].comedyRepeatClear, true)
			assert.equal(select(2, triggerComedyWithRoll(wBefore, authored, oBefore, 11, { 1401 }, 0.95)), "G01")

			-- Late join of novice [5] during an active [6,6] fight stays frozen at repeat clear, then recomputes on retry.
			local wLate, oLate = setupPartyOnFloor(authored, 6, {
				{ userId = 1411, cleared = 6 },
				{ userId = 1412, cleared = 6 },
			})
			wLate =
				DungeonRuntimeDomain.stepFloor(wLate, authored, oLate, 10, 0.1, makeCandidates({ 1411, 1412 }), zeroRng)
			assert.equal(wLate.floors[oLate].comedyRepeatClear, true)
			local okLateJoin, joinedLate = DungeonRuntimeDomain.joinInstance(wLate, authored, 1413, oLate, 99, 10.2, 5)
			assert.equal(okLateJoin, true)
			wLate = joinedLate :: DungeonRuntimeDomain.DungeonWorldState
			assert.equal(wLate.floors[oLate].comedyRepeatClear, true)
			-- Down and revive during active fight keep comedyRepeatClear frozen.
			local okDown, downedW = DungeonRuntimeDomain.markPlayerDownedInBoss(wLate, authored, 1412, 10.3)
			assert.equal(okDown, true)
			wLate = downedW :: DungeonRuntimeDomain.DungeonWorldState
			local reviveAt = (wLate.floors[oLate].downedPlayers :: any)[1412].reviveReadyAt
			local okRev, revivedW = DungeonRuntimeDomain.revivePlayerInDungeon(wLate, authored, 1412, true, reviveAt)
			assert.equal(okRev, true)
			wLate = revivedW :: DungeonRuntimeDomain.DungeonWorldState
			assert.equal(wLate.floors[oLate].comedyRepeatClear, true)
			assert.equal(
				select(2, triggerComedyWithRoll(wLate, authored, oLate, reviveAt + 1, { 1411, 1412 }, 0.95)),
				"G01"
			)

			-- Encounter timeout resets comedyRepeatClear to nil; retry with [6,6,5] recomputes to first-clear G03.
			local expiresAt = wLate.floors[oLate].bossTimerExpiresAt :: number
			wLate = DungeonRuntimeDomain.stepFloor(
				wLate,
				authored,
				oLate,
				expiresAt + 1,
				0.1,
				makeCandidates({ 1411, 1412 }),
				zeroRng
			)
			assert.equal(wLate.floors[oLate].session.bossEncounterActive, false)
			assert.equal(wLate.floors[oLate].comedyRepeatClear, nil)
			for _, uid in { 1411, 1412, 1413 } do
				local okZ, zW = DungeonRuntimeDomain.enterBossZone(wLate, authored, uid, expiresAt + 2)
				assert.equal(okZ, true)
				wLate = zW :: DungeonRuntimeDomain.DungeonWorldState
			end
			wLate = DungeonRuntimeDomain.stepFloor(
				wLate,
				authored,
				oLate,
				expiresAt + 12,
				0.1,
				makeCandidates({ 1411, 1412, 1413 }),
				zeroRng
			)
			assert.equal(wLate.floors[oLate].comedyRepeatClear, false)
			assert.equal(
				select(2, triggerComedyWithRoll(wLate, authored, oLate, expiresAt + 13, { 1411, 1412, 1413 }, 0.95)),
				"G03"
			)

			-- Stale state isolation: copyWorld/copyFloor clones comedyClearsByUser independently.
			local snapshotBeforeLeave = wLate
			local afterLeave = DungeonRuntimeDomain.leaveFloor(wLate, authored, 1413, expiresAt + 14)
			assert.equal(snapshotBeforeLeave.floors[oLate].comedyClearsByUser[1413], 5)
			assert.equal(afterLeave.floors[oLate].comedyClearsByUser[1413], nil)

			-- Retry after novice leaves recomputes to repeat-clear G01.
			local wRetryRepeat = afterLeave
			wRetryRepeat = DungeonRuntimeDomain.onPlayerDeath(wRetryRepeat, authored, 1411, expiresAt + 15)
			wRetryRepeat = DungeonRuntimeDomain.onPlayerDeath(wRetryRepeat, authored, 1412, expiresAt + 15)
			assert.equal(wRetryRepeat.floors[oLate].comedyRepeatClear, nil)
			for _, uid in { 1411, 1412 } do
				local okZ, zW = DungeonRuntimeDomain.enterBossZone(wRetryRepeat, authored, uid, expiresAt + 16)
				assert.equal(okZ, true)
				wRetryRepeat = zW :: DungeonRuntimeDomain.DungeonWorldState
			end
			wRetryRepeat = DungeonRuntimeDomain.stepFloor(
				wRetryRepeat,
				authored,
				oLate,
				expiresAt + 26,
				0.1,
				makeCandidates({ 1411, 1412 }),
				zeroRng
			)
			assert.equal(wRetryRepeat.floors[oLate].comedyRepeatClear, true)
			assert.equal(
				select(2, triggerComedyWithRoll(wRetryRepeat, authored, oLate, expiresAt + 27, { 1411, 1412 }, 0.95)),
				"G01"
			)
		end
	)

	t.test("TASK-313: repeat-clear never repeats patterns in an encounter and preserves B15 P035 priority", function()
		local authored = loadData()

		-- B6 repeat-clear selects G01 first at roll 0.95, then never repeats G01 on subsequent selections.
		local wB6, oB6 = setupPartyOnFloor(authored, 6, {
			{ userId = 1501, cleared = 6 },
			{ userId = 1502, cleared = 6 },
		})
		wB6 = DungeonRuntimeDomain.stepFloor(wB6, authored, oB6, 10, 0.1, makeCandidates({ 1501, 1502 }), zeroRng)
		local picked: { string } = {}
		local tNow = 20
		for _ = 1, 3 do
			local nextW, pat = triggerComedyWithRoll(wB6, authored, oB6, tNow, { 1501, 1502 }, 0.95)
			assert.truthy(pat ~= nil)
			table.insert(picked, pat :: string)
			nextW.floors[oB6].activeComedy = nil
			nextW.floors[oB6].comedyScheduler =
				BossGymComedyRules.markComedyEnded(nextW.floors[oB6].comedyScheduler :: any, tNow + 1)
			wB6 = nextW
			tNow += 45
		end
		assert.equal(picked[1], "G01")
		assert.truthy(picked[2] ~= picked[1])
		assert.truthy(picked[3] ~= picked[1] and picked[3] ~= picked[2])
		local _, fourth = triggerComedyWithRoll(wB6, authored, oB6, tNow, { 1501, 1502 }, 0.95)
		assert.equal(fourth, nil)

		-- B15 repeat-clear still preserves P035 at HP <= 30% and suppresses comedy at HP <= 15%.
		local wB15, oB15 = setupPartyOnFloor(authored, 15, {
			{ userId = 1511, cleared = 15 },
			{ userId = 1512, cleared = 15 },
		})
		wB15 = DungeonRuntimeDomain.stepFloor(wB15, authored, oB15, 10, 0.1, makeCandidates({ 1511, 1512 }), zeroRng)
		assert.equal(wB15.floors[oB15].comedyRepeatClear, true)
		wB15.floors[oB15].boss.hp = wB15.floors[oB15].boss.maxHp * 0.28
		wB15.floors[oB15].signatureBudget.triggeredSlots[1] = true
		wB15.floors[oB15].bossEncounterElapsedSec = 25
		wB15.floors[oB15].boss.phase = "Idle"
		wB15.floors[oB15].nextPatternAllowedAt = nil
		local ctxB15 = makeContext(0, 0, 0.85)
		ctxB15.candidateRoll = 0.95
		local wBlocked = DungeonRuntimeDomain.stepFloor(
			wB15,
			authored,
			oB15,
			11,
			0.1,
			makeCandidates({ 1511, 1512 }),
			function()
				return 0.95
			end,
			ctxB15
		)
		assert.equal(wBlocked.floors[oB15].activeComedy, nil)

		wBlocked.floors[oB15].signatureBudget.triggeredSlots[2] = true
		wBlocked.floors[oB15].signatureBudget.pendingSlot = nil
		wBlocked.floors[oB15].boss.hp = wBlocked.floors[oB15].boss.maxHp * 0.25
		wBlocked.floors[oB15].boss.phase = "Idle"
		wBlocked.floors[oB15].boss.activePattern = nil
		wBlocked.floors[oB15].nextPatternAllowedAt = nil
		local wAllowed = DungeonRuntimeDomain.stepFloor(
			wBlocked,
			authored,
			oB15,
			12,
			0.1,
			makeCandidates({ 1511, 1512 }),
			function()
				return 0.95
			end,
			ctxB15
		)
		assert.truthy(wAllowed.floors[oB15].activeComedy ~= nil)
		-- B15 pool is { G08, G02, G07 }; repeatClear + roll 0.95 selects G07.
		assert.equal(wAllowed.floors[oB15].activeComedy.patternId, "G07")
	end)
end
