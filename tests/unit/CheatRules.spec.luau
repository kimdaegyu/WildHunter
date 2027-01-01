--!strict

local CheatRules = require("../../src/ReplicatedStorage/Shared/Rules/CheatRules")

local NAN = 0 / 0

return function(t: any)
	local assert = t.assert

	t.test("catalog lists the eight cheats with unique ids and fresh tables", function()
		local first = CheatRules.catalog()
		assert.equal(#first, 8)
		assert.equal(first[1].id, "ResetAccountData")
		assert.equal(first[2].id, "ZeroDamage")
		assert.equal(first[3].id, "SetGold")
		assert.equal(first[4].id, "GrantBossCage")
		assert.equal(first[5].id, "SetHunterLevel")
		assert.equal(first[6].id, "DamageMult")
		assert.equal(first[7].id, "BossDebugTelegraph")
		assert.equal(first[8].id, "TriggerGymComedy")
		assert.equal(first[7].param1Default, "1")
		assert.equal(first[7].param2Default, "1")
		assert.equal(first[7].nameKey, "Cheat.DebugTelegraph.Name")
		assert.equal(first[7].descKey, "Cheat.DebugTelegraph.Desc")
		assert.equal(first[7].param1LabelKey, "Cheat.DebugTelegraph.P1")
		assert.equal(first[7].param2LabelKey, "Cheat.DebugTelegraph.P2")
		assert.equal(first[8].param1Default, "G08")
		assert.equal(first[8].param2Default, "")
		assert.equal(first[8].nameKey, "Cheat.TriggerGymComedy.Name")
		assert.equal(first[8].descKey, "Cheat.TriggerGymComedy.Desc")
		assert.equal(first[8].param1LabelKey, "Cheat.TriggerGymComedy.P1")
		assert.equal(first[8].param2LabelKey, "Cheat.TriggerGymComedy.P2")
		first[1].id = "ZeroDamage" :: any
		local second = CheatRules.catalog()
		assert.equal(second[1].id, "ResetAccountData")
		assert.truthy(CheatRules.find("ZeroDamage") ~= nil)
		assert.truthy(CheatRules.find("SetGold") ~= nil)
		assert.truthy(CheatRules.find("GrantBossCage") ~= nil)
		assert.truthy(CheatRules.find("SetHunterLevel") ~= nil)
		assert.truthy(CheatRules.find("DamageMult") ~= nil)
		assert.truthy(CheatRules.find("BossDebugTelegraph") ~= nil)
		assert.truthy(CheatRules.find("TriggerGymComedy") ~= nil)
		assert.falsy(CheatRules.find("Nope"))
		assert.falsy(CheatRules.find(12))
	end)

	t.test("reset requires the confirm word and a sane starting gold", function()
		local ok, reason, spec = CheatRules.parseResetAccountData("  reset ", "")
		assert.truthy(ok)
		assert.equal(reason, nil)
		assert.equal((spec :: any).startingGold, 0)

		local withGold, _, goldSpec = CheatRules.parseResetAccountData("RESET", "2500")
		assert.truthy(withGold)
		assert.equal((goldSpec :: any).startingGold, 2500)

		assert.falsy((CheatRules.parseResetAccountData("", "0")))
		assert.falsy((CheatRules.parseResetAccountData("yes", "0")))
		assert.falsy((CheatRules.parseResetAccountData("RESET", "-1")))
		assert.falsy((CheatRules.parseResetAccountData("RESET", "abc")))
		assert.falsy((CheatRules.parseResetAccountData("RESET", "1e30")))
		assert.falsy((CheatRules.parseResetAccountData("RESET", NAN)))
		assert.falsy((CheatRules.parseResetAccountData("RESET", math.huge)))
		assert.falsy((CheatRules.parseResetAccountData({}, "0")))
		assert.falsy((CheatRules.parseResetAccountData(string.rep("x", 64), "0")))
	end)

	t.test("set gold parses an absolute amount or an add and rejects bad payloads", function()
		local setOk, setReason, setSpec = CheatRules.parseSetGold("  2500 ", "")
		assert.truthy(setOk)
		assert.equal(setReason, nil)
		assert.deepEqual(setSpec, { amount = 2500, mode = "Set" })

		local zeroOk, _, zeroSpec = CheatRules.parseSetGold("0", "set")
		assert.truthy(zeroOk)
		assert.deepEqual(zeroSpec, { amount = 0, mode = "Set" })

		local addOk, _, addSpec = CheatRules.parseSetGold("1e6", "1")
		assert.truthy(addOk)
		assert.deepEqual(addSpec, { amount = 1000000, mode = "Add" })

		local capOk, _, capSpec = CheatRules.parseSetGold(CheatRules.MAX_GOLD, 0)
		assert.truthy(capOk)
		assert.equal((capSpec :: any).amount, CheatRules.MAX_GOLD)
		assert.equal((capSpec :: any).mode, "Set")

		assert.falsy((CheatRules.parseSetGold("", "0")))
		assert.falsy((CheatRules.parseSetGold("0", "add")))
		assert.falsy((CheatRules.parseSetGold("-1", "0")))
		assert.falsy((CheatRules.parseSetGold("abc", "0")))
		assert.falsy((CheatRules.parseSetGold("1e251", "0")))
		assert.falsy((CheatRules.parseSetGold(NAN, "0")))
		assert.falsy((CheatRules.parseSetGold(math.huge, "0")))
		assert.falsy((CheatRules.parseSetGold("100", "2")))
		assert.falsy((CheatRules.parseSetGold({}, "0")))
		assert.falsy((CheatRules.parseSetGold(string.rep("1", 40), "0")))
	end)

	t.test("set hunter level parses one integer and ignores the second parameter", function()
		local ok, reason, spec = CheatRules.parseSetHunterLevel("  15 ", "leftover")
		assert.truthy(ok)
		assert.equal(reason, nil)
		assert.deepEqual(spec, { level = 15 })

		local edgeOk, _, edgeSpec = CheatRules.parseSetHunterLevel(99, {})
		assert.truthy(edgeOk)
		assert.equal((edgeSpec :: any).level, 99)

		local paddedOk, _, paddedSpec = CheatRules.parseSetHunterLevel("01", "")
		assert.truthy(paddedOk)
		assert.equal((paddedSpec :: any).level, 1)

		assert.falsy((CheatRules.parseSetHunterLevel("", "")))
		assert.falsy((CheatRules.parseSetHunterLevel("0", "")))
		assert.falsy((CheatRules.parseSetHunterLevel("1000", "")))
		assert.falsy((CheatRules.parseSetHunterLevel("1.5", "")))
		assert.falsy((CheatRules.parseSetHunterLevel("-1", "")))
		assert.falsy((CheatRules.parseSetHunterLevel("max", "")))
		assert.falsy((CheatRules.parseSetHunterLevel(NAN, "")))
		assert.falsy((CheatRules.parseSetHunterLevel(math.huge, "")))
		assert.falsy((CheatRules.parseSetHunterLevel({}, "")))
		assert.falsy((CheatRules.parseSetHunterLevel(string.rep("1", 40), "")))
	end)

	t.test("grant boss cage parses a dungeon floor and ignores the second parameter", function()
		local ok, reason, spec = CheatRules.parseGrantBossCage("  3 ", "leftover")
		assert.truthy(ok)
		assert.equal(reason, nil)
		assert.deepEqual(spec, { floor = 3 })

		local edgeOk, _, edgeSpec = CheatRules.parseGrantBossCage(15, {})
		assert.truthy(edgeOk)
		assert.equal((edgeSpec :: any).floor, 15)

		local oneOk, _, oneSpec = CheatRules.parseGrantBossCage("01", "")
		assert.truthy(oneOk)
		assert.equal((oneSpec :: any).floor, 1)

		assert.falsy((CheatRules.parseGrantBossCage("", "")))
		assert.falsy((CheatRules.parseGrantBossCage("0", "")))
		assert.falsy((CheatRules.parseGrantBossCage("16", "")))
		assert.falsy((CheatRules.parseGrantBossCage("1.5", "")))
		assert.falsy((CheatRules.parseGrantBossCage("-1", "")))
		assert.falsy((CheatRules.parseGrantBossCage("b1", "")))
		assert.falsy((CheatRules.parseGrantBossCage(NAN, "")))
		assert.falsy((CheatRules.parseGrantBossCage(math.huge, "")))
		assert.falsy((CheatRules.parseGrantBossCage({}, "")))
		assert.falsy((CheatRules.parseGrantBossCage(string.rep("1", 40), "")))
	end)

	t.test("resolve boss cage grant skips the drop roll and rejects floors without a cage", function()
		local floors = {
			[1] = { bossMonsterId = 101 },
			[2] = { bossMonsterId = 202 },
			[3] = { bossMonsterId = 303 },
			[4] = { bossMonsterId = 404 },
		}
		local monsters = {
			[101] = { eggDropId = 503, eggDropChance = 1 },
			[202] = { eggDropId = 501, eggDropChance = 0.35 },
			[303] = { eggDropId = nil, eggDropChance = 1 },
			[404] = { eggDropId = 502, eggDropChance = 0 },
		}

		local ok, reason, grant = CheatRules.resolveBossCageGrant(1, floors, monsters)
		assert.truthy(ok)
		assert.equal(reason, nil)
		assert.deepEqual(grant, { eggId = 503, sourceFloor = 1 })

		local partialOk, _, partial = CheatRules.resolveBossCageGrant(2, floors, monsters)
		assert.truthy(partialOk)
		assert.deepEqual(partial, { eggId = 501, sourceFloor = 2 })

		local missingOk, missingReason = CheatRules.resolveBossCageGrant(9, floors, monsters)
		assert.falsy(missingOk)
		assert.equal(missingReason, "UnknownDungeon")

		local noEggOk, noEggReason = CheatRules.resolveBossCageGrant(3, floors, monsters)
		assert.falsy(noEggOk)
		assert.equal(noEggReason, "NoCageDrop")

		local zeroOk, zeroReason = CheatRules.resolveBossCageGrant(4, floors, monsters)
		assert.falsy(zeroOk)
		assert.equal(zeroReason, "NoCageDrop")

		local goneOk, goneReason = CheatRules.resolveBossCageGrant(1, { [1] = { bossMonsterId = 999 } }, monsters)
		assert.falsy(goneOk)
		assert.equal(goneReason, "NoCageDrop")

		local badOk, badReason = CheatRules.resolveBossCageGrant(0, floors, monsters)
		assert.falsy(badOk)
		assert.equal(badReason, "InvalidParam")
	end)

	t.test("damage multiplier parses one factor and scales dealt damage", function()
		local ok, reason, spec = CheatRules.parseDamageMult("  2.5 ", "leftover")
		assert.truthy(ok)
		assert.equal(reason, nil)
		assert.deepEqual(spec, { mult = 2.5 })

		local oneOk, _, oneSpec = CheatRules.parseDamageMult(1, {})
		assert.truthy(oneOk)
		assert.equal((oneSpec :: any).mult, 1)

		local capOk, _, capSpec = CheatRules.parseDamageMult(CheatRules.MAX_DAMAGE_MULT, "")
		assert.truthy(capOk)
		assert.equal((capSpec :: any).mult, CheatRules.MAX_DAMAGE_MULT)

		assert.falsy((CheatRules.parseDamageMult("", "")))
		assert.falsy((CheatRules.parseDamageMult("0", "")))
		assert.falsy((CheatRules.parseDamageMult("0.5", "")))
		assert.falsy((CheatRules.parseDamageMult("10001", "")))
		assert.falsy((CheatRules.parseDamageMult("-2", "")))
		assert.falsy((CheatRules.parseDamageMult("x10", "")))
		assert.falsy((CheatRules.parseDamageMult(NAN, "")))
		assert.falsy((CheatRules.parseDamageMult(math.huge, "")))
		assert.falsy((CheatRules.parseDamageMult({}, "")))
		assert.falsy((CheatRules.parseDamageMult(string.rep("1", 40), "")))

		assert.equal(CheatRules.applyDamageMult(40, 2.5), 100)
		assert.equal(CheatRules.applyDamageMult(40, 1), 40)
		assert.equal(CheatRules.applyDamageMult(40, nil), 40)
		assert.equal(CheatRules.applyDamageMult(NAN, 10), 0)
		assert.equal(CheatRules.applyDamageMult(-4, 10), 0)
		assert.equal(
			CheatRules.resolveDamage({ dealZero = true, takeZero = false }, "Deal", CheatRules.applyDamageMult(40, 10)),
			0
		)
	end)

	t.test("zero damage parses mode and toggle with defaults", function()
		local ok, _, both = CheatRules.parseZeroDamage("", "")
		assert.truthy(ok)
		assert.deepEqual(both, { dealZero = true, takeZero = true, enabled = true })

		local _, _, deal = CheatRules.parseZeroDamage("0", "1")
		assert.deepEqual(deal, { dealZero = true, takeZero = false, enabled = true })
		local _, _, take = CheatRules.parseZeroDamage("Take", "off")
		assert.deepEqual(take, { dealZero = false, takeZero = true, enabled = false })
		local _, _, bothOff = CheatRules.parseZeroDamage(2, 0)
		assert.deepEqual(bothOff, { dealZero = true, takeZero = true, enabled = false })

		assert.falsy((CheatRules.parseZeroDamage("3", "1")))
		assert.falsy((CheatRules.parseZeroDamage("2", "maybe")))
		assert.falsy((CheatRules.parseZeroDamage(NAN, "1")))
		assert.falsy((CheatRules.parseZeroDamage(true, "1")))
		assert.falsy((CheatRules.parseZeroDamage(string.rep("1", 40), "1")))
	end)

	t.test("applyZeroDamage only touches the selected channels", function()
		local state = CheatRules.createZeroDamageState()
		state = CheatRules.applyZeroDamage(state, { dealZero = true, takeZero = false, enabled = true })
		assert.deepEqual(state, { dealZero = true, takeZero = false })
		state = CheatRules.applyZeroDamage(state, { dealZero = false, takeZero = true, enabled = true })
		assert.deepEqual(state, { dealZero = true, takeZero = true })
		state = CheatRules.applyZeroDamage(state, { dealZero = true, takeZero = false, enabled = false })
		assert.deepEqual(state, { dealZero = false, takeZero = true })
		local original: any = { dealZero = false, takeZero = false }
		CheatRules.applyZeroDamage(original, { dealZero = true, takeZero = true, enabled = true })
		assert.deepEqual(original, { dealZero = false, takeZero = false }, "input is never mutated")
	end)

	t.test("resolveDamage pins the matching channel to 0 and sanitizes input", function()
		local state = { dealZero = true, takeZero = false }
		assert.equal(CheatRules.resolveDamage(state, "Deal", 120), 0)
		assert.equal(CheatRules.resolveDamage(state, "Take", 120), 120)
		assert.falsy(CheatRules.isTakeZero(state))
		assert.truthy(CheatRules.isTakeZero({ dealZero = false, takeZero = true }))
		assert.falsy(CheatRules.isTakeZero(nil))
		assert.equal(CheatRules.resolveDamage(nil, "Deal", 50), 50)
		assert.equal(CheatRules.resolveDamage(nil, "Deal", NAN), 0)
		assert.equal(CheatRules.resolveDamage(nil, "Take", -5), 0)
		assert.equal(CheatRules.resolveDamage(nil, "Take", math.huge), 0)
	end)

	t.test("boss debug telegraph parses overlay and timing toggles with defaults", function()
		local ok, reason, spec = CheatRules.parseBossDebugTelegraph("", "")
		assert.truthy(ok)
		assert.equal(reason, nil)
		assert.deepEqual(spec, { enabled = true, showTiming = true })

		local onOk, _, onSpec = CheatRules.parseBossDebugTelegraph("1", "on")
		assert.truthy(onOk)
		assert.deepEqual(onSpec, { enabled = true, showTiming = true })

		local offOk, _, offSpec = CheatRules.parseBossDebugTelegraph("off", "false")
		assert.truthy(offOk)
		assert.deepEqual(offSpec, { enabled = false, showTiming = false })

		local mixedOk, _, mixedSpec = CheatRules.parseBossDebugTelegraph(" TRUE ", "0")
		assert.truthy(mixedOk)
		assert.deepEqual(mixedSpec, { enabled = true, showTiming = false })

		local numOk, _, numSpec = CheatRules.parseBossDebugTelegraph(0, 1)
		assert.truthy(numOk)
		assert.deepEqual(numSpec, { enabled = false, showTiming = true })

		assert.falsy((CheatRules.parseBossDebugTelegraph("maybe", "1")))
		assert.falsy((CheatRules.parseBossDebugTelegraph("1", "maybe")))
		assert.falsy((CheatRules.parseBossDebugTelegraph(NAN, "1")))
		assert.falsy((CheatRules.parseBossDebugTelegraph("1", math.huge)))
		assert.falsy((CheatRules.parseBossDebugTelegraph(true, "1")))
		assert.falsy((CheatRules.parseBossDebugTelegraph("1", {})))
		assert.falsy((CheatRules.parseBossDebugTelegraph(string.rep("1", 40), "1")))
		assert.falsy((CheatRules.parseBossDebugTelegraph("1", string.rep("0", 40))))
	end)

	t.test("trigger gym comedy parses pattern ids, aliases, and rejects invalid inputs", function()
		local cases = {
			{ "G02", "G02" },
			{ "g02", "G02" },
			{ "  2  ", "G02" },
			{ "mirror", "G02" },
			{ "G03", "G03" },
			{ "3", "G03" },
			{ "SQUAT", "G03" },
			{ "G01", "G01" },
			{ "1", "G01" },
			{ "protein", "G01" },
			{ "G04", "G04" },
			{ "4", "G04" },
			{ "kettlebell", "G04" },
			{ "KB", "G04" },
			{ "G06", "G06" },
			{ "6", "G06" },
			{ "treadmill", "G06" },
			{ "TM", "G06" },
			{ "G05", "G05" },
			{ "g05", "G05" },
			{ "5", "G05" },
			{ "pushup", "G05" },
			{ "PUSH-UP", "G05" },
			{ "G07", "G07" },
			{ "g07", "G07" },
			{ "7", "G07" },
			{ "cheatday", "G07" },
			{ "CHEAT-DAY", "G07" },
			{ "food", "G07" },
			{ "G08", "G08" },
			{ "g08", "G08" },
			{ "8", "G08" },
			{ "flexbattle", "G08" },
			{ "FLEX-BATTLE", "G08" },
			{ "flex", "G08" },
			{ 2, "G02" },
			{ 5, "G05" },
			{ 6, "G06" },
			{ 7, "G07" },
			{ 8, "G08" },
		}
		for _, case in cases do
			local ok, reason, spec = CheatRules.parseTriggerGymComedy(case[1], "ignored")
			assert.truthy(ok, tostring(case[1]))
			assert.equal(reason, nil)
			assert.equal((spec :: any).patternId, case[2])
		end

		assert.falsy((CheatRules.parseTriggerGymComedy("", "")))
		assert.falsy((CheatRules.parseTriggerGymComedy(nil, "")))
		assert.falsy((CheatRules.parseTriggerGymComedy("G09", "")))
		assert.falsy((CheatRules.parseTriggerGymComedy("9", "")))
		assert.falsy((CheatRules.parseTriggerGymComedy("bench", "")))
		assert.falsy((CheatRules.parseTriggerGymComedy(NAN, "")))
		assert.falsy((CheatRules.parseTriggerGymComedy(math.huge, "")))
		assert.falsy((CheatRules.parseTriggerGymComedy(true, "")))
		assert.falsy((CheatRules.parseTriggerGymComedy({}, "")))
		assert.falsy((CheatRules.parseTriggerGymComedy(string.rep("g", 40), "")))
	end)
end
