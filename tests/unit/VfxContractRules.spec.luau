--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local EquipIconsPages = require("../../src/ReplicatedStorage/Core/Atlases/EquipIconsPages")
local EquipIconsSlots = require("../../src/ReplicatedStorage/Core/Atlases/EquipIconsSlots")
local VfxContractRules = require("../../src/ReplicatedStorage/Shared/Rules/VfxContractRules")

local NAN = 0 / 0
local HUGE = math.huge

local EXPECTED_NAMES = {
	"VFX_Hit_Normal",
	"VFX_Hit_Crit",
	"VFX_Hit_WeakPoint",
	"VFX_Boss_PartBreak",
	"VFX_Seal_TailShackle",
	"VFX_Player_Hit",
	"VFX_Player_LaunchDust",
	"VFX_Buff_Overdrive_Greatsword",
	"VFX_Buff_Overdrive_Hammer",
	"VFX_Buff_Overdrive_DualBlades",
	"VFX_Buff_Overdrive_Staff",
	"VFX_Weapon_Trail_Greatsword",
	"VFX_Weapon_Trail_Hammer",
	"VFX_Weapon_Trail_DualBlades",
	"VFX_Weapon_Trail_Staff",
	"VFX_Telegraph_Circle",
	"VFX_Telegraph_Cone",
	"VFX_Telegraph_Line",
	"VFX_Cage_Aura_G1",
	"VFX_Cage_Aura_G2",
	"VFX_Cage_Aura_G3",
	"VFX_Cage_Aura_G4",
	"VFX_Cage_Aura_G5",
	"VFX_Cage_Open",
	"VFX_Facility_Upgrade",
	"VFX_Dummy_HitSpark",
	"VFX_Warp_Portal",
	"VFX_CarryCage_AutoReturn",
}

local function isCleanNumber(value: number): boolean
	return value == value and value ~= HUGE and value ~= -HUGE and value >= 0
end

