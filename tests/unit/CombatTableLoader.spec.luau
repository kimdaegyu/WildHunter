--!strict

local fs = require("@lune/fs")
local CombatTableLoader = require("../../src/ReplicatedStorage/Shared/Config/CombatTableLoader")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local WEAPON_TYPES = { "Greatsword", "Hammer", "DualBlades", "Staff" }
local MOVE_SLOTS = { "Normal1", "Normal2", "Normal3", "Charge1", "Charge2", "Special", "Skill1", "Skill2" }

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadTables()
	return {
		consts = readRows("ConstDataSheet.txt"),
		weapons = readRows("WeaponDataSheet.txt"),
		weaponMoves = readRows("WeaponMoveDataSheet.txt"),
	}
end

return function(t: any)
	local assert = t.assert

	t.test("builds a CombatConfig for every weapon with all 8 move slots from the real sheets", function()
		local data = CombatTableLoader.build(loadTables())
		assert.equal(data.masteryDamagePctPerPoint, 1)
		assert.equal(CombatTableLoader.reachFor("Staff"), 32)
		assert.equal(CombatTableLoader.reachFor("Greatsword"), 14)

		for _, weaponType in WEAPON_TYPES do
			local stats = data.weaponsByType[weaponType]
			local config = data.configsByType[weaponType]
			assert.truthy(stats ~= nil, weaponType)
			assert.truthy(config ~= nil, weaponType)
			assert.equal(stats.weaponType, weaponType)
			assert.equal(config.weaponType, weaponType)
			assert.equal(config.gaugeMax, stats.gaugeMax)
			assert.truthy(stats.baseDamage > 0, weaponType)
			assert.truthy(stats.nameKey ~= "", weaponType)
			assert.equal(config.inputBufferWindowSec, 0.2)
			assert.equal(config.baseDodgeCooldownSec, 1.2)
			assert.equal(config.dodgeIFrameStartSec, 0.05)
			assert.equal(config.dodgeIFrameEndSec, 0.32)
			assert.equal(config.dodgeDurationSec, 0.45)
			assert.equal(config.dodgeMoveDist, 11)
			assert.equal(config.modifiers.attackSpeedMult, 1)
			assert.equal(config.modifiers.gaugeGainMult, 1)

			local count = 0
			for _, slot in MOVE_SLOTS do
				local move = config.moves[slot]
				assert.truthy(move ~= nil, weaponType .. " " .. slot)
				assert.equal(move.weaponType, weaponType)
				assert.equal(move.moveSlot, slot)
				assert.truthy(move.hitStartSec < move.hitEndSec, weaponType .. " " .. slot)
				assert.truthy(move.animClipName ~= "", weaponType .. " " .. slot)
				count += 1
			end
			local stored = 0
			for _ in config.moves do
				stored += 1
			end
			assert.equal(count, 8)
			assert.equal(stored, if weaponType == "Greatsword" then 9 else 8)
		end

		assert.equal(data.weaponsByType.Greatsword.baseDamage, 48)
		assert.equal(data.weaponsByType.Greatsword.nameKey, "Weapon.IronGreatsword.Name")
		assert.equal(data.configsByType.Greatsword.moves.Normal1.motionValue, 1.15)
		assert.equal(data.configsByType.Greatsword.moves.Normal1.animClipName, "Player_Greatsword_Attack_01")
		assert.equal(data.configsByType.Greatsword.moves.Special.gaugeDelta, -100)
		assert.equal(data.weaponsByType.Staff.baseCriRate, 0.1)
		assert.equal(data.configsByType.DualBlades.moves.Skill1.cooldownSec, 5)
	end)

	t.test("parses Greatsword Charge3, drops Tackle, and loads Special LifestealPct", function()
		local data = CombatTableLoader.build(loadTables())
		local moves = data.configsByType.Greatsword.moves
		local charge3 = moves.Charge3
		assert.truthy(charge3 ~= nil)
		assert.equal(charge3.chargeSec, 2.05)
		assert.equal(charge3.chargeLevel, 3)
		assert.equal(charge3.overchargeSec, 0.45)
		assert.equal(charge3.overchargeMult, 0.8)
		assert.equal(charge3.hitCount, 2)
		assert.equal(charge3.impactType, "Launch")
		assert.equal(charge3.cameraShakePreset, "Ultra")
		assert.equal(charge3.launchHeight, 5)

		assert.equal(moves.Tackle, nil)
		assert.equal(moves.Normal1.cancelToSlots[1], "Dodge")
		assert.equal(moves.Normal1.cancelToSlots[2], nil)
		assert.equal(data.configsByType.Hammer.moves.Normal1.cancelToSlots[2], nil)
		assert.equal(moves.Special.lifestealPct, 0.1)
		assert.equal(moves.Normal1.lifestealPct, 0)
		assert.equal(data.lifestealMaxHealPctOfMaxHp, 0.3)
		for _, weaponType in WEAPON_TYPES do
			assert.equal(data.configsByType[weaponType].moves.Special.lifestealPct, 0.1, weaponType)
			for _, move in data.configsByType[weaponType].moves do
				assert.truthy(move.moveStartSec >= 0, weaponType)
				assert.truthy(move.moveStartSec < move.moveEndSec, weaponType)
				assert.truthy(move.moveEndSec <= move.hitEndSec, weaponType)
				for _, cancel in move.cancelToSlots do
					assert.truthy(cancel ~= "Tackle", weaponType .. " " .. move.moveSlot)
				end
			end
		end
	end)

	t.test("legacy rows without MHW columns fall back to DATA_SCHEMA defaults", function()
		local tables = loadTables()
		local legacyMoves = {}
		for _, row in tables.weaponMoves do
			if row.WeaponType == "Hammer" and row.MoveSlot == "Normal1" then
				legacyMoves[1] = {
					Id = row.Id,
					WeaponType = row.WeaponType,
					MoveSlot = row.MoveSlot,
					MotionValue = row.MotionValue,
					StunDamage = row.StunDamage,
					KnockdownDamage = row.KnockdownDamage,
					PartBreakMult = row.PartBreakMult,
					GaugeDelta = row.GaugeDelta,
					ChargeSec = row.ChargeSec,
					CooldownSec = row.CooldownSec,
					AttackMoveDist = row.AttackMoveDist,
					HitStartSec = row.HitStartSec,
					HitEndSec = row.HitEndSec,
					ComboWindowSec = row.ComboWindowSec,
					DodgeCancelSec = row.DodgeCancelSec,
					RecoveryEndSec = row.RecoveryEndSec,
					AnimClipName = row.AnimClipName,
				}
			end
		end
		tables.weaponMoves = legacyMoves
		local move = CombatTableLoader.build(tables).configsByType.Hammer.moves.Normal1
		assert.truthy(move ~= nil)
		assert.equal(move.chargeLevel, 0)
		assert.equal(move.overchargeSec, 0)
		assert.equal(move.overchargeMult, 1)
		assert.equal(move.moveStartSec, 0)
		assert.equal(move.moveEndSec, move.hitEndSec)
		assert.equal(move.hitboxShape, "Arc")
		assert.equal(move.hitboxRange, 10)
		assert.equal(move.hitboxWidthDeg, 90)
		assert.equal(move.hitCount, 1)
		assert.equal(move.superArmorEndSec, 0)
		assert.equal(move.superArmorDmgMult, 1)
		assert.equal(move.hitstopSec, 0.03)
		assert.equal(move.cameraShakePreset, "Light")
		assert.equal(move.impactType, "Light")
		assert.equal(move.knockbackDist, 0)
		assert.equal(move.launchHeight, 0)
		assert.equal(#move.cancelToSlots, 1)
		assert.equal(move.cancelToSlots[1], "Dodge")
		assert.equal(move.lifestealPct, 0)
	end)

	t.test("uses M2 defaults when optional combat consts are omitted", function()
		local tables = loadTables()
		tables.consts = {}
		local data = CombatTableLoader.build(tables)
		local config = data.configsByType.Hammer
		assert.equal(data.masteryDamagePctPerPoint, 1)
		assert.equal(config.inputBufferWindowSec, 0.2)
		assert.equal(config.baseDodgeCooldownSec, 1.2)
		assert.equal(config.dodgeIFrameStartSec, 0.05)
		assert.equal(config.dodgeIFrameEndSec, 0.32)
		assert.equal(config.dodgeDurationSec, 0.45)
		assert.equal(config.dodgeMoveDist, 11)
		assert.equal(data.lifestealMaxHealPctOfMaxHp, 0.3)
	end)

	t.test("cleaveSpecFor returns weapon reach, finisher arcs, and a safe fallback", function()
		local greatsword = CombatTableLoader.cleaveSpecFor("Greatsword", "Normal1")
		assert.equal(greatsword.range, 14)
		assert.equal(greatsword.halfAngleDeg, 75)
		assert.equal(greatsword.maxTargets, 8)
		assert.equal(CombatTableLoader.cleaveSpecFor("Greatsword", "Special").halfAngleDeg, 180)
		assert.equal(CombatTableLoader.cleaveSpecFor("Greatsword", "Skill2").halfAngleDeg, 180)

		local hammer = CombatTableLoader.cleaveSpecFor("Hammer", "Normal2")
		assert.equal(hammer.range, 13)
		assert.equal(hammer.halfAngleDeg, 70)
		assert.truthy(hammer.maxTargets > 0)
		assert.equal(CombatTableLoader.cleaveSpecFor("Hammer", "Special").halfAngleDeg, 180)
		assert.equal(CombatTableLoader.cleaveSpecFor("Hammer", "Charge2").halfAngleDeg, 180)
		assert.equal(CombatTableLoader.cleaveSpecFor("Hammer", "Skill2").halfAngleDeg, 180)

		local blades = CombatTableLoader.cleaveSpecFor("DualBlades", "Normal3")
		assert.equal(blades.range, 11)
		assert.equal(blades.halfAngleDeg, 60)
		assert.truthy(blades.maxTargets > 0)
		assert.equal(CombatTableLoader.cleaveSpecFor("DualBlades", "Special").halfAngleDeg, 180)
		assert.equal(CombatTableLoader.cleaveSpecFor("DualBlades", "Skill1").halfAngleDeg, 180)

		local staff = CombatTableLoader.cleaveSpecFor("Staff", "Skill1")
		assert.equal(staff.range, CombatTableLoader.STAFF_REACH)
		assert.equal(staff.halfAngleDeg, 55)
		assert.truthy(staff.maxTargets > 0)
		assert.equal(CombatTableLoader.cleaveSpecFor("Staff", "Special").halfAngleDeg, 180)
		assert.equal(CombatTableLoader.cleaveSpecFor("Staff", "Skill2").range, 32)
		assert.equal(CombatTableLoader.cleaveSpecFor("Staff", "Skill2").halfAngleDeg, 180)

		local unknown = CombatTableLoader.cleaveSpecFor("Polearm" :: any, "Normal1")
		assert.equal(unknown.range, CombatTableLoader.MELEE_REACH)
		assert.equal(unknown.halfAngleDeg, 70)
		assert.equal(unknown.maxTargets, 8)
	end)

	t.test("loads full-charge buff columns, field consts, and wide cleave caps", function()
		local data = CombatTableLoader.build(loadTables())
		assert.equal(data.fieldKillSkillCooldownReduceSec, 0.5)
		assert.equal(data.fieldMobHitstopSec, 0.025)
		assert.equal(data.fieldCleaveMaxTargetsWide, 16)

		assert.equal(data.weaponsByType.Greatsword.fullChargeBuffMult, 1.5)
		assert.equal(data.weaponsByType.Greatsword.fullChargeBuffSec, 4.5)
		assert.equal(data.weaponsByType.Greatsword.fullChargeBuffVfx, "VFX_Buff_Overdrive_Greatsword")
		assert.equal(data.weaponsByType.Hammer.fullChargeBuffMult, 1.45)
		assert.equal(data.weaponsByType.DualBlades.fullChargeBuffMult, 1.4)
		assert.equal(data.weaponsByType.Staff.fullChargeBuffVfx, "VFX_Buff_Overdrive_Staff")

		assert.equal(CombatTableLoader.cleaveSpecFor("Greatsword", "Normal1").maxTargets, 8)
		assert.equal(CombatTableLoader.cleaveSpecFor("Greatsword", "Special").maxTargets, 16)
		assert.equal(CombatTableLoader.cleaveSpecFor("Greatsword", "Skill2").maxTargets, 16)
		assert.equal(CombatTableLoader.cleaveSpecFor("Hammer", "Charge2").maxTargets, 16)
		assert.equal(CombatTableLoader.cleaveSpecFor("Hammer", "Skill2").maxTargets, 16)
		assert.equal(CombatTableLoader.cleaveSpecFor("DualBlades", "Skill1").maxTargets, 16)
		assert.equal(CombatTableLoader.cleaveSpecFor("Staff", "Skill2").maxTargets, 16)
		assert.equal(CombatTableLoader.cleaveSpecFor("Staff", "Normal1").maxTargets, 8)
		assert.equal(
			CombatTableLoader.cleaveSpecFor("Greatsword", "Special", data.fieldCleaveMaxTargetsWide).maxTargets,
			16
		)
		assert.equal(CombatTableLoader.cleaveSpecFor("Greatsword", "Special", 20).maxTargets, 20)
		assert.equal(CombatTableLoader.cleaveSpecFor("Greatsword", "Special", 4).maxTargets, 8)
		assert.equal(CombatTableLoader.cleaveSpecFor("Greatsword", "Normal1", 20).maxTargets, 8)

		local tables = loadTables()
		tables.consts = {}
		local legacyWeapons = {}
		for _, row in tables.weapons do
			if row.WeaponType == "Hammer" then
				legacyWeapons[1] = {
					Id = row.Id,
					WeaponType = row.WeaponType,
					NameKey = row.NameKey,
					BaseDamage = row.BaseDamage,
					BaseCriRate = row.BaseCriRate,
					GaugeMax = row.GaugeMax,
				}
			end
		end
		tables.weapons = legacyWeapons
		local legacy = CombatTableLoader.build(tables)
		assert.equal(legacy.fieldKillSkillCooldownReduceSec, 0.5)
		assert.equal(legacy.fieldMobHitstopSec, 0.025)
		assert.equal(legacy.fieldCleaveMaxTargetsWide, 16)
		assert.equal(legacy.weaponsByType.Hammer.fullChargeBuffMult, 1)
		assert.equal(legacy.weaponsByType.Hammer.fullChargeBuffSec, 0)
		assert.equal(legacy.weaponsByType.Hammer.fullChargeBuffVfx, "")
	end)
end
