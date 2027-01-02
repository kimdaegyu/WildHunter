--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local PrefabContractRules = require("../../src/ReplicatedStorage/Shared/Rules/PrefabContractRules")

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
		mobWeapons = readRows("MobWeaponDataSheet.txt"),
	}
end

return function(t: any)
	local assert = t.assert

	t.test("loads MobWeaponDataSheet and Monster combat columns from the real sheets", function()
		local data = DungeonTableLoader.build(loadTables())
		assert.falsy(data.useTempCombatPrefabs)
		assert.equal(data.tempSwarmTestCount, 0)

		local sword = data.mobWeaponsById[1]
		assert.equal(sword.code, "Sword_Basic")
		assert.equal(sword.prefabName, "Sword1")
		local swordPath =
			PrefabContractRules.resolveCombatPrefabPath("MobWeapon", sword.prefabName, data.useTempCombatPrefabs)
		assert.equal(swordPath, "MonsterWeapon/Sword1")
		assert.equal(sword.attackMode, "Melee")
		assert.equal(sword.attackRange, 6)
		assert.equal(sword.attackCooldownSec, 1.4)
		assert.equal(sword.attackDurationSec, 0.72)
		assert.equal(sword.hitTimingSec, 0.34)
		assert.equal(sword.hitRadius, 3.5)
		assert.equal(sword.hitAngleDeg, 110)
		assert.equal(sword.projectileSpeed, 0)
		assert.equal(sword.projectileMaxRange, 0)
		assert.equal(sword.projectilePrefabName, "")
		assert.equal(sword.projectileColorHex, "#F59E0B")
		assert.equal(sword.attackAnimClip, "Mob_R15_Attack_Melee")
		assert.equal(sword.gripOffsetPos, "-0.1,-0.255,-1.1")
		assert.equal(sword.gripOffsetRotDeg, "0,0,90")

		local heavy = data.mobWeaponsById[2]
		assert.equal(heavy.code, "Sword_Heavy")
		assert.equal(heavy.prefabName, "DumbbellHammer")
		assert.equal(heavy.attackMode, "Melee")
		assert.equal(heavy.attackRange, 6.5)
		assert.equal(heavy.attackCooldownSec, 1.8)
		assert.equal(heavy.attackDurationSec, 0.9)
		assert.equal(heavy.hitTimingSec, 0.46)
		assert.equal(heavy.hitRadius, 4)
		assert.equal(heavy.hitAngleDeg, 130)
		assert.equal(heavy.attackAnimClip, "Mob_R15_Attack_Slam")
		assert.equal(
			PrefabContractRules.resolveCombatPrefabPath("MobWeapon", heavy.prefabName, data.useTempCombatPrefabs),
			"MonsterWeapon/DumbbellHammer"
		)

		local wand = data.mobWeaponsById[3]
		assert.equal(wand.code, "Wand_Bolt")
		assert.equal(wand.prefabName, "ProteinWand")
		assert.equal(wand.attackMode, "Projectile")
		assert.equal(wand.attackRange, 26)
		assert.equal(wand.attackCooldownSec, 2)
		assert.equal(wand.attackDurationSec, 0.8)
		assert.equal(wand.hitTimingSec, 0.6)
		assert.equal(wand.hitRadius, 1.8)
		assert.equal(wand.projectileSpeed, 38)
		assert.equal(wand.projectileMaxRange, 34)
		assert.equal(wand.projectilePrefabName, "MonsterWeapon/ShotProtein")
		assert.equal(wand.projectileColorHex, "#38BDF8")
		assert.equal(wand.attackAnimClip, "Mob_R15_Attack_Ranged")

		local kettle = data.mobWeaponsById[4]
		assert.equal(kettle.code, "Kettle_Lob")
		assert.equal(kettle.prefabName, "Kettlebell")
		assert.equal(kettle.attackMode, "Lob")
		assert.equal(kettle.attackRange, 28)
		assert.equal(kettle.attackCooldownSec, 3.2)
		assert.equal(kettle.attackDurationSec, 1.10)
		assert.equal(kettle.hitTimingSec, 0.60)
		assert.equal(kettle.hitRadius, 5)
		assert.equal(kettle.hitAngleDeg, 0)
		assert.equal(kettle.projectileSpeed, 32)
		assert.equal(kettle.projectileMaxRange, 32)
		assert.equal(kettle.projectilePrefabName, "MonsterWeapon/ShotKettlebell")
		assert.equal(kettle.attackAnimClip, "Mob_R15_Attack_Throw")

		local spear = data.mobWeaponsById[5]
		assert.equal(spear.code, "Spear_Thrust")
		assert.equal(spear.prefabName, "BarbellSpear")
		assert.equal(spear.attackMode, "Melee")
		assert.equal(spear.attackRange, 11)
		assert.equal(spear.attackCooldownSec, 2.1)
		assert.equal(spear.attackDurationSec, 0.84)
		assert.equal(spear.hitTimingSec, 0.43)
		assert.equal(spear.hitRadius, 2)
		assert.equal(spear.hitAngleDeg, 32)
		assert.equal(spear.attackAnimClip, "Mob_R15_Attack_Thrust")

		local crossbow = data.mobWeaponsById[6]
		assert.equal(crossbow.code, "Crossbow_Bolt")
		assert.equal(crossbow.prefabName, "WristCrossbow")
		assert.equal(crossbow.attackMode, "Projectile")
		assert.equal(crossbow.attackRange, 32)
		assert.equal(crossbow.attackCooldownSec, 2.6)
		assert.equal(crossbow.attackDurationSec, 0.95)
		assert.equal(crossbow.hitTimingSec, 0.40)
		assert.equal(crossbow.hitRadius, 1.0)
		assert.equal(crossbow.projectileSpeed, 58)
		assert.equal(crossbow.projectileMaxRange, 42)
		assert.equal(crossbow.projectilePrefabName, "MonsterWeapon/ShotBolt")
		assert.equal(crossbow.attackAnimClip, "Mob_R15_Attack_Shoot")

		local charge = data.mobWeaponsById[7]
		assert.equal(charge.code, "Spear_Charge")
		assert.equal(charge.prefabName, "BarbellSpear")
		assert.equal(charge.attackMode, "Melee")
		assert.equal(charge.attackRange, 11)
		assert.equal(charge.attackCooldownSec, 2.8)
		assert.equal(charge.attackDurationSec, 1.24)
		assert.equal(charge.hitTimingSec, 0.60)
		assert.equal(charge.hitRadius, 2)
		assert.equal(charge.hitAngleDeg, 32)
		assert.equal(charge.attackAnimClip, "Mob_R15_Attack_Charge")
		assert.equal(charge.gripOffsetPos, "-0.1,-0.255,-1.1")
		assert.equal(charge.gripOffsetRotDeg, "0,0,90")

		local moss = data.monstersById[1]
		assert.equal(moss.mobWeaponId, 1)
		assert.equal(moss.moveSpeed, 11)
		assert.equal(moss.attackSpeedMult, 1)
		assert.equal(moss.aggroRadius, 55)
		assert.equal(moss.idleAnimClip, "Mob_R15_Idle")
		assert.equal(moss.moveAnimClip, "Mob_R15_Move")
		assert.equal(moss.attackAnimClip, nil)

		local stalker = data.monstersById[3]
		assert.equal(stalker.mobWeaponId, 3)
		assert.equal(stalker.moveSpeed, 10.5)
		assert.equal(stalker.aggroRadius, 60)

		local boss = data.monstersById[101]
		assert.equal(boss.mobWeaponId, 0)
		assert.equal(boss.moveSpeed, 18)
		assert.equal(boss.aggroRadius, 48)
		assert.equal(boss.idleAnimClip, nil)
	end)

	t.test("resolveMobCombatProfile scales timing and falls back when the weapon is missing", function()
		local data = DungeonTableLoader.build(loadTables())
		local moss = data.monstersById[1]
		local profile = DungeonTableLoader.resolveMobCombatProfile(moss, data.mobWeaponsById)
		assert.equal(profile.weaponId, 1)
		assert.equal(profile.weaponPrefabName, "Sword1")
		assert.equal(profile.attackMode, "Melee")
		assert.equal(profile.attackRange, 6)
		assert.near(profile.attackCooldownSec, 1.4, 1e-9)
		assert.near(profile.attackDurationSec, 0.72, 1e-9)
		assert.near(profile.hitTimingSec, 0.34, 1e-9)
		assert.equal(profile.moveSpeed, 11)
		assert.equal(profile.aggroRadius, 55)
		assert.equal(profile.attackAnimClip, "Mob_R15_Attack_Melee")

		local faster = {
			id = moss.id,
			nameKey = moss.nameKey,
			isBoss = moss.isBoss,
			baseHp = moss.baseHp,
			baseDamage = moss.baseDamage,
			hunterExp = moss.hunterExp,
			goldDrop = moss.goldDrop,
			stunThreshold = moss.stunThreshold,
			knockdownThreshold = moss.knockdownThreshold,
			eggDropId = moss.eggDropId,
			eggDropChance = moss.eggDropChance,
			matDrops = moss.matDrops,
			prefabName = moss.prefabName,
			stunDurationSec = moss.stunDurationSec,
			knockdownDurationSec = moss.knockdownDurationSec,
			enrageHpRatio = moss.enrageHpRatio,
			enrageSpeedMult = moss.enrageSpeedMult,
			enrageDamageMult = moss.enrageDamageMult,
			headHitHeightStuds = moss.headHitHeightStuds,
			mobWeaponId = 1,
			moveSpeed = 11,
			attackSpeedMult = 2,
			aggroRadius = 55,
			idleAnimClip = moss.idleAnimClip,
			moveAnimClip = moss.moveAnimClip,
			attackAnimClip = moss.attackAnimClip,
		}
		local scaled = DungeonTableLoader.resolveMobCombatProfile(faster, data.mobWeaponsById)
		assert.near(scaled.attackCooldownSec, 0.7, 1e-9)
		assert.near(scaled.attackDurationSec, 0.36, 1e-9)
		assert.near(scaled.hitTimingSec, 0.17, 1e-9)

		faster.attackSpeedMult = 0.1
		local slow = DungeonTableLoader.resolveMobCombatProfile(faster, data.mobWeaponsById)
		assert.near(slow.attackCooldownSec, 1.4 / 0.25, 1e-9)
		assert.near(slow.attackDurationSec, 0.72 / 0.25, 1e-9)

		faster.attackSpeedMult = 10
		local capped = DungeonTableLoader.resolveMobCombatProfile(faster, data.mobWeaponsById)
		assert.near(capped.attackCooldownSec, 1.4 / 4, 1e-9)
		assert.near(capped.hitTimingSec, 0.34 / 4, 1e-9)

		local fallback = DungeonTableLoader.resolveMobCombatProfile(moss, {})
		assert.equal(fallback.weaponId, 0)
		assert.equal(fallback.attackMode, "Melee")
		assert.equal(fallback.attackRange, 5.5)
		assert.near(fallback.attackCooldownSec, 1.4, 1e-9)
		assert.near(fallback.attackDurationSec, 0.6, 1e-9)
		assert.equal(fallback.hitTimingSec, 0)
		assert.equal(fallback.hitRadius, 2.5)
		assert.equal(fallback.hitAngleDeg, 120)

		local unarmed = DungeonTableLoader.resolveMobCombatProfile(data.monstersById[101], data.mobWeaponsById)
		assert.equal(unarmed.weaponId, 0)
		assert.equal(unarmed.hitTimingSec, 0)
		assert.equal(unarmed.moveSpeed, 18)
		assert.equal(unarmed.aggroRadius, 48)

		local zeroAggro = table.clone(data.monstersById[101])
		zeroAggro.aggroRadius = 0
		local unarmedFallback = DungeonTableLoader.resolveMobCombatProfile(zeroAggro, data.mobWeaponsById)
		assert.equal(unarmedFallback.aggroRadius, 55)

		local missing = DungeonTableLoader.resolveMobCombatProfile(nil, data.mobWeaponsById)
		assert.equal(missing.hitTimingSec, 0)
		assert.equal(missing.attackRange, 5.5)
		assert.equal(missing.moveSpeed, 11)
	end)

	t.test("skips malformed weapon rows and omitted monster combat columns", function()
		local data = DungeonTableLoader.build({
			consts = {
				{ Key = "UseTempCombatPrefabs", Value = "nope" },
				{ Key = "TempSwarmTestCount", Value = "-4" },
			},
			dungeons = {},
			monsters = {
				{
					Id = "9",
					NameKey = "Monster.Partial.Name",
					IsBoss = "FALSE",
					BaseHP = "10",
					BaseDamage = "1",
					HunterExp = "2",
					StunThreshold = "3",
					KnockdownThreshold = "4",
					PrefabName = "Mob_Partial",
				},
			},
			bossParts = {},
			bossPatterns = {},
			mobWeapons = {
				{
					Id = "1",
					Code = "Sword_Basic",
					PrefabName = "Sword1",
					AttackMode = "Melee",
					AttackRange = "6",
					AttackCooldownSec = "1.4",
					AttackDurationSec = "0.72",
					HitTimingSec = "0.34",
					HitRadius = "3.5",
					HitAngleDeg = "110",
					ProjectileSpeed = "0",
					ProjectileMaxRange = "0",
					ProjectilePrefabName = "",
					ProjectileColorHex = "#F59E0B",
					AttackAnimClip = "Mob_R15_Attack_Melee",
					GripOffsetPos = "-0.1,-0.255,-1.1",
					GripOffsetRotDeg = "0,0,90",
				},
				{
					Id = "bad",
					Code = "SkipMe",
				},
				{
					Id = "2",
					Code = "",
					PrefabName = "Sword1",
				},
				{
					Id = "4",
					Code = "OddMode",
					AttackMode = "Laser",
					AttackRange = "nope",
				},
			},
		})

		assert.falsy(data.useTempCombatPrefabs)
		assert.equal(data.tempSwarmTestCount, 0)
		assert.equal(data.monstersById[9].mobWeaponId, nil)
		assert.equal(data.monstersById[9].moveSpeed, nil)
		assert.equal(data.mobWeaponsById[1].code, "Sword_Basic")
		assert.equal(data.mobWeaponsById[2], nil)
		assert.equal(data.mobWeaponsById[4].attackMode, "Melee")
		assert.equal(data.mobWeaponsById[4].attackRange, 5.5)

		local omitted = DungeonTableLoader.build({
			consts = {},
			dungeons = {},
			monsters = {},
			bossParts = {},
			bossPatterns = {},
		})
		assert.equal(next(omitted.mobWeaponsById), nil)
		assert.falsy(omitted.useTempCombatPrefabs)
		assert.equal(omitted.tempSwarmTestCount, 0)
	end)
end
