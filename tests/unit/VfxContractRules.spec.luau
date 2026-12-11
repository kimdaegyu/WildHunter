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
	"VFX_Seal_HeadCrown",
	"VFX_Seal_BackChains",
	"VFX_Seal_TailShackle",
	"VFX_Player_Hit",
	"VFX_Player_LaunchDust",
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

	t.test("manifest has the 26 unique Zone 1 VFX with spec categories", function()
		local manifest = VfxContractRules.defaultZone1VfxManifest()
		assert.equal(#manifest, 26)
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
		assert.equal(counts.CombatHit, 9)
		assert.equal(counts.WeaponTrail, 4)
		assert.equal(counts.Telegraph, 3)
		assert.equal(counts.World, 10)
		assert.falsy(VfxContractRules.isKnownVfx("VFX_Nope"))
		assert.falsy(VfxContractRules.isKnownVfx(nil :: any))
	end)

	t.test("manifest returns a fresh table on every call", function()
		local first = VfxContractRules.defaultZone1VfxManifest()
		first[1].vfxName = "Mutated"
		table.remove(first, 2)
		local second = VfxContractRules.defaultZone1VfxManifest()
		assert.equal(#second, 26)
		assert.equal(second[1].vfxName, "VFX_Hit_Normal")
		assert.equal(second[2].vfxName, "VFX_Hit_Crit")
	end)

	t.test("boss seal resolver maps restraint styles and ignores none", function()
		assert.equal(VfxContractRules.resolveBossSealVfx("HeadCrown"), "VFX_Seal_HeadCrown")
		assert.equal(VfxContractRules.resolveBossSealVfx("BackChains"), "VFX_Seal_BackChains")
		assert.equal(VfxContractRules.resolveBossSealVfx("TailShackle"), "VFX_Seal_TailShackle")
		assert.equal(VfxContractRules.resolveBossSealVfx("None"), nil)
		assert.equal(VfxContractRules.resolveBossSealVfx(""), nil)
		assert.equal(VfxContractRules.resolveBossSealVfx(nil), nil)
		assert.truthy(VfxContractRules.isKnownVfx("VFX_Seal_HeadCrown"))
		assert.truthy(VfxContractRules.isKnownVfx("VFX_Seal_BackChains"))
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
end
