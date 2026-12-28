--!strict
-- Repo-root relative sheet paths. scripts/run-tests.luau is launched from the repository root.

local fs = require("@lune/fs")
local CombatActionFSM = require("../../src/ReplicatedStorage/Shared/Rules/CombatActionFSM")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local SkillTreeRules = require("../../src/ReplicatedStorage/Shared/Rules/SkillTreeRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local MOVE_SLOTS = { "Normal1", "Normal2", "Normal3", "Charge1", "Charge2", "Special", "Skill1", "Skill2" }
local WEAPON_TYPES = { "Greatsword", "Hammer", "DualBlades", "Staff" }
local STAT_TYPES = {
	BaseDamagePct = true,
	BaseHPPct = true,
	Skill1MoveDistPct = true,
	Skill1CooldownReducePct = true,
	Skill1DamagePct = true,
	Skill2RangePct = true,
	Skill2CooldownReducePct = true,
	Skill2DamagePct = true,
	DodgeCooldownReducePct = true,
	PartBreakPct = true,
	StunPct = true,
	SpecialDamagePct = true,
	KnockdownPct = true,
	OverdriveDurationPct = true,
	BossDamagePct = true,
	CritDamageAdd = true,
}
local EQUIPMENT_STATS = {
	AttackPower = true,
	CritRate = true,
	Focus = true,
	MaxHP = true,
	Defense = true,
	MoveSpeed = true,
	EvadeDistance = true,
	EnergyGain = true,
	SkillHealBonus = true,
	EnclosureGoldRate = true,
	DummyMasteryRate = true,
}

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function numberField(row: { [string]: string }, key: string): number
	local value = tonumber(row[key])
	if value == nil then
		error("missing number " .. key .. "=" .. tostring(row[key]), 2)
	end
	return value
end

local function loadCombat()
	local weaponRows = readRows("WeaponDataSheet.txt")
	local moveRows = readRows("WeaponMoveDataSheet.txt")
	local skillRows = readRows("SkillTreeDataSheet.txt")
	local constRows = readRows("ConstDataSheet.txt")

	local weapons = {}
	for _, row in weaponRows do
		local weaponType = row.WeaponType
		weapons[weaponType] = {
			id = numberField(row, "Id"),
			weaponType = weaponType,
			gaugeMax = numberField(row, "GaugeMax"),
		}
	end

	local movesByWeapon = {}
	local moveIds = {}
	for _, row in moveRows do
		local id = numberField(row, "Id")
		local weaponType = row.WeaponType
		local slot = row.MoveSlot
		local move = {
			id = id,
			weaponType = weaponType,
			moveSlot = slot,
			motionValue = numberField(row, "MotionValue"),
			stunDamage = numberField(row, "StunDamage"),
			knockdownDamage = numberField(row, "KnockdownDamage"),
			partBreakMult = numberField(row, "PartBreakMult"),
			gaugeDelta = numberField(row, "GaugeDelta"),
			chargeSec = numberField(row, "ChargeSec"),
			cooldownSec = numberField(row, "CooldownSec"),
			attackMoveDist = numberField(row, "AttackMoveDist"),
			hitStartSec = numberField(row, "HitStartSec"),
			hitEndSec = numberField(row, "HitEndSec"),
			comboWindowSec = numberField(row, "ComboWindowSec"),
			dodgeCancelSec = numberField(row, "DodgeCancelSec"),
			recoveryEndSec = numberField(row, "RecoveryEndSec"),
			animClipName = row.AnimClipName,
		}
		if movesByWeapon[weaponType] == nil then
			movesByWeapon[weaponType] = {}
		end
		movesByWeapon[weaponType][slot] = move
		moveIds[id] = (moveIds[id] or 0) + 1
	end

	local nodes = {}
	for _, row in skillRows do
		local id = numberField(row, "Id")
		nodes[id] = {
			id = id,
			weaponType = row.WeaponType,
			statType = row.StatType,
			valuePerRank = numberField(row, "ValuePerRank"),
			maxRank = numberField(row, "MaxRank"),
			prereqNodeId = numberField(row, "PrereqNodeId"),
			unlockHunterLv = numberField(row, "UnlockHunterLv"),
			costType = row.CostType,
			baseCost = numberField(row, "BaseCost"),
			costGrowth = numberField(row, "CostGrowth"),
		}
	end

	local consts = {}
	for _, row in constRows do
		consts[row.Key] = row.Value
	end

	return {
		weaponRows = weaponRows,
		moveRows = moveRows,
		skillRows = skillRows,
		weapons = weapons,
		movesByWeapon = movesByWeapon,
		moveIds = moveIds,
		nodes = nodes,
		consts = consts,
	}
end

local function constNumber(consts: { [string]: string }, key: string): number
	local value = tonumber(consts[key])
	if value == nil then
		error("missing const " .. key, 2)
	end
	return value
end

local function pressDodge(config: any, facing: { x: number, z: number }): any
	return CombatActionFSM.submitInput(CombatActionFSM.createInitial(facing, 0), config, "Dodge", facing)
end

local function play(state: any, config: any, dt: number, slot: string): (any, any)
	local result = CombatActionFSM.step(state, config, dt)
	local nextState = result.state
	for _, eventName in result.events do
		if eventName == "HitStart" then
			nextState = CombatActionFSM.applyGaugeOnHit(nextState, config, slot)
		end
	end
	return nextState, result
end

return function(t: any)
	local assert = t.assert
	local data = loadCombat()

	t.test("loads four weapons, 33 moves, and M2 combat constants", function()
		assert.equal(#data.weaponRows, 4)
		assert.equal(#data.moveRows, 33)
		assert.equal(#data.skillRows, 18)
		for _, weaponType in WEAPON_TYPES do
			assert.truthy(data.weapons[weaponType] ~= nil, weaponType)
			local slots = data.movesByWeapon[weaponType]
			assert.truthy(slots ~= nil, weaponType)
			for _, slot in MOVE_SLOTS do
				local move = slots[slot]
				assert.truthy(move ~= nil, weaponType .. " " .. slot)
				assert.truthy(move.hitStartSec >= 0, slot)
				assert.truthy(move.hitStartSec < move.hitEndSec, weaponType .. " hit window " .. slot)
				assert.truthy(move.hitEndSec <= move.recoveryEndSec, weaponType .. " recovery " .. slot)
				assert.truthy(move.dodgeCancelSec <= move.recoveryEndSec, weaponType .. " dodge cancel " .. slot)
				assert.truthy(move.animClipName ~= nil and move.animClipName ~= "", weaponType .. " anim " .. slot)
			end
			assert.truthy(slots.Charge1.chargeSec > 0 and slots.Charge1.chargeSec < slots.Charge2.chargeSec)
			assert.truthy(slots.Normal1.comboWindowSec > 0 and slots.Normal2.comboWindowSec > 0)
			assert.equal(slots.Normal3.comboWindowSec, 0)
			assert.truthy(slots.Special.gaugeDelta < 0)
		end
		local seen = 0
		for id, count in data.moveIds do
			assert.equal(count, 1, "duplicate move id " .. tostring(id))
			seen += 1
		end
		assert.equal(seen, 33)
		local greatsword = data.movesByWeapon.Greatsword
		assert.truthy(greatsword.Charge3 ~= nil, "Greatsword Charge3 row")
		assert.equal(greatsword.Tackle, nil)
		assert.equal(greatsword.Charge3.id, 10109)
		assert.truthy(greatsword.Charge2.chargeSec < greatsword.Charge3.chargeSec)

		assert.equal(constNumber(data.consts, "InputBufferWindowSec"), 0.2)
		assert.equal(constNumber(data.consts, "SoftAimMaxAngleDeg"), 30)
		assert.equal(constNumber(data.consts, "SoftAimMaxDist"), 18)
		assert.equal(constNumber(data.consts, "BaseDodgeCooldownSec"), 1.2)
		assert.equal(constNumber(data.consts, "DodgeIFrameStartSec"), 0.05)
		assert.equal(constNumber(data.consts, "DodgeIFrameEndSec"), 0.32)
		assert.equal(constNumber(data.consts, "DodgeDurationSec"), 0.45)
		assert.equal(constNumber(data.consts, "DodgeMoveDist"), 15)

		local nodeCount = 0
		for _, node in data.nodes do
			nodeCount += 1
			assert.equal(node.weaponType, "All")
			assert.truthy(STAT_TYPES[node.statType] == true, node.statType)
			assert.equal(EQUIPMENT_STATS[node.statType], nil)
		end
		assert.equal(nodeCount, 18)
		local totalRanks = 0
		for _, node in data.nodes do
			assert.equal(node.maxRank, 10)
			assert.equal(node.prereqNodeId, 0)
			totalRanks += node.maxRank
		end
		assert.equal(totalRanks, 180)
		local low, lowReason =
			SkillTreeRules.canUpgrade({ hunterLevel = 4, skillPoints = 5, gold = 0, ranks = {} }, data.nodes, 4)
		assert.falsy(low)
		assert.equal(lowReason, "HunterLevelTooLow")
		local bought, ranked =
			SkillTreeRules.upgrade({ hunterLevel = 5, skillPoints = 5, gold = 0, ranks = {} }, data.nodes, 4)
		assert.truthy(bought)
		local at4 = SkillTreeRules.computeModifiers({}, data.nodes, "Greatsword", 4)
		local at5 = SkillTreeRules.computeModifiers({}, data.nodes, "Greatsword", 5)
		local at9 = SkillTreeRules.computeModifiers({}, data.nodes, "Staff", 9)
		local at10 = SkillTreeRules.computeModifiers(ranked.ranks, data.nodes, "Greatsword", 10)
		assert.equal(at4.skill1Unlocked, false)
		assert.equal(at4.skill2Unlocked, false)
		assert.equal(at5.skill1Unlocked, true)
		assert.equal(at5.skill2Unlocked, false)
		assert.equal(at9.skill2Unlocked, false)
		assert.equal(at10.skill1Unlocked, true)
		assert.equal(at10.skill2Unlocked, true)
		assert.equal(at10.attackSpeedMult, 1)
		assert.equal(at10.magicFindBonus, 0)
		assert.equal(at10.criRateAdd, 0)
		local maxed = {}
		for id, node in data.nodes do
			maxed[id] = node.maxRank
		end
		local full = SkillTreeRules.computeModifiers(maxed, data.nodes, "DualBlades", 99)
		assert.equal(full.attackSpeedMult, 1)
		assert.equal(full.chargeTimeMult, 1)
		assert.near(full.damageMult, 1.35, 1e-9)
		assert.near(full.hpMult, 1.35, 1e-9)
		assert.near(full.baseDamagePct, 0.35, 1e-9)
		assert.near(full.baseHpPct, 0.35, 1e-9)
		assert.equal(full.criRateAdd, 0)
		assert.equal(full.gaugeGainMult, 1)
		assert.equal(full.magicFindBonus, 0)
		assert.truthy(full.skill1CooldownMult >= 0.65)
		assert.truthy(full.skill1MoveDistMult <= 1.35)
		assert.truthy(full.skill2RangeMult <= 1.30)
		assert.equal(full.skill1Unlocked, true)
		assert.equal(full.skill2Unlocked, true)
	end)

	t.test("simulates combo, charge, and special rotations for every weapon", function()
		local facing = { x = 0, z = 1 }
		local stunByWeapon = {}
		local chargeMotion = {}
		local comboTime = {}

		for _, weaponType in WEAPON_TYPES do
			local weapon = data.weapons[weaponType]
			local moves = data.movesByWeapon[weaponType]
			local config = {
				weaponType = weaponType,
				gaugeMax = weapon.gaugeMax,
				moves = moves,
				modifiers = SkillTreeRules.computeModifiers({}, data.nodes, weaponType),
				inputBufferWindowSec = constNumber(data.consts, "InputBufferWindowSec"),
				baseDodgeCooldownSec = constNumber(data.consts, "BaseDodgeCooldownSec"),
				dodgeIFrameStartSec = constNumber(data.consts, "DodgeIFrameStartSec"),
				dodgeIFrameEndSec = constNumber(data.consts, "DodgeIFrameEndSec"),
				dodgeDurationSec = constNumber(data.consts, "DodgeDurationSec"),
				dodgeMoveDist = constNumber(data.consts, "DodgeMoveDist"),
			}

			if weaponType == "Greatsword" then
				local dodge = pressDodge(config, facing)
				local opened = CombatActionFSM.step(dodge, config, config.dodgeIFrameStartSec)
				assert.truthy(opened.state.hasIFrame, "dodge i-frames use ConstDataSheet")
				local closed = CombatActionFSM.step(dodge, config, config.dodgeIFrameEndSec)
				assert.falsy(closed.state.hasIFrame)
				assert.equal(closed.state.phase, "Dodging")
				local rolled = CombatActionFSM.step(dodge, config, config.dodgeDurationSec)
				assert.equal(rolled.state.phase, "Idle")
				assert.near(rolled.displacement.z, config.dodgeMoveDist, 1e-4)
			end

			local state = CombatActionFSM.createInitial(facing, 0)
			local stun = 0
			local function swing(slot: string, dt: number): any
				local before = state.combatGauge
				local result
				state, result = play(state, config, dt, slot)
				if state.combatGauge > before then
					stun += moves[slot].stunDamage
				end
				return result
			end

			state = CombatActionFSM.submitInput(state, config, "NormalAttack", facing)
			local normal1 = swing("Normal1", moves.Normal1.comboWindowSec)
			assert.equal(state.activeMove, "Normal1")
			assert.near(normal1.displacement.z, moves.Normal1.attackMoveDist, 1e-4)
			state = CombatActionFSM.submitInput(state, config, "NormalAttack", facing)
			assert.equal(state.activeMove, "Normal2")
			local normal2 = swing("Normal2", moves.Normal2.comboWindowSec)
			assert.near(normal2.displacement.z, moves.Normal2.attackMoveDist, 1e-4)
			state = CombatActionFSM.submitInput(state, config, "NormalAttack", facing)
			assert.equal(state.activeMove, "Normal3")
			swing("Normal3", moves.Normal3.recoveryEndSec)
			assert.equal(state.phase, "Idle")
			local expectedCombo = moves.Normal1.comboWindowSec
				+ moves.Normal2.comboWindowSec
				+ moves.Normal3.recoveryEndSec
			assert.near(state.now, expectedCombo, 1e-4)
			comboTime[weaponType] = state.now

			state = CombatActionFSM.submitInput(state, config, "ChargeStart", facing)
			state = CombatActionFSM.step(state, config, moves.Charge2.chargeSec).state
			state = CombatActionFSM.submitInput(state, config, "ChargeRelease", facing)
			assert.equal(state.activeMove, "Charge2")
			local charged = swing("Charge2", moves.Charge2.recoveryEndSec)
			assert.equal(state.phase, "Idle")
			assert.near(charged.displacement.z, moves.Charge2.attackMoveDist, 1e-4)
			chargeMotion[weaponType] = moves.Charge2.motionValue
			stunByWeapon[weaponType] = moves.Normal1.stunDamage
				+ moves.Normal2.stunDamage
				+ moves.Normal3.stunDamage
				+ moves.Charge2.stunDamage
				+ moves.Special.stunDamage
			assert.equal(stun, stunByWeapon[weaponType] - moves.Special.stunDamage)

			local cost = math.abs(moves.Special.gaugeDelta)
			local safety = 0
			while state.combatGauge < cost and safety < 8 do
				safety += 1
				state = CombatActionFSM.submitInput(state, config, "NormalAttack", facing)
				swing("Normal1", moves.Normal1.recoveryEndSec)
				assert.equal(state.phase, "Idle")
			end
			assert.truthy(state.combatGauge >= cost, weaponType .. " gauge")
			local beforeSpecial = state.combatGauge
			state = CombatActionFSM.submitInput(state, config, "Special", facing)
			assert.equal(state.activeMove, "Special")
			assert.equal(state.combatGauge, beforeSpecial - cost)
			swing("Special", moves.Special.recoveryEndSec)
			assert.equal(state.phase, "Idle")
		end

		assert.truthy(stunByWeapon.Greatsword > 0)
		assert.truthy(stunByWeapon.DualBlades > 0)
		assert.truthy(stunByWeapon.Staff > 0)
		assert.truthy(stunByWeapon.Hammer > stunByWeapon.Greatsword)
		assert.truthy(stunByWeapon.Hammer > stunByWeapon.DualBlades)
		assert.truthy(stunByWeapon.Hammer > stunByWeapon.Staff)
		assert.truthy(chargeMotion.Greatsword > chargeMotion.Hammer)
		assert.truthy(chargeMotion.Greatsword > chargeMotion.DualBlades)
		assert.truthy(chargeMotion.Greatsword > chargeMotion.Staff)
		assert.truthy(comboTime.DualBlades < comboTime.Greatsword)
		assert.truthy(comboTime.DualBlades < comboTime.Hammer)
		assert.truthy(comboTime.DualBlades < comboTime.Staff)
	end)
end
