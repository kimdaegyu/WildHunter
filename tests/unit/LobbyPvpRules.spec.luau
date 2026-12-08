--!strict

local LobbyPvpRules = require("../../src/ReplicatedStorage/Shared/Rules/LobbyPvpRules")

return function(t: any)
	local assert = t.assert

	local function fighter(userId: number, patch: { [string]: any }?)
		local participant = {
			userId = userId,
			inLobby = true,
			pvpEnabled = true,
			alive = true,
			pos = { x = 0, z = 0 },
			maxHp = 1000,
			currentHp = 1000,
		}
		if patch ~= nil then
			for key, value in pairs(patch) do
				(participant :: any)[key] = value
			end
		end
		return participant
	end

	local function strike(defender, rawDamage: number, now: number, isCritical: boolean?, range: number?)
		return LobbyPvpRules.resolveHit({
			attacker = fighter(1),
			defender = defender,
			rawDamage = rawDamage,
			isCritical = isCritical,
			weaponRangeStuds = if range ~= nil then range else 8,
			now = now,
		})
	end

	t.test("publishes the 1F lobby anti-oneshot defaults", function()
		assert.equal(LobbyPvpRules.DEFAULT_CONFIG.damageScale, 0.35)
		assert.equal(LobbyPvpRules.DEFAULT_CONFIG.maxHpFractionPerHit, 0.45)
		assert.equal(LobbyPvpRules.DEFAULT_CONFIG.spawnProtectionSec, 3)
		assert.equal(LobbyPvpRules.DEFAULT_CONFIG.duelRangeGraceStuds, 4)
	end)

	t.test("canDuel accepts only two living opted-in lobby players", function()
		local ok, reason = LobbyPvpRules.canDuel(fighter(1), fighter(2))
		assert.truthy(ok)
		assert.equal(reason, nil)

		local sameOk, sameReason = LobbyPvpRules.canDuel(fighter(7, { inLobby = false, alive = false }), fighter(7))
		assert.falsy(sameOk)
		assert.equal(sameReason, "SamePlayer")

		local attackerOut, attackerOutReason = LobbyPvpRules.canDuel(fighter(1, { inLobby = false }), fighter(2))
		assert.falsy(attackerOut)
		assert.equal(attackerOutReason, "NotInLobby")
		local defenderOut, defenderOutReason =
			LobbyPvpRules.canDuel(fighter(1), fighter(2, { inLobby = false, pvpEnabled = false }))
		assert.falsy(defenderOut)
		assert.equal(defenderOutReason, "NotInLobby")

		local attackerOff, attackerOffReason =
			LobbyPvpRules.canDuel(fighter(1, { pvpEnabled = false }), fighter(2, { pvpEnabled = false, alive = false }))
		assert.falsy(attackerOff)
		assert.equal(attackerOffReason, "AttackerPvpOff")
		local defenderOff, defenderOffReason = LobbyPvpRules.canDuel(fighter(1), fighter(2, { pvpEnabled = false }))
		assert.falsy(defenderOff)
		assert.equal(defenderOffReason, "DefenderPvpOff")

		local attackerDead, attackerDeadReason = LobbyPvpRules.canDuel(fighter(1, { alive = false }), fighter(2))
		assert.falsy(attackerDead)
		assert.equal(attackerDeadReason, "AttackerDead")
		local attackerHp, attackerHpReason = LobbyPvpRules.canDuel(fighter(1, { currentHp = 0 }), fighter(2))
		assert.falsy(attackerHp)
		assert.equal(attackerHpReason, "AttackerDead")
		local attackerNan, attackerNanReason = LobbyPvpRules.canDuel(fighter(1, { currentHp = 0 / 0 }), fighter(2))
		assert.falsy(attackerNan)
		assert.equal(attackerNanReason, "AttackerDead")

		local defenderDead, defenderDeadReason = LobbyPvpRules.canDuel(fighter(1), fighter(2, { alive = false }))
		assert.falsy(defenderDead)
		assert.equal(defenderDeadReason, "DefenderDead")
		local defenderHp, defenderHpReason = LobbyPvpRules.canDuel(fighter(1), fighter(2, { currentHp = -5 }))
		assert.falsy(defenderHp)
		assert.equal(defenderHpReason, "DefenderDead")
	end)

	t.test("isSpawnProtected is strict before the timestamp and ignores non-finite clocks", function()
		local fighterNow = fighter(1, { spawnProtectedUntil = 10 })
		assert.equal(LobbyPvpRules.isSpawnProtected(fighterNow, 9.999), true)
		assert.equal(LobbyPvpRules.isSpawnProtected(fighterNow, 10), false)
		assert.equal(LobbyPvpRules.isSpawnProtected(fighterNow, 0 / 0), false)
		assert.equal(LobbyPvpRules.isSpawnProtected(fighterNow, math.huge), false)
		assert.equal(LobbyPvpRules.isSpawnProtected(fighter(1), 5), false)
		assert.equal(LobbyPvpRules.isSpawnProtected(fighter(1, { spawnProtectedUntil = 0 / 0 }), 5), false)
	end)

	t.test("resolveHit rejects invalid numbers, range, and spawn protection in that order", function()
		local nan = 0 / 0
		local same = fighter(1)
		local badSame = strike(same, nan, 10)
		assert.equal(badSame.accepted, false)
		assert.equal(badSame.reason, "InvalidInput")
		assert.equal(badSame.evaded, false)
		assert.equal(badSame.damage, 0)
		assert.equal(badSame.defenderDefeated, false)
		assert.equal(badSame.defenderNextHp, 1000)

		local cases = {
			{ rawDamage = nan },
			{ rawDamage = math.huge },
			{ rawDamage = -1 },
			{ weaponRangeStuds = -0.1 },
			{ weaponRangeStuds = nan },
			{ now = nan },
			{ now = math.huge },
			{ now = -math.huge },
		}
		for _, patch in cases do
			local result = LobbyPvpRules.resolveHit({
				attacker = fighter(1),
				defender = fighter(2),
				rawDamage = if patch.rawDamage ~= nil then patch.rawDamage else 25,
				weaponRangeStuds = if patch.weaponRangeStuds ~= nil then patch.weaponRangeStuds else 8,
				now = if patch.now ~= nil then patch.now else 10,
			})
			assert.equal(result.reason, "InvalidInput")
			assert.equal(result.defenderNextHp, 1000)
			assert.equal(result.damage, 0)
		end

		local brokenHp = strike(fighter(2, { currentHp = nan, maxHp = 0 }), 25, 10)
		assert.equal(brokenHp.reason, "InvalidInput")
		assert.equal(brokenHp.defenderNextHp, 0)

		local farProtected = fighter(2, {
			pos = { x = 30, z = 0 },
			spawnProtectedUntil = 50,
			hasIFrame = true,
		})
		local outOfRange = strike(farProtected, 100, 10, false, 6)
		assert.equal(outOfRange.accepted, false)
		assert.equal(outOfRange.reason, "OutOfRange")
		assert.equal(outOfRange.evaded, false)
		assert.equal(outOfRange.defenderNextHp, 1000)

		local edge = strike(fighter(2, { pos = { x = 10, z = 0 } }), 100, 10, false, 6)
		assert.equal(edge.accepted, true)
		assert.equal(edge.reason, nil)
		local past = strike(fighter(2, { pos = { x = 11, z = 0 } }), 100, 10, false, 6)
		assert.equal(past.reason, "OutOfRange")

		local protected = fighter(2, { spawnProtectedUntil = 20, hasIFrame = true, currentHp = 800 })
		local blocked = strike(protected, 100, 19.999)
		assert.equal(blocked.accepted, false)
		assert.equal(blocked.reason, "SpawnProtected")
		assert.equal(blocked.evaded, false)
		assert.equal(blocked.defenderNextHp, 800)
		local opened = strike(protected, 100, 20)
		assert.equal(opened.accepted, true)
		assert.equal(opened.reason, "Evaded")
		assert.equal(opened.defenderNextHp, 800)
	end)

	t.test("i-frames evade without spending health", function()
		local defender = fighter(2, { hasIFrame = true, currentHp = 640 })
		local result = strike(defender, 1e20, 5, true, 8)
		assert.equal(result.accepted, true)
		assert.equal(result.reason, "Evaded")
		assert.equal(result.evaded, true)
		assert.equal(result.damage, 0)
		assert.equal(result.isCritical, false)
		assert.equal(result.defenderNextHp, 640)
		assert.equal(result.defenderDefeated, false)
		assert.equal(defender.currentHp, 640)
	end)

	t.test("caps an endgame mastery hit at 45 percent so 1000 HP takes three hits", function()
		local defender = fighter(2)
		local expectedHp = { 550, 100, 0 }
		for index = 1, 3 do
			local result = strike(defender, 1e20, 50, index == 1, 8)
			assert.equal(result.accepted, true)
			assert.equal(result.reason, nil)
			assert.equal(result.evaded, false)
			assert.equal(result.damage, 450)
			assert.equal(result.isCritical, index == 1)
			assert.equal(result.defenderNextHp, expectedHp[index])
			assert.equal(result.defenderDefeated, index == 3)
			defender.currentHp = result.defenderNextHp
		end

		local zeroScale = LobbyPvpRules.resolveHit({
			attacker = fighter(1),
			defender = fighter(2, { currentHp = 1000 }),
			rawDamage = 500,
			weaponRangeStuds = 8,
			now = 10,
		}, {
			damageScale = 0,
			maxHpFractionPerHit = 0.01,
			spawnProtectionSec = 3,
			duelRangeGraceStuds = 4,
		})
		assert.equal(zeroScale.accepted, true)
		assert.equal(zeroScale.damage, 0)
		assert.equal(zeroScale.defenderNextHp, 1000)
		assert.equal(zeroScale.defenderDefeated, false)

		local clamped = LobbyPvpRules.resolveHit({
			attacker = fighter(1),
			defender = fighter(2),
			rawDamage = 1e20,
			weaponRangeStuds = 8,
			now = 10,
		}, {
			damageScale = 0.35,
			maxHpFractionPerHit = 0.01,
			spawnProtectionSec = 3,
			duelRangeGraceStuds = -10,
		})
		assert.equal(clamped.damage, 50)
		assert.equal(clamped.defenderNextHp, 950)
	end)
end
