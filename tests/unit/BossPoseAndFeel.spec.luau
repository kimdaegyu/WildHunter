--!strict

local BossPoseRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPoseRules")
local CombatFeelRules = require("../../src/ReplicatedStorage/Shared/Rules/CombatFeelRules")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")

local function dist(x: number, z: number, cx: number, cz: number): number
	local dx = x - cx
	local dz = z - cz
	return math.sqrt(dx * dx + dz * dz)
end

return function(t: any)
	local assert = t.assert

	t.test("pose: stunned and knocked-down are visually distinct", function()
		local stunned = BossPoseRules.resolveBossPose("Stunned", false)
		local down = BossPoseRules.resolveBossPose("KnockedDown", false)
		assert.equal(stunned.poseId, "Stunned")
		assert.equal(stunned.rootOffsetY, -0.35)
		assert.equal(stunned.pitchDeg, 22)
		assert.equal(stunned.rollDeg, 0)
		assert.equal(stunned.animClipName, "Boss_AshWyvern_Stun_Loop")
		assert.equal(stunned.statusTint, "Amber")
		assert.equal(down.poseId, "KnockedDown")
		assert.equal(down.rootOffsetY, -1.7)
		assert.equal(down.pitchDeg, 0)
		assert.equal(down.rollDeg, 85)
		assert.equal(down.animClipName, "Boss_AshWyvern_Knockdown_Loop")
		assert.equal(down.statusTint, "Cyan")
		assert.truthy(stunned.animClipName ~= down.animClipName)
		assert.truthy(stunned.rollDeg ~= down.rollDeg)
		assert.truthy(stunned.rootOffsetY ~= down.rootOffsetY)
	end)

	t.test("pose: dead, telegraph, attacking, enraged and neutral", function()
		local dead = BossPoseRules.resolveBossPose("Dead", true)
		assert.equal(dead.poseId, "Dead")
		assert.equal(dead.animClipName, "Boss_AshWyvern_Death")
		assert.equal(dead.statusTint, "None")

		local telegraph = BossPoseRules.resolveBossPose("Telegraph", false)
		assert.equal(telegraph.poseId, "Telegraph")
		assert.equal(telegraph.pitchDeg, -8)
		assert.equal(telegraph.statusTint, "None")
		assert.equal(BossPoseRules.resolveBossPose("Telegraph", true).statusTint, "Crimson")

		for _, phase in { "Active", "Recovery" } do
			local attacking = BossPoseRules.resolveBossPose(phase, true)
			assert.equal(attacking.poseId, "Attacking")
			assert.equal(attacking.pitchDeg, 10)
			assert.equal(attacking.statusTint, "Crimson")
			assert.equal(attacking.animClipName, "Boss_AshWyvern_Idle")
		end

		local idle = BossPoseRules.resolveBossPose("Idle", false)
		assert.equal(idle.poseId, "Neutral")
		assert.equal(idle.statusTint, "None")
		local enragedIdle = BossPoseRules.resolveBossPose("Idle", true)
		assert.equal(enragedIdle.poseId, "Enraged")
		assert.equal(enragedIdle.statusTint, "Crimson")
		assert.equal(BossPoseRules.resolveBossPose("Mystery", nil).poseId, "Neutral")

		local partBreak =
			BossPoseRules.resolveBossPose("PartBreak", true, "Boss_AshWyvern", "Boss_AshWyvern_ClawSwipe_01")
		assert.equal(partBreak.poseId, "PartBreak")
		assert.equal(partBreak.rootOffsetY, -0.25)
		assert.equal(partBreak.pitchDeg, -18)
		assert.equal(partBreak.rollDeg, 0)
		assert.equal(partBreak.animClipName, "Boss_AshWyvern_PartBreak")
		assert.equal(partBreak.statusTint, "Amber")
	end)

	t.test("pose: custom boss prefix is applied to clip names", function()
		assert.equal(BossPoseRules.resolveBossPose("Stunned", false, "Boss_Frost").animClipName, "Boss_Frost_Stun_Loop")
		assert.equal(BossPoseRules.resolveBossPose("Idle", false, "").animClipName, "Boss_AshWyvern_Idle")
	end)

	t.test("lunge: advances in direction when well inside the arena", function()
		local x, z = BossPoseRules.computeArenaClampedLunge(0, -110, 0, 1, 10, 0, -110, 64)
		assert.near(x, 0, 1e-9)
		assert.near(z, -100, 1e-9)
		local nx, nz = BossPoseRules.computeArenaClampedLunge(0, -110, 3, 4, 10, 0, -110, 64)
		assert.near(nx, 6, 1e-9)
		assert.near(nz, -102, 1e-9)
	end)

	t.test("lunge: 28 stud lunge near the arena edge clamps to 58 from center", function()
		local cx, cz = 0, -110
		local x, z = BossPoseRules.computeArenaClampedLunge(0, cz + 50, 0, 1, 28, cx, cz, 64)
		assert.near(dist(x, z, cx, cz), 58, 1e-6)
		assert.near(z, cz + 58, 1e-6)
		local layout = DungeonLayoutRules.computeFloorLayout(1, 0, 500)
		assert.truthy(DungeonLayoutRules.isInsideBossArena(x, z, layout))
		local mx, mz = BossPoseRules.computeArenaClampedLunge(0, cz + 50, 0, 1, 28, cx, cz, 64, 10)
		assert.near(dist(mx, mz, cx, cz), 54, 1e-6)
	end)

	t.test("lunge: invalid inputs are safe", function()
		local nan = 0 / 0
		local x, z = BossPoseRules.computeArenaClampedLunge(nan, 5, 0, 1, 10, 0, 0, 64)
		assert.truthy(x ~= x)
		assert.equal(z, 5)
		local ox, oz = BossPoseRules.computeArenaClampedLunge(3, 4, 0, 1, -5, 0, 0, 64)
		assert.equal(ox, 3)
		assert.equal(oz, 4)
		local zx, zz = BossPoseRules.computeArenaClampedLunge(3, 4, 0, 1, 0, 0, 0, 64)
		assert.equal(zx, 3)
		assert.equal(zz, 4)
		local hx, hz = BossPoseRules.computeArenaClampedLunge(3, 4, 0, 1, math.huge, 0, 0, 64)
		assert.equal(hx, 3)
		assert.equal(hz, 4)
		-- Zero or NaN direction falls back to +Z.
		local fx, fz = BossPoseRules.computeArenaClampedLunge(0, 0, 0, 0, 5, 0, 0, 64)
		assert.near(fx, 0, 1e-9)
		assert.near(fz, 5, 1e-9)
		local gx, gz = BossPoseRules.computeArenaClampedLunge(0, 0, nan, nan, 5, 0, 0, 64)
		assert.near(gx, 0, 1e-9)
		assert.near(gz, 5, 1e-9)
		-- Tiny arena never pushes outside the center.
		local tx, tz = BossPoseRules.computeArenaClampedLunge(0, 0, 1, 0, 5, 0, 0, 3)
		assert.near(tx, 0, 1e-9)
		assert.near(tz, 0, 1e-9)
	end)

	t.test("telegraph: legacy fallback when MHW fields are missing", function()
		local spec = BossPoseRules.telegraphSpecForPattern({ patternCode = "ClawSwipe" })
		local legacy = DungeonLayoutRules.getTelegraphSpec("ClawSwipe")
		assert.deepEqual(spec, legacy)
		local bad = BossPoseRules.telegraphSpecForPattern({
			patternCode = "TailSweep",
			telegraphShape = "Circle",
			hitboxRange = -4,
		})
		assert.deepEqual(bad, DungeonLayoutRules.getTelegraphSpec("TailSweep"))
		local nanRange = BossPoseRules.telegraphSpecForPattern({
			patternCode = "TailSweep",
			telegraphShape = "Circle",
			hitboxRange = 0 / 0,
		})
		assert.deepEqual(nanRange, DungeonLayoutRules.getTelegraphSpec("TailSweep"))
		local unknown = BossPoseRules.telegraphSpecForPattern({
			patternCode = "TailSweep",
			telegraphShape = "Blob",
			hitboxRange = 10,
		})
		assert.deepEqual(unknown, DungeonLayoutRules.getTelegraphSpec("TailSweep"))
	end)

	t.test("telegraph: Circle, Ring, Line and Cone convert from MHW fields", function()
		local circle = BossPoseRules.telegraphSpecForPattern({
			patternCode = "TailSweep",
			telegraphShape = "Circle",
			hitboxRange = 20,
		})
		assert.equal(circle.shape, "Circle")
		assert.equal(circle.radius, 20)
		assert.equal(circle.length, 20)
		assert.equal(circle.width, 20)
		assert.equal(circle.halfAngleDeg, 180)

		local ring = BossPoseRules.telegraphSpecForPattern({
			patternCode = "AshRoarSlam",
			telegraphShape = "Ring",
			hitboxRange = 30,
		})
		assert.equal(ring.shape, "Circle")
		assert.equal(ring.radius, 30)

		local line = BossPoseRules.telegraphSpecForPattern({
			patternCode = "LungingBite",
			telegraphShape = "Line",
			hitboxRange = 40,
			hitboxWidth = 9,
		})
		assert.equal(line.shape, "Rect")
		assert.equal(line.length, 40)
		assert.equal(line.radius, 40)
		assert.equal(line.width, 9)
		assert.equal(line.halfAngleDeg, 20)
		local lineDefaultWidth = BossPoseRules.telegraphSpecForPattern({
			patternCode = "LungingBite",
			telegraphShape = "Line",
			hitboxRange = 40,
		})
		assert.equal(lineDefaultWidth.width, DungeonLayoutRules.getTelegraphSpec("LungingBite").width)

		local cone = BossPoseRules.telegraphSpecForPattern({
			patternCode = "ClawSwipe",
			telegraphShape = "Cone",
			hitboxRange = 18,
			hitboxWidth = 90,
		})
		assert.equal(cone.shape, "Cone")
		assert.equal(cone.length, 18)
		assert.equal(cone.halfAngleDeg, 45)
		assert.equal(cone.width, DungeonLayoutRules.getTelegraphSpec("ClawSwipe").width)
		local coneDefault = BossPoseRules.telegraphSpecForPattern({
			patternCode = "ClawSwipe",
			telegraphShape = "Cone",
			hitboxRange = 18,
		})
		assert.equal(coneDefault.halfAngleDeg, 55)
		local coneNarrow = BossPoseRules.telegraphSpecForPattern({
			patternCode = "ClawSwipe",
			telegraphShape = "Cone",
			hitboxRange = 18,
			hitboxWidth = 2,
		})
		assert.equal(coneNarrow.halfAngleDeg, 5)
		local coneWide = BossPoseRules.telegraphSpecForPattern({
			patternCode = "ClawSwipe",
			telegraphShape = "Cone",
			hitboxRange = 18,
			hitboxWidth = 999,
		})
		assert.equal(coneWide.halfAngleDeg, 180)

		-- Converted specs still work with the containment test.
		assert.truthy(DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 0, 35, line))
		assert.truthy(not DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, 0, 45, line))
	end)

	t.test("feel: shake presets map to the spec table", function()
		local expected = {
			None = { 0, 0, 0 },
			Light = { 0.14, 0.10, 26 },
			Medium = { 0.30, 0.15, 24 },
			Heavy = { 0.55, 0.22, 22 },
			Ultra = { 0.85, 0.30, 20 },
		}
		for preset, values in expected do
			local impulse = CombatFeelRules.getShakeForPreset(preset, true, false)
			assert.near(impulse.amplitudeStuds, values[1], 1e-9)
			assert.near(impulse.durationSec, values[2], 1e-9)
			assert.near(impulse.frequencyHz, values[3], 1e-9)
		end
		local omitted = CombatFeelRules.getShakeForPreset("Heavy", nil, nil)
		assert.near(omitted.amplitudeStuds, 0.55, 1e-9)
	end)

	t.test("feel: shake respects cameraShake off, reducedVfx and unknown presets", function()
		local off = CombatFeelRules.getShakeForPreset("Ultra", false, false)
		assert.equal(off.amplitudeStuds, 0)
		assert.equal(off.durationSec, 0)
		assert.equal(off.frequencyHz, 0)
		local reduced = CombatFeelRules.getShakeForPreset("Heavy", true, true)
		assert.near(reduced.amplitudeStuds, 0.55 * 0.4, 1e-9)
		assert.near(reduced.durationSec, 0.22, 1e-9)
		for _, bad in { "Bogus", "", "light" } do
			local impulse = CombatFeelRules.getShakeForPreset(bad, true, false)
			assert.equal(impulse.amplitudeStuds, 0)
			assert.equal(impulse.durationSec, 0)
		end
		local nilPreset = CombatFeelRules.getShakeForPreset(nil, true, false)
		assert.equal(nilPreset.amplitudeStuds, 0)
	end)

	t.test("feel: per-move hitstop scales time and clamps", function()
		assert.equal(CombatFeelRules.MAX_MOVE_HITSTOP_SEC, 0.12)
		assert.equal(CombatFeelRules.MAX_HITSTOP_SEC, 0.085)

		local heavy = CombatFeelRules.getHitstopForSeconds(0.1, false)
		assert.near(heavy.durationSec, 0.1, 1e-9)
		assert.equal(heavy.timeScale, 0.06)
		local mid = CombatFeelRules.getHitstopForSeconds(0.06, false)
		assert.near(mid.durationSec, 0.06, 1e-9)
		assert.equal(mid.timeScale, 0.12)
		local light = CombatFeelRules.getHitstopForSeconds(0.03, false)
		assert.near(light.durationSec, 0.03, 1e-9)
		assert.equal(light.timeScale, 0.22)

		local capped = CombatFeelRules.getHitstopForSeconds(0.5, false)
		assert.near(capped.durationSec, 0.12, 1e-9)
		assert.equal(capped.timeScale, 0.06)

		-- Reduced VFX halves the duration but keeps the raw-tier time scale.
		local reduced = CombatFeelRules.getHitstopForSeconds(0.1, true)
		assert.near(reduced.durationSec, 0.05, 1e-9)
		assert.equal(reduced.timeScale, 0.06)

		for _, bad in { 0, -1, 0 / 0, math.huge, -math.huge } do
			local spec = CombatFeelRules.getHitstopForSeconds(bad, false)
			assert.equal(spec.durationSec, 0)
			assert.equal(spec.timeScale, 1)
		end
		local missing = CombatFeelRules.getHitstopForSeconds(nil, false)
		assert.equal(missing.durationSec, 0)
		assert.equal(missing.timeScale, 1)
	end)
end
