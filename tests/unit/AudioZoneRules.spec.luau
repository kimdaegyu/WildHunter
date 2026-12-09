--!strict

local AudioZoneRules = require("../../src/ReplicatedStorage/Shared/Rules/AudioZoneRules")

local function part(partId: string, broken: boolean)
	return {
		partId = partId,
		broken = broken,
	}
end

local function boss(monsterId: number, phase: string, parts: { any })
	return {
		monsterId = monsterId,
		phase = phase,
		parts = parts,
	}
end

local function idle(
	penLevel: number,
	dummyLevel: number,
	eggCount: number,
	totalMonsterCount: number,
	offlineEarned: number?
)
	return {
		penLevel = penLevel,
		dummyLevel = dummyLevel,
		eggCount = eggCount,
		totalMonsterCount = totalMonsterCount,
		offlineEarned = offlineEarned,
	}
end

return function(t: any)
	local assert = t.assert

	t.test("resolveBgmKey routes lobby, dungeon, and living boss phases", function()
		assert.equal(AudioZoneRules.resolveBgmKey(nil, false, nil), "BgmLobby")
		assert.equal(AudioZoneRules.resolveBgmKey(0, true, "Active"), "BgmLobby")
		assert.equal(AudioZoneRules.resolveBgmKey(-1, true, "Telegraph"), "BgmLobby")
		assert.equal(AudioZoneRules.resolveBgmKey(0 / 0, true, "Stunned"), "BgmLobby")
		assert.equal(AudioZoneRules.resolveBgmKey(math.huge, true, "KnockedDown"), "BgmLobby")
		assert.equal(AudioZoneRules.resolveBgmKey(-math.huge, false, nil), "BgmLobby")

		assert.equal(AudioZoneRules.resolveBgmKey(1, false, nil), "BgmDungeon")
		assert.equal(AudioZoneRules.resolveBgmKey(1, false, "Telegraph"), "BgmDungeon")
		assert.equal(AudioZoneRules.resolveBgmKey(15, nil, "Active"), "BgmDungeon")

		for _, phase in { "Idle", "Telegraph", "Active", "Recovery", "Stunned", "KnockedDown" } do
			assert.equal(AudioZoneRules.resolveBgmKey(1, true, phase), "BgmBoss")
		end

		assert.equal(AudioZoneRules.resolveBgmKey(1, true, "Dead"), "BgmDungeon")
		assert.equal(AudioZoneRules.resolveBgmKey(1, true, nil), "BgmDungeon")
		assert.equal(AudioZoneRules.resolveBgmKey(1, true, ""), "BgmDungeon")
	end)

	t.test("detectBossTransitionCues ignores the first snapshot, boss changes, and repeated states", function()
		local joined = boss(9, "Stunned", { part("Horn", true), part("Tail", true) })
		local joinDelta = AudioZoneRules.detectBossTransitionCues(nil, joined)
		assert.deepEqual(joinDelta.sfxCues, {})
		assert.deepEqual(joinDelta.feedbackEvents, {})
		assert.deepEqual(AudioZoneRules.detectBossTransitionCues(joined, nil), {
			sfxCues = {},
			feedbackEvents = {},
		})

		local otherBoss = boss(10, "KnockedDown", { part("Horn", true) })
		local swapped = AudioZoneRules.detectBossTransitionCues(joined, otherBoss)
		assert.deepEqual(swapped.sfxCues, {})
		assert.deepEqual(swapped.feedbackEvents, {})

		local telegraph = boss(9, "Telegraph", { part("Horn", false) })
		assert.deepEqual(AudioZoneRules.detectBossTransitionCues(telegraph, telegraph).sfxCues, {})
		local stunned = boss(9, "Stunned", { part("Horn", false) })
		assert.deepEqual(AudioZoneRules.detectBossTransitionCues(stunned, stunned).sfxCues, {})
		local down = boss(9, "KnockedDown", { part("Horn", false) })
		assert.deepEqual(AudioZoneRules.detectBossTransitionCues(down, down).sfxCues, {})

		local already = boss(9, "Active", { part("Horn", true), part("Tail", false) })
		local stillBroken = boss(9, "Active", { part("Horn", true), part("Tail", false) })
		local repeatBreak = AudioZoneRules.detectBossTransitionCues(already, stillBroken)
		assert.deepEqual(repeatBreak.sfxCues, {})
		assert.deepEqual(repeatBreak.feedbackEvents, {})
	end)

	t.test("detectBossTransitionCues emits one part break and phase cues in a fixed order", function()
		local idleBoss = boss(4, "Idle", { part("Horn", false), part("Tail", false), part("Wing", true) })
		local telegraph = boss(4, "Telegraph", { part("Horn", false), part("Tail", false), part("Wing", true) })
		local telegraphDelta = AudioZoneRules.detectBossTransitionCues(idleBoss, telegraph)
		assert.deepEqual(telegraphDelta.sfxCues, { "BossTelegraph" })
		assert.deepEqual(telegraphDelta.feedbackEvents, {})

		local active = boss(4, "Active", { part("Horn", false) })
		local stunned = boss(4, "Stunned", { part("Horn", false) })
		local stunDelta = AudioZoneRules.detectBossTransitionCues(active, stunned)
		assert.deepEqual(stunDelta.sfxCues, { "BossStun" })
		assert.deepEqual(stunDelta.feedbackEvents, { "BossStun" })

		local before = boss(4, "Active", { part("Horn", false), part("Tail", false), part("Wing", true) })
		local after = boss(4, "KnockedDown", { part("Horn", true), part("Tail", true), part("Wing", true) })
		local combined = AudioZoneRules.detectBossTransitionCues(before, after)
		assert.deepEqual(combined.sfxCues, { "BossPartBreak", "BossKnockdown" })
		assert.deepEqual(combined.feedbackEvents, { "BossPartBreak", "BossKnockdown" })
		assert.equal(before.phase, "Active")
		assert.equal(before.parts[1].broken, false)
		assert.equal(before.parts[2].broken, false)
		assert.equal(after.phase, "KnockedDown")
		assert.equal(after.parts[1].broken, true)

		local onlyBreak = boss(4, "Active", { part("Horn", true), part("Tail", false) })
		local breakDelta = AudioZoneRules.detectBossTransitionCues(before, onlyBreak)
		assert.deepEqual(breakDelta.sfxCues, { "BossPartBreak" })
		assert.deepEqual(breakDelta.feedbackEvents, { "BossPartBreak" })

		local recovered = boss(4, "Recovery", { part("Horn", false) })
		assert.deepEqual(AudioZoneRules.detectBossTransitionCues(active, recovered).sfxCues, {})
	end)

	t.test("detectIdleTransitionCues reports upgrade, cage open, and offline reward once", function()
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(nil, nil, false), {})

		local joined = idle(5, 1, 0, 0, 0)
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(nil, joined, false), {})

		local offline = idle(1, 1, 0, 0, 1200)
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(nil, offline, false), { "Reward" })
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(nil, offline, true), {})
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(nil, offline, nil), { "Reward" })

		local base = idle(1, 1, 2, 1, 0)
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(base, idle(2, 1, 2, 1, 0), false), { "Upgrade" })
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(base, idle(1, 2, 2, 1, 0), false), { "Upgrade" })
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(base, idle(2, 3, 2, 1, 0), false), { "Upgrade" })

		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(base, idle(1, 1, 1, 2, 0), false), { "CageOpen" })
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(base, idle(1, 1, 3, 1, 0), false), {})
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(idle(1, 1, 1, 2, 0), idle(1, 1, 1, 1, 0), false), {})
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(base, idle(1, 1, 1, 1, 0), false), {})

		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(base, idle(1, 1, 2, 1, 0 / 0), false), {})
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(base, idle(1, 1, 2, 1, math.huge), false), {})
		assert.deepEqual(AudioZoneRules.detectIdleTransitionCues(base, idle(1, 1, 2, 1, -5), false), {})

		local progressed = AudioZoneRules.detectIdleTransitionCues(base, idle(2, 1, 1, 2, 40), false)
		assert.deepEqual(progressed, { "Upgrade", "CageOpen", "Reward" })
		assert.equal(base.penLevel, 1)
		assert.equal(base.eggCount, 2)
		assert.equal(base.totalMonsterCount, 1)
	end)
end
