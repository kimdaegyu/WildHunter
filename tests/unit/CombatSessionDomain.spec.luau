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

	t.test("scales damage with mastery, crits inside the rate, and iframes evade", function()
		local state = CombatSessionDomain.createState("Greatsword")
		local stats = data.weaponsByType.Greatsword
		local move = data.configsByType.Greatsword.moves.Normal1
		local plain = hit(state, { masteryPoints = 0, critRoll = 0.9 })
		local mastered = hit(state, { masteryPoints = 50, critRoll = 0.9 })
		local expected = DamageRules.calculateHit({
			baseAttack = stats.baseDamage,
			motionValue = move.motionValue,
			idlePowerMultiplier = 1 + (50 * data.masteryDamagePctPerPoint / 100),
			isCritical = false,
		})
		assert.equal(plain.isCritical, false)
		assert.truthy(mastered.damage > plain.damage)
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
		assert.truthy(crit.stunDamage > 0)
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
end
