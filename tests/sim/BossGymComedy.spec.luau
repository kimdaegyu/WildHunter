--!strict
-- Deterministic B13/B15 gym-comedy encounter timelines. No wall clock, no RNG.

local BossGymComedyRules = require("../../src/ReplicatedStorage/Shared/Rules/BossGymComedyRules")
local BossSignatureBudgetRules = require("../../src/ReplicatedStorage/Shared/Rules/BossSignatureBudgetRules")

local DT = 0.05

local function hpAt(elapsed: number, killSec: number): number
	if elapsed >= killSec then
		return 0
	end
	return 1 - elapsed / killSec
end

type EncounterResult = {
	comedyStarts: { number },
	comedyCount: number,
	p035Triggered: boolean,
	p035ConsumedAt: number?,
	firstComedyHp: number?,
	signatureCodes: { string },
}

local function simulateEncounter(
	monsterId: number,
	killSec: number,
	durationSec: number,
	pool: { BossGymComedyRules.ComedyPatternId }
): EncounterResult
	local comedy = BossGymComedyRules.createSchedulerState(monsterId)
	local signature = BossSignatureBudgetRules.createInitial(monsterId)
	signature = BossSignatureBudgetRules.onEncounterStart(signature)
	local prevHp = 1
	local starts: { number } = {}
	local codes: { string } = {}
	local p035Triggered = false
	local p035ConsumedAt: number? = nil
	local firstComedyHp: number? = nil
	local activeUntil: number? = nil
	local comedyDuration = 0.75 + 3.0 + 7.5

	local t = 0
	while t <= durationSec + 1e-9 do
		local hp = hpAt(t, killSec)
		signature = BossSignatureBudgetRules.onHpRatioChanged(signature, prevHp, hp)
		prevHp = hp

		if hp <= 0 then
			break
		end

		local ready = BossSignatureBudgetRules.peekReadySlot(signature, hp)
		if ready ~= nil then
			table.insert(codes, ready.patternCode)
			if ready.patternCode == "P035" then
				p035Triggered = true
				p035ConsumedAt = t
			end
			signature = BossSignatureBudgetRules.markSlotConsumed(signature, ready.slotIndex)
			signature = BossSignatureBudgetRules.markNeutralExchangeStarted(signature)
		end

		if activeUntil ~= nil and t + 1e-9 >= activeUntil then
			comedy = BossGymComedyRules.markComedyEnded(comedy, t)
			activeUntil = nil
		end

		local ctx: BossGymComedyRules.ComedySelectContext = {
			now = t,
			elapsedSec = t,
			hpRatio = hp,
			bossPhase = "Idle",
			introFrozen = false,
			hasActiveComedy = activeUntil ~= nil,
			hasReadySignatureSlot = BossSignatureBudgetRules.peekReadySlot(signature, hp) ~= nil,
			b15ClimaxConsumed = p035Triggered,
			pool = pool,
		}
		local selected = BossGymComedyRules.trySelectComedy(comedy, ctx)
		if selected ~= nil then
			comedy = BossGymComedyRules.markComedyStarted(comedy, selected)
			table.insert(starts, t)
			if firstComedyHp == nil then
				firstComedyHp = hp
			end
			activeUntil = t + comedyDuration
		end

		t += DT
	end

	return {
		comedyStarts = starts,
		comedyCount = comedy.usedCount,
		p035Triggered = p035Triggered,
		p035ConsumedAt = p035ConsumedAt,
		firstComedyHp = firstComedyHp,
		signatureCodes = codes,
	}
end

