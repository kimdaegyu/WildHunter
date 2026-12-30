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

	t.test("break part host resolution prefers parent limb and maps standard R15 fallbacks", function()
		assert.deepEqual(BossPoseRules.resolveBreakPartHostCandidates("Head", "Part_Head", "Head"), { "Head" })
		assert.deepEqual(
			BossPoseRules.resolveBreakPartHostCandidates("Back", "Part_Back", "UpperTorso"),
			{ "UpperTorso", "Torso" }
		)
		assert.deepEqual(
			BossPoseRules.resolveBreakPartHostCandidates("Leg", "Part_LegL", "LeftLowerLeg"),
			{ "LeftLowerLeg", "LeftUpperLeg", "Left Leg" }
		)
		assert.deepEqual(
			BossPoseRules.resolveBreakPartHostCandidates("Leg", "Part_LegR", "RightLowerLeg"),
			{ "RightLowerLeg", "RightUpperLeg", "Right Leg" }
		)
		assert.deepEqual(
			BossPoseRules.resolveBreakPartHostCandidates("Tail", "boss1_tail", nil),
			{ "LowerTorso", "Torso" }
		)
		-- Custom parent limb goes first, HumanoidRootPart is never returned as a limb candidate.
		assert.deepEqual(
			BossPoseRules.resolveBreakPartHostCandidates("Head", "Part_Head", "CustomSkull"),
			{ "CustomSkull", "Head" }
		)
		assert.deepEqual(
			BossPoseRules.resolveBreakPartHostCandidates("Back", "Part_Back", "HumanoidRootPart"),
			{ "UpperTorso", "Torso" }
		)
		assert.deepEqual(BossPoseRules.resolveBreakPartHostCandidates("Leg", "Part_Leg", nil), {
			"LeftLowerLeg",
			"RightLowerLeg",
			"LowerTorso",
		})
		assert.deepEqual(BossPoseRules.resolveBreakPartHostCandidates(nil, nil, nil), {})
	end)

	t.test("animated ground offset drops lying KnockedDown/Dead rigs and respects live bounds", function()
		-- Standing / attack phases stay at standing root Y (0 offset).
		for _, phase in { "Idle", "Neutral", "Enraged", "Telegraph", "Active", "Recovery", "Flinch", "PartBreak" } do
			assert.equal(BossPoseRules.resolveAnimatedGroundOffsetY(phase, 7.2, 3.0, 3.2), 0, phase)
		end

		-- KnockedDown with live server bounds drops exactly to place the lowest animated point on the floor.
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("KnockedDown", 7.2, 3.0, 3.2), -4.0, 1e-6)
		-- KnockedDown before server bounds update (still at standing 7.2 or nil) falls back to lyingHalfHeight.
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("KnockedDown", 7.2, 3.0, 7.2), -4.2, 1e-6)
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("KnockedDown", 7.2, 3.0, nil), -4.2, 1e-6)
		-- Dead also grounds instead of floating.
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("Dead", 7.2, 3.0, nil), -4.2, 1e-6)
		-- Default lying ratio (~0.42) is used when lyingHalfHeight is omitted.
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("KnockedDown", 10.0, nil, nil), -5.8, 1e-6)

		-- Stunned grounds when live animation lowers the rig (kneeling/collapsed), stays 0 when standing dizzy.
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("Stunned", 7.2, 3.0, 4.1), -3.1, 1e-6)
		assert.equal(BossPoseRules.resolveAnimatedGroundOffsetY("Stunned", 7.2, 3.0, 7.1), 0)
		assert.equal(BossPoseRules.resolveAnimatedGroundOffsetY("Stunned", 7.2, 3.0, nil), 0)

		-- Extreme / invalid inputs clamp safely and never return NaN or positive lift.
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("KnockedDown", 7.2, 3.0, -5.0), 1.5 - 7.2, 1e-6)
		assert.equal(BossPoseRules.resolveAnimatedGroundOffsetY("KnockedDown", 0, 3.0, 1.0), 0)
		assert.equal(BossPoseRules.resolveAnimatedGroundOffsetY("KnockedDown", -2, 3.0, 1.0), 0)
		assert.equal(BossPoseRules.resolveAnimatedGroundOffsetY("KnockedDown", 0 / 0, 3.0, 1.0), 0)
	end)

	t.test("collapsed torso grounding ignores dangling limbs and elevated root animations", function()
		-- Torso tilt threshold (~45 deg from vertical).
		assert.equal(BossPoseRules.isTorsoCollapsed(1.0), false)
		assert.equal(BossPoseRules.isTorsoCollapsed(0.85), false)
		assert.equal(BossPoseRules.isTorsoCollapsed(0.7), true)
		assert.equal(BossPoseRules.isTorsoCollapsed(0.05), true)
		assert.equal(BossPoseRules.isTorsoCollapsed(-0.1), true)
		assert.equal(BossPoseRules.isTorsoCollapsed(nil), false)
		assert.equal(BossPoseRules.isTorsoCollapsed(0 / 0), false)

		-- Ellipsoid half-Y avoids box-corner inflation on tilted meshes.
		assert.near(BossPoseRules.computeEllipsoidHalfY(1, 0, 0, 5.36, 5.75, 5.03, 1), 5.36, 1e-6)
		local sin60 = math.sin(math.rad(60))
		local cos60 = math.cos(math.rad(60))
		local tiltedFull = BossPoseRules.computeEllipsoidHalfY(sin60, cos60, 0, 5.36, 5.75, 5.03, 1)
		local boxCornerL1 = sin60 * 5.36 + cos60 * 5.75
		assert.truthy(tiltedFull < boxCornerL1 - 1.5)
		assert.near(
			BossPoseRules.computeEllipsoidHalfY(1, 0, 0, 5.36, 5.75, 5.03, BossPoseRules.CORE_SURFACE_FILL),
			5.36 * BossPoseRules.CORE_SURFACE_FILL,
			1e-6
		)
		assert.equal(BossPoseRules.computeEllipsoidHalfY(0 / 0, 0, 0, 5, 5, 5, 1), 0)

		-- KnockedDown on Boss_AshWyvern (standingFootOffset=10.8, lyingHalfHeight=3.4):
		-- Dangling LeftHand yields liveBottomOffset=9.8, while collapsed torso coreBottomOffset=5.2.
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("KnockedDown", 10.8, 3.4, 9.8, 5.2, true), -5.6, 1e-6)
		-- Animation lifting pelvis above HRP (negative coreBottomOffset=-1.2) drops fully to place torso on floor.
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("KnockedDown", 10.8, 3.4, 4.5, -1.2, true), -12.0, 1e-6)
		-- Extreme negative coreBottomOffset clamps at -standingFootOffset (never drops unbounded).
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("KnockedDown", 10.8, 3.4, 0, -50.0, true), -21.6, 1e-6)
		-- Frame 0 / blend-in before torso tilts drops immediately to lyingHalfHeight (ignores dangling arm).
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("KnockedDown", 10.8, 3.4, 9.8, 4.3, false), -7.4, 1e-6)
		-- Dead also grounds to collapsed torso core.
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("Dead", 10.8, 3.4, 9.5, 4.8, true), -6.0, 1e-6)

		-- Stunned: collapsed stun grounds to torso core (ignores dangling limbs),
		-- upright standing stun stays at 0 (never buries legs), kneeling stun drops to knees.
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("Stunned", 10.8, 3.4, 9.8, 5.2, true), -5.6, 1e-6)
		assert.equal(BossPoseRules.resolveAnimatedGroundOffsetY("Stunned", 10.8, 3.4, 10.7, 4.3, false), 0)
		assert.near(BossPoseRules.resolveAnimatedGroundOffsetY("Stunned", 10.8, 3.4, 6.5, 4.3, false), -4.3, 1e-6)
	end)

	t.test("standing ground correction lifts sunk skinned bosses and ignores CC/Dead phases", function()
		for _, phase in { "Idle", "Telegraph", "Active", "Recovery", "Flinch", "PartBreak" } do
			assert.equal(BossPoseRules.resolveStandingGroundCorrectionY(phase, 7.2, 7.2), 0, phase)
			assert.equal(BossPoseRules.resolveStandingGroundCorrectionY(phase, 7.2, 7.45), 0, phase)
			assert.near(BossPoseRules.resolveStandingGroundCorrectionY(phase, 7.2, 8.0), 0.8, 1e-9)
			assert.near(BossPoseRules.resolveStandingGroundCorrectionY(phase, 7.2, 20.0), 7.2, 1e-9)
		end
		assert.equal(BossPoseRules.resolveStandingGroundCorrectionY("KnockedDown", 7.2, 9.0), 0)
		assert.equal(BossPoseRules.resolveStandingGroundCorrectionY("Stunned", 7.2, 9.0), 0)
		assert.equal(BossPoseRules.resolveStandingGroundCorrectionY("Dead", 7.2, 9.0), 0)
		assert.equal(BossPoseRules.resolveStandingGroundCorrectionY("Idle", 0, 8.0), 0)
		assert.equal(BossPoseRules.resolveStandingGroundCorrectionY("Idle", -2, 8.0), 0)
		assert.equal(BossPoseRules.resolveStandingGroundCorrectionY("Idle", 0 / 0, 8.0), 0)
		assert.equal(BossPoseRules.resolveStandingGroundCorrectionY("Idle", 7.2, nil), 0)
		assert.equal(BossPoseRules.resolveStandingGroundCorrectionY("Idle", 7.2, 0 / 0), 0)
		assert.equal(BossPoseRules.resolveStandingGroundCorrectionY("Idle", 7.2, math.huge), 0)
		assert.equal(BossPoseRules.resolveStandingGroundCorrectionY("Idle", 7.2, 6.0), 0)
	end)

	t.test("skinned knockdown pose is 90 deg face-down and rests flush on the floor", function()
		local useFaceDown, pitchDeg, rollDeg, rootOffsetY =
			BossPoseRules.resolveSkinnedKnockdownPose("KnockedDown", 7.2, 3.0)
		assert.equal(useFaceDown, true)
		assert.equal(pitchDeg, 90)
		assert.equal(rollDeg, 0)
		assert.near(rootOffsetY, 3.0 - 7.2, 1e-9)

		local defaultUse, defaultPitch, defaultRoll, defaultOffset =
			BossPoseRules.resolveSkinnedKnockdownPose("KnockedDown", 7.2, nil)
		assert.equal(defaultUse, true)
		assert.equal(defaultPitch, 90)
		assert.equal(defaultRoll, 0)
		assert.near(defaultOffset, 7.2 * 0.42 - 7.2, 1e-9)

		local _, _, _, minOffset = BossPoseRules.resolveSkinnedKnockdownPose("KnockedDown", 7.2, 0.1)
		assert.near(minOffset, 1.35 - 7.2, 1e-9)
		-- Allows lifting above standingFootOffset (clamped to 2.5x) so deep bone clearance never sinks underground.
		local _, _, _, maxOffset = BossPoseRules.resolveSkinnedKnockdownPose("KnockedDown", 7.2, 20)
		assert.near(maxOffset, 7.2 * 2.5 - 7.2, 1e-9)

		for _, phase in { "Idle", "Stunned", "Dead", "Telegraph", "Active", "Flinch", "PartBreak" } do
			local use, pitch, roll, offset = BossPoseRules.resolveSkinnedKnockdownPose(phase, 7.2, 3.0)
			assert.equal(use, false, phase)
			assert.equal(pitch, 0, phase)
			assert.equal(roll, 0, phase)
			assert.equal(offset, 0, phase)
		end

		local zeroUse, zeroPitch, zeroRoll, zeroOffset =
			BossPoseRules.resolveSkinnedKnockdownPose("KnockedDown", 0, 3.0)
		assert.equal(zeroUse, true)
		assert.equal(zeroPitch, 90)
		assert.equal(zeroRoll, 0)
		assert.equal(zeroOffset, 0)
		local negUse, _, _, negOffset = BossPoseRules.resolveSkinnedKnockdownPose("KnockedDown", -2, 3.0)
		assert.equal(negUse, true)
		assert.equal(negOffset, 0)
		local nanUse, nanPitch, _, nanOffset = BossPoseRules.resolveSkinnedKnockdownPose("KnockedDown", 0 / 0, 3.0)
		assert.equal(nanUse, true)
		assert.equal(nanPitch, 90)
		assert.equal(nanOffset, 0)

		local down = BossPoseRules.resolveBossPose("KnockedDown", false)
		assert.equal(down.rootOffsetY, -1.7)
		assert.equal(down.pitchDeg, 0)
		assert.equal(down.rollDeg, 85)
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

	t.test("computeSkinnedBossTorsoHalfExtent uses min axis, clamps, and rejects bad sizes", function()
		assert.near(BossPoseRules.computeSkinnedBossTorsoHalfExtent(10, 4) :: number, 2.6, 1e-9)
		assert.near(BossPoseRules.computeSkinnedBossTorsoHalfExtent(4, 10) :: number, 2.6, 1e-9)
		assert.equal(BossPoseRules.computeSkinnedBossTorsoHalfExtent(1, 1), 1.8)
		assert.equal(BossPoseRules.computeSkinnedBossTorsoHalfExtent(20, 20), 5.0)
		assert.equal(BossPoseRules.computeSkinnedBossTorsoHalfExtent(0, 4), nil)
		assert.equal(BossPoseRules.computeSkinnedBossTorsoHalfExtent(4, 0), nil)
		assert.equal(BossPoseRules.computeSkinnedBossTorsoHalfExtent(-3, 4), nil)
		assert.equal(BossPoseRules.computeSkinnedBossTorsoHalfExtent(0 / 0, 4), nil)
		assert.equal(BossPoseRules.computeSkinnedBossTorsoHalfExtent(4, math.huge), nil)
		assert.equal(BossPoseRules.computeSkinnedBossTorsoHalfExtent(-math.huge, 4), nil)
	end)

	t.test("smoothing: computeBossCoreRadius derives, clamps and defaults", function()
		assert.near(BossPoseRules.computeBossCoreRadius(10.8), 4.86, 1e-9)
		assert.equal(BossPoseRules.computeBossCoreRadius(1), 2.5)
		assert.equal(BossPoseRules.computeBossCoreRadius(100), 6.0)
		for _, bad in { 0, -3, 0 / 0, math.huge, -math.huge } do
			assert.equal(BossPoseRules.computeBossCoreRadius(bad), 4.5)
		end
		assert.equal(BossPoseRules.computeBossCoreRadius(nil), 4.5)

		assert.equal(BossPoseRules.MIN_TORSO_BARRIER_RADIUS, 3.0)
		assert.equal(BossPoseRules.MAX_TORSO_BARRIER_RADIUS, 6.2)
		assert.near(BossPoseRules.computeBossCoreRadius(10.8, 1.0), 4.86, 1e-9)
		assert.equal(BossPoseRules.computeBossCoreRadius(nil, 1.0), 3.0)
		local ash = BossPoseRules.computeBossCoreRadius(10.8, 4.8)
		assert.truthy(ash >= 5.7 and ash <= 6.2)
		assert.near(ash, math.max(10.8 * 0.45, 4.8 + 1.1), 1e-9)
		assert.equal(BossPoseRules.computeBossCoreRadius(10.8, 8.0), 6.2)
		assert.equal(BossPoseRules.computeBossCoreRadius(2.0, 1.2), 3.0)
		assert.near(BossPoseRules.computeBossCoreRadius(nil, 4.6), 5.7, 1e-9)
		for _, bad in { 0, -3, 0 / 0, math.huge, -math.huge } do
			assert.near(BossPoseRules.computeBossCoreRadius(10.8, bad), 4.86, 1e-9)
			assert.equal(BossPoseRules.computeBossCoreRadius(nil, bad), 4.5)
		end
	end)

	local function transform(x: number, y: number, z: number, yaw: number, pitch: number?, roll: number?)
		return { x = x, y = y, z = z, yaw = yaw, pitchDeg = pitch or 0, rollDeg = roll or 0 }
	end

	t.test("smoothing: stepSmoothedBossTransform converges at 60Hz without overshoot", function()
		local current = transform(0, 0, 0, 0)
		local target = transform(10, -2, 6, 1, 20, 85)
		local snapshot = transform(0, 0, 0, 0)
		local previousX = 0
		for _ = 1, 6 do
			current = BossPoseRules.stepSmoothedBossTransform(current, target, 1 / 60)
			assert.truthy(current.x > previousX)
			assert.truthy(current.x < target.x)
			previousX = current.x
		end
		-- ~0.1s at posRate 18 converges ~83% of the gap.
		assert.near(current.x, 10 * (1 - math.exp(-1.8)), 1e-6)
		assert.near(current.y, -2 * (1 - math.exp(-1.4)), 1e-6)
		assert.near(current.yaw, 1 * (1 - math.exp(-1.2)), 1e-6)
		assert.near(current.pitchDeg, 20 * (1 - math.exp(-1.4)), 1e-6)
		assert.near(current.rollDeg, 85 * (1 - math.exp(-1.4)), 1e-6)

		-- Framerate independence: one 0.1s step equals six 1/60s steps.
		local single = BossPoseRules.stepSmoothedBossTransform(snapshot, target, 0.1)
		assert.near(single.x, current.x, 1e-6)

		-- Inputs are never mutated.
		assert.equal(snapshot.x, 0)
		assert.equal(target.x, 10)

		-- Long convergence lands exactly on the target (epsilon snap).
		local settled = current
		for _ = 1, 600 do
			settled = BossPoseRules.stepSmoothedBossTransform(settled, target, 1 / 60)
		end
		assert.equal(settled.x, 10)
		assert.equal(settled.y, -2)
		assert.equal(settled.yaw, 1)
		assert.equal(settled.rollDeg, 85)
	end)

	t.test("smoothing: yaw takes the shortest path across the +-pi wrap", function()
		local current = transform(0, 0, 0, math.pi - 0.1)
		local target = transform(0, 0, 0, -math.pi + 0.1)
		local nextTransform = BossPoseRules.stepSmoothedBossTransform(current, target, 1 / 60)
		-- Shortest delta is +0.2 rad (through pi), so yaw increases instead of swinging -6.08 rad backwards.
		assert.truthy(nextTransform.yaw > current.yaw)
		assert.truthy(nextTransform.yaw - current.yaw < 0.2)
		local reverse = BossPoseRules.stepSmoothedBossTransform(target, current, 1 / 60)
		assert.truthy(reverse.yaw < target.yaw)
	end)

	t.test("smoothing: respawn snap, dt guards and custom config", function()
		local current = transform(0, 0, 0, 0)
		local farTarget = transform(60, 0, 0, 2)
		local snapped = BossPoseRules.stepSmoothedBossTransform(current, farTarget, 1 / 60)
		assert.equal(snapped.x, 60)
		assert.equal(snapped.yaw, 2)
		assert.truthy(snapped ~= farTarget)

		local target = transform(5, 1, 5, 0.5)
		for _, badDt in { 0, -1, 0 / 0, math.huge } do
			local kept = BossPoseRules.stepSmoothedBossTransform(current, target, badDt)
			assert.equal(kept.x, 0)
			assert.equal(kept.y, 0)
			assert.truthy(kept ~= current)
		end

		-- Non-finite current snaps to the target.
		local broken = transform(0 / 0, 0, 0, 0)
		local recovered = BossPoseRules.stepSmoothedBossTransform(broken, target, 0)
		assert.equal(recovered.x, 5)
		assert.equal(recovered.z, 5)

		-- dt is clamped to 0.25s.
		local clamped = BossPoseRules.stepSmoothedBossTransform(current, target, 10)
		local expected = BossPoseRules.stepSmoothedBossTransform(current, target, 0.25)
		assert.near(clamped.x, expected.x, 1e-9)

		-- Custom config: slower rate and tighter snap distance.
		local slow = BossPoseRules.stepSmoothedBossTransform(current, target, 0.1, { posRate = 1 })
		assert.near(slow.x, 5 * (1 - math.exp(-0.1)), 1e-9)
		local tightSnap =
			BossPoseRules.stepSmoothedBossTransform(current, transform(9, 0, 0, 0), 0.1, { snapDistance = 5 })
		assert.equal(tightSnap.x, 9)
	end)

	t.test("softbody: pushes players radially out of the boss core", function()
		local x, z, pushed = BossPoseRules.computeSoftBodyPushout(1, 0, 0, 0, 4)
		assert.truthy(pushed)
		assert.near(x, 4, 1e-9)
		assert.near(z, 0, 1e-9)

		local dx, dz, diagonalPushed = BossPoseRules.computeSoftBodyPushout(11, 12, 10, 10, 5)
		assert.truthy(diagonalPushed)
		assert.near(dist(dx, dz, 10, 10), 5, 1e-9)
		assert.truthy(dx > 10 and dz > 10)

		-- Outside or exactly on the radius is untouched.
		local ox, oz, outsidePushed = BossPoseRules.computeSoftBodyPushout(6, 0, 0, 0, 4)
		assert.equal(ox, 6)
		assert.equal(oz, 0)
		assert.falsy(outsidePushed)
		local _, _, edgePushed = BossPoseRules.computeSoftBodyPushout(4, 0, 0, 0, 4)
		assert.falsy(edgePushed)
	end)

	t.test("softbody: dead-center push, dodge i-frame pass-through and NaN/Inf guards", function()
		local cx, cz, centerPushed = BossPoseRules.computeSoftBodyPushout(3, 7, 3, 7, 4.8)
		assert.truthy(centerPushed)
		assert.equal(cx, 3)
		assert.near(cz, 11.8, 1e-9)

		local px, pz, passed = BossPoseRules.computeSoftBodyPushout(1, 0, 0, 0, 4, true)
		assert.equal(px, 1)
		assert.equal(pz, 0)
		assert.falsy(passed)

		local _, _, zeroRadius = BossPoseRules.computeSoftBodyPushout(0.5, 0, 0, 0, 0)
		assert.falsy(zeroRadius)
		local _, _, negativeRadius = BossPoseRules.computeSoftBodyPushout(0.5, 0, 0, 0, -2)
		assert.falsy(negativeRadius)
		for _, bad in { 0 / 0, math.huge, -math.huge } do
			local bx, bz, badPushed = BossPoseRules.computeSoftBodyPushout(bad, 0, 0, 0, 4)
			assert.falsy(badPushed)
			assert.equal(bz, 0)
			assert.truthy(bx ~= bx or math.abs(bx) == math.huge)
			local _, _, badBoss = BossPoseRules.computeSoftBodyPushout(1, 0, bad, 0, 4)
			assert.falsy(badBoss)
			local _, _, badRadius = BossPoseRules.computeSoftBodyPushout(1, 0, 0, 0, bad)
			assert.falsy(badRadius)
		end
	end)

	t.test("camera fade: ramps from 0 outside to max inside the torso core", function()
		local max = BossPoseRules.MAX_CAMERA_FADE
		assert.equal(max, 1.0)
		-- inner 4, outer 8, boss at origin.
		assert.equal(BossPoseRules.resolveCameraCoreFadeAlpha(20, 0, 0, 0, 0, 0, 4, 8), 0)
		assert.equal(BossPoseRules.resolveCameraCoreFadeAlpha(8, 0, 0, 0, 0, 0, 4, 8), 0)
		assert.near(BossPoseRules.resolveCameraCoreFadeAlpha(6, 0, 0, 0, 0, 0, 4, 8), max * 0.5, 1e-9)
		assert.equal(BossPoseRules.resolveCameraCoreFadeAlpha(4, 0, 0, 0, 0, 0, 4, 8), max)
		assert.equal(BossPoseRules.resolveCameraCoreFadeAlpha(0, 0, 0, 0, 0, 0, 4, 8), max)
		-- 3D distance: a camera 3 above and 4 beside is 5 away (alpha = (8-5)/4 * max).
		assert.near(BossPoseRules.resolveCameraCoreFadeAlpha(4, 3, 0, 0, 0, 0, 4, 8), max * 0.75, 1e-9)
		-- Inner radius larger than outer is clamped; zero-width ramp returns max inside.
		assert.equal(BossPoseRules.resolveCameraCoreFadeAlpha(1, 0, 0, 0, 0, 0, 12, 8), max)
		assert.equal(BossPoseRules.resolveCameraCoreFadeAlpha(1, 0, 0, 0, 0, 0, 8, 8), max)
	end)

	t.test("camera fade: NaN/Inf and invalid radii return 0", function()
		assert.equal(BossPoseRules.resolveCameraCoreFadeAlpha(0 / 0, 0, 0, 0, 0, 0, 4, 8), 0)
		assert.equal(BossPoseRules.resolveCameraCoreFadeAlpha(0, math.huge, 0, 0, 0, 0, 4, 8), 0)
		assert.equal(BossPoseRules.resolveCameraCoreFadeAlpha(0, 0, 0, 0, -math.huge, 0, 4, 8), 0)
		assert.equal(BossPoseRules.resolveCameraCoreFadeAlpha(0, 0, 0, 0, 0, 0, 0 / 0, 8), 0)
		assert.equal(BossPoseRules.resolveCameraCoreFadeAlpha(0, 0, 0, 0, 0, 0, 4, 0), 0)
		assert.equal(BossPoseRules.resolveCameraCoreFadeAlpha(0, 0, 0, 0, 0, 0, 4, -8), 0)
	end)

	t.test("telegraph fill progress is linear and guards invalid clocks", function()
		assert.equal(BossPoseRules.computeTelegraphFillProgress(0.5, 1), 0.5)
		assert.equal(BossPoseRules.computeTelegraphFillProgress(1, 1), 1)
		assert.equal(BossPoseRules.computeTelegraphFillProgress(2, 1), 1)
		assert.equal(BossPoseRules.computeTelegraphFillProgress(0, 1), 0)
		assert.equal(BossPoseRules.computeTelegraphFillProgress(-0.2, 1), 0)
		assert.equal(BossPoseRules.computeTelegraphFillProgress(0 / 0, 1), 0)
		assert.equal(BossPoseRules.computeTelegraphFillProgress(math.huge, 1), 0)
		assert.equal(BossPoseRules.computeTelegraphFillProgress(-math.huge, 1), 0)
		-- Non-positive or non-finite duration snaps to full once elapsed is positive.
		assert.equal(BossPoseRules.computeTelegraphFillProgress(0.1, 0), 1)
		assert.equal(BossPoseRules.computeTelegraphFillProgress(0.1, -4), 1)
		assert.equal(BossPoseRules.computeTelegraphFillProgress(0.1, 0 / 0), 1)
		assert.equal(BossPoseRules.computeTelegraphFillProgress(0.1, math.huge), 1)
		assert.equal(BossPoseRules.computeTelegraphFillProgress(0, 0), 0)
	end)

	t.test("cone fan segments split ClawSwipe and TailSweep without gaps", function()
		local claw = BossPoseRules.computeConeFanSegments(16, 55)
		assert.equal(#claw, 7)
		local sliceHalf = math.rad(55) / 7
		assert.near(claw[1].halfChord, 16 * math.sin(sliceHalf), 1e-9)
		assert.near(claw[1].apothem, 16 * math.cos(sliceHalf), 1e-9)
		assert.near(claw[1].angleRad, -math.rad(55) + sliceHalf, 1e-9)
		assert.near(claw[7].angleRad, math.rad(55) - sliceHalf, 1e-9)
		-- Adjacent slice centers are exactly one slice apart, covering the full sector.
		assert.near(claw[2].angleRad - claw[1].angleRad, sliceHalf * 2, 1e-9)

		local sweep = BossPoseRules.computeConeFanSegments(22, 90)
		assert.equal(#sweep, 10)
		assert.near(sweep[1].angleRad, -math.rad(90) + math.rad(9), 1e-9)

		local narrow = BossPoseRules.computeConeFanSegments(8, 5)
		assert.equal(#narrow, 3)
		local wide = BossPoseRules.computeConeFanSegments(8, 180)
		assert.equal(#wide, 12)

		local custom = BossPoseRules.computeConeFanSegments(10, 45, 4)
		assert.equal(#custom, 4)
		assert.near(custom[1].halfChord, 10 * math.sin(math.rad(45) / 4), 1e-9)
	end)

	t.test("cone fan segments reject non-positive and non-finite inputs", function()
		assert.deepEqual(BossPoseRules.computeConeFanSegments(0, 55), {})
		assert.deepEqual(BossPoseRules.computeConeFanSegments(-4, 55), {})
		assert.deepEqual(BossPoseRules.computeConeFanSegments(16, 0), {})
		assert.deepEqual(BossPoseRules.computeConeFanSegments(16, -10), {})
		assert.deepEqual(BossPoseRules.computeConeFanSegments(0 / 0, 55), {})
		assert.deepEqual(BossPoseRules.computeConeFanSegments(16, math.huge), {})
		assert.deepEqual(BossPoseRules.computeConeFanSegments(16, 55, 0 / 0), {})
		assert.deepEqual(BossPoseRules.computeConeFanSegments(16, 55, 0), {})
		assert.deepEqual(BossPoseRules.computeConeFanSegments(16, 55, -2), {})
	end)

	t.test("only a broken Tail mesh is hidden on the rig", function()
		assert.equal(BossPoseRules.shouldHideBrokenPartMesh("Tail", true), true)
		assert.equal(BossPoseRules.shouldHideBrokenPartMesh("Tail", false), false)
		assert.equal(BossPoseRules.shouldHideBrokenPartMesh("Tail", nil), false)
		assert.equal(BossPoseRules.shouldHideBrokenPartMesh("Head", true), false)
		assert.equal(BossPoseRules.shouldHideBrokenPartMesh("Back", true), false)
		assert.equal(BossPoseRules.shouldHideBrokenPartMesh("Leg", true), false)
		assert.equal(BossPoseRules.shouldHideBrokenPartMesh(nil, true), false)
	end)

	t.test("severed tail impulse pushes outward and falls back to boss backward", function()
		local vx, vy, vz = BossPoseRules.computeSeveredTailImpulse(0, 0, -10, 0, 0)
		assert.near(vx, 0, 1e-9)
		assert.equal(vy, 14)
		assert.near(vz, -12, 1e-9)

		local dx, dy, dz = BossPoseRules.computeSeveredTailImpulse(0, 3, 4, 0, 0)
		assert.near(dx, 12 * 0.6, 1e-9)
		assert.equal(dy, 14)
		assert.near(dz, 12 * 0.8, 1e-9)

		-- Coincident tail/boss uses backward = (+sin(yaw), +cos(yaw)).
		local bx, by, bz = BossPoseRules.computeSeveredTailImpulse(0, 1, 1, 1, 1)
		assert.near(bx, 0, 1e-9)
		assert.equal(by, 14)
		assert.near(bz, 12, 1e-9)
		local rx, _, rz = BossPoseRules.computeSeveredTailImpulse(math.pi, 0, 0, 0, 0)
		assert.near(rx, 0, 1e-9)
		assert.near(rz, -12, 1e-9)

		-- Non-finite yaw falls back to 0; other non-finite inputs also use the backward fallback.
		local nx, ny, nz = BossPoseRules.computeSeveredTailImpulse(0 / 0, 0, 0, 0, 0)
		assert.near(nx, 0, 1e-9)
		assert.equal(ny, 14)
		assert.near(nz, 12, 1e-9)
		local ix, iy, iz = BossPoseRules.computeSeveredTailImpulse(0, 0 / 0, 4, 0, 0)
		assert.near(ix, 0, 1e-9)
		assert.equal(iy, 14)
		assert.near(iz, 12, 1e-9)
	end)

	t.test("multi-circle pushout clears overlapping collapsed torso and root circles", function()
		local x, z, pushed = BossPoseRules.computeMultiCirclePushout(1, 0, {
			{ x = 0, z = 0, radius = 4 },
		})
		assert.truthy(pushed)
		assert.near(x, 4, 1e-9)
		assert.near(z, 0, 1e-9)

		local ox, oz, outside = BossPoseRules.computeMultiCirclePushout(6, 0, {
			{ x = 0, z = 0, radius = 4 },
		})
		assert.equal(ox, 6)
		assert.equal(oz, 0)
		assert.falsy(outside)

		local collapsed = {
			{ x = 0, z = 0, radius = 4.5 },
			{ x = 1.2, z = 0.4, radius = 3.6 },
		}
		local cx, cz, collapsedPushed = BossPoseRules.computeMultiCirclePushout(0.4, 0.2, collapsed)
		assert.truthy(collapsedPushed)
		assert.truthy(dist(cx, cz, 0, 0) >= 4.5 - 1e-6)
		assert.truthy(dist(cx, cz, 1.2, 0.4) >= 3.6 - 1e-6)

		local px, pz, passed = BossPoseRules.computeMultiCirclePushout(1, 0, {
			{ x = 0, z = 0, radius = 4 },
		}, true)
		assert.equal(px, 1)
		assert.equal(pz, 0)
		assert.falsy(passed)

		local dx, dz, centerPushed = BossPoseRules.computeMultiCirclePushout(3, 7, {
			{ x = 3, z = 7, radius = 4.8 },
		})
		assert.truthy(centerPushed)
		assert.equal(dx, 3)
		assert.near(dz, 11.8, 1e-9)

		local ex, ez, emptyPushed = BossPoseRules.computeMultiCirclePushout(1, 2, {})
		assert.equal(ex, 1)
		assert.equal(ez, 2)
		assert.falsy(emptyPushed)
		local ix, iz, invalidPushed = BossPoseRules.computeMultiCirclePushout(1, 2, {
			{ x = 0 / 0, z = 0, radius = 4 },
			{ x = 0, z = 0, radius = 0 },
			{ x = 0, z = 0, radius = -2 },
		})
		assert.equal(ix, 1)
		assert.equal(iz, 2)
		assert.falsy(invalidPushed)
		local nx, nz, nanPushed = BossPoseRules.computeMultiCirclePushout(0 / 0, 2, {
			{ x = 0, z = 0, radius = 4 },
		})
		assert.truthy(nx ~= nx)
		assert.equal(nz, 2)
		assert.falsy(nanPushed)
	end)

	t.test("stripInwardVelocity keeps tangential slide and preserves outward motion", function()
		local vx, vz = BossPoseRules.stripInwardVelocity(-4, 3, 5, 0, 0, 0)
		assert.near(vx, 0, 1e-9)
		assert.near(vz, 3, 1e-9)

		local ox, oz = BossPoseRules.stripInwardVelocity(4, 3, 5, 0, 0, 0)
		assert.equal(ox, 4)
		assert.equal(oz, 3)
		local tx, tz = BossPoseRules.stripInwardVelocity(0, 5, 5, 0, 0, 0)
		assert.equal(tx, 0)
		assert.equal(tz, 5)

		local cx, cz = BossPoseRules.stripInwardVelocity(-2, 1, 0, 0, 0, 0)
		assert.equal(cx, -2)
		assert.equal(cz, 1)
		local nx, nz = BossPoseRules.stripInwardVelocity(0 / 0, 2, 5, 0, 0, 0)
		assert.truthy(nx ~= nx)
		assert.equal(nz, 2)
		local hx, hz = BossPoseRules.stripInwardVelocity(-3, 1, math.huge, 0, 0, 0)
		assert.equal(hx, -3)
		assert.equal(hz, 1)
	end)

	t.test("multi-point camera fade picks the highest sphere alpha", function()
		local max = BossPoseRules.MAX_CAMERA_FADE
		local far = BossPoseRules.resolveMultiPointCameraFadeAlpha(20, 0, 0, {
			{ x = 0, y = 0, z = 0, innerRadius = 4, outerRadius = 8 },
			{ x = 30, y = 0, z = 0, innerRadius = 3, outerRadius = 6 },
		})
		assert.equal(far, 0)

		local mixed = BossPoseRules.resolveMultiPointCameraFadeAlpha(6, 0, 0, {
			{ x = 0, y = 0, z = 0, innerRadius = 4, outerRadius = 8 },
			{ x = 20, y = 0, z = 0, innerRadius = 4, outerRadius = 8 },
		})
		assert.near(mixed, max * 0.5, 1e-9)

		local inside = BossPoseRules.resolveMultiPointCameraFadeAlpha(0, 0, 0, {
			{ x = 12, y = 0, z = 0, innerRadius = 4, outerRadius = 8 },
			{ x = 0, y = 0, z = 0, innerRadius = 4, outerRadius = 8 },
		})
		assert.equal(inside, 1.0)

		assert.equal(BossPoseRules.resolveMultiPointCameraFadeAlpha(0, 0, 0, {}), 0)
		assert.equal(
			BossPoseRules.resolveMultiPointCameraFadeAlpha(0 / 0, 0, 0, {
				{ x = 0, y = 0, z = 0, innerRadius = 4, outerRadius = 8 },
			}),
			0
		)
		assert.equal(
			BossPoseRules.resolveMultiPointCameraFadeAlpha(0, math.huge, 0, {
				{ x = 0, y = 0, z = 0, innerRadius = 4, outerRadius = 8 },
			}),
			0
		)
		assert.equal(
			BossPoseRules.resolveMultiPointCameraFadeAlpha(0, 0, 0, {
				{ x = 0 / 0, y = 0, z = 0, innerRadius = 4, outerRadius = 8 },
				{ x = 0, y = 0, z = 0, innerRadius = 4, outerRadius = 0 },
			}),
			0
		)
	end)

	t.test("standing ground correction drops crouched skinned bosses when maxDropStuds > 0", function()
		-- Standing footOffset = 9.995, crouched liveBottomOffset = 6.224 -> drops -3.771 studs.
		assert.near(BossPoseRules.resolveStandingGroundCorrectionY("Idle", 9.995, 6.224, 6.0), -3.771, 1e-6)
		assert.near(BossPoseRules.resolveStandingGroundCorrectionY("Active", 9.995, 5.0, 6.0), -4.995, 1e-6)
		-- Respects maxDropStuds clamp (and 0 during LeapSlam).
		assert.near(BossPoseRules.resolveStandingGroundCorrectionY("Idle", 9.995, 2.0, 4.0), -4.0, 1e-6)
		assert.equal(BossPoseRules.resolveStandingGroundCorrectionY("Active", 9.995, 2.0, 0), 0)
		-- Deadzone 0.25 prevents jitter.
		assert.equal(BossPoseRules.resolveStandingGroundCorrectionY("Idle", 9.995, 9.8, 6.0), 0)
		-- Swing SFX suppression helper for Training Dummy.
		assert.equal(CombatFeelRules.isSwingSfxCue("SwingLight"), true)
		assert.equal(CombatFeelRules.isSwingSfxCue("SwingHeavy"), true)
		assert.equal(CombatFeelRules.isSwingSfxCue("DummyHit"), false)
		assert.equal(CombatFeelRules.shouldSuppressSwingAudio(true, nil), true)
		assert.equal(CombatFeelRules.shouldSuppressSwingAudio(false, "Dummy"), true)
		assert.equal(CombatFeelRules.shouldSuppressSwingAudio(false, "Boss"), false)
	end)

	t.test(
		"v3.2 3-stage casting state machine & 16-boss Idle/Approach/N01-N10 clip routing with published fallbacks",
		function()
			-- P046: Reflect_Guard_Loop during Telegraph/Active -> Exhausted_Tired during 2s Recovery.
			local rTel, rTelFb = BossPoseRules.resolveBossCombatClip({
				monsterId = 108,
				phase = "Telegraph",
				patternCode = "P046",
				defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
			})
			assert.equal(rTel, "Boss_Common_Reflect_Guard_Loop")
			assert.truthy(rTelFb ~= nil and #(rTelFb :: any) > 0)
			local rRec, rRecFb = BossPoseRules.resolveBossCombatClip({
				monsterId = 108,
				phase = "Recovery",
				patternCode = "P046",
				defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
			})
			assert.equal(rRec, "Boss_Common_Exhausted_Tired")
			assert.truthy(rRecFb ~= nil and #(rRecFb :: any) > 0)

			-- Structure/area-summon signatures (P056, P058, P042, P022, P025, P054) route to mixamo_boss_selfmagic clips.
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 106,
					phase = "Telegraph",
					patternCode = "P056",
					defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
				}),
				"Boss_Common_Summon_GroundSlam"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 106,
					phase = "Active",
					patternCode = "P056",
					defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
				}),
				"Boss_Common_Cast_Release_Roar"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 105,
					phase = "Telegraph",
					patternCode = "P042",
					defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
				}),
				"Boss_Common_Reflect_Guard_Loop"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 105,
					phase = "Active",
					patternCode = "P042",
					defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
				}),
				"Boss_Common_Summon_GroundSlam"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 107,
					phase = "Active",
					patternCode = "P058",
					defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
				}),
				"Boss_Common_Summon_GroundSlam"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 112,
					phase = "Active",
					patternCode = "P014",
					defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
				}),
				"Boss_Common_Breath_Fire_Loop"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 112,
					phase = "Recovery",
					patternCode = "P014",
					defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
				}),
				"Boss_Common_Exhausted_Tired"
			)

			-- N05 intact -> TailSpinSweep; tail broken -> short Swipe_Right hip shove.
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 103,
					phase = "Active",
					patternCode = "N05",
					tailBroken = false,
					defaultClip = "Boss_AshWyvern_TailSweep_01",
				}),
				"Boss_Common_TailSpinSweep"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 103,
					phase = "Active",
					patternCode = "N05",
					tailBroken = true,
					defaultClip = "Boss_AshWyvern_TailSweep_01",
				}),
				"Boss_Common_Swipe_Right"
			)

			-- N08: Backstep during <0.55s Telegraph -> FlyingKick on Active pounce.
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 102,
					phase = "Telegraph",
					patternCode = "N08",
					phaseElapsed = 0.25,
					defaultClip = "Boss_AshWyvern_LungingBite_01",
				}),
				"Boss_Common_Backstep"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 102,
					phase = "Active",
					patternCode = "N08",
					phaseElapsed = 1.25,
					defaultClip = "Boss_AshWyvern_LungingBite_01",
				}),
				"Boss_Common_FlyingKick_L"
			)

			-- N06 & P002_Magma: Windup_Loop -> Charge/DropKick -> Stumble (tail broken) or Brake.
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 115,
					phase = "Active",
					patternCode = "N06",
					defaultClip = "Boss_AshWyvern_LungingBite_01",
				}),
				"Boss_Common_DropKick"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 110,
					phase = "Recovery",
					patternCode = "P002_Magma",
					tailBroken = true,
					defaultClip = "Boss_AshWyvern_LungingBite_01",
				}),
				"Boss_102_P002_TailBrokenStumble"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 115,
					phase = "Recovery",
					patternCode = "P044_Hyper",
					defaultClip = "Boss_AshWyvern_LungingBite_01",
				}),
				"Boss_Common_Exhausted_Tired"
			)

			-- 16-boss dynamic Idle & unified crisp Chase Approach with non-empty fallbacks.
			local idle101, fb101 = BossPoseRules.resolveBossIdleClip(101)
			assert.equal(idle101, "Boss_Idle_CrossJump")
			assert.truthy(#fb101 > 0)
			assert.equal(BossPoseRules.resolveBossIdleClip(106), "Boss_AshWyvern_Idle")
			assert.equal(BossPoseRules.resolveBossIdleClip(108), "Boss_AshWyvern_Idle")
			assert.equal(BossPoseRules.resolveBossIdleClip(115), "Boss_Idle_SwingDance")

			local heavyWalk, heavyFb = BossPoseRules.resolveBossApproachClip(106)
			assert.equal(heavyWalk, "Boss_Common_Walk_Loop")
			assert.equal(heavyFb[1], "Boss_Common_Chase_Loop")
			assert.equal(BossPoseRules.resolveBossApproachClip(102), "Boss_Common_Walk_Loop")
			assert.truthy(
				BossPoseRules.resolveBossApproachSpeed(106, false) < BossPoseRules.resolveBossApproachSpeed(102, false)
			)
		end
	)

	t.test("B2F Fox sprints through P002 and replays one overhead slam per P015 burst", function()
		local charge, chargeFb = BossPoseRules.resolveBossCombatClip({
			monsterId = 102,
			phase = "Active",
			patternCode = "P002",
			defaultClip = "Boss_AshWyvern_LungingBite_01",
		})
		assert.equal(charge, "Boss_Common_Charge_Sprint_Loop")
		assert.equal((chargeFb :: any)[1], "Boss_Common_Charge_Tackle")

		assert.truthy(BossPoseRules.shouldRestartClipPerStage("P015"))
		local ended: { [number]: boolean } = {}
		for burst = 1, 3 do
			local stageIndex = BossPoseRules.resolveClipStageId({ 1, 2, 3 }, ended)
			assert.equal(stageIndex, burst)
			for _, burstPhase in { "Telegraph", "Active" } do
				local slam, slamFb = BossPoseRules.resolveBossCombatClip({
					monsterId = 102,
					phase = burstPhase,
					patternCode = "P015",
					stageIndex = stageIndex,
					defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
				})
				assert.equal(slam, "Boss_Common_Slam_Overhead_L")
				assert.equal((slamFb :: any)[1], "Boss_Common_HeavySlam")
			end
			ended[burst] = true
		end
	end)
end
