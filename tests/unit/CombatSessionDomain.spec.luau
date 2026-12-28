--!strict

local fs = require("@lune/fs")
local CombatSessionDomain = require("../../src/ServerScriptService/Server/Domain/CombatSessionDomain")
local CombatTableLoader = require("../../src/ReplicatedStorage/Shared/Config/CombatTableLoader")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DamageRules = require("../../src/ReplicatedStorage/Shared/Rules/DamageRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadData()
	return CombatTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		weapons = readRows("WeaponDataSheet.txt"),
		weaponMoves = readRows("WeaponMoveDataSheet.txt"),
	})
end

return function(t: any)
	local assert = t.assert
	local data = loadData()

	local function snapshot(state)
		return {
			weaponType = state.weaponType,
			combatGauge = state.combatGauge,
			lastMoveAt = state.lastMoveAt,
			dodgeCooldownEnd = state.dodgeCooldownEnd,
			skill1CooldownEnd = state.skill1CooldownEnd,
			skill2CooldownEnd = state.skill2CooldownEnd,
		}
	end

	local function assertUntouched(state, before)
		assert.equal(state.weaponType, before.weaponType)
		assert.equal(state.combatGauge, before.combatGauge)
		assert.equal(state.lastMoveAt, before.lastMoveAt)
		assert.equal(state.dodgeCooldownEnd, before.dodgeCooldownEnd)
		assert.equal(state.skill1CooldownEnd, before.skill1CooldownEnd)
		assert.equal(state.skill2CooldownEnd, before.skill2CooldownEnd)
	end

	local function hit(state, overrides: { [string]: any }?)
		local input: { [string]: any } = {
			weaponType = state.weaponType,
			moveSlot = "Normal1",
			attackerPos = { x = 0, z = 0 },
			targetPos = { x = 0, z = 4 },
			masteryPoints = 0,
			now = 10,
			critRoll = 0.5,
		}
		if overrides ~= nil then
			for key, value in overrides do
				input[key] = value
			end
		end
		return CombatSessionDomain.validateAndResolveHit(state, data, input :: any)
	end

	t.test("rejects out of range, bad positions, invalid moves, empty gauge, and skill cooldowns", function()
		local melee = CombatSessionDomain.createState("Greatsword")
		local edge = hit(melee, { targetPos = { x = 0, z = 14 } })
		assert.truthy(edge.accepted, "melee edge")
		local tooFar = hit(melee, { targetPos = { x = 0, z = 14.01 } })
		assert.falsy(tooFar.accepted)
		assert.equal(tooFar.reason, "OutOfRange")

		local staff = CombatSessionDomain.createState("Staff")
		local staffEdge = hit(staff, { targetPos = { x = 0, z = 32 } })
		assert.truthy(staffEdge.accepted, "staff edge")
		local staffFar = hit(staff, { targetPos = { x = 0, z = 32.01 } })
		assert.equal(staffFar.reason, "OutOfRange")
		local hammerFar = hit(CombatSessionDomain.createState("Hammer"), { targetPos = { x = 20, z = 0 } })
		assert.equal(hammerFar.reason, "OutOfRange")

		local nan = 0 / 0
		assert.equal(hit(melee, { attackerPos = { x = nan, z = 0 } }).reason, "BadPosition")
		assert.equal(hit(melee, { targetPos = { x = 0, z = math.huge } }).reason, "BadPosition")
		assert.equal(hit(melee, { attackerPos = { x = 1, z = -math.huge } }).reason, "BadPosition")
		assert.equal(hit(melee, { now = nan }).reason, "BadPosition")

		assert.equal(hit(melee, { moveSlot = "Spin" }).reason, "InvalidMove")
		assert.equal(hit(melee, { weaponType = "Staff" }).reason, "InvalidMove")
		assert.equal(hit(melee, { weaponType = "Bow" }).reason, "InvalidMove")

		local dry = hit(melee, { moveSlot = "Special" })
		assert.falsy(dry.accepted)
		assert.equal(dry.reason, "InsufficientGauge")

		local skilled = hit(melee, { moveSlot = "Skill1", now = 10 })
		assert.truthy(skilled.accepted, "first skill")
		local cooling =
			hit(skilled.nextState, { moveSlot = "Skill1", now = skilled.nextState.skill1CooldownEnd - 0.01 })
		assert.equal(cooling.reason, "Cooldown")
		local ready = hit(skilled.nextState, { moveSlot = "Skill1", now = skilled.nextState.skill1CooldownEnd })
		assert.truthy(ready.accepted, "skill ready")

		local second = hit(melee, { moveSlot = "Skill2", now = 4 })
		assert.truthy(second.accepted)
		local secondCooling = hit(second.nextState, { moveSlot = "Skill2", now = 4 })
		assert.equal(secondCooling.reason, "Cooldown")
	end)

	t.test("keeps mastery neutral (1.0x), crits inside the rate, and iframes evade", function()
		local state = CombatSessionDomain.createState("Greatsword")
		local stats = data.weaponsByType.Greatsword
		local move = data.configsByType.Greatsword.moves.Normal1
		local plain = hit(state, { masteryPoints = 0, critRoll = 0.9 })
		local mastered = hit(state, { masteryPoints = 50, critRoll = 0.9 })
		local expected = DamageRules.calculateHit({
			baseAttack = stats.baseDamage,
			motionValue = move.motionValue,
			idlePowerMultiplier = 1,
			isCritical = false,
		})
		assert.equal(plain.isCritical, false)
		assert.equal(mastered.damage, plain.damage)
		assert.equal(mastered.damage, expected.damage)
		assert.equal(mastered.nextState.combatGauge, move.gaugeDelta)

		local charged = {
			weaponType = "Greatsword" :: "Greatsword",
			combatGauge = 95,
			lastMoveAt = 0,
			dodgeCooldownEnd = 0,
			skill1CooldownEnd = 0,
			skill2CooldownEnd = 0,
		}
		local clamped = hit(charged, { critRoll = 0.9 })
		assert.equal(clamped.nextState.combatGauge, stats.gaugeMax)

		local crit = hit(state, { critRoll = 0 })
		local critExpected = DamageRules.calculateHit({
			baseAttack = stats.baseDamage,
			motionValue = move.motionValue,
			idlePowerMultiplier = 1,
			isCritical = true,
		})
		assert.equal(crit.isCritical, true)
		assert.equal(crit.damage, critExpected.damage)
		assert.equal(crit.stunDamage, move.stunDamage)
		assert.truthy(crit.knockdownDamage > 0)

		local whiff = hit(state, { targetHasIFrame = true, critRoll = 0, masteryPoints = 50 })
		assert.equal(whiff.accepted, true)
		assert.equal(whiff.evaded, true)
		assert.equal(whiff.damage, 0)
		assert.equal(whiff.isCritical, false)
		assert.equal(whiff.stunDamage, 0)
		assert.equal(whiff.knockdownDamage, 0)
		assert.equal(whiff.nextState.combatGauge, state.combatGauge)

		local specialState = {
			weaponType = "Greatsword" :: "Greatsword",
			combatGauge = 100,
			lastMoveAt = 1,
			dodgeCooldownEnd = 2,
			skill1CooldownEnd = 3,
			skill2CooldownEnd = 4,
		}
		local special = hit(specialState, { moveSlot = "Special", critRoll = 0.9 })
		assert.truthy(special.accepted)
		assert.equal(special.nextState.combatGauge, 0)
		assert.equal(specialState.combatGauge, 100)
	end)

	t.test("never mutates the input combatant state", function()
		local state = {
			weaponType = "DualBlades" :: "DualBlades",
			combatGauge = 25,
			lastMoveAt = 3,
			dodgeCooldownEnd = 4,
			skill1CooldownEnd = 5,
			skill2CooldownEnd = 6,
		}
		local before = snapshot(state)
		local result = hit(state, { masteryPoints = 8, critRoll = 0.2 })
		assert.truthy(result.accepted)
		assert.truthy(result.nextState ~= state)
		assert.truthy(result.nextState.combatGauge ~= state.combatGauge)
		assertUntouched(state, before)

		local rejected = hit(state, { targetPos = { x = 0, z = 0 / 0 } })
		assert.equal(rejected.reason, "BadPosition")
		assert.truthy(rejected.nextState ~= state)
		assertUntouched(state, before)
	end)

	t.test("switches weapons immutably and resets gauge only when the archetype changes", function()
		local state = {
			weaponType = "Greatsword" :: "Greatsword",
			combatGauge = 40,
			lastMoveAt = 5,
			dodgeCooldownEnd = 1,
			skill1CooldownEnd = 2,
			skill2CooldownEnd = 3,
		}
		local before = snapshot(state)
		local ok, swapped = CombatSessionDomain.switchWeapon(state, "Hammer")
		assert.truthy(ok)
		assert.equal(type(swapped), "table")
		if type(swapped) == "table" then
			assert.equal(swapped.weaponType, "Hammer")
			assert.equal(swapped.combatGauge, 0)
			assert.equal(swapped.skill1CooldownEnd, 2)
			assert.truthy(swapped ~= state)
		end
		assertUntouched(state, before)

		local sameOk, same = CombatSessionDomain.switchWeapon(state, "Greatsword")
		assert.truthy(sameOk)
		if type(same) == "table" then
			assert.equal(same.combatGauge, 40)
			assert.truthy(same ~= state)
		end
		assertUntouched(state, before)

		local badOk, reason = CombatSessionDomain.switchWeapon(state, "Bow")
		assert.falsy(badOk)
		assert.equal(reason, "InvalidWeapon")
		assertUntouched(state, before)

		local created = CombatSessionDomain.createState(nil)
		assert.equal(created.weaponType, "Greatsword")
		assert.equal(created.combatGauge, 0)
	end)

	t.test("keeps legacy hit math and reports part-break damage without equipment stats", function()
		local state = CombatSessionDomain.createState("Greatsword")
		local stats = data.weaponsByType.Greatsword
		local config = data.configsByType.Greatsword
		local move = config.moves.Normal1
		local skill = config.moves.Skill1
		local legacy = hit(state, { masteryPoints = 40, critRoll = 0.9, now = 12 })
		local explicitNil = hit(state, { masteryPoints = 40, critRoll = 0.9, now = 12, equipmentStats = nil })
		local expected = DamageRules.calculateHit({
			baseAttack = stats.baseDamage,
			motionValue = move.motionValue,
			idlePowerMultiplier = 1,
			isCritical = false,
		})
		assert.equal(legacy.damage, expected.damage)
		assert.equal(legacy.isCritical, false)
		assert.equal(legacy.stunDamage, move.stunDamage)
		assert.equal(legacy.knockdownDamage, move.knockdownDamage)
		assert.equal(legacy.partBreakDamage, legacy.damage * move.partBreakMult)
		assert.equal(legacy.nextState.combatGauge, move.gaugeDelta * config.modifiers.gaugeGainMult)
		assert.equal(explicitNil.damage, legacy.damage)
		assert.equal(explicitNil.isCritical, legacy.isCritical)
		assert.equal(explicitNil.stunDamage, legacy.stunDamage)
		assert.equal(explicitNil.knockdownDamage, legacy.knockdownDamage)
		assert.equal(explicitNil.partBreakDamage, legacy.partBreakDamage)
		assert.equal(explicitNil.nextState.combatGauge, legacy.nextState.combatGauge)
		local skilled = hit(state, { moveSlot = "Skill1", now = 8, critRoll = 0.9 })
		assert.equal(skilled.nextState.skill1CooldownEnd, 8 + math.max(0, skill.cooldownSec))
		assert.equal(skilled.partBreakDamage, skilled.damage * skill.partBreakMult)
	end)

	t.test("does not apply mastery twice when equipment stats already include it", function()
		local state = CombatSessionDomain.createState("Greatsword")
		local move = data.configsByType.Greatsword.moves.Normal1
		local result = hit(state, {
			masteryPoints = 500,
			critRoll = 0,
			equipmentStats = {
				totalDamage = 120,
				criRate = 0,
				useStarterWeaponFloor = false,
			},
		})
		local expected = DamageRules.calculateHit({
			baseAttack = 120,
			motionValue = move.motionValue,
			idlePowerMultiplier = 1,
			isCritical = false,
		})
		local doubled = DamageRules.calculateHit({
			baseAttack = 120,
			motionValue = move.motionValue,
			idlePowerMultiplier = 1 + (500 * data.masteryDamagePctPerPoint / 100),
			isCritical = false,
		})
		assert.equal(result.isCritical, false)
		assert.equal(result.damage, expected.damage)
		assert.truthy(result.damage ~= doubled.damage)
	end)

	t.test(
		"floors starter weapons at base damage without mastery multiplier and applies Lv.50/75 skill modifiers",
		function()
			local state = CombatSessionDomain.createState("Greatsword")
			local stats = data.weaponsByType.Greatsword
			local move = data.configsByType.Greatsword.moves.Normal1
			assert.equal(stats.baseDamage, 48)
			local floored = hit(state, {
				masteryPoints = 100,
				critRoll = 0.5,
				equipmentStats = {
					totalDamage = 15,
					criRate = 0.08,
					useStarterWeaponFloor = true,
				},
			})
			local floorExpected = DamageRules.calculateHit({
				baseAttack = stats.baseDamage,
				motionValue = move.motionValue,
				idlePowerMultiplier = 1,
				isCritical = false,
			})
			assert.equal(floored.isCritical, false)
			assert.equal(floored.damage, floorExpected.damage)
			local crafted = hit(state, {
				masteryPoints = 100,
				critRoll = 0.5,
				equipmentStats = {
					totalDamage = 200,
					criRate = 0.08,
					useStarterWeaponFloor = true,
				},
			})
			local craftedExpected = DamageRules.calculateHit({
				baseAttack = 200,
				motionValue = move.motionValue,
				idlePowerMultiplier = 1,
				isCritical = false,
			})
			assert.equal(crafted.damage, craftedExpected.damage)

			-- Verify Lv.50/75 Skill Tree combat modifiers: SpecialDamagePct, KnockdownPct, OverdriveDurationPct, BossDamagePct, CritDamageAdd
			local baseSpecial = hit({
				weaponType = "Greatsword" :: "Greatsword",
				combatGauge = 100,
				lastMoveAt = 0,
				dodgeCooldownEnd = 0,
				skill1CooldownEnd = 0,
				skill2CooldownEnd = 0,
				lastAttackSerial = 0,
				consumedHitTicks = {},
				fullChargeBuffUntil = 0,
				fullChargeBuffMult = 1,
				fullChargeBuffVfx = "",
				specialPaidSerial = -1,
			}, {
				moveSlot = "Special",
				critRoll = 0,
				targetIsBossOrElite = true,
				equipmentStats = {
					totalDamage = 100,
					criRate = 1,
					critDamageAdd = 0,
					specialDamagePct = 0,
					knockdownPct = 0,
					bossDamagePct = 0,
				},
			})
			local boostedSpecial = hit({
				weaponType = "Greatsword" :: "Greatsword",
				combatGauge = 100,
				lastMoveAt = 0,
				dodgeCooldownEnd = 0,
				skill1CooldownEnd = 0,
				skill2CooldownEnd = 0,
				lastAttackSerial = 0,
				consumedHitTicks = {},
				fullChargeBuffUntil = 0,
				fullChargeBuffMult = 1,
				fullChargeBuffVfx = "",
				specialPaidSerial = -1,
			}, {
				moveSlot = "Special",
				critRoll = 0,
				targetIsBossOrElite = true,
				equipmentStats = {
					totalDamage = 100,
					criRate = 1,
					critDamageAdd = 0.5,
					specialDamagePct = 0.4,
					knockdownPct = 0.5,
					bossDamagePct = 0.25,
				},
			})
			assert.truthy(boostedSpecial.damage > baseSpecial.damage * 2)
			assert.truthy(math.abs(boostedSpecial.knockdownDamage - baseSpecial.knockdownDamage * 1.5) < 1e-6)

			-- OverdriveDurationPct extends fullChargeBuffUntil on max charge
			local baseCharge = hit(state, {
				moveSlot = "Charge3",
				now = 10,
				critRoll = 0.9,
				equipmentStats = { totalDamage = 100, criRate = 0, overdriveDurationPct = 0 },
			})
			local extCharge = hit(state, {
				moveSlot = "Charge3",
				now = 10,
				critRoll = 0.9,
				equipmentStats = { totalDamage = 100, criRate = 0, overdriveDurationPct = 0.5 },
			})
			local baseDur = baseCharge.fullChargeBuffUntil - 10
			local extDur = extCharge.fullChargeBuffUntil - 10
			assert.truthy(baseDur > 0)
			assert.truthy(math.abs(extDur - baseDur * 1.5) < 1e-6)
		end
	)

	t.test("applies crit, stun, part-break, and gauge modifiers and zeroes iframe hits", function()
		local state = CombatSessionDomain.createState("Greatsword")
		local move = data.configsByType.Greatsword.moves.Normal1
		local result = hit(state, {
			masteryPoints = 0,
			critRoll = 0,
			equipmentStats = {
				totalDamage = 100,
				criRate = 1,
				critDamageAdd = 0.25,
				stunMult = 1.25,
				partBreakMult = 1.25,
				gaugeGainMult = 1.2,
				useStarterWeaponFloor = false,
			},
		})
		local expected = DamageRules.calculateHit({
			baseAttack = 100,
			motionValue = move.motionValue,
			idlePowerMultiplier = 1,
			isCritical = true,
			critMultiplier = 1.75,
		})
		assert.equal(result.isCritical, true)
		assert.equal(result.damage, expected.damage)
		assert.near(result.stunDamage, move.stunDamage * 1.25, 1e-6)
		assert.equal(result.knockdownDamage, move.knockdownDamage)
		assert.near(result.partBreakDamage, result.damage * move.partBreakMult * 1.25, 1e-6)
		assert.near(result.nextState.combatGauge, move.gaugeDelta * 1.2, 1e-6)
		local whiff = hit(state, {
			critRoll = 0,
			targetHasIFrame = true,
			equipmentStats = {
				totalDamage = 100,
				criRate = 1,
				critDamageAdd = 0.25,
				stunMult = 1.25,
				partBreakMult = 1.25,
				gaugeGainMult = 1.2,
			},
		})
		assert.equal(whiff.damage, 0)
		assert.equal(whiff.stunDamage, 0)
		assert.equal(whiff.knockdownDamage, 0)
		assert.equal(whiff.partBreakDamage, 0)
		assert.equal(whiff.nextState.combatGauge, state.combatGauge)
	end)

	t.test("sanitizes non-finite equipment stats into finite non-negative combat outputs", function()
		local state = CombatSessionDomain.createState("Greatsword")
		local move = data.configsByType.Greatsword.moves.Normal1
		local config = data.configsByType.Greatsword
		local nan = 0 / 0
		local function assertSane(value: number)
			assert.equal(value, value)
			assert.truthy(value >= 0)
			assert.truthy(value < math.huge)
		end
		local dirty = hit(state, {
			masteryPoints = 10,
			critRoll = 0,
			equipmentStats = {
				totalDamage = nan,
				criRate = math.huge,
				critDamageAdd = -4,
				stunMult = nan,
				partBreakMult = -math.huge,
				gaugeGainMult = -5,
				useStarterWeaponFloor = false,
			},
		})
		assert.equal(dirty.damage, 0)
		assert.equal(dirty.isCritical, false)
		assert.equal(dirty.stunDamage, move.stunDamage)
		assert.equal(dirty.partBreakDamage, 0)
		assert.near(dirty.nextState.combatGauge, move.gaugeDelta * config.modifiers.gaugeGainMult, 1e-6)
		assertSane(dirty.damage)
		assertSane(dirty.stunDamage)
		assertSane(dirty.knockdownDamage)
		assertSane(dirty.partBreakDamage)
		assertSane(dirty.nextState.combatGauge)
		local huge = hit(state, {
			critRoll = 0.9,
			equipmentStats = {
				totalDamage = math.huge,
				criRate = nan,
				stunMult = math.huge,
				partBreakMult = math.huge,
				gaugeGainMult = math.huge,
				useStarterWeaponFloor = false,
			},
		})
		assert.equal(huge.damage, 0)
		assert.equal(huge.stunDamage, move.stunDamage)
		assert.equal(huge.partBreakDamage, 0)
		assert.near(huge.nextState.combatGauge, move.gaugeDelta * config.modifiers.gaugeGainMult, 1e-6)
		assertSane(huge.nextState.combatGauge)
		local negative = hit(state, {
			critRoll = 0.5,
			equipmentStats = {
				totalDamage = -20,
				criRate = -1,
				useStarterWeaponFloor = false,
			},
		})
		assert.equal(negative.damage, 0)
		assert.equal(negative.isCritical, false)
		assertSane(negative.stunDamage)
		local floored = hit(state, {
			masteryPoints = 100,
			critRoll = 0.5,
			equipmentStats = {
				totalDamage = -50,
				criRate = 0,
				useStarterWeaponFloor = true,
			},
		})
		local floorExpected = DamageRules.calculateHit({
			baseAttack = data.weaponsByType.Greatsword.baseDamage,
			motionValue = move.motionValue,
			idlePowerMultiplier = 1,
			isCritical = false,
		})
		assert.equal(floored.damage, floorExpected.damage)
		assertSane(floored.damage)
	end)

	t.test("activates full-charge buff without self-multiply and applies 1.5x follow-up damage", function()
		local created = CombatSessionDomain.createState("Greatsword")
		assert.equal(created.fullChargeBuffUntil, 0)
		assert.equal(created.fullChargeBuffMult, 1)
		assert.equal(created.fullChargeBuffVfx, "")

		local stats = data.weaponsByType.Greatsword
		local baseline = hit(created, { moveSlot = "Normal1", now = 10, critRoll = 0.9 })
		local maxCharge = hit(created, { moveSlot = "Charge3", now = 10, critRoll = 0.9 })
		assert.truthy(maxCharge.accepted)
		assert.falsy(maxCharge.fullChargeBuffApplied)
		assert.truthy(maxCharge.fullChargeBuffTriggered)
		assert.equal(maxCharge.fullChargeBuffMult, stats.fullChargeBuffMult)
		assert.equal(maxCharge.fullChargeBuffUntil, 10 + stats.fullChargeBuffSec)
		assert.equal(maxCharge.fullChargeBuffVfx, stats.fullChargeBuffVfx)
		assert.falsy(maxCharge.isOverdriveFinish)
		local unbuffedCharge = DamageRules.calculateHit({
			baseAttack = stats.baseDamage,
			motionValue = data.configsByType.Greatsword.moves.Charge3.motionValue,
			idlePowerMultiplier = 1,
			isCritical = false,
		})
		assert.equal(maxCharge.damage, unbuffedCharge.damage)

		local follow = hit(maxCharge.nextState, { moveSlot = "Normal1", now = 11, critRoll = 0.9 })
		assert.truthy(follow.fullChargeBuffApplied)
		assert.falsy(follow.fullChargeBuffTriggered)
		assert.equal(follow.fullChargeBuffMult, 1.5)
		assert.near(follow.damage, baseline.damage * 1.5, 1e-6)
		assert.falsy(follow.isOverdriveFinish)

		local specialState = follow.nextState
		specialState = {
			weaponType = specialState.weaponType,
			combatGauge = 100,
			lastMoveAt = specialState.lastMoveAt,
			dodgeCooldownEnd = specialState.dodgeCooldownEnd,
			skill1CooldownEnd = specialState.skill1CooldownEnd,
			skill2CooldownEnd = specialState.skill2CooldownEnd,
			lastAttackSerial = specialState.lastAttackSerial,
			consumedHitTicks = specialState.consumedHitTicks,
			fullChargeBuffUntil = specialState.fullChargeBuffUntil,
			fullChargeBuffMult = specialState.fullChargeBuffMult,
			fullChargeBuffVfx = specialState.fullChargeBuffVfx,
		}
		local finish = hit(specialState, { moveSlot = "Special", now = 12, critRoll = 0.9 })
		assert.truthy(finish.accepted)
		assert.truthy(finish.fullChargeBuffApplied)
		assert.truthy(finish.isOverdriveFinish)

		local expired =
			hit(follow.nextState, { moveSlot = "Normal1", now = follow.fullChargeBuffUntil, critRoll = 0.9 })
		assert.falsy(expired.fullChargeBuffApplied)
		assert.equal(expired.fullChargeBuffMult, 1)
		assert.equal(expired.fullChargeBuffUntil, 0)
		assert.equal(expired.nextState.fullChargeBuffUntil, 0)
		assert.equal(expired.damage, baseline.damage)

		local refreshed = hit(maxCharge.nextState, { moveSlot = "Charge3", now = 12, critRoll = 0.9 })
		assert.truthy(refreshed.fullChargeBuffTriggered)
		assert.falsy(refreshed.fullChargeBuffApplied)
		assert.equal(refreshed.fullChargeBuffUntil, 12 + stats.fullChargeBuffSec)

		local evaded = hit(created, { moveSlot = "Charge3", now = 10, targetHasIFrame = true, critRoll = 0.9 })
		assert.truthy(evaded.accepted)
		assert.truthy(evaded.evaded)
		assert.falsy(evaded.fullChargeBuffTriggered)
		assert.equal(evaded.nextState.fullChargeBuffUntil, 0)

		local ok, swapped = CombatSessionDomain.switchWeapon(maxCharge.nextState, "Hammer")
		assert.truthy(ok)
		if type(swapped) == "table" then
			assert.equal(swapped.fullChargeBuffUntil, 0)
			assert.equal(swapped.fullChargeBuffMult, 1)
			assert.equal(swapped.fullChargeBuffVfx, "")
		end

		local cooling = CombatSessionDomain.createState("Greatsword")
		cooling.skill1CooldownEnd = 14
		cooling.skill2CooldownEnd = 13
		local reduced = CombatSessionDomain.applyFieldKillCooldownReduce(cooling, 10, 2, 0.5)
		assert.equal(cooling.skill1CooldownEnd, 14)
		assert.equal(reduced.skill1CooldownEnd, 13)
		assert.equal(reduced.skill2CooldownEnd, 12)
		local clamped = CombatSessionDomain.applyFieldKillCooldownReduce(cooling, 10, 20, 0.5)
		assert.equal(clamped.skill1CooldownEnd, 10)
		assert.equal(clamped.skill2CooldownEnd, 10)
		local ignored = CombatSessionDomain.applyFieldKillCooldownReduce(cooling, 10, 0 / 0, 0.5)
		assert.equal(ignored.skill1CooldownEnd, 14)
		assert.equal(CombatSessionDomain.applyFieldKillCooldownReduce(cooling, 10, -2, 0.5).skill2CooldownEnd, 13)
		assert.equal(CombatSessionDomain.applyFieldKillCooldownReduce(cooling, 10, 2, math.huge).skill1CooldownEnd, 14)
	end)

	t.test("charges Special on start, skips a second deduction, and keeps legacy on-hit spend", function()
		local created = CombatSessionDomain.createState("Greatsword")
		assert.equal(created.specialPaidSerial, -1)
		local specialMove = data.configsByType.Greatsword.moves.Special
		local cost = math.abs(specialMove.gaugeDelta)
		assert.equal(cost, 100)

		local charged = {
			weaponType = "Greatsword" :: "Greatsword",
			combatGauge = 100,
			lastMoveAt = 0,
			dodgeCooldownEnd = 0,
			skill1CooldownEnd = 0,
			skill2CooldownEnd = 0,
			lastAttackSerial = 0,
			consumedHitTicks = {},
			fullChargeBuffUntil = 0,
			fullChargeBuffMult = 1,
			fullChargeBuffVfx = "",
			specialPaidSerial = -1,
		}
		local started = CombatSessionDomain.startSpecial(charged, data, 7)
		assert.truthy(started.accepted)
		assert.equal(started.nextState.combatGauge, 0)
		assert.equal(started.nextState.specialPaidSerial, 7)
		assert.equal(charged.combatGauge, 100)
		assert.equal(charged.specialPaidSerial, -1)

		local repeated = CombatSessionDomain.startSpecial(started.nextState, data, 7)
		assert.truthy(repeated.accepted)
		assert.equal(repeated.nextState.combatGauge, 0)
		assert.equal(repeated.nextState.specialPaidSerial, 7)

		local dry = CombatSessionDomain.startSpecial(created, data, 3)
		assert.falsy(dry.accepted)
		assert.equal(dry.reason, "InsufficientGauge")
		assert.equal(dry.nextState.combatGauge, 0)
		assert.equal(dry.nextState.specialPaidSerial, -1)
		assert.equal(created.combatGauge, 0)

		local nan = 0 / 0
		assert.equal(CombatSessionDomain.startSpecial(charged, data, nan).reason, "InvalidHitTick")
		assert.equal(CombatSessionDomain.startSpecial(charged, data, math.huge).reason, "InvalidHitTick")
		assert.equal(CombatSessionDomain.startSpecial(charged, data, -math.huge).reason, "InvalidHitTick")
		assert.equal(charged.combatGauge, 100)

		local paidHit = hit(started.nextState, {
			moveSlot = "Special",
			attackSerial = 7,
			hitIndex = 1,
			critRoll = 0.9,
		})
		assert.truthy(paidHit.accepted)
		assert.equal(paidHit.nextState.combatGauge, 0)
		assert.equal(paidHit.nextState.specialPaidSerial, 7)

		local leftover = {
			weaponType = "Greatsword" :: "Greatsword",
			combatGauge = 40,
			lastMoveAt = 0,
			dodgeCooldownEnd = 0,
			skill1CooldownEnd = 0,
			skill2CooldownEnd = 0,
			lastAttackSerial = 0,
			consumedHitTicks = {},
			fullChargeBuffUntil = 0,
			fullChargeBuffMult = 1,
			fullChargeBuffVfx = "",
			specialPaidSerial = 11,
		}
		local paidWhileLow = hit(leftover, {
			moveSlot = "Special",
			attackSerial = 11,
			hitIndex = 1,
			critRoll = 0.9,
		})
		assert.truthy(paidWhileLow.accepted)
		assert.equal(paidWhileLow.nextState.combatGauge, 40)

		local otherSerial = hit(leftover, {
			moveSlot = "Special",
			attackSerial = 12,
			hitIndex = 1,
			critRoll = 0.9,
		})
		assert.falsy(otherSerial.accepted)
		assert.equal(otherSerial.reason, "InsufficientGauge")
		assert.equal(otherSerial.nextState.combatGauge, 40)

		local whiffed = CombatSessionDomain.startSpecial(charged, data, 21)
		assert.truthy(whiffed.accepted)
		assert.equal(whiffed.nextState.combatGauge, 0)
		assert.equal(whiffed.nextState.specialPaidSerial, 21)

		local firstGain = hit(CombatSessionDomain.createState("Greatsword"), {
			moveSlot = "Normal1",
			attackSerial = 4,
			hitIndex = 1,
			critRoll = 0.9,
		})
		assert.truthy(firstGain.accepted)
		local normal1 = data.configsByType.Greatsword.moves.Normal1
		assert.equal(firstGain.nextState.combatGauge, normal1.gaugeDelta)
		local laterTick = hit(firstGain.nextState, {
			moveSlot = "Skill2",
			attackSerial = 4,
			hitIndex = 2,
			critRoll = 0.9,
		})
		assert.truthy(laterTick.accepted)
		assert.equal(laterTick.nextState.combatGauge, firstGain.nextState.combatGauge)
		local evaded = hit(CombatSessionDomain.createState("Greatsword"), {
			moveSlot = "Normal1",
			attackSerial = 5,
			hitIndex = 1,
			targetHasIFrame = true,
			critRoll = 0.9,
		})
		assert.truthy(evaded.accepted)
		assert.truthy(evaded.evaded)
		assert.equal(evaded.nextState.combatGauge, 0)

		local legacyState = {
			weaponType = "Greatsword" :: "Greatsword",
			combatGauge = 100,
			lastMoveAt = 1,
			dodgeCooldownEnd = 2,
			skill1CooldownEnd = 3,
			skill2CooldownEnd = 4,
		}
		local legacy = hit(legacyState, { moveSlot = "Special", critRoll = 0.9 })
		assert.truthy(legacy.accepted)
		assert.equal(legacy.nextState.combatGauge, 0)
		assert.equal(legacyState.combatGauge, 100)

		local ok, swapped = CombatSessionDomain.switchWeapon(started.nextState, "Hammer")
		assert.truthy(ok)
		if type(swapped) == "table" then
			assert.equal(swapped.specialPaidSerial, -1)
			assert.equal(swapped.combatGauge, 0)
		end
		local sameOk, same = CombatSessionDomain.switchWeapon(started.nextState, "Greatsword")
		assert.truthy(sameOk)
		if type(same) == "table" then
			assert.equal(same.specialPaidSerial, -1)
		end
	end)

	t.test("computes Special lifesteal from dealt damage and ignores other slots", function()
		assert.equal(CombatSessionDomain.computeSpecialLifesteal("Special", 100, 0.1, false), 10)
		assert.equal(CombatSessionDomain.computeSpecialLifesteal("Special", 100, 0.1, true), 0)
		assert.equal(CombatSessionDomain.computeSpecialLifesteal("Normal1", 100, 0.1, false), 0)
		assert.equal(CombatSessionDomain.computeSpecialLifesteal("Special", 100, 0, false), 0)
		assert.equal(CombatSessionDomain.computeSpecialLifesteal("Special", 0, 0.1, false), 0)
		assert.equal(CombatSessionDomain.computeSpecialLifesteal("Special", 100, 0 / 0, false), 0)
		assert.equal(CombatSessionDomain.computeSpecialLifesteal("Special", 0 / 0, 0.1, false), 0)
		assert.equal(CombatSessionDomain.computeSpecialLifesteal("Special", 100, 1.5, false), 100)

		local charged = {
			weaponType = "Greatsword" :: "Greatsword",
			combatGauge = 100,
			lastMoveAt = 0,
			dodgeCooldownEnd = 0,
			skill1CooldownEnd = 0,
			skill2CooldownEnd = 0,
		}
		local special = hit(charged, { moveSlot = "Special", critRoll = 0.9 })
		assert.truthy(special.accepted)
		assert.near(
			special.lifestealHeal,
			CombatSessionDomain.computeSpecialLifesteal("Special", special.damage, 0.1, special.evaded),
			1e-9
		)
		assert.truthy(special.lifestealHeal > 0)
		local normal = hit(CombatSessionDomain.createState("Greatsword"), { moveSlot = "Normal1", critRoll = 0.9 })
		assert.equal(normal.lifestealHeal, 0)
		local evaded = hit(charged, { moveSlot = "Special", targetHasIFrame = true, critRoll = 0.9 })
		assert.truthy(evaded.accepted)
		assert.equal(evaded.lifestealHeal, 0)
		local rejected = hit(CombatSessionDomain.createState("Greatsword"), { moveSlot = "Special" })
		assert.equal(rejected.lifestealHeal, 0)
	end)

	t.test("sums Special lifesteal from actual HP lost and ignores overkill", function()
		assert.equal(CombatSessionDomain.actualHpLost(300, 1000), 300)
		assert.equal(CombatSessionDomain.actualHpLost(1000, 300), 300)
		assert.equal(CombatSessionDomain.actualHpLost(0, 1000), 0)
		assert.equal(CombatSessionDomain.actualHpLost(300, 0), 0)
		assert.equal(CombatSessionDomain.actualHpLost(300, -10), 0)
		assert.equal(CombatSessionDomain.actualHpLost(0 / 0, 1000), 0)
		assert.equal(CombatSessionDomain.actualHpLost(300, 0 / 0), 0)
		assert.equal(CombatSessionDomain.sumActualHpLost({ 300, 400, 200 }), 900)
		assert.equal(CombatSessionDomain.sumActualHpLost({ 300, 0, -5, 0 / 0 }), 300)
		assert.equal(CombatSessionDomain.sumActualHpLost({}), 0)
		local summed = CombatSessionDomain.sumActualHpLost({
			CombatSessionDomain.actualHpLost(300, 1000),
			CombatSessionDomain.actualHpLost(400, 1000),
			CombatSessionDomain.actualHpLost(200, 1000),
		})
		assert.equal(summed, 900)
		assert.equal(CombatSessionDomain.computeSpecialLifesteal("Special", summed, 0.1, false), 90)

		local fresh = CombatSessionDomain.createState("Greatsword")
		local lockedSkill = hit(fresh, {
			moveSlot = "Skill1",
			equipmentStats = {
				totalDamage = 100,
				criRate = 0,
				skill1Unlocked = false,
			},
		})
		assert.falsy(lockedSkill.accepted)
		assert.equal(lockedSkill.reason, "SkillLocked")
		assert.equal(lockedSkill.nextState.skill1CooldownEnd, fresh.skill1CooldownEnd)
		local lockedSkill2 = hit(fresh, {
			moveSlot = "Skill2",
			equipmentStats = {
				totalDamage = 100,
				criRate = 0,
				skill2Unlocked = false,
			},
		})
		assert.equal(lockedSkill2.reason, "SkillLocked")
		assert.equal(lockedSkill2.nextState.skill2CooldownEnd, fresh.skill2CooldownEnd)

		local skillMove = data.configsByType.Greatsword.moves.Skill1
		local plainSkill = hit(fresh, {
			moveSlot = "Skill1",
			critRoll = 0.9,
			equipmentStats = {
				totalDamage = 100,
				criRate = 0,
				useStarterWeaponFloor = false,
				skill1Unlocked = true,
			},
		})
		local boostedSkill = hit(fresh, {
			moveSlot = "Skill1",
			critRoll = 0.9,
			equipmentStats = {
				totalDamage = 100,
				criRate = 0,
				useStarterWeaponFloor = false,
				skill1Unlocked = true,
				skill1DamageMult = 1.5,
			},
		})
		assert.truthy(plainSkill.accepted)
		assert.truthy(boostedSkill.accepted)
		assert.near(boostedSkill.damage, plainSkill.damage * 1.5, 1e-6)
		assert.near(boostedSkill.damage, 100 * skillMove.motionValue * 1.5, 1e-4)

		local skill2Move = data.configsByType.Greatsword.moves.Skill2
		local baseRange = skill2Move.hitboxRange
		local short = hit(fresh, {
			moveSlot = "Skill2",
			targetPos = { x = 0, z = baseRange + 0.2 },
			equipmentStats = {
				totalDamage = 100,
				criRate = 0,
				skill2Unlocked = true,
				skill2RangeMult = 1,
			},
		})
		assert.equal(short.reason, "OutOfRange")
		local reached = hit(fresh, {
			moveSlot = "Skill2",
			targetPos = { x = 0, z = baseRange * 1.2 },
			critRoll = 0.9,
			equipmentStats = {
				totalDamage = 100,
				criRate = 0,
				useStarterWeaponFloor = false,
				skill2Unlocked = true,
				skill2RangeMult = 1.2,
				skill2DamageMult = 1.5,
				stunMult = 1.25,
				partBreakMult = 1.25,
				skillStunMult = 1.4,
				skillPartBreakMult = 1.4,
			},
		})
		assert.truthy(reached.accepted, "expanded skill2 reach")
		local beyond = hit(fresh, {
			moveSlot = "Skill2",
			targetPos = { x = 0, z = baseRange * 1.2 + 0.05 },
			equipmentStats = {
				totalDamage = 100,
				criRate = 0,
				skill2Unlocked = true,
				skill2RangeMult = 1.2,
			},
		})
		assert.equal(beyond.reason, "OutOfRange")
		local plainSkill2 = hit(fresh, {
			moveSlot = "Skill2",
			critRoll = 0.9,
			equipmentStats = {
				totalDamage = 100,
				criRate = 0,
				useStarterWeaponFloor = false,
				skill2Unlocked = true,
				stunMult = 1.25,
				partBreakMult = 1.25,
			},
		})
		assert.near(reached.damage, plainSkill2.damage * 1.5, 1e-4)
		assert.near(reached.stunDamage, skill2Move.stunDamage * 1.25 * 1.4, 1e-4)
		assert.near(reached.partBreakDamage, reached.damage * skill2Move.partBreakMult * 1.25 * 1.4, 1e-4)
		assert.near(plainSkill2.stunDamage, skill2Move.stunDamage * 1.25, 1e-4)
		assert.equal(
			CombatSessionDomain.computeSpecialLifesteal(
				"Special",
				CombatSessionDomain.actualHpLost(300, 1000),
				0.1,
				false
			),
			30
		)
	end)

	t.test("mitigates incoming damage with defense K=250 and spends overheal shield", function()
		local open = CombatSessionDomain.resolvePlayerIncomingDamage(1000, 250, nil, nil, 1)
		assert.equal(open.mitigatedDamage, 500)
		assert.equal(open.hpDamage, 500)
		assert.equal(open.shieldAbsorbed, 0)
		assert.equal(open.nextShield, nil)

		local shield = { amount = 200, expiresAt = 10 }
		local partial = CombatSessionDomain.resolvePlayerIncomingDamage(1000, 250, 250, shield, 1)
		assert.equal(partial.mitigatedDamage, 500)
		assert.equal(partial.shieldAbsorbed, 200)
		assert.equal(partial.hpDamage, 300)
		assert.equal(partial.nextShield, nil)
		assert.equal(shield.amount, 200)

		local thick = { amount = 800, expiresAt = 9 }
		local blocked = CombatSessionDomain.resolvePlayerIncomingDamage(1000, 250, 250, thick, 1)
		assert.equal(blocked.shieldAbsorbed, 500)
		assert.equal(blocked.hpDamage, 0)
		assert.equal(blocked.nextShield.amount, 300)
		assert.equal(blocked.nextShield.expiresAt, 9)

		local expired =
			CombatSessionDomain.resolvePlayerIncomingDamage(1000, 0, 250, { amount = 400, expiresAt = 8 }, 8)
		assert.equal(expired.hpDamage, 1000)
		assert.equal(expired.shieldAbsorbed, 0)
		assert.equal(expired.nextShield, nil)

		local kept = CombatSessionDomain.resolvePlayerIncomingDamage(0, 250, 250, thick, 1)
		assert.equal(kept.hpDamage, 0)
		assert.equal(kept.mitigatedDamage, 0)
		assert.equal(kept.nextShield.amount, 800)
		assert.equal(kept.nextShield.expiresAt, 9)
		local ignored = CombatSessionDomain.resolvePlayerIncomingDamage(0 / 0, 10, 250, nil, 1)
		assert.equal(ignored.hpDamage, 0)
	end)

	t.test("adds 10 percent focus damage on max charge and overdrive hits only", function()
		local plainStats = {
			totalDamage = 200,
			criRate = 0,
			useStarterWeaponFloor = false,
			focusMaxPerkActive = false,
		}
		local perkStats = {
			totalDamage = 200,
			criRate = 0,
			useStarterWeaponFloor = false,
			focusMaxPerkActive = true,
		}
		local state = CombatSessionDomain.createState("Greatsword")
		local normal = hit(state, { moveSlot = "Normal1", critRoll = 0.9, equipmentStats = plainStats })
		local normalPerk = hit(state, { moveSlot = "Normal1", critRoll = 0.9, equipmentStats = perkStats })
		assert.falsy(normal.fullChargeBuffApplied)
		assert.equal(normalPerk.damage, normal.damage)
		assert.equal(normalPerk.partBreakDamage, normal.partBreakDamage)

		local charged = hit(state, { moveSlot = "Charge3", now = 10, critRoll = 0.9, equipmentStats = plainStats })
		local chargedPerk = hit(state, { moveSlot = "Charge3", now = 10, critRoll = 0.9, equipmentStats = perkStats })
		assert.equal(chargedPerk.damage, math.floor(charged.damage * 1.1 + 0.5))
		assert.equal(chargedPerk.partBreakDamage, math.floor(charged.partBreakDamage * 1.1 + 0.5))

		local follow =
			hit(charged.nextState, { moveSlot = "Normal1", now = 11, critRoll = 0.9, equipmentStats = plainStats })
		local followPerk =
			hit(charged.nextState, { moveSlot = "Normal1", now = 11, critRoll = 0.9, equipmentStats = perkStats })
		assert.truthy(follow.fullChargeBuffApplied)
		assert.equal(followPerk.damage, math.floor(follow.damage * 1.1 + 0.5))
		assert.equal(followPerk.partBreakDamage, math.floor(follow.partBreakDamage * 1.1 + 0.5))
	end)

	t.test("regenerates 2 energy per second only while the max perk is in combat", function()
		local state = CombatSessionDomain.createState("Greatsword")
		state.combatGauge = 10
		local stepped = CombatSessionDomain.stepEnergyRegen(state, 100, true, true, 0.5)
		assert.equal(stepped.combatGauge, 11)
		assert.equal(state.combatGauge, 10)
		local capped = CombatSessionDomain.stepEnergyRegen(stepped, 100, true, true, 100)
		assert.equal(capped.combatGauge, 100)
		local idle = CombatSessionDomain.stepEnergyRegen(state, 100, true, false, 1)
		assert.equal(idle.combatGauge, 10)
		local locked = CombatSessionDomain.stepEnergyRegen(state, 100, false, true, 1)
		assert.equal(locked.combatGauge, 10)
		local paused = CombatSessionDomain.stepEnergyRegen(state, 100, true, true, 0)
		assert.equal(paused.combatGauge, 10)
	end)

	t.test("scales special healing and grants a capped 8 second overheal shield", function()
		local scaled =
			CombatSessionDomain.computeSpecialHealAndShield(1000, 0.1, false, 500, 1000, 0.3, 1, 1.2, false, nil, 4)
		assert.near(scaled.hpHealed, 120, 1e-6)
		assert.equal(scaled.shieldGranted, 0)
		assert.equal(scaled.nextShield, nil)

		local over =
			CombatSessionDomain.computeSpecialHealAndShield(1000, 0.1, false, 950, 1000, 0.3, 1, 1.6, true, nil, 4)
		assert.near(over.hpHealed, 50, 1e-6)
		assert.near(over.shieldGranted, 55, 1e-6)
		assert.near(over.nextShield.amount, 55, 1e-6)
		assert.equal(over.nextShield.expiresAt, 12)

		local existing = { amount = 200, expiresAt = 20 }
		local stacked =
			CombatSessionDomain.computeSpecialHealAndShield(1000, 0.1, false, 950, 1000, 0.3, 1, 1.6, true, existing, 4)
		assert.near(stacked.shieldGranted, 50, 1e-6)
		assert.near(stacked.nextShield.amount, 250, 1e-6)
		assert.equal(stacked.nextShield.expiresAt, 12)
		assert.equal(existing.amount, 200)

		local flooded =
			CombatSessionDomain.computeSpecialHealAndShield(100000, 1, false, 1000, 1000, 1, 1, 1.6, true, nil, 2)
		assert.equal(flooded.hpHealed, 0)
		assert.near(flooded.nextShield.amount, 250, 1e-6)
		assert.equal(flooded.nextShield.expiresAt, 10)
	end)

	t.test("starts a free special at zero gauge and resolves the paid hit", function()
		local broke = CombatSessionDomain.createState("Greatsword")
		local denied = CombatSessionDomain.startSpecial(broke, data, 4, false)
		assert.falsy(denied.accepted)
		assert.equal(denied.reason, "InsufficientGauge")

		local started = CombatSessionDomain.startSpecial(broke, data, 4, true)
		assert.truthy(started.accepted)
		assert.equal(started.nextState.combatGauge, 0)
		assert.equal(started.nextState.specialPaidSerial, 4)
		assert.equal(broke.combatGauge, 0)

		local paid = hit(started.nextState, {
			moveSlot = "Special",
			attackSerial = 4,
			hitIndex = 1,
			critRoll = 0.9,
		})
		assert.truthy(paid.accepted)
		assert.equal(paid.nextState.combatGauge, 0)
		assert.equal(paid.nextState.specialPaidSerial, 4)
	end)
end