local function readIds(fileName: string): { number }
	local ids: { number } = {}
	for _, row in ipairs(CsvParser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/" .. fileName) :: string)) do
		table.insert(ids, tonumber(row.Id) :: number)
	end
	return ids
end

return function(t: any)
	local assert = t.assert

	t.test("manifest has the 28 unique Zone 1 VFX with spec categories", function()
		local manifest = VfxContractRules.defaultZone1VfxManifest()
		assert.equal(#manifest, 28)
		local seen: { [string]: boolean } = {}
		local counts: { [string]: number } = {}
		for index, item in ipairs(manifest) do
			assert.equal(item.vfxName, EXPECTED_NAMES[index])
			assert.falsy(seen[item.vfxName], "duplicate " .. item.vfxName)
			seen[item.vfxName] = true
			counts[item.category] = (counts[item.category] or 0) + 1
			assert.truthy(item.defaultLifetimeSec > 0)
			assert.truthy(item.minCooldownSec >= 0)
			assert.truthy(VfxContractRules.isKnownVfx(item.vfxName))
			if item.category == "WeaponTrail" then
				assert.equal(item.essential, false)
			elseif item.category == "Telegraph" or item.category == "CombatHit" then
				assert.equal(item.essential, true)
			end
		end
		assert.equal(counts.CombatHit, 11)
		assert.equal(counts.WeaponTrail, 4)
		assert.equal(counts.Telegraph, 3)
		assert.equal(counts.World, 10)
		assert.falsy(VfxContractRules.isKnownVfx("VFX_Nope"))
		assert.falsy(VfxContractRules.isKnownVfx(nil :: any))
	end)

	t.test("bossPatternPhase2VfxManifest returns 6 fresh Phase 2 entries without changing Zone 1", function()
		local zone1 = VfxContractRules.defaultZone1VfxManifest()
		assert.equal(#zone1, 28)
		local manifest = VfxContractRules.bossPatternPhase2VfxManifest()
		assert.equal(#manifest, 6)
		local expected = {
			{ "VFX_Telegraph_Donut", "Telegraph", true, 1.2, 0 },
			{ "VFX_Telegraph_Cross", "Telegraph", true, 1.2, 0 },
			{ "VFX_Telegraph_JumpRing", "Telegraph", true, 1.5, 0 },
			{ "VFX_Boss_DetonatePillar", "Telegraph", false, 0.45, 0.05 },
			{ "VFX_Boss_ResidualZone", "Telegraph", true, 6.0, 0 },
			{ "VFX_JustDodge_Flash", "CombatHit", true, 0.4, 0.08 },
		}
		for index, item in ipairs(manifest) do
			assert.equal(item.vfxName, expected[index][1])
			assert.equal(item.category, expected[index][2])
			assert.equal(item.essential, expected[index][3])
			assert.equal(item.defaultLifetimeSec, expected[index][4])
			assert.equal(item.minCooldownSec, expected[index][5])
		end
		manifest[1].vfxName = "Mutated"
		local again = VfxContractRules.bossPatternPhase2VfxManifest()
		assert.equal(again[1].vfxName, "VFX_Telegraph_Donut")
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
	end)

	t.test("bossPatternPhase3VfxManifest returns 3 entries without changing Zone 1 or Phase 2", function()
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
		assert.equal(#VfxContractRules.bossPatternPhase2VfxManifest(), 6)
		local manifest = VfxContractRules.bossPatternPhase3VfxManifest()
		assert.equal(#manifest, 3)
		local expected = {
			{ "VFX_Boss_AggroMark", "Telegraph", true, 1.0, 0.10 },
			{ "VFX_Boss_EyeLockTether", "Telegraph", true, 1.5, 0.10 },
			{ "VFX_Boss_ApproachDust", "World", false, 0.5, 0.20 },
		}
		for index, item in ipairs(manifest) do
			assert.equal(item.vfxName, expected[index][1])
			assert.equal(item.category, expected[index][2])
			assert.equal(item.essential, expected[index][3])
			assert.equal(item.defaultLifetimeSec, expected[index][4])
			assert.equal(item.minCooldownSec, expected[index][5])
		end
		manifest[1].vfxName = "Mutated"
		local again = VfxContractRules.bossPatternPhase3VfxManifest()
		assert.equal(again[1].vfxName, "VFX_Boss_AggroMark")
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
		assert.equal(#VfxContractRules.bossPatternPhase2VfxManifest(), 6)
	end)

	t.test("bossPatternPhase4AVfxManifest returns 4 entries without changing Zone 1, Phase 2, or Phase 3", function()
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
		assert.equal(#VfxContractRules.bossPatternPhase2VfxManifest(), 6)
		assert.equal(#VfxContractRules.bossPatternPhase3VfxManifest(), 3)
		local manifest = VfxContractRules.bossPatternPhase4AVfxManifest()
		assert.equal(#manifest, 4)
		local expected = {
			{ "VFX_Telegraph_Pizza", "Telegraph", true, 1.5, 0 },
			{ "VFX_Telegraph_SafeArea", "Telegraph", true, 2.0, 0 },
			{ "VFX_Boss_BeamStream", "Telegraph", true, 4.8, 0.10 },
			{ "VFX_Boss_StateGroggy", "CombatHit", true, 3.0, 0.10 },
		}
		for index, item in ipairs(manifest) do
			assert.equal(item.vfxName, expected[index][1])
			assert.equal(item.category, expected[index][2])
			assert.equal(item.essential, expected[index][3])
			assert.equal(item.defaultLifetimeSec, expected[index][4])
			assert.equal(item.minCooldownSec, expected[index][5])
		end
		manifest[1].vfxName = "Mutated"
		local again = VfxContractRules.bossPatternPhase4AVfxManifest()
		assert.equal(again[1].vfxName, "VFX_Telegraph_Pizza")
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
		assert.equal(#VfxContractRules.bossPatternPhase2VfxManifest(), 6)
		assert.equal(#VfxContractRules.bossPatternPhase3VfxManifest(), 3)
	end)

	t.test("bossPatternPhase4BVfxManifest returns 3 entries without changing earlier manifests", function()
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
		assert.equal(#VfxContractRules.bossPatternPhase2VfxManifest(), 6)
		assert.equal(#VfxContractRules.bossPatternPhase3VfxManifest(), 3)
		assert.equal(#VfxContractRules.bossPatternPhase4AVfxManifest(), 4)
		local manifest = VfxContractRules.bossPatternPhase4BVfxManifest()
		assert.equal(#manifest, 3)
		local expected = {
			{ "VFX_Telegraph_Star", "Telegraph", true, 1.6, 0 },
			{ "VFX_Boss_CoverRock", "World", true, 6.0, 0.10 },
			{ "VFX_Boss_TrackingDumbbell", "Telegraph", true, 8.0, 0.10 },
		}
		for index, item in ipairs(manifest) do
			assert.equal(item.vfxName, expected[index][1])
			assert.equal(item.category, expected[index][2])
			assert.equal(item.essential, expected[index][3])
			assert.equal(item.defaultLifetimeSec, expected[index][4])
			assert.equal(item.minCooldownSec, expected[index][5])
		end
		manifest[1].vfxName = "Mutated"
		local again = VfxContractRules.bossPatternPhase4BVfxManifest()
		assert.equal(again[1].vfxName, "VFX_Telegraph_Star")
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
		assert.equal(#VfxContractRules.bossPatternPhase2VfxManifest(), 6)
		assert.equal(#VfxContractRules.bossPatternPhase3VfxManifest(), 3)
		assert.equal(#VfxContractRules.bossPatternPhase4AVfxManifest(), 4)
	end)

	t.test("bossPatternPhase4CVfxManifest returns 4 entries without changing earlier manifests", function()
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
		assert.equal(#VfxContractRules.bossPatternPhase2VfxManifest(), 6)
		assert.equal(#VfxContractRules.bossPatternPhase3VfxManifest(), 3)
		assert.equal(#VfxContractRules.bossPatternPhase4AVfxManifest(), 4)
		assert.equal(#VfxContractRules.bossPatternPhase4BVfxManifest(), 3)
		local manifest = VfxContractRules.bossPatternPhase4CVfxManifest()
		assert.equal(#manifest, 4)
		local expected = {
			{ "VFX_Boss_StateReflect", "Telegraph", true, 4.0, 0.10 },
			{ "VFX_Boss_StateInvuln", "Telegraph", true, 1.2, 0.10 },
			{ "VFX_Boss_PrisonWall", "World", true, 4.5, 0.10 },
			{ "VFX_Boss_CloneStrike", "Telegraph", true, 1.5, 0.10 },
		}
		for index, item in ipairs(manifest) do
			assert.equal(item.vfxName, expected[index][1])
			assert.equal(item.category, expected[index][2])
			assert.equal(item.essential, expected[index][3])
			assert.equal(item.defaultLifetimeSec, expected[index][4])
			assert.equal(item.minCooldownSec, expected[index][5])
		end
		manifest[1].vfxName = "Mutated"
		local again = VfxContractRules.bossPatternPhase4CVfxManifest()
		assert.equal(again[1].vfxName, "VFX_Boss_StateReflect")
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
		assert.equal(#VfxContractRules.bossPatternPhase2VfxManifest(), 6)
		assert.equal(#VfxContractRules.bossPatternPhase3VfxManifest(), 3)
		assert.equal(#VfxContractRules.bossPatternPhase4AVfxManifest(), 4)
		assert.equal(#VfxContractRules.bossPatternPhase4BVfxManifest(), 3)
	end)

	t.test("bossPatternPhase4DVfxManifest returns 4 entries without changing earlier manifests", function()
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
		assert.equal(#VfxContractRules.bossPatternPhase2VfxManifest(), 6)
		assert.equal(#VfxContractRules.bossPatternPhase3VfxManifest(), 3)
		assert.equal(#VfxContractRules.bossPatternPhase4AVfxManifest(), 4)
		assert.equal(#VfxContractRules.bossPatternPhase4BVfxManifest(), 3)
		assert.equal(#VfxContractRules.bossPatternPhase4CVfxManifest(), 4)
		local manifest = VfxContractRules.bossPatternPhase4DVfxManifest()
		assert.equal(#manifest, 4)
		local expected = {
			{ "VFX_Boss_ChainTether", "World", true, 4.5, 0.10 },
			{ "VFX_Boss_SpearBarrier", "World", true, 6.0, 0.10 },
			{ "VFX_Boss_GazeFlash", "Telegraph", true, 2.2, 0.10 },
			{ "VFX_Boss_SafeDome", "Telegraph", true, 4.8, 0.10 },
		}
		for index, item in ipairs(manifest) do
			assert.equal(item.vfxName, expected[index][1])
			assert.equal(item.category, expected[index][2])
			assert.equal(item.essential, expected[index][3])
			assert.equal(item.defaultLifetimeSec, expected[index][4])
			assert.equal(item.minCooldownSec, expected[index][5])
		end
		manifest[1].vfxName = "Mutated"
		local again = VfxContractRules.bossPatternPhase4DVfxManifest()
		assert.equal(again[1].vfxName, "VFX_Boss_ChainTether")
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
		assert.equal(#VfxContractRules.bossPatternPhase2VfxManifest(), 6)
		assert.equal(#VfxContractRules.bossPatternPhase3VfxManifest(), 3)
		assert.equal(#VfxContractRules.bossPatternPhase4AVfxManifest(), 4)
		assert.equal(#VfxContractRules.bossPatternPhase4BVfxManifest(), 3)
		assert.equal(#VfxContractRules.bossPatternPhase4CVfxManifest(), 4)
	end)

	t.test("bossPatternPhase5VfxManifest returns 4 entries without changing earlier manifests", function()
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
		assert.equal(#VfxContractRules.bossPatternPhase2VfxManifest(), 6)
		assert.equal(#VfxContractRules.bossPatternPhase3VfxManifest(), 3)
		assert.equal(#VfxContractRules.bossPatternPhase4AVfxManifest(), 4)
		assert.equal(#VfxContractRules.bossPatternPhase4BVfxManifest(), 3)
		assert.equal(#VfxContractRules.bossPatternPhase4CVfxManifest(), 4)
		assert.equal(#VfxContractRules.bossPatternPhase4DVfxManifest(), 4)
		local manifest = VfxContractRules.bossPatternPhase5VfxManifest()
		assert.equal(#manifest, 4)
		local expected = {
			{ "VFX_Boss_BrazierWarmth", "World", true, 14.0, 0.10 },
			{ "VFX_Boss_FrostShrink", "Telegraph", true, 18.0, 0.10 },
			{ "VFX_Boss_MovingSafeRing", "Telegraph", true, 6.0, 0.10 },
			{ "VFX_Boss_ClimaxBeam", "Telegraph", true, 2.0, 0.10 },
		}
		for index, item in ipairs(manifest) do
			assert.equal(item.vfxName, expected[index][1])
			assert.equal(item.category, expected[index][2])
			assert.equal(item.essential, expected[index][3])
			assert.equal(item.defaultLifetimeSec, expected[index][4])
			assert.equal(item.minCooldownSec, expected[index][5])
		end
		manifest[1].vfxName = "Mutated"
		local again = VfxContractRules.bossPatternPhase5VfxManifest()
		assert.equal(again[1].vfxName, "VFX_Boss_BrazierWarmth")
		assert.equal(#VfxContractRules.defaultZone1VfxManifest(), 28)
		assert.equal(#VfxContractRules.bossPatternPhase2VfxManifest(), 6)
		assert.equal(#VfxContractRules.bossPatternPhase3VfxManifest(), 3)
		assert.equal(#VfxContractRules.bossPatternPhase4AVfxManifest(), 4)
		assert.equal(#VfxContractRules.bossPatternPhase4BVfxManifest(), 3)
		assert.equal(#VfxContractRules.bossPatternPhase4CVfxManifest(), 4)
		assert.equal(#VfxContractRules.bossPatternPhase4DVfxManifest(), 4)
	end)

	t.test("manifest returns a fresh table on every call", function()
		local first = VfxContractRules.defaultZone1VfxManifest()
		first[1].vfxName = "Mutated"
		table.remove(first, 2)
		local second = VfxContractRules.defaultZone1VfxManifest()
		assert.equal(#second, 28)
		assert.equal(second[1].vfxName, "VFX_Hit_Normal")
		assert.equal(second[2].vfxName, "VFX_Hit_Crit")
	end)

	t.test("boss seal resolver maps restraint styles and ignores none", function()
		assert.equal(VfxContractRules.resolveBossSealVfx("HeadCrown"), nil)
		assert.equal(VfxContractRules.resolveBossSealVfx("BackChains"), nil)
		assert.equal(VfxContractRules.resolveBossSealVfx("TailShackle"), "VFX_Seal_TailShackle")
		assert.equal(VfxContractRules.resolveBossSealVfx("None"), nil)
		assert.equal(VfxContractRules.resolveBossSealVfx(""), nil)
		assert.equal(VfxContractRules.resolveBossSealVfx(nil), nil)
		assert.falsy(VfxContractRules.isKnownVfx("VFX_Seal_HeadCrown"))
		assert.falsy(VfxContractRules.isKnownVfx("VFX_Seal_BackChains"))
		assert.truthy(VfxContractRules.isKnownVfx("VFX_Seal_TailShackle"))
	end)

	t.test("hit resolver priority is part break > weak point > crit > normal", function()
		assert.equal(VfxContractRules.resolveHitVfx(true, true, true), "VFX_Boss_PartBreak")
		assert.equal(VfxContractRules.resolveHitVfx(false, false, true), "VFX_Boss_PartBreak")
		assert.equal(VfxContractRules.resolveHitVfx(true, true, false), "VFX_Hit_WeakPoint")
		assert.equal(VfxContractRules.resolveHitVfx(true, false, false), "VFX_Hit_Crit")
		assert.equal(VfxContractRules.resolveHitVfx(false, false, false), "VFX_Hit_Normal")
	end)

	t.test("weapon trail and telegraph resolvers fall back safely", function()
		for _, weaponType in ipairs({ "Greatsword", "Hammer", "DualBlades", "Staff" }) do
			assert.equal(VfxContractRules.resolveWeaponTrailVfx(weaponType), "VFX_Weapon_Trail_" .. weaponType)
		end
		assert.equal(VfxContractRules.resolveWeaponTrailVfx("Bow"), "VFX_Weapon_Trail_Greatsword")
		assert.equal(VfxContractRules.resolveWeaponTrailVfx(""), "VFX_Weapon_Trail_Greatsword")
		assert.equal(VfxContractRules.resolveWeaponTrailVfx(nil :: any), "VFX_Weapon_Trail_Greatsword")
		assert.equal(VfxContractRules.resolveTelegraphVfx("Cone"), "VFX_Telegraph_Cone")
		assert.equal(VfxContractRules.resolveTelegraphVfx("Line"), "VFX_Telegraph_Line")
		assert.equal(VfxContractRules.resolveTelegraphVfx("Rect"), "VFX_Telegraph_Line")
		assert.equal(VfxContractRules.resolveTelegraphVfx("Circle"), "VFX_Telegraph_Circle")
		assert.equal(VfxContractRules.resolveTelegraphVfx("Spiral"), "VFX_Telegraph_Circle")
		assert.equal(VfxContractRules.resolveTelegraphVfx(nil :: any), "VFX_Telegraph_Circle")
	end)

	t.test("cage aura resolver clamps grade to G1..G5", function()
		assert.equal(VfxContractRules.resolveCageAuraVfx(0), "VFX_Cage_Aura_G1")
		assert.equal(VfxContractRules.resolveCageAuraVfx(-3), "VFX_Cage_Aura_G1")
		assert.equal(VfxContractRules.resolveCageAuraVfx(1), "VFX_Cage_Aura_G1")
		assert.equal(VfxContractRules.resolveCageAuraVfx(3), "VFX_Cage_Aura_G3")
		assert.equal(VfxContractRules.resolveCageAuraVfx(3.9), "VFX_Cage_Aura_G3")
		assert.equal(VfxContractRules.resolveCageAuraVfx(5), "VFX_Cage_Aura_G5")
		assert.equal(VfxContractRules.resolveCageAuraVfx(99), "VFX_Cage_Aura_G5")
		assert.equal(VfxContractRules.resolveCageAuraVfx(NAN), "VFX_Cage_Aura_G1")
		assert.equal(VfxContractRules.resolveCageAuraVfx(HUGE), "VFX_Cage_Aura_G5")
		assert.equal(VfxContractRules.resolveCageAuraVfx(-HUGE), "VFX_Cage_Aura_G1")
		for grade = 1, 5 do
			assert.truthy(VfxContractRules.isKnownVfx(VfxContractRules.resolveCageAuraVfx(grade)))
		end
	end)

	t.test("budgets match the Reduced VFX / Mobile table", function()
		assert.deepEqual(VfxContractRules.computeBudget(true, false), {
			rateScale = 0.35,
			burstScale = 0.4,
			lifetimeScale = 0.75,
			maxConcurrentBursts = 10,
			allowNonEssential = false,
		})
		assert.deepEqual(VfxContractRules.computeBudget(true, true), {
			rateScale = 0.35,
			burstScale = 0.4,
			lifetimeScale = 0.75,
			maxConcurrentBursts = 8,
			allowNonEssential = false,
		})
		assert.deepEqual(VfxContractRules.computeBudget(false, true), {
			rateScale = 0.7,
			burstScale = 0.7,
			lifetimeScale = 0.9,
			maxConcurrentBursts = 16,
			allowNonEssential = true,
		})
		assert.deepEqual(VfxContractRules.computeBudget(false, false), {
			rateScale = 1.0,
			burstScale = 1.0,
			lifetimeScale = 1.0,
			maxConcurrentBursts = 24,
			allowNonEssential = true,
		})
	end)

	t.test("Reduced VFX disables non-essential but keeps scaled essential VFX", function()
		local reduced = VfxContractRules.computeBudget(true, false)
		local off = VfxContractRules.scaleParticleParams(40, 10, 1, reduced, false)
		assert.deepEqual(off, { rate = 0, burstCount = 0, lifetimeSec = 0, enabled = false })

		local essential = VfxContractRules.scaleParticleParams(40, 10, 1, reduced, true)
		assert.equal(essential.enabled, true)
		assert.near(essential.rate, 14)
		assert.equal(essential.burstCount, 4)
		assert.near(essential.lifetimeSec, 0.75)

		local defaultEssential = VfxContractRules.scaleParticleParams(40, 10, 1, reduced, nil)
		assert.deepEqual(defaultEssential, essential)

		local tiny = VfxContractRules.scaleParticleParams(0, 1, 1, reduced, true)
		assert.equal(tiny.burstCount, 1)
		assert.equal(tiny.enabled, true)

		local full =
			VfxContractRules.scaleParticleParams(40, 10, 1, VfxContractRules.computeBudget(false, false), false)
		assert.equal(full.enabled, true)
		assert.near(full.rate, 40)
		assert.equal(full.burstCount, 10)

		local mobile =
			VfxContractRules.scaleParticleParams(10, 10, 2, VfxContractRules.computeBudget(false, true), false)
		assert.near(mobile.rate, 7)
		assert.equal(mobile.burstCount, 7)
		assert.near(mobile.lifetimeSec, 1.8)

		local none = VfxContractRules.scaleParticleParams(0, 0, 1, reduced, true)
		assert.equal(none.enabled, false)
		assert.equal(none.burstCount, 0)
	end)

	t.test("non-finite and negative base params never leak NaN or negatives", function()
		for _, budget in ipairs({
			VfxContractRules.computeBudget(true, true),
			VfxContractRules.computeBudget(false, true),
			VfxContractRules.computeBudget(false, false),
		}) do
			for _, bad in ipairs({ NAN, HUGE, -HUGE, -5 }) do
				for _, essential in ipairs({ true, false }) do
					local scaled = VfxContractRules.scaleParticleParams(bad, bad, bad, budget, essential)
					assert.truthy(isCleanNumber(scaled.rate))
					assert.truthy(isCleanNumber(scaled.burstCount))
					assert.truthy(isCleanNumber(scaled.lifetimeSec))
					assert.equal(scaled.enabled, false)
				end
			end
		end
	end)

	t.test("throttle enforces cap, cooldown, and non-finite guards", function()
		local throttle = VfxContractRules.shouldThrottleSpawn
		assert.equal(throttle(0, 10, nil, 5, 0.1), false)
		assert.equal(throttle(9, 10, nil, 5, 0.1), false)
		assert.equal(throttle(10, 10, nil, 5, 0.1), true)
		assert.equal(throttle(11, 10, nil, 5, 0.1), true)
		assert.equal(throttle(0, 0, nil, 5, 0), true)
		assert.equal(throttle(0, -1, nil, 5, 0), true)

		assert.equal(throttle(0, 10, 4.95, 5, 0.1), true)
		assert.equal(throttle(0, 10, 4.5, 5, 0.1), false)
		assert.equal(throttle(0, 10, 5, 5, 0), false)
		assert.equal(throttle(0, 10, 4.99, 5, 0), false)
		assert.equal(throttle(0, 10, nil, 5, 100), false)

		assert.equal(throttle(NAN, 10, nil, 5, 0), true)
		assert.equal(throttle(0, HUGE, nil, 5, 0), true)
		assert.equal(throttle(0, 10, nil, NAN, 0), true)
		assert.equal(throttle(0, 10, nil, 5, HUGE), true)
		assert.equal(throttle(0, 10, NAN, 5, 0.1), true)
		assert.equal(throttle(0, 10, -HUGE, 5, 0.1), true)
	end)

	t.test("hit flash priority is part break > weak point > crit > normal", function()
		local normal = VfxContractRules.resolveHitFlashSpec(false, false, false, false)
		assert.equal(normal.tier, "Normal")
		assert.deepEqual(normal.color, { r = 255, g = 255, b = 255 })
		assert.equal(normal.fillTransparency, 0.56)
		assert.equal(normal.durationSec, 0.08)

		local crit = VfxContractRules.resolveHitFlashSpec(true, false, false)
		assert.equal(crit.tier, "Crit")
		assert.deepEqual(crit.color, { r = 255, g = 214, b = 88 })
		assert.equal(crit.fillTransparency, 0.44)
		assert.equal(crit.durationSec, 0.11)

		local weak = VfxContractRules.resolveHitFlashSpec(true, true, false, false)
		assert.equal(weak.tier, "WeakPoint")
		assert.deepEqual(weak.color, { r = 255, g = 150, b = 70 })
		assert.equal(weak.fillTransparency, 0.4)
		assert.equal(weak.durationSec, 0.12)

		local broken = VfxContractRules.resolveHitFlashSpec(true, true, true, false)
		assert.equal(broken.tier, "PartBreak")
		assert.deepEqual(broken.color, { r = 255, g = 190, b = 80 })
		assert.equal(broken.fillTransparency, 0.24)
		assert.equal(broken.durationSec, 0.18)

		local reduced = VfxContractRules.resolveHitFlashSpec(false, false, false, true)
		assert.near(reduced.durationSec, 0.08 * 0.55, 1e-9)
		assert.equal(reduced.fillTransparency, math.min(0.85, 0.56 + 0.25))
		local reducedBreak = VfxContractRules.resolveHitFlashSpec(false, false, true, true)
		assert.near(reducedBreak.durationSec, 0.18 * 0.55, 1e-9)
		assert.equal(reducedBreak.fillTransparency, math.min(0.85, 0.24 + 0.25))
	end)

	t.test("slash arc specs scale by weapon and skip non-slash slots", function()
		assert.equal(VfxContractRules.resolveSlashArcSpec("Greatsword", "Tackle"), nil)
		assert.equal(VfxContractRules.resolveSlashArcSpec("Greatsword", "Dodge"), nil)
		assert.equal(VfxContractRules.resolveSlashArcSpec("Greatsword", ""), nil)
		assert.equal(VfxContractRules.resolveSlashArcSpec("Greatsword", nil), nil)
		assert.equal(VfxContractRules.resolveSlashArcSpec(nil, "Unknown"), nil)

		local gs = VfxContractRules.resolveSlashArcSpec("Greatsword", "Normal1", false)
		assert.truthy(gs ~= nil)
		assert.near(gs.radiusStuds, 7.2, 1e-9)
		assert.equal(gs.arcAngleDeg, 95)
		assert.equal(gs.tiltDeg, -28)
		assert.equal(gs.sweepDeg, 42)
		assert.equal(gs.durationSec, 0.2)
		assert.equal(gs.essential, false)
		assert.deepEqual(gs.color, { r = 220, g = 235, b = 255 })
		assert.equal(gs.ribbonWidthStuds, 2.4)
		assert.deepEqual(gs.coreColor, { r = 255, g = 255, b = 255 })
		assert.equal(gs.sparkCount, 6)
		assert.equal(gs.hasShockwave, false)

		local hammer = VfxContractRules.resolveSlashArcSpec("Hammer", "Normal3", false)
		assert.truthy(hammer ~= nil)
		assert.near(hammer.radiusStuds, 7.8 * 0.95, 1e-9)
		assert.equal(hammer.tiltDeg, 85)
		assert.deepEqual(hammer.color, { r = 255, g = 200, b = 140 })
		assert.near(hammer.ribbonWidthStuds, 3.1 * 0.95, 1e-9)
		assert.equal(hammer.sparkCount, 10)
		assert.equal(hammer.hasShockwave, false)

		local blades = VfxContractRules.resolveSlashArcSpec("DualBlades", "Normal2", false)
		assert.truthy(blades ~= nil)
		assert.near(blades.radiusStuds, 7.4 * 0.72, 1e-9)
		assert.equal(blades.durationSec, 0.14)
		assert.deepEqual(blades.color, { r = 170, g = 255, b = 230 })
		assert.near(blades.ribbonWidthStuds, 2.6 * 0.72, 1e-9)
		assert.equal(blades.sparkCount, 7)

		local staff = VfxContractRules.resolveSlashArcSpec("Staff", "Normal1", false)
		assert.truthy(staff ~= nil)
		assert.near(staff.radiusStuds, 7.2 * 0.85, 1e-9)
		assert.deepEqual(staff.color, { r = 200, g = 160, b = 255 })
		assert.near(staff.ribbonWidthStuds, 2.4 * 0.85, 1e-9)

		local unknown = VfxContractRules.resolveSlashArcSpec("Bow", "Normal1", false)
		assert.truthy(unknown ~= nil)
		assert.near(unknown.radiusStuds, 7.2, 1e-9)
		assert.equal(unknown.ribbonWidthStuds, 2.4)

		local charge1 = VfxContractRules.resolveSlashArcSpec("Greatsword", "Charge1", false)
		assert.truthy(charge1 ~= nil)
		assert.deepEqual(charge1.color, { r = 250, g = 204, b = 21 })
		assert.equal(charge1.essential, false)
		assert.equal(charge1.ribbonWidthStuds, 3.4)
		assert.deepEqual(charge1.coreColor, { r = 255, g = 250, b = 220 })
		assert.equal(charge1.sparkCount, 12)
		assert.equal(charge1.hasShockwave, false)
		local charge2 = VfxContractRules.resolveSlashArcSpec("Greatsword", "Charge2", false)
		assert.truthy(charge2 ~= nil)
		assert.deepEqual(charge2.color, { r = 245, g = 158, b = 11 })
		assert.equal(charge2.essential, true)
		assert.equal(charge2.ribbonWidthStuds, 3.8)
		assert.deepEqual(charge2.coreColor, { r = 255, g = 250, b = 220 })
		assert.equal(charge2.sparkCount, 15)
		assert.equal(charge2.hasShockwave, true)
		local charge3 = VfxContractRules.resolveSlashArcSpec("Greatsword", "Charge3", false)
		assert.truthy(charge3 ~= nil)
		assert.deepEqual(charge3.color, { r = 239, g = 68, b = 68 })
		assert.equal(charge3.essential, true)
		assert.equal(charge3.ribbonWidthStuds, 4.4)
		assert.deepEqual(charge3.coreColor, { r = 255, g = 235, b = 200 })
		assert.equal(charge3.sparkCount, 18)
		assert.equal(charge3.hasShockwave, true)
		local special = VfxContractRules.resolveSlashArcSpec("Staff", "Special", false)
		assert.truthy(special ~= nil)
		assert.equal(special.essential, true)
		assert.deepEqual(special.color, { r = 239, g = 68, b = 68 })
		assert.near(special.ribbonWidthStuds, 4.2 * 0.85, 1e-9)
		assert.deepEqual(special.coreColor, { r = 255, g = 235, b = 200 })
		assert.equal(special.sparkCount, 18)
		assert.equal(special.hasShockwave, true)

		local reduced = VfxContractRules.resolveSlashArcSpec("Greatsword", "Normal1", true)
		assert.truthy(reduced ~= nil)
		assert.near(reduced.durationSec, 0.2 * 0.8, 1e-9)
		assert.near(reduced.arcAngleDeg, 95 * 0.85, 1e-9)
		assert.near(reduced.ribbonWidthStuds, 2.4 * 0.85, 1e-9)
		assert.equal(reduced.sparkCount, math.floor(6 * 0.4))
		assert.equal(reduced.hasShockwave, false)
		local reducedBlades = VfxContractRules.resolveSlashArcSpec("DualBlades", "Charge2", true)
		assert.truthy(reducedBlades ~= nil)
		assert.near(reducedBlades.durationSec, 0.14 * 0.8, 1e-9)
		assert.equal(reducedBlades.essential, true)
		assert.near(reducedBlades.ribbonWidthStuds, 3.8 * 0.72 * 0.85, 1e-9)
		assert.equal(reducedBlades.sparkCount, math.floor(15 * 0.4))
		assert.equal(reducedBlades.hasShockwave, false)
		local reducedCharge3 = VfxContractRules.resolveSlashArcSpec("Greatsword", "Charge3", true)
		assert.truthy(reducedCharge3 ~= nil)
		assert.equal(reducedCharge3.hasShockwave, true)
		assert.equal(reducedCharge3.sparkCount, math.floor(18 * 0.4))
	end)

	t.test("charge pulse specs clamp stage and shrink under Reduced-VFX", function()
		local stage1 = VfxContractRules.resolveChargePulseSpec(1, false)
		assert.equal(stage1.stage, 1)
		assert.deepEqual(stage1.color, { r = 250, g = 204, b = 21 })
		assert.equal(stage1.ringDiameter, 5.5)
		assert.equal(stage1.sparkCount, 8)
		assert.equal(stage1.durationSec, 0.28)
		assert.equal(stage1.essential, false)

		local stage2 = VfxContractRules.resolveChargePulseSpec(2)
		assert.equal(stage2.stage, 2)
		assert.deepEqual(stage2.color, { r = 245, g = 158, b = 11 })
		assert.equal(stage2.ringDiameter, 7.5)
		assert.equal(stage2.sparkCount, 14)
		assert.equal(stage2.durationSec, 0.34)
		assert.equal(stage2.essential, true)

		local stage3 = VfxContractRules.resolveChargePulseSpec(3, false)
		assert.equal(stage3.stage, 3)
		assert.deepEqual(stage3.color, { r = 239, g = 68, b = 68 })
		assert.equal(stage3.ringDiameter, 10.0)
		assert.equal(stage3.sparkCount, 22)
		assert.equal(stage3.durationSec, 0.42)
		assert.equal(stage3.essential, true)

		assert.equal(VfxContractRules.resolveChargePulseSpec(0).stage, 1)
		assert.equal(VfxContractRules.resolveChargePulseSpec(-4).stage, 1)
		assert.equal(VfxContractRules.resolveChargePulseSpec(9).stage, 3)
		assert.equal(VfxContractRules.resolveChargePulseSpec(NAN).stage, 1)
		assert.equal(VfxContractRules.resolveChargePulseSpec(HUGE).stage, 1)
		assert.equal(VfxContractRules.resolveChargePulseSpec(-HUGE).stage, 1)
		assert.equal(VfxContractRules.resolveChargePulseSpec(2.9).stage, 2)

		local reduced1 = VfxContractRules.resolveChargePulseSpec(1, true)
		assert.equal(reduced1.sparkCount, math.max(4, math.floor(8 * 0.45)))
		assert.near(reduced1.durationSec, 0.28 * 0.75, 1e-9)
		local reduced3 = VfxContractRules.resolveChargePulseSpec(3, true)
		assert.equal(reduced3.sparkCount, math.max(4, math.floor(22 * 0.45)))
		assert.near(reduced3.durationSec, 0.42 * 0.75, 1e-9)
		assert.equal(reduced3.essential, true)
	end)

	t.test("rules module stays pure Luau with strict mode and no Roblox globals", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau") :: string
		assert.equal(string.sub(source, 1, 9), "--!strict")
		local code = string.gsub(source, "%-%-[^\n]*", "")
		for _, banned in ipairs({
			"game",
			"workspace",
			"script",
			"RunService",
			"Players",
			"Instance",
			"task",
			"tick",
			"os",
			"Random",
			"Enum",
			"Vector3",
			"CFrame",
			"require",
		}) do
			assert.falsy(string.find(code, "%f[%w_]" .. banned .. "%f[^%w_]"), "forbidden global " .. banned)
		end
	end)

	t.test("EquipIcons atlas is wired for three sheets with non-colliding ids", function()
		local config = serde.decode("json", fs.readFile("assets/atlases/atlas-config.json")) :: any
		local equip: any = nil
		for _, atlas in ipairs(config.atlases) do
			if atlas.name == "EquipIcons" then
				equip = atlas
			end
		end
		assert.truthy(equip ~= nil)
		assert.equal(#equip.sheets, 3)
		assert.equal(equip.optional, true)
		assert.equal(equip.cellSize, 64)
		assert.equal(equip.grid, 16)
		assert.equal(equip.padding, 2)

		assert.equal(EquipIconsSlots.CellSize, 64)
		assert.equal(EquipIconsSlots.Grid, 16)
		assert.equal(EquipIconsSlots.Padding, 2)
		assert.equal(type(EquipIconsSlots.Slots), "table")
		assert.equal(type(EquipIconsPages), "table")
		local util = fs.readFile("src/ReplicatedStorage/Core/EquipIconUtil.luau") :: string
		assert.truthy(string.find(util, "createRegistry(Slots, Pages)", 1, true) ~= nil)

		local owner: { [number]: string } = {}
		for _, fileName in ipairs({ "WeaponDataSheet.txt", "ArmorPartDataSheet.txt", "AccessoryDataSheet.txt" }) do
			for _, id in ipairs(readIds(fileName)) do
				assert.falsy(owner[id], "id collision " .. tostring(id))
				owner[id] = fileName
			end
		end
	end)

	t.test("overdrive body auras resolve palettes, reduced rates, and reject unknown names", function()
		local names = {
			"VFX_Buff_Overdrive_Greatsword",
			"VFX_Buff_Overdrive_Hammer",
			"VFX_Buff_Overdrive_DualBlades",
			"VFX_Buff_Overdrive_Staff",
		}
		local expected = {
			VFX_Buff_Overdrive_Greatsword = {
				primary = { r = 255, g = 96, b = 48 },
				rim = { r = 255, g = 196, b = 64 },
			},
			VFX_Buff_Overdrive_Hammer = {
				primary = { r = 255, g = 190, b = 40 },
				rim = { r = 255, g = 235, b = 140 },
			},
			VFX_Buff_Overdrive_DualBlades = {
				primary = { r = 56, g = 216, b = 255 },
				rim = { r = 180, g = 120, b = 255 },
			},
			VFX_Buff_Overdrive_Staff = {
				primary = { r = 176, g = 96, b = 255 },
				rim = { r = 96, g = 235, b = 255 },
			},
		}
		local manifest = VfxContractRules.defaultZone1VfxManifest()
		local byName: { [string]: VfxContractRules.VfxManifestEntry } = {}
		for _, item in ipairs(manifest) do
			byName[item.vfxName] = item
		end
		for _, name in ipairs(names) do
			local entry = byName[name]
			assert.truthy(entry ~= nil, name)
			assert.equal(entry.category, "CombatHit")
			assert.equal(entry.essential, true)
			assert.equal(entry.defaultLifetimeSec, 4.5)
			assert.equal(entry.minCooldownSec, 0)
			local full = VfxContractRules.resolveCharacterAuraSpec(name, false)
			assert.truthy(full ~= nil)
			assert.equal(full.vfxName, name)
			assert.equal(full.primaryColor.r, expected[name].primary.r)
			assert.equal(full.primaryColor.g, expected[name].primary.g)
			assert.equal(full.primaryColor.b, expected[name].primary.b)
			assert.equal(full.rimColor.r, expected[name].rim.r)
			assert.equal(full.rimColor.g, expected[name].rim.g)
			assert.equal(full.rimColor.b, expected[name].rim.b)
			assert.equal(full.particleRate, 24)
			assert.equal(full.essential, true)
			assert.truthy(full.fillTransparency >= 0 and full.fillTransparency <= 1)
			local reduced = VfxContractRules.resolveCharacterAuraSpec(name, true)
			assert.truthy(reduced ~= nil)
			assert.equal(reduced.particleRate, 8)
			assert.equal(reduced.primaryColor.r, expected[name].primary.r)
		end
		assert.equal(VfxContractRules.resolveCharacterAuraSpec("", false), nil)
		assert.equal(VfxContractRules.resolveCharacterAuraSpec("   ", false), nil)
		assert.equal(VfxContractRules.resolveCharacterAuraSpec("VFX_Nope", false), nil)
		assert.equal(VfxContractRules.resolveCharacterAuraSpec(nil :: any, false), nil)
	end)

	local function ringSpec(lv: number, base: number?, reduced: boolean?): VfxContractRules.DummyTierRingSpec
		local spec = VfxContractRules.resolveDummyTierRingSpec(lv, base, reduced)
		assert.truthy(spec ~= nil, "missing ring spec for Lv." .. lv)
		return spec :: VfxContractRules.DummyTierRingSpec
	end

	t.test("resolveDummyTierRingSpec skips Lv.1..2 and escalates 120%-scaled rings for Lv.3..10", function()
		assert.equal(VfxContractRules.resolveDummyTierRingSpec(1, 12, false), nil)
		assert.equal(VfxContractRules.resolveDummyTierRingSpec(2, 12, false), nil)
		assert.equal(VfxContractRules.resolveDummyTierRingSpec(0, 12, false), nil)
		assert.equal(VfxContractRules.resolveDummyTierRingSpec(0 / 0, 12, false), nil)
		assert.equal(VfxContractRules.resolveDummyTierRingSpec(math.huge, 12, false), nil)

		assert.near(ringSpec(3).ringDiameterStuds, 16.8, 1e-6)
		assert.near(ringSpec(3, 0).ringDiameterStuds, 16.8, 1e-6)
		assert.near(ringSpec(3, 0 / 0).ringDiameterStuds, 16.8, 1e-6)
		assert.deepEqual(ringSpec(3).primaryColor, { r = 203, g = 213, b = 225 })
		assert.deepEqual(ringSpec(10).primaryColor, { r = 250, g = 204, b = 21 })

		for lv = 3, 10 do
			local s = ringSpec(lv, 12, false)
			local step = lv - 3
			assert.equal(s.tier, lv)
			assert.near(s.ringDiameterStuds, 14.4, 1e-6)
			assert.near(s.intensity, (lv - 2) / 8, 1e-6)
			assert.near(s.riseHeightStuds, (4.5 + step) * 1.2, 1e-6)
			assert.near(s.ringThicknessStuds, (0.18 + step * 0.042) * 1.2, 1e-6)
			assert.equal(s.particleCount, 10 + step * 5)
			assert.equal(s.emitterPoints, 6 + math.floor(step * 1.5))
			assert.near(s.durationSec, 0.45 + step * 0.05, 1e-6)
			assert.equal(s.hasDoubleRing, lv >= 6)
		end
	end)

	t.test("resolveDummyTierRingSpec reuses the Lv.10 look for Lv.11..15", function()
		for lv = 11, 15 do
			local expected = ringSpec(10)
			expected.tier = lv
			assert.deepEqual(ringSpec(lv), expected)
			assert.equal(ringSpec(lv).intensity, 1)
		end
	end)

	t.test("resolveDummyTierRingSpec adds distinct capped tiers for Lv.16..30", function()
		local bands = {
			{ 16, 18, 1.05, 1.15, 8 },
			{ 19, 22, 1.18, 1.26, 10 },
			{ 23, 26, 1.28, 1.35, 10 },
			{ 27, 30, 1.38, 1.45, 12 },
		}
		local seenColors: { [string]: boolean } = {}
		local prev = ringSpec(15)
		for _, band in ipairs(bands) do
			assert.near(ringSpec(band[1]).intensity, band[3], 1e-6)
			assert.near(ringSpec(band[2]).intensity, band[4], 1e-6)
			for lv = band[1], band[2] do
				local s = ringSpec(lv)
				assert.equal(s.tier, lv)
				assert.equal(s.pillarCount, band[5])
				assert.equal(s.hasDoubleRing, true)
				assert.truthy(s.intensity > prev.intensity)
				assert.truthy(s.riseHeightStuds > prev.riseHeightStuds)
				assert.truthy(s.particleCount > prev.particleCount)
				assert.truthy(s.emitterPoints >= prev.emitterPoints)
				assert.truthy(s.ringThicknessStuds > prev.ringThicknessStuds)
				assert.truthy(s.durationSec > prev.durationSec)
				assert.truthy(s.emitterPoints <= 18)
				assert.truthy(s.particleCount <= 60)
				assert.truthy(s.riseHeightStuds <= 17.5)
				local c = s.primaryColor
				local key = c.r .. "," .. c.g .. "," .. c.b
				assert.truthy(seenColors[key] == nil, "duplicate palette at Lv." .. lv)
				seenColors[key] = true
				prev = s
			end
		end
		assert.truthy(ringSpec(30).emitterPoints > ringSpec(15).emitterPoints)
		assert.deepEqual(ringSpec(999), ringSpec(30))
	end)

	t.test("resolveDummyTierRingSpec thins every tier when reducedVfx is on", function()
		for lv = 3, 30 do
			local full = ringSpec(lv, nil, false)
			local reduced = ringSpec(lv, nil, true)
			assert.equal(reduced.ringDiameterStuds, full.ringDiameterStuds)
			assert.equal(reduced.hasDoubleRing, false)
			assert.equal(reduced.pillarCount, math.floor(full.pillarCount / 2))
			assert.truthy(reduced.particleCount < full.particleCount)
			assert.truthy(reduced.emitterPoints < full.emitterPoints)
			assert.truthy(reduced.durationSec < full.durationSec)
		end
	end)

	t.test("computeGroundFeetY places charge rings under the feet and falls back safely", function()
		assert.near(VfxContractRules.computeGroundFeetY(10, 2, 2), 7.15, 1e-6)
		assert.near(VfxContractRules.computeGroundFeetY(10, 2, 2, 0.3), 7.3, 1e-6)
		assert.near(VfxContractRules.computeGroundFeetY(10, 2, nil), 7.3, 1e-6)
		assert.near(VfxContractRules.computeGroundFeetY(10, nil, 2), 7.3, 1e-6)
		assert.near(VfxContractRules.computeGroundFeetY(10, -1, 2), 7.3, 1e-6)
		assert.near(VfxContractRules.computeGroundFeetY(10, 2, -0.5), 7.3, 1e-6)
		assert.near(VfxContractRules.computeGroundFeetY(10, 0, 2), 7.3, 1e-6)
		assert.near(VfxContractRules.computeGroundFeetY(10, 2, 2, 0 / 0), 7.15, 1e-6)
		assert.equal(VfxContractRules.computeGroundFeetY(0 / 0, 2, 2), 0)
		assert.equal(VfxContractRules.computeGroundFeetY(math.huge, 2, 2), 0)
	end)
end