return function(t: any)
	local assert = t.assert

	t.test("15s high-DPS farm can finish before comedy or allow at most one G02", function()
		local g02Pool = { "G02" } :: { BossGymComedyRules.ComedyPatternId }
		local fastKill = simulateEncounter(113, 10, 10, g02Pool)
		assert.equal(fastKill.comedyCount, 0)
		assert.equal(#fastKill.comedyStarts, 0)

		local farm = simulateEncounter(113, 15, 15, g02Pool)
		assert.truthy(farm.comedyCount <= 1)
		if farm.comedyCount == 1 then
			assert.truthy(farm.comedyStarts[1] >= 12)
			assert.truthy((farm.firstComedyHp :: number) > 0.15)
		end
	end)

	t.test("60s target-gear B13 fight yields about one G02 after signature windows", function()
		local fight = simulateEncounter(113, 60, 60, { "G02" })
		assert.equal(fight.comedyCount, 1)
		assert.equal(#fight.comedyStarts, 1)
		assert.truthy(fight.comedyStarts[1] >= 12)
		assert.truthy(fight.comedyStarts[1] < 45)
		local sawP022 = false
		local sawP031 = false
		for _, code in fight.signatureCodes do
			if code == "P022" then
				sawP022 = true
			end
			if code == "P031" then
				sawP031 = true
			end
		end
		assert.truthy(sawP022)
		assert.truthy(sawP031)
	end)

	t.test("60s target-gear B15 fight preserves P035 and still allows one G02", function()
		local fight = simulateEncounter(115, 60, 60, { "G02" })
		assert.truthy(fight.p035Triggered)
		assert.equal(fight.comedyCount, 1)
		assert.truthy(fight.p035ConsumedAt ~= nil)
		if fight.firstComedyHp ~= nil then
			assert.truthy(
				(fight.firstComedyHp :: number) > 0.30 or fight.comedyStarts[1] >= (fight.p035ConsumedAt :: number)
			)
		end
		local sawClimax = false
		for _, code in fight.signatureCodes do
			if code == "P035" then
				sawClimax = true
			end
		end
		assert.truthy(sawClimax)
	end)

	t.test("120s low-DPS fight cycles G02 then G03 after the 40s cooldown", function()
		local fight = simulateEncounter(113, 120, 120, { "G02", "G03" })
		assert.equal(fight.comedyCount, 2)
		assert.equal(#fight.comedyStarts, 2)
		assert.truthy(fight.comedyStarts[1] >= 12)
		assert.truthy(fight.comedyStarts[1] <= 35 + 1e-6)
		assert.truthy(fight.comedyStarts[2] >= fight.comedyStarts[1] + 40)
	end)

	t.test("Tail-vs-Mirror race: tail break wins and mirror knockdown is never granted", function()
		local placement = BossGymComedyRules.resolveMirrorPlacement({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossScale = 1.30,
		})
		assert.truthy(placement ~= nil)
		local state = BossGymComedyRules.createMirrorState(
			1,
			placement :: BossGymComedyRules.MirrorPlacement,
			BossGymComedyRules.computeMirrorMaxHp(980000),
			false,
			20,
			nil
		)
		state = select(1, BossGymComedyRules.stepMirror(state, 1.20, 0, 0))
		state = select(1, BossGymComedyRules.stepMirror(state, 0.1, state.standX, state.standZ))
		assert.equal(state.subPhase, "Flexing")
		assert.equal(BossGymComedyRules.getTailBreakMultiplier(state, false), 3.0)

		local shattered: boolean
		state, shattered = BossGymComedyRules.damageMirror(state, state.mirrorHp)
		assert.truthy(shattered)
		local cancelled: boolean
		state, cancelled = BossGymComedyRules.onBossTailBroken(state)
		assert.truthy(cancelled)
		assert.equal(state.subPhase, "Cancelled_TailBroken")
		assert.falsy(state.grantMirrorDownReward)

		local events: { string }
		state, events = BossGymComedyRules.stepMirror(state, 1.0, state.standX, state.standZ)
		assert.equal(#events, 0)
		assert.falsy(state.grantMirrorDownReward)
		assert.equal(BossGymComedyRules.getTailBreakMultiplier(state, true), 1.0)
	end)

	local function countEvents(events: { string }, name: string): number
		local count = 0
		for _, eventName in events do
			if eventName == name then
				count += 1
			end
		end
		return count
	end

	local function g03Placement(monsterId: number, bossScale: number): BossGymComedyRules.BarbellPlacement
		local placement = BossGymComedyRules.resolveBarbellPlacement({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossScale = bossScale,
			monsterId = monsterId,
		})
		assert.truthy(placement ~= nil)
		return placement :: BossGymComedyRules.BarbellPlacement
	end

	t.test("G03 full 5-rep completion emits 4 waves, 1 finisher, then exhaustion", function()
		local placement = g03Placement(113, 1.30)
		local state = BossGymComedyRules.createSquatState(1, placement, 200, 20, nil)
		local events: { string }
		state, events = BossGymComedyRules.stepSquat(state, 1.20, 0, 0)
		assert.equal(countEvents(events, "SquatRunStarted"), 1)
		state, events = BossGymComedyRules.stepSquat(state, 0, state.standX, state.standZ)
		assert.equal(state.subPhase, "Squatting")

		local shockwaves = 0
		local finishers = 0
		local t = 0
		while state.subPhase == "Squatting" and t < 20 do
			state, events = BossGymComedyRules.stepSquat(state, DT, state.standX, state.standZ)
			shockwaves += countEvents(events, "SquatShockwave")
			finishers += countEvents(events, "SquatFinisherSlam")
			t += DT
		end
		assert.equal(shockwaves, 4)
		assert.equal(finishers, 1)
		assert.equal(state.subPhase, "Exhausted")
		assert.equal(state.platePairs, 5)
		assert.truthy(state.finisherEmitted)

		state, events = BossGymComedyRules.stepSquat(state, 2.5, state.standX, state.standZ)
		assert.equal(state.subPhase, "Resolved_Completed")
		assert.equal(countEvents(events, "SquatCompleted"), 1)
		assert.falsy(state.grantToppleDownReward)
	end)

	t.test("G03 mid-squat 3x leg-topple cancels remaining waves and grants 5.0s down", function()
		local placement = g03Placement(115, 0.85)
		local state = BossGymComedyRules.createSquatState(2, placement, 200, 20, nil)
		state = select(1, BossGymComedyRules.stepSquat(state, 1.20, 0, 0))
		state = select(1, BossGymComedyRules.stepSquat(state, 0, state.standX, state.standZ))
		state = select(1, BossGymComedyRules.stepSquat(state, 0.40, state.standX, state.standZ))
		assert.equal(state.subPhase, "Squatting")
		assert.equal(BossGymComedyRules.getSquatKnockdownMultiplier(state), 3.0)

		local toppled: boolean
		local applied: number
		state, toppled, applied = BossGymComedyRules.applySquatKnockdownBuildup(state, 50)
		assert.truthy(toppled)
		assert.equal(applied, 150)
		assert.equal(state.subPhase, "ToppleFall")

		local events: { string }
		state, events = BossGymComedyRules.stepSquat(state, 1.0, state.standX, state.standZ)
		assert.equal(countEvents(events, "SquatShockwave"), 0)
		assert.equal(countEvents(events, "SquatFinisherSlam"), 0)
		assert.equal(state.subPhase, "ToppleFall")

		state, events = BossGymComedyRules.stepSquat(state, 0.15, state.standX, state.standZ)
		assert.equal(state.subPhase, "Resolved_Toppled")
		assert.truthy(state.grantToppleDownReward)
		assert.equal(state.downDurationSec, 5.0)
		assert.equal(countEvents(events, "SquatToppleKnockdown"), 1)
		assert.equal(state.shockwavesEmitted, 0)
	end)

	t.test(
		"120s B13/B15 encounter cycles G02 -> 40s cooldown -> G03 -> 40s cooldown -> G01 -> pool exhausted",
		function()
			for _, monsterId in { 113, 115 } do
				local comedy = BossGymComedyRules.createSchedulerState(monsterId)
				local selectedIds: { string } = {}
				local starts: { number } = {}
				local activeUntil: number? = nil
				local g02Duration = 0.75 + 3.0 + 7.5
				local g03Duration = 0.80 + 0.0 + 5 * BossGymComedyRules.SQUAT_CLIP_LENGTH_SEC + 2.5
				local g01Duration = 1.0 + 0.0 + 5.0 + 1.65
				local t = 0
				while t <= 180 + 1e-9 do
					if activeUntil ~= nil and t + 1e-9 >= activeUntil then
						comedy = BossGymComedyRules.markComedyEnded(comedy, t)
						activeUntil = nil
					end
					local selected = BossGymComedyRules.trySelectComedy(comedy, {
						now = t,
						elapsedSec = t,
						hpRatio = 0.50,
						bossPhase = "Idle",
						introFrozen = false,
						hasActiveComedy = activeUntil ~= nil,
						hasReadySignatureSlot = false,
						b15ClimaxConsumed = true,
						pool = { "G02", "G03", "G01" },
					})
					if selected ~= nil then
						comedy = BossGymComedyRules.markComedyStarted(comedy, selected)
						table.insert(selectedIds, selected)
						table.insert(starts, t)
						activeUntil = t
							+ if selected == "G03"
								then g03Duration
								elseif selected == "G01" then g01Duration
								else g02Duration
					end
					t += DT
				end
				assert.deepEqual(selectedIds, { "G02", "G03", "G01" })
				assert.equal(comedy.usedCount, 3)
				assert.truthy(starts[2] >= starts[1] + 40)
				assert.truthy(starts[3] >= starts[2] + 40)
				assert.equal(
					BossGymComedyRules.trySelectComedy(comedy, {
						now = 220,
						elapsedSec = 220,
						hpRatio = 0.50,
						bossPhase = "Idle",
						b15ClimaxConsumed = true,
						pool = { "G02", "G03", "G01" },
					}),
					nil
				)
			end
		end
	)

	t.test("Tail-break during G03 ToppleFall wins and never grants the topple down reward", function()
		local placement = g03Placement(113, 1.30)
		local state = BossGymComedyRules.createSquatState(3, placement, 200, 20, nil)
		state = select(1, BossGymComedyRules.stepSquat(state, 1.20, 0, 0))
		state = select(1, BossGymComedyRules.stepSquat(state, 0, state.standX, state.standZ))
		state = select(1, BossGymComedyRules.stepSquat(state, 0.40, state.standX, state.standZ))
		local toppled: boolean
		state, toppled = BossGymComedyRules.applySquatKnockdownBuildup(state, 50)
		assert.truthy(toppled)
		assert.equal(state.subPhase, "ToppleFall")

		local cancelled: boolean
		state, cancelled = BossGymComedyRules.onSquatBossTailBroken(state)
		assert.truthy(cancelled)
		assert.equal(state.subPhase, "Cancelled_TailBroken")
		assert.falsy(state.grantToppleDownReward)
		assert.equal(state.downDurationSec, 0)

		local events: { string }
		state, events = BossGymComedyRules.stepSquat(state, 2.0, state.standX, state.standZ)
		assert.equal(#events, 0)
		assert.falsy(state.grantToppleDownReward)
		assert.equal(state.subPhase, "Cancelled_TailBroken")
	end)

	local function g01Placement(monsterId: number, bossScale: number): BossGymComedyRules.ShakerPlacement
		local placement = BossGymComedyRules.resolveShakerPlacement({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossScale = bossScale,
			monsterId = monsterId,
		})
		assert.truthy(placement ~= nil)
		return placement :: BossGymComedyRules.ShakerPlacement
	end

	t.test("G01 full chug completion tosses the bottle then runs 8s ProteinRage and 2s Exhausted", function()
		local placement = g01Placement(113, 1.30)
		local state = BossGymComedyRules.createProteinState(1, placement, 980000, 20, nil)
		local events: { string }
		state, events = BossGymComedyRules.stepProtein(state, 1.20, 0, 0)
		assert.equal(countEvents(events, "ProteinRunStarted"), 1)
		state, events = BossGymComedyRules.stepProtein(state, 0, state.standX, state.standZ)
		assert.equal(state.subPhase, "Drinking")

		local gulps = 0
		local drains = 0
		local t = 0
		while state.subPhase == "Drinking" and t < 8 do
			state, events = BossGymComedyRules.stepProtein(state, DT, state.standX, state.standZ)
			gulps += countEvents(events, "ProteinGulpBeat")
			drains += countEvents(events, "ProteinLiquidDrained")
			t += DT
		end
		assert.equal(state.subPhase, "TossAndFlex")
		assert.equal(state.liquidStage, 0)
		assert.equal(gulps, 6)
		assert.truthy(drains >= 3)

		local tossed = 0
		t = 0
		while state.subPhase == "TossAndFlex" and t < 3 do
			state, events = BossGymComedyRules.stepProtein(state, DT, state.standX, state.standZ)
			tossed += countEvents(events, "ProteinBottleTossed")
			t += DT
		end
		assert.equal(tossed, 1)
		assert.equal(state.subPhase, "Resolved_Enraged")
		assert.truthy(state.grantProteinRageBuff)

		local buff = BossGymComedyRules.createProteinBuffState()
		local overlap = BossGymComedyRules.resolveProteinCombatModifiers(1.25, 1.40, true, buff)
		assert.near(overlap.speedMult, 1.45)
		assert.near(overlap.damageMult, 1.40 * 1.40)

		local buffEvents: { string }
		buff, buffEvents = BossGymComedyRules.stepProteinBuff(buff, 8.0)
		assert.equal(buff.phase, "Exhausted")
		assert.equal(countEvents(buffEvents, "ProteinExhaustedStarted"), 1)
		buff, buffEvents = BossGymComedyRules.stepProteinBuff(buff, 2.0)
		assert.equal(buff.phase, "Ended")
		assert.equal(countEvents(buffEvents, "ProteinBuffEnded"), 1)
	end)

	t.test("G01 mid-chug DPS interrupt spit-takes into 5s knockdown with a frozen party threshold", function()
		local placement = g01Placement(115, 0.85)
		local partyHp = 980000 * 3.2
		local state = BossGymComedyRules.createProteinState(2, placement, partyHp, 20, nil)
		local frozen = state.interruptThreshold
		assert.equal(frozen, BossGymComedyRules.computeProteinInterruptThreshold(partyHp))
		state = select(1, BossGymComedyRules.stepProtein(state, 1.20, 0, 0))
		state = select(1, BossGymComedyRules.stepProtein(state, 0, state.standX, state.standZ))
		state = select(1, BossGymComedyRules.stepProtein(state, 1.5, state.standX, state.standZ))
		assert.equal(state.subPhase, "Drinking")

		-- Party shrinks mid-drink; the frozen threshold must stay at the 4P baseline.
		assert.equal(state.interruptThreshold, frozen)
		local interrupted: boolean
		state, interrupted = BossGymComedyRules.applyProteinDamage(state, frozen)
		assert.truthy(interrupted)
		assert.equal(state.subPhase, "SpitTake")
		assert.equal(state.interruptThreshold, frozen)

		local events: { string }
		state, events = BossGymComedyRules.stepProtein(state, 0.65, state.standX, state.standZ)
		assert.equal(state.subPhase, "Resolved_Interrupted")
		assert.truthy(state.grantInterruptDownReward)
		assert.equal(state.downDurationSec, 5.0)
		assert.equal(countEvents(events, "ProteinInterruptKnockdown"), 1)
		assert.falsy(state.grantProteinRageBuff)
	end)

	t.test("Tail-break during G01 SpitTake and TossAndFlex wins and never grants comedy rewards", function()
		local placement = g01Placement(113, 1.30)
		local spit = BossGymComedyRules.createProteinState(3, placement, 980000, 20, nil)
		spit = select(1, BossGymComedyRules.stepProtein(spit, 1.20, 0, 0))
		spit = select(1, BossGymComedyRules.stepProtein(spit, 0, spit.standX, spit.standZ))
		spit = select(1, BossGymComedyRules.applyProteinDamage(spit, spit.interruptThreshold))
		assert.equal(spit.subPhase, "SpitTake")
		local cancelled: boolean
		spit, cancelled = BossGymComedyRules.onProteinBossTailBroken(spit)
		assert.truthy(cancelled)
		assert.equal(spit.subPhase, "Cancelled_TailBroken")
		assert.falsy(spit.grantInterruptDownReward)
		local events: { string }
		spit, events = BossGymComedyRules.stepProtein(spit, 1.0, spit.standX, spit.standZ)
		assert.equal(#events, 0)
		assert.falsy(spit.grantInterruptDownReward)

		local toss = BossGymComedyRules.createProteinState(4, placement, 980000, 20, nil)
		toss = select(1, BossGymComedyRules.stepProtein(toss, 1.20, 0, 0))
		toss = select(1, BossGymComedyRules.stepProtein(toss, 0, toss.standX, toss.standZ))
		toss = select(1, BossGymComedyRules.stepProtein(toss, 5.0, toss.standX, toss.standZ))
		assert.equal(toss.subPhase, "TossAndFlex")
		toss, cancelled = BossGymComedyRules.onProteinBossTailBroken(toss)
		assert.truthy(cancelled)
		assert.equal(toss.subPhase, "Cancelled_TailBroken")
		assert.falsy(toss.grantProteinRageBuff)
		toss, events = BossGymComedyRules.stepProtein(toss, 2.0, toss.standX, toss.standZ)
		assert.equal(#events, 0)
		assert.falsy(toss.grantProteinRageBuff)
	end)

	t.test("B15 P035 preservation blocks comedy at or below 30% until the climax is consumed", function()
		local scheduler = BossGymComedyRules.createSchedulerState(115)
		local blocked = BossGymComedyRules.trySelectComedy(scheduler, {
			now = 50,
			elapsedSec = 50,
			hpRatio = 0.28,
			bossPhase = "Idle",
			b15ClimaxConsumed = false,
			pool = { "G02" },
		})
		assert.equal(blocked, nil)
		local allowed = BossGymComedyRules.trySelectComedy(scheduler, {
			now = 50,
			elapsedSec = 50,
			hpRatio = 0.28,
			bossPhase = "Idle",
			b15ClimaxConsumed = true,
			pool = { "G02" },
		})
		assert.equal(allowed, "G02")
	end)

	local function g04Placement(monsterId: number, bossScale: number): BossGymComedyRules.KettlebellPlacement
		local placement = BossGymComedyRules.resolveKettlebellPlacement({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossScale = bossScale,
			monsterId = monsterId,
		})
		assert.truthy(placement ~= nil)
		return placement :: BossGymComedyRules.KettlebellPlacement
	end

	local function launchG04(monsterId: number, bossScale: number, scaledHp: number): BossGymComedyRules.KettlebellState
		local placement = g04Placement(monsterId, bossScale)
		local state = BossGymComedyRules.createKettlebellState(1, placement, 0, 0, 75, monsterId, scaledHp, 20, nil)
		state = select(1, BossGymComedyRules.stepKettlebell(state, 1.20, 0, 0, 24, 0))
		state = select(1, BossGymComedyRules.stepKettlebell(state, 0.05, state.standX, state.standZ, 24, 0))
		local clip = BossGymComedyRules.KETTLEBELL_SWING_CLIP_LENGTH_SEC
		state = select(1, BossGymComedyRules.stepKettlebell(state, clip / 1.00, state.standX, state.standZ, 24, 0))
		state = select(1, BossGymComedyRules.stepKettlebell(state, clip / 1.25, state.standX, state.standZ, 24, 0))
		state = select(
			1,
			BossGymComedyRules.stepKettlebell(
				state,
				BossGymComedyRules.KETTLEBELL_SWING_RELEASE_SEC / 1.50,
				state.standX,
				state.standZ,
				24,
				0
			)
		)
		return state
	end

	t.test("B13/B15 G04 slip-launch, wall bounce, dodge, counter-topple, and 5.0s GroggyExpose", function()
		for _, spec in { { id = 113, scale = 1.30 }, { id = 115, scale = 0.85 } } do
			local state = launchG04(spec.id, spec.scale, 980000)
			assert.equal(state.subPhase, "SlipRecoil")
			assert.equal(state.projectilePhase, "Flying")
			assert.truthy(state.trajectory ~= nil)
			local traj = state.trajectory :: BossGymComedyRules.KettlebellTrajectory
			local midX = (traj.startX + traj.impactX) * 0.5
			local midZ = (traj.startZ + traj.impactZ) * 0.5
			assert.truthy(
				BossGymComedyRules.isPointHitByKettlebellSweep(
					traj.startX,
					traj.startZ,
					traj.impactX,
					traj.impactZ,
					midX,
					midZ,
					traj.lineHalfWidth
				)
			)
			local dodgeX = midX - traj.dirZ * (traj.lineHalfWidth + 6)
			local dodgeZ = midZ + traj.dirX * (traj.lineHalfWidth + 6)
			assert.falsy(
				BossGymComedyRules.isPointHitByKettlebellSweep(
					traj.startX,
					traj.startZ,
					traj.impactX,
					traj.impactZ,
					dodgeX,
					dodgeZ,
					traj.lineHalfWidth
				)
			)

			local bounced = 0
			local landed = 0
			local t = 0
			local events: { string }
			while (state.projectilePhase == "Flying" or state.projectilePhase == "Bouncing") and t < 3 do
				state, events = BossGymComedyRules.stepKettlebell(state, DT, state.standX, state.standZ, 24, 0)
				bounced += countEvents(events, "KettlebellWallBounced")
				landed += countEvents(events, "KettlebellBounceLanded")
				t += DT
			end
			assert.equal(bounced, 1)
			assert.equal(landed, 1)
			assert.equal(state.projectilePhase, "Landed")
			assert.equal(state.subPhase, "OffBalance")

			local toppled: boolean
			state, toppled = BossGymComedyRules.applyKettlebellCounterDamage(state, state.counterThreshold)
			assert.truthy(toppled)
			assert.equal(state.subPhase, "ToppleFall")
			state, events = BossGymComedyRules.stepKettlebell(state, 1.15, state.standX, state.standZ, nil, nil)
			assert.equal(state.subPhase, "Resolved_Toppled")
			assert.truthy(state.grantToppleDownReward)
			assert.equal(state.downDurationSec, 5.0)
			assert.equal(countEvents(events, "KettlebellToppleKnockdown"), 1)
		end
	end)

	t.test("G04 missed counter recovers cleanly without a topple reward", function()
		local state = launchG04(113, 1.30, 980000)
		state = select(1, BossGymComedyRules.stepKettlebell(state, 0.70, state.standX, state.standZ, 24, 0))
		assert.equal(state.subPhase, "OffBalance")
		local events: { string }
		state, events = BossGymComedyRules.stepKettlebell(state, 3.80, state.standX, state.standZ, 24, 0)
		assert.equal(state.subPhase, "Resolved_Recovered")
		assert.falsy(state.grantToppleDownReward)
		assert.equal(state.downDurationSec, 0)
		assert.equal(countEvents(events, "KettlebellRecovered"), 1)
	end)

	t.test("Tail-break during G04 swinging and OffBalance cancels the projectile hazard", function()
		local placement = g04Placement(113, 1.30)
		local swinging = BossGymComedyRules.createKettlebellState(2, placement, 0, 0, 75, 113, 980000, 20, nil)
		swinging = select(1, BossGymComedyRules.stepKettlebell(swinging, 1.20, 0, 0, nil, nil))
		swinging =
			select(1, BossGymComedyRules.stepKettlebell(swinging, 0.05, swinging.standX, swinging.standZ, nil, nil))
		assert.equal(swinging.subPhase, "Swinging")
		local cancelled: boolean
		swinging, cancelled = BossGymComedyRules.onKettlebellBossTailBroken(swinging)
		assert.truthy(cancelled)
		assert.equal(swinging.subPhase, "Cancelled_TailBroken")
		assert.equal(swinging.projectilePhase, "Cancelled")

		local offBalance = launchG04(115, 0.85, 980000)
		offBalance =
			select(1, BossGymComedyRules.stepKettlebell(offBalance, 0.70, offBalance.standX, offBalance.standZ, 24, 0))
		assert.equal(offBalance.subPhase, "OffBalance")
		offBalance, cancelled = BossGymComedyRules.onKettlebellBossTailBroken(offBalance)
		assert.truthy(cancelled)
		assert.equal(offBalance.subPhase, "Cancelled_TailBroken")
		assert.equal(offBalance.projectilePhase, "Cancelled")
		assert.falsy(offBalance.grantToppleDownReward)
		local sample = BossGymComedyRules.sampleKettlebellProjectile(offBalance)
		assert.falsy(sample.activeHazard)
	end)

	t.test(
		"3-entry floor pool scheduling respects first-clear signature, maxPerEncounter = 3 and the 40s cooldown",
		function()
			for _, monsterId in { 113, 115 } do
				local comedy = BossGymComedyRules.createSchedulerState(monsterId)
				local selectedIds: { string } = {}
				local starts: { number } = {}
				local rolls = { 0.90, 0.10, 0.90 }
				local rollIndex = 1
				local activeUntil: number? = nil
				local pool = { "G05", "G07", "G06" } :: { BossGymComedyRules.ComedyPatternId }
				local t = 0
				while t <= 180 + 1e-9 do
					if activeUntil ~= nil and t + 1e-9 >= activeUntil then
						comedy = BossGymComedyRules.markComedyEnded(comedy, t)
						activeUntil = nil
					end
					local selected = BossGymComedyRules.trySelectComedy(comedy, {
						now = t,
						elapsedSec = t,
						hpRatio = 0.50,
						bossPhase = "Idle",
						introFrozen = false,
						hasActiveComedy = activeUntil ~= nil,
						hasReadySignatureSlot = false,
						b15ClimaxConsumed = true,
						candidateRoll = rolls[rollIndex],
						pool = pool,
					})
					if selected ~= nil then
						comedy = BossGymComedyRules.markComedyStarted(comedy, selected)
						table.insert(selectedIds, selected)
						table.insert(starts, t)
						activeUntil = t + 8
						rollIndex += 1
					end
					t += DT
				end
				assert.equal(#selectedIds, 3)
				assert.equal(comedy.usedCount, 3)
				assert.equal(selectedIds[1], "G05")
				assert.truthy(selectedIds[2] ~= selectedIds[1])
				assert.truthy(selectedIds[3] ~= selectedIds[1] and selectedIds[3] ~= selectedIds[2])
				assert.truthy(starts[2] >= starts[1] + 40)
				assert.truthy(starts[3] >= starts[2] + 40)
				assert.equal(
					BossGymComedyRules.trySelectComedy(comedy, {
						now = 220,
						elapsedSec = 220,
						hpRatio = 0.50,
						bossPhase = "Idle",
						b15ClimaxConsumed = true,
						candidateRoll = 0.99,
						pool = pool,
					}),
					nil
				)
			end
		end
	)

	local function g06Placement(monsterId: number, bossScale: number): BossGymComedyRules.TreadmillPlacement
		local placement = BossGymComedyRules.resolveTreadmillPlacement({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossScale = bossScale,
			monsterId = monsterId,
		})
		assert.truthy(placement ~= nil)
		return placement :: BossGymComedyRules.TreadmillPlacement
	end

	local function mountG06(monsterId: number, bossScale: number): BossGymComedyRules.TreadmillState
		local placement = g06Placement(monsterId, bossScale)
		local state = BossGymComedyRules.createTreadmillState(1, placement, monsterId, 20, nil)
		state = select(1, BossGymComedyRules.stepTreadmill(state, 1.20, 0, 0))
		return select(1, BossGymComedyRules.stepTreadmill(state, 0.05, state.bossDeckX, state.bossDeckZ))
	end

	t.test(
		"B13/B15 G06 button-mash 10-20-40-80-999, backward flail launch, wall crash, and 5.0s GroggyExpose",
		function()
			for _, spec in { { id = 113, scale = 1.30 }, { id = 115, scale = 0.85 } } do
				local state = mountG06(spec.id, spec.scale)
				assert.equal(state.subPhase, "RunningOnBelt")
				assert.equal(state.speedValue, 10)
				for expected = 2, 5 do
					local increased: boolean
					local overdrive: boolean
					state, increased, overdrive = BossGymComedyRules.hitTreadmillSpeedButton(state)
					assert.truthy(increased)
					assert.equal(state.speedTier, expected)
					assert.equal(state.speedValue, BossGymComedyRules.TREADMILL_SPEED_VALUES[expected])
					if expected < 5 then
						assert.falsy(overdrive)
						assert.equal(state.subPhase, "RunningOnBelt")
						state =
							select(1, BossGymComedyRules.stepTreadmill(state, 0.45, state.bossDeckX, state.bossDeckZ))
					else
						assert.truthy(overdrive)
						assert.equal(state.subPhase, "OverdriveSpin")
					end
				end

				state = select(1, BossGymComedyRules.stepTreadmill(state, 0.45, state.bossDeckX, state.bossDeckZ))
				assert.equal(state.subPhase, "LaunchingBackward")
				state = select(1, BossGymComedyRules.stepTreadmill(state, 0.35, state.bossDeckX, state.bossDeckZ))
				local mid = BossGymComedyRules.sampleTreadmillLaunch(state)
				assert.truthy(mid.inFlight)
				assert.truthy(mid.y > 8)

				state = select(1, BossGymComedyRules.stepTreadmill(state, 0.35, state.bossDeckX, state.bossDeckZ))
				assert.equal(state.subPhase, "WallCrashFall")
				local rebound = BossGymComedyRules.sampleTreadmillLaunch(state)
				assert.falsy(rebound.inFlight)
				assert.near(rebound.x, state.reboundX, 1e-6)
				assert.near(rebound.z, state.reboundZ, 1e-6)
				if spec.id == 113 then
					assert.near(state.reboundYawOffsetDeg, 101)
				else
					assert.near(state.reboundYawOffsetDeg, 90)
					assert.near(math.sqrt(state.reboundX * state.reboundX + state.reboundZ * state.reboundZ), 63, 1e-4)
				end

				state = select(1, BossGymComedyRules.stepTreadmill(state, 1.15, state.bossDeckX, state.bossDeckZ))
				assert.equal(state.subPhase, "Resolved_WallCrashed")
				assert.truthy(state.grantWallCrashDownReward)
				assert.equal(state.downDurationSec, 5.0)
			end
		end
	)

	t.test("ignored G06 treadmill finishes cleanly as Resolved_Finished", function()
		local state = mountG06(113, 1.30)
		state = select(1, BossGymComedyRules.stepTreadmill(state, 10.0, state.bossDeckX, state.bossDeckZ))
		assert.equal(state.subPhase, "Resolved_Finished")
		assert.falsy(state.grantWallCrashDownReward)
		assert.equal(state.downDurationSec, 0)
	end)

	t.test("Tail-break during G06 running and mid-launch cancels without a wall-crash reward", function()
		local running = mountG06(113, 1.30)
		local cancelled: boolean
		running, cancelled = BossGymComedyRules.onTreadmillBossTailBroken(running)
		assert.truthy(cancelled)
		assert.equal(running.subPhase, "Cancelled_TailBroken")
		assert.falsy(running.grantWallCrashDownReward)

		local launching = mountG06(115, 0.85)
		for _ = 1, 4 do
			launching = select(1, BossGymComedyRules.hitTreadmillSpeedButton(launching))
			if launching.subPhase == "RunningOnBelt" then
				launching = select(
					1,
					BossGymComedyRules.stepTreadmill(launching, 0.45, launching.bossDeckX, launching.bossDeckZ)
				)
			end
		end
		launching =
			select(1, BossGymComedyRules.stepTreadmill(launching, 0.45, launching.bossDeckX, launching.bossDeckZ))
		assert.equal(launching.subPhase, "LaunchingBackward")
		launching, cancelled = BossGymComedyRules.onTreadmillBossTailBroken(launching)
		assert.truthy(cancelled)
		assert.equal(launching.subPhase, "Cancelled_TailBroken")
		assert.falsy(launching.grantWallCrashDownReward)
		local sample = BossGymComedyRules.sampleTreadmillLaunch(launching)
		assert.falsy(sample.inFlight)
	end)

	local function g05Placement(monsterId: number, bossScale: number): BossGymComedyRules.PushUpPlacement
		local placement = BossGymComedyRules.resolvePushUpPlacement({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossScale = bossScale,
			monsterId = monsterId,
		})
		assert.truthy(placement ~= nil)
		return placement :: BossGymComedyRules.PushUpPlacement
	end

	local function mountG05(monsterId: number, bossScale: number): BossGymComedyRules.PushUpState
		local placement = g05Placement(monsterId, bossScale)
		local state = BossGymComedyRules.createPushUpState(1, placement, monsterId, 100, 20, nil)
		state = select(1, BossGymComedyRules.stepPushUp(state, 1.20, 0, 0))
		return select(1, BossGymComedyRules.stepPushUp(state, 0.05, state.matX, state.matZ))
	end

	t.test("B13/B15 G05 full 5-rep alternating Plus/Cross completion through FinisherFlex and Exhausted", function()
		for _, spec in { { id = 113, scale = 1.30 }, { id = 115, scale = 0.85 } } do
			local state = mountG05(spec.id, spec.scale)
			assert.equal(state.subPhase, "PushUpMadness")
			local waves = 0
			local plusHits = 0
			local crossHits = 0
			local safeMisses = 0
			for rep = 1, 5 do
				assert.equal(state.repIndex, rep)
				assert.equal(state.wavePattern, BossGymComedyRules.getPushUpWavePattern(rep))
				local duration = state.repDurationSec
				local impactAt = duration * BossGymComedyRules.PUSHUP_IMPACT_NORMALIZED
				local beforeImpact = impactAt - state.repElapsed - 0.001
				if beforeImpact > 0 then
					state = select(1, BossGymComedyRules.stepPushUp(state, beforeImpact, state.matX, state.matZ))
				end
				assert.falsy(state.repShockwaveFired)
				local events: { string }
				state, events = BossGymComedyRules.stepPushUp(state, 0.002, state.matX, state.matZ)
				assert.equal(#events, 1)
				assert.equal(events[1], "PushUpShockwave")
				waves += 1
				local laneX = state.matX + state.faceX * 12
				local laneZ = state.matZ + state.faceZ * 12
				local safeX = state.matX + (state.faceX + -state.faceZ) * 8
				local safeZ = state.matZ + (state.faceZ + state.faceX) * 8
				if state.wavePattern == "Plus" then
					assert.truthy(
						BossGymComedyRules.evaluatePushUpCrossHit(
							state.matX,
							state.matZ,
							state.faceX,
							state.faceZ,
							state.wavePattern,
							state.laneHalfWidth,
							state.laneLength,
							laneX,
							laneZ
						)
					)
					assert.falsy(
						BossGymComedyRules.evaluatePushUpCrossHit(
							state.matX,
							state.matZ,
							state.faceX,
							state.faceZ,
							state.wavePattern,
							state.laneHalfWidth,
							state.laneLength,
							safeX,
							safeZ
						)
					)
					plusHits += 1
					safeMisses += 1
				else
					assert.truthy(
						BossGymComedyRules.evaluatePushUpCrossHit(
							state.matX,
							state.matZ,
							state.faceX,
							state.faceZ,
							state.wavePattern,
							state.laneHalfWidth,
							state.laneLength,
							safeX,
							safeZ
						)
					)
					assert.falsy(
						BossGymComedyRules.evaluatePushUpCrossHit(
							state.matX,
							state.matZ,
							state.faceX,
							state.faceZ,
							state.wavePattern,
							state.laneHalfWidth,
							state.laneLength,
							laneX,
							laneZ
						)
					)
					crossHits += 1
				end
				state = select(
					1,
					BossGymComedyRules.stepPushUp(state, duration - state.repElapsed + 1e-6, state.matX, state.matZ)
				)
			end
			assert.equal(waves, 5)
			assert.equal(plusHits, 3)
			assert.equal(crossHits, 2)
			assert.equal(safeMisses, 3)
			assert.equal(state.subPhase, "FinisherFlex")
			state = select(1, BossGymComedyRules.stepPushUp(state, 0.55, state.matX, state.matZ))
			assert.truthy(state.finisherPulseFired)
			state = select(1, BossGymComedyRules.stepPushUp(state, 0.60, state.matX, state.matZ))
			assert.equal(state.subPhase, "Exhausted")
			state = select(1, BossGymComedyRules.stepPushUp(state, 2.0, state.matX, state.matZ))
			assert.equal(state.subPhase, "Resolved_Completed")
			assert.falsy(state.grantCrushDownReward)
			assert.equal(state.downDurationSec, 0)
		end
	end)

	t.test("B13/B15 G05 3-plate overload crush mid-rep grants 5.0s GroggyExpose", function()
		for _, spec in { { id = 113, scale = 1.30 }, { id = 115, scale = 0.85 } } do
			local state = mountG05(spec.id, spec.scale)
			state = select(1, BossGymComedyRules.stepPushUp(state, 0.40, state.matX, state.matZ))
			assert.equal(state.subPhase, "PushUpMadness")
			local crushed: boolean
			state, _, crushed = BossGymComedyRules.applyPushUpBackDamage(state, state.backLoadThreshold)
			assert.truthy(crushed)
			assert.equal(state.subPhase, "CrushCollapse")
			assert.equal(state.backPlates, 3)
			state = select(1, BossGymComedyRules.stepPushUp(state, 0.55, state.matX, state.matZ))
			assert.equal(state.subPhase, "Resolved_Crushed")
			assert.truthy(state.grantCrushDownReward)
			assert.equal(state.downDurationSec, 5.0)
		end
	end)

	t.test("Tail-break during G05 push-up and mid-collapse cancels without a crush reward", function()
		local madness = mountG05(113, 1.30)
		madness = select(1, BossGymComedyRules.stepPushUp(madness, 0.40, madness.matX, madness.matZ))
		local cancelled: boolean
		madness, cancelled = BossGymComedyRules.onPushUpBossTailBroken(madness)
		assert.truthy(cancelled)
		assert.equal(madness.subPhase, "Cancelled_TailBroken")
		assert.falsy(madness.grantCrushDownReward)

		local collapsing = mountG05(115, 0.85)
		collapsing = select(1, BossGymComedyRules.applyPushUpBackDamage(collapsing, collapsing.backLoadThreshold))
		assert.equal(collapsing.subPhase, "CrushCollapse")
		collapsing, cancelled = BossGymComedyRules.onPushUpBossTailBroken(collapsing)
		assert.truthy(cancelled)
		assert.equal(collapsing.subPhase, "Cancelled_TailBroken")
		assert.falsy(collapsing.grantCrushDownReward)
		assert.equal(collapsing.downDurationSec, 0)
	end)

	local function g07Placement(): BossGymComedyRules.CheatDayPlacement
		local placement = BossGymComedyRules.resolveCheatDayPlacement({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
		})
		assert.truthy(placement ~= nil)
		return placement :: BossGymComedyRules.CheatDayPlacement
	end

	local function mountG07(monsterId: number): BossGymComedyRules.CheatDayState
		local placement = g07Placement()
		local state = BossGymComedyRules.createCheatDayState(1, placement, monsterId, 20, nil)
		return select(1, BossGymComedyRules.stepCheatDay(state, 1.20, 0, 0, {}))
	end

	local function g07Food(
		state: BossGymComedyRules.CheatDayState,
		slotIndex: number
	): BossGymComedyRules.CheatDayFoodSlot
		for _, food in state.foods do
			if food.slotIndex == slotIndex then
				return food
			end
		end
		error("missing G07 food", 2)
	end

	t.test("B13/B15 G07 4-player party spread claims all 3 dishes into 5.0s TantrumDown", function()
		for _, monsterId in { 113, 115 } do
			local state = mountG07(monsterId)
			assert.equal(state.subPhase, "FoodRace")
			local burger = g07Food(state, 1)
			local pizza = g07Food(state, 2)
			local chicken = g07Food(state, 3)
			state = select(
				1,
				BossGymComedyRules.stepCheatDay(state, 0.05, 0, 0, {
					{ userId = 101, x = burger.x, z = burger.z, alive = true },
					{ userId = 102, x = pizza.x, z = pizza.z, alive = true },
					{ userId = 103, x = chicken.x, z = chicken.z, alive = true },
					{ userId = 104, x = 0, z = 0, alive = true },
				})
			)
			assert.equal(state.playerClaimedCount, 3)
			assert.equal(state.bossClaimedCount, 0)
			assert.equal(state.subPhase, "Tantrum")
			state = select(1, BossGymComedyRules.stepCheatDay(state, 1.60, 0, 0, {}))
			assert.equal(state.subPhase, "Resolved_TantrumDown")
			assert.truthy(state.grantTantrumDownReward)
			assert.equal(state.downDurationSec, 5.0)
		end
	end)

	t.test("B13/B15 G07 boss eating dishes walks BellySlam to Exhausted and Resolved_Fed", function()
		for _, monsterId in { 113, 115 } do
			local state = mountG07(monsterId)
			local first = g07Food(state, state.targetSlotIndex :: number)
			state = select(1, BossGymComedyRules.stepCheatDay(state, 0.05, first.x, first.z, {}))
			assert.equal(state.subPhase, "BossEat")
			state = select(1, BossGymComedyRules.stepCheatDay(state, 0.857, first.x, first.z, {}))
			assert.equal(state.subPhase, "BellySlam")
			state = select(1, BossGymComedyRules.stepCheatDay(state, 1.25, first.x, first.z, {}))
			assert.equal(state.subPhase, "FoodRace")
			assert.equal(state.bellySlamCount, 1)
			assert.truthy(state.bellySlamImpactFired)

			local second = g07Food(state, state.targetSlotIndex :: number)
			state = select(1, BossGymComedyRules.stepCheatDay(state, 0.05, second.x, second.z, {}))
			state = select(1, BossGymComedyRules.stepCheatDay(state, 0.857, second.x, second.z, {}))
			state = select(1, BossGymComedyRules.stepCheatDay(state, 1.25, second.x, second.z, {}))
			local third = g07Food(state, state.targetSlotIndex :: number)
			state = select(1, BossGymComedyRules.stepCheatDay(state, 0.05, third.x, third.z, {}))
			state = select(1, BossGymComedyRules.stepCheatDay(state, 0.857, third.x, third.z, {}))
			state = select(1, BossGymComedyRules.stepCheatDay(state, 1.25, third.x, third.z, {}))
			assert.equal(state.subPhase, "Exhausted")
			assert.equal(state.bossClaimedCount, 3)
			state = select(1, BossGymComedyRules.stepCheatDay(state, 1.80, third.x, third.z, {}))
			assert.equal(state.subPhase, "Resolved_Fed")
			assert.falsy(state.grantTantrumDownReward)
			assert.equal(state.downDurationSec, 0)
		end
	end)

	t.test("Tail-break during G07 race and mid-tantrum cancels without a tantrum reward", function()
		local racing = mountG07(113)
		racing = select(1, BossGymComedyRules.stepCheatDay(racing, 0.40, 0, 0, {}))
		local cancelled: boolean
		racing, cancelled = BossGymComedyRules.onCheatDayBossTailBroken(racing)
		assert.truthy(cancelled)
		assert.equal(racing.subPhase, "Cancelled_TailBroken")
		assert.falsy(racing.grantTantrumDownReward)

		local tantrum = mountG07(115)
		for slotIndex = 1, 3 do
			local food = g07Food(tantrum, slotIndex)
			tantrum = select(
				1,
				BossGymComedyRules.stepCheatDay(tantrum, 0.05, 0, 0, {
					{ userId = 200 + slotIndex, x = food.x, z = food.z, alive = true },
				})
			)
		end
		assert.equal(tantrum.subPhase, "Tantrum")
		tantrum, cancelled = BossGymComedyRules.onCheatDayBossTailBroken(tantrum)
		assert.truthy(cancelled)
		assert.equal(tantrum.subPhase, "Cancelled_TailBroken")
		assert.falsy(tantrum.grantTantrumDownReward)
		assert.equal(tantrum.downDurationSec, 0)
	end)

	local function g08Placement(monsterId: number): BossGymComedyRules.FlexBattlePlacement
		local placement = BossGymComedyRules.resolveFlexBattlePlacement({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			monsterId = monsterId,
		})
		assert.truthy(placement ~= nil)
		return placement :: BossGymComedyRules.FlexBattlePlacement
	end

	local function mountG08(monsterId: number): BossGymComedyRules.FlexBattleState
		local placement = g08Placement(monsterId)
		local state = BossGymComedyRules.createFlexBattleState(1, placement, monsterId, 20, nil)
		state = select(1, BossGymComedyRules.stepFlexBattle(state, 1.20, placement.podiumX, placement.podiumZ))
		return select(1, BossGymComedyRules.stepFlexBattle(state, 0.05, placement.podiumX, placement.podiumZ))
	end

	local function winFlexRound(
		state: BossGymComedyRules.FlexBattleState,
		userId: number
	): BossGymComedyRules.FlexBattleState
		state =
			select(1, BossGymComedyRules.stepFlexBattle(state, state.roundTelegraphSec, state.podiumX, state.podiumZ))
		state = select(1, BossGymComedyRules.onFlexBattleBossHit(state, userId))
		return select(1, BossGymComedyRules.stepFlexBattle(state, 0.55, state.podiumX, state.podiumZ))
	end

	local function loseFlexRound(state: BossGymComedyRules.FlexBattleState): BossGymComedyRules.FlexBattleState
		state =
			select(1, BossGymComedyRules.stepFlexBattle(state, state.roundTelegraphSec, state.podiumX, state.podiumZ))
		state = select(1, BossGymComedyRules.stepFlexBattle(state, state.roundWindowSec, state.podiumX, state.podiumZ))
		return select(1, BossGymComedyRules.stepFlexBattle(state, 1.05, state.podiumX, state.podiumZ))
	end

	t.test("B13/B15 G08 solo clean 2-0 player victory grants 5.5s GroggyExpose", function()
		for _, monsterId in { 113, 115 } do
			local state = mountG08(monsterId)
			assert.equal(state.subPhase, "RoundTelegraph")
			state = winFlexRound(state, 101)
			assert.equal(state.playerWins, 1)
			assert.equal(state.roundIndex, 2)
			state = winFlexRound(state, 101)
			assert.equal(state.subPhase, "PrideCollapse")
			assert.equal(state.playerWins, 2)
			state = select(1, BossGymComedyRules.stepFlexBattle(state, 1.90, state.podiumX, state.podiumZ))
			assert.equal(state.subPhase, "Resolved_PlayerWin")
			assert.truthy(state.grantCollapseDownReward)
			assert.equal(state.downDurationSec, 5.5)
		end
	end)

	t.test("B13/B15 G08 4-player party early spammer is locked out while teammate counters into 2-1 win", function()
		for _, monsterId in { 113, 115 } do
			local state = mountG08(monsterId)
			state = select(1, BossGymComedyRules.stepFlexBattle(state, 1.09, state.podiumX, state.podiumZ))
			assert.equal(state.subPhase, "RoundTelegraph")
			local outcome: BossGymComedyRules.FlexBattleHitOutcome
			state, outcome = BossGymComedyRules.onFlexBattleBossHit(state, 201)
			assert.equal(outcome, "EarlyLockedOut")
			state = select(1, BossGymComedyRules.stepFlexBattle(state, 0.06, state.podiumX, state.podiumZ))
			assert.equal(state.subPhase, "FlexWindow")
			state, outcome = BossGymComedyRules.onFlexBattleBossHit(state, 201)
			assert.equal(outcome, "LockedOut")
			state, outcome = BossGymComedyRules.onFlexBattleBossHit(state, 202)
			assert.equal(outcome, "PlayerRoundWon")
			assert.equal(state.lastWinnerUserId, 202)
			state = select(1, BossGymComedyRules.stepFlexBattle(state, 0.55, state.podiumX, state.podiumZ))
			state = loseFlexRound(state)
			assert.equal(state.playerWins, 1)
			assert.equal(state.bossWins, 1)
			state = winFlexRound(state, 203)
			assert.equal(state.subPhase, "PrideCollapse")
			assert.equal(state.playerWins, 2)
			assert.equal(state.bossWins, 1)
			state = select(1, BossGymComedyRules.stepFlexBattle(state, 1.90, state.podiumX, state.podiumZ))
			assert.equal(state.subPhase, "Resolved_PlayerWin")
			assert.equal(state.downDurationSec, 5.5)
		end
	end)

	t.test("B13/B15 G08 boss 2-0 win walks shockwaves, Exhausted, and Resolved_BossWin", function()
		for _, monsterId in { 113, 115 } do
			local state = mountG08(monsterId)
			state = loseFlexRound(state)
			assert.equal(state.bossWins, 1)
			assert.equal(state.shockwaveCount, 1)
			state = loseFlexRound(state)
			assert.equal(state.subPhase, "ChampionPose")
			assert.equal(state.bossWins, 2)
			state = select(1, BossGymComedyRules.stepFlexBattle(state, 1.05, state.podiumX, state.podiumZ))
			assert.equal(state.subPhase, "Exhausted")
			assert.equal(state.shockwaveCount, 3)
			state = select(1, BossGymComedyRules.stepFlexBattle(state, 1.80, state.podiumX, state.podiumZ))
			assert.equal(state.subPhase, "Resolved_BossWin")
			assert.falsy(state.grantCollapseDownReward)
			assert.equal(state.downDurationSec, 0)
		end
	end)

	t.test("Tail-break during G08 mid-round and mid-collapse cancels without a collapse reward", function()
		local racing = mountG08(113)
		racing = select(1, BossGymComedyRules.stepFlexBattle(racing, 0.40, racing.podiumX, racing.podiumZ))
		local cancelled: boolean
		racing, cancelled = BossGymComedyRules.onFlexBattleBossTailBroken(racing)
		assert.truthy(cancelled)
		assert.equal(racing.subPhase, "Cancelled_TailBroken")
		assert.falsy(racing.grantCollapseDownReward)

		local collapse = mountG08(115)
		collapse = winFlexRound(collapse, 301)
		collapse = winFlexRound(collapse, 301)
		assert.equal(collapse.subPhase, "PrideCollapse")
		collapse, cancelled = BossGymComedyRules.onFlexBattleBossTailBroken(collapse)
		assert.truthy(cancelled)
		assert.equal(collapse.subPhase, "Cancelled_TailBroken")
		assert.falsy(collapse.grantCollapseDownReward)
		assert.equal(collapse.downDurationSec, 0)
	end)

	t.test(
		"TASK-313: B6 repeat-clear vs first-clear timeline uses roll 0.95 without repeats and preserves B15 P035",
		function()
			local b6Pool = { "G03", "G05", "G01" } :: { BossGymComedyRules.ComedyPatternId }

			local function runB6Cycle(repeatClear: boolean): { string }
				local scheduler = BossGymComedyRules.createSchedulerState(106)
				local selectedIds: { string } = {}
				local activeUntil: number? = nil
				local t = 0
				while t <= 180 + 1e-9 do
					if activeUntil ~= nil and t + 1e-9 >= activeUntil then
						scheduler = BossGymComedyRules.markComedyEnded(scheduler, t)
						activeUntil = nil
					end
					local selected = BossGymComedyRules.trySelectComedy(scheduler, {
						now = t,
						elapsedSec = t,
						hpRatio = 0.50,
						bossPhase = "Idle",
						introFrozen = false,
						hasActiveComedy = activeUntil ~= nil,
						hasReadySignatureSlot = false,
						b15ClimaxConsumed = true,
						candidateRoll = 0.95,
						pool = b6Pool,
						repeatClear = repeatClear,
					})
					if selected ~= nil then
						scheduler = BossGymComedyRules.markComedyStarted(scheduler, selected)
						table.insert(selectedIds, selected)
						activeUntil = t + 8
					end
					t += DT
				end
				return selectedIds
			end

			local firstClearSeq = runB6Cycle(false)
			assert.equal(#firstClearSeq, 3)
			assert.equal(firstClearSeq[1], "G03")
			assert.truthy(firstClearSeq[2] ~= firstClearSeq[1])
			assert.truthy(firstClearSeq[3] ~= firstClearSeq[1] and firstClearSeq[3] ~= firstClearSeq[2])

			local repeatClearSeq = runB6Cycle(true)
			assert.equal(#repeatClearSeq, 3)
			assert.equal(repeatClearSeq[1], "G01")
			assert.truthy(repeatClearSeq[2] ~= repeatClearSeq[1])
			assert.truthy(repeatClearSeq[3] ~= repeatClearSeq[1] and repeatClearSeq[3] ~= repeatClearSeq[2])

			-- B15 repeat-clear still blocks comedy until P035 is consumed.
			local b15Scheduler = BossGymComedyRules.createSchedulerState(115)
			local blocked = BossGymComedyRules.trySelectComedy(b15Scheduler, {
				now = 45,
				elapsedSec = 45,
				hpRatio = 0.28,
				bossPhase = "Idle",
				b15ClimaxConsumed = false,
				candidateRoll = 0.95,
				pool = { "G08", "G02", "G07" },
				repeatClear = true,
			})
			assert.equal(blocked, nil)
			local allowed = BossGymComedyRules.trySelectComedy(b15Scheduler, {
				now = 45,
				elapsedSec = 45,
				hpRatio = 0.28,
				bossPhase = "Idle",
				b15ClimaxConsumed = true,
				candidateRoll = 0.95,
				pool = { "G08", "G02", "G07" },
				repeatClear = true,
			})
			assert.equal(allowed, "G07")
		end
	)
end
