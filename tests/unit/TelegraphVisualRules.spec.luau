--!strict

local TelegraphVisualRules = require("../../src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules")

local Responsive = require("../../src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules")
local NAN = 0 / 0

local function fillAt(progress: number): number
	return 0.68 - 0.44 * (progress ^ 0.85)
end

return function(t: any)
	local assert = t.assert
	t.test("strike limb follows kick, combo and alternating hand stages", function()
		local limb = TelegraphVisualRules.resolveStrikeLimbName
		for _, code in { "N05", "N08" } do
			assert.truthy(limb(code, 1) == "LeftFoot" and limb(code, 2) == "LeftFoot")
		end
		assert.truthy(limb("N04", 1) == "LeftHand" and limb("N04", 2) == "RightHand" and limb("N04", 3) == "LeftHand")
		for _, code in { "N01", "N02", "N03", "BasicAttack", "P065" } do
			assert.truthy(limb(code, 1) == "RightHand" and limb(code, 2) == "LeftHand" and limb(code, 3) == "RightHand")
		end
	end)
	t.test("reduced effects halve emissions and retain at least one particle per burst", function()
		local budget = TelegraphVisualRules.vfxBudget
		assert.truthy(budget(false).echoes == 5 and budget(true).echoes == 2)
		assert.truthy(budget(false).rate == 1 and budget(true).rate == 0.5)
		local burst = TelegraphVisualRules.burstCount
		assert.truthy(burst(16, true) == 8 and burst(1, true) == 1 and burst(0, true) == 0 and burst(7, false) == 7)
	end)
	t.test("only the N02 finisher, N03 and N08 have an early flash cue", function()
		local has = TelegraphVisualRules.hasFlashCue
		assert.falsy(has("N02", 1))
		assert.falsy(has("N02", 2))
		assert.truthy(has("N02", 3))
		assert.truthy(has("N03", 1))
		assert.truthy(has("N08", 1))
		assert.falsy(has("N05", 1))
	end)
	t.test("status and guide clear the boss timer, callout and touch zone", function()
		local cfg = TelegraphVisualRules.OVERLAY
		for _, device in
			{
				{ 667, 375 },
				{ 844, 390 },
				{ 1024, 768 },
				{ 960, 540 },
				{ 800, 600 },
				{ 1920, 1080 },
				{ 2560, 1440 },
				{
					3840,
					2160,
				},
			}
		do
			local metrics = Responsive.computeCanvas(device[1], device[2])
			local layout = Responsive.computeDungeonHudLayout(metrics)
			local hp = layout.bossHud
			local rect = { x = hp.x + hp.w + cfg.gap, y = hp.y, w = cfg.width, h = cfg.height }
			assert.falsy(Responsive.rectsOverlap(rect, layout.bossMeta))
			assert.falsy(Responsive.rectsOverlap(rect, layout.bossCallout))
			assert.truthy(rect.y + rect.h < metrics.virtualHeight * 0.66 and cfg.edgeBottom < 0.66)
		end
	end)
	t.test("16 distinct boss themes have complete RGB channels", function()
		local seen = {}
		for id = 100, 115 do
			local p = TelegraphVisualRules.resolveBossThemePalette(id)
			assert.falsy(seen[p.motif])
			seen[p.motif] = true
			for _, color in { p.primary, p.accent, p.particle } do
				for _, channel in { color.r, color.g, color.b } do
					assert.truthy(channel >= 0 and channel <= 255)
				end
			end
		end
		assert.equal(TelegraphVisualRules.resolveBossThemePalette(115).motif, "HeartStars")
		assert.equal(TelegraphVisualRules.resolveBossThemePalette(NAN).motif, "SunFeather")
	end)
	t.test("neutral and signature cues use diegetic modes, including multi-form stages", function()
		local mode = TelegraphVisualRules.resolveTelegraphVisualMode
		for expected, codes in
			{
				GroundFillTelegraph = { "BasicAttack", "N01", "N02", "N03", "N04", "N05", "N08", "P065" },
				LimbFlashOnly = {
					"P046",
					"P008",
					"P030",
					"P048",
					"P055",
				},
				ChargeFissure = { "N06", "P002", "P044", "P002_Magma", "P044_Hyper", "P032" },
				LandingShadow = { "N07", "P006", "P066_LeapSlam", "P062" },
				WaveWall3D = { "N09", "P010", "P047" },
				FissurePillar = { "P015" },
				BreathStream3D = { "N10", "P023", "P035", "P038" },
				ResidualPool3D = { "P042" },
				DonutFissureBurst = { "P059" },
				FrostWall3D = { "P025" },
				SafeObject3D = { "P056", "P014", "P058", "P054", "P034", "P022", "P028", "P031", "P051", "P061" },
			}
		do
			for _, code in codes do
				assert.equal(mode(code, nil), expected)
			end
		end
		for _, code in { "P006", "P035" } do
			assert.equal(mode(code, "ExpandingJumpRing"), "WaveWall3D")
		end
		assert.equal(mode("P014", "Cone"), "BreathStream3D")
		assert.equal(mode("P014", "Circle"), "SafeObject3D")
		assert.equal(mode("P002_Magma", "Circle"), "ResidualPool3D")
		assert.equal(mode("P059", "Donut"), "DonutFissureBurst")
		assert.equal(mode("P059", "Circle"), "DonutFissureBurst")
	end)
	t.test("reduced effects only trim decoration", function()
		for _, name in { "Direction", "LimbFlash", "ShieldBreak", "CoverShadow", "FrostBoundary", "DomeBoundary" } do
			assert.truthy(TelegraphVisualRules.isEffectVisible(name, true))
		end
		assert.falsy(TelegraphVisualRules.isEffectVisible("Decoration", true))
		assert.truthy(TelegraphVisualRules.isEffectVisible("Decoration", false))
	end)
	local fill = TelegraphVisualRules.computeFillVisualState
	local curtain = TelegraphVisualRules.computeVerticalCurtainSpec
	local backing = TelegraphVisualRules.resolveBiomeBackingSpec

	t.test("fill transparency ramps from 0.68 to 0.24 along progress^0.85", function()
		local start = fill(0, false, 1, nil, false)
		assert.near(start.fillTransparency, 0.68, 1e-9)
		assert.near(start.footprintTransparency, 0.54, 1e-9)
		assert.near(start.leadingEdgeWidth, 0.12, 1e-9)
		assert.near(start.leadingEdgeTransparency, 0.20, 1e-9)

		local mid = fill(0.5, false, 1, nil, false)
		assert.near(mid.fillTransparency, fillAt(0.5), 1e-9)

		local done = fill(1, true, 1, nil, false)
		assert.near(done.fillTransparency, 0.24, 1e-9)
		assert.near(done.leadingEdgeWidth, 0.22, 1e-9)
		assert.truthy(done.leadingEdgeTransparency >= 0.05 and done.leadingEdgeTransparency <= 0.20)
		assert.truthy(done.leadingEdgeWidth >= 0.12 and done.leadingEdgeWidth <= 0.22)
	end)

	t.test("progress NaN, Inf, and out-of-bounds values clamp before the fill ramp", function()
		for _, progress in { NAN, math.huge, -math.huge, -4, 0 } do
			local state = fill(progress, false, 1, nil, false)
			assert.near(state.fillTransparency, 0.68, 1e-9)
		end
		for _, progress in { 1, 1.8, 40 } do
			local state = fill(progress, false, 1, nil, false)
			assert.near(state.fillTransparency, 0.24, 1e-9)
		end
	end)

	t.test("peak pulse runs only inside (0, 0.25] unless ReducedVfx is on", function()
		local function pulse(timeToHit: number, reduced: boolean?): number
			return fill(0.8, true, timeToHit, nil, reduced).peakPulseAlpha
		end
		assert.equal(pulse(0.26, false), 0)
		assert.equal(pulse(0, false), 0)
		assert.equal(pulse(-0.05, false), 0)
		assert.equal(pulse(NAN, false), 0)
		assert.equal(pulse(math.huge, false), 0)
		assert.equal(pulse(0.25, true), 0)
		assert.equal(pulse(0.12, true), 0)

		local atWindow = pulse(0.25, false)
		assert.near(atWindow, 0.5 + 0.5 * math.sin(0), 1e-9)
		local mid = pulse(0.125, false)
		assert.near(mid, 0.5 + 0.5 * math.sin((0.25 - 0.125) * math.pi * 16), 1e-9)
		assert.truthy(mid >= 0 and mid <= 1)
		local nearHit = pulse(0.01, false)
		assert.truthy(nearHit >= 0 and nearHit <= 1)
	end)

	t.test("lock snap scales 1.06 to 1.0 and flashes across [0, 0.12)", function()
		local idle = fill(0.4, false, 1, nil, false)
		assert.equal(idle.lockSnapScale, 1)
		assert.equal(idle.lockFlashAlpha, 0)

		local atLock = fill(0.4, true, 1, 0, false)
		assert.near(atLock.lockSnapScale, 1.06, 1e-9)
		assert.near(atLock.lockFlashAlpha, 1, 1e-9)

		local mid = fill(0.4, true, 1, 0.06, false)
		assert.near(mid.lockSnapScale, 1.03, 1e-9)
		assert.near(mid.lockFlashAlpha, 0.5, 1e-9)

		for _, elapsed in { 0.12, 0.2, -0.01, NAN, math.huge } do
			local state = fill(0.4, true, 1, elapsed, false)
			assert.equal(state.lockSnapScale, 1)
			assert.equal(state.lockFlashAlpha, 0)
		end
	end)

	t.test("vertical curtain disables on ReducedVfx and caps mobile arc segments", function()
		local pc = curtain("Unblockable", true, false, false)
		assert.equal(pc.enabled, true)
		assert.equal(pc.heightStuds, 0.95)
		assert.equal(pc.baseTransparency, 0.28)
		assert.equal(pc.textureSpeed, 1.8)
		assert.equal(pc.segments, 36)

		local tracking = curtain("Unblockable", false, false, false)
		assert.equal(tracking.heightStuds, 0.75)
		assert.equal(tracking.baseTransparency, 0.48)

		local safe = curtain("SafeArea", true, false, false)
		assert.equal(safe.heightStuds, 1.20)
		assert.equal(safe.textureSpeed, 2.6)

		local jump = curtain("Jump", true, false, true)
		assert.equal(jump.heightStuds, 1.20)
		assert.equal(jump.textureSpeed, 2.6)
		assert.equal(jump.segments, 24)

		local mobile = curtain("Blockable", true, false, true)
		assert.equal(mobile.segments, 24)

		local reduced = curtain("SafeArea", true, true, false)
		assert.equal(reduced.enabled, false)
		assert.equal(reduced.segments, 36)
	end)

	t.test("biome backing presets cover Frost, Volcanic, Canyon, and default floors", function()
		local frost = backing(13)
		assert.equal(frost.backingTransparency, 0.36)
		assert.equal(frost.backingWidthMult, 1.20)
		assert.equal(frost.footprintContrastBoost, 0.08)

		local volcanic = backing(10)
		assert.equal(volcanic.backingTransparency, 0.38)
		assert.equal(volcanic.backingWidthMult, 1.20)
		assert.equal(volcanic.footprintContrastBoost, 0.05)

		local canyon = backing(7)
		assert.equal(canyon.backingTransparency, 0.46)
		assert.equal(canyon.backingWidthMult, 1.08)
		assert.equal(canyon.footprintContrastBoost, 0.03)

		for _, floor in { 1, 4, 0, -2, nil, NAN } do
			local spec = backing(floor :: any)
			assert.equal(spec.backingTransparency, 0.54)
			assert.equal(spec.backingWidthMult, 1.0)
			assert.equal(spec.footprintContrastBoost, 0)
		end

		assert.equal(backing(15).backingTransparency, 0.36)
		assert.equal(backing(12).backingTransparency, 0.38)
		assert.equal(backing(9).backingTransparency, 0.46)
	end)

	local burst = TelegraphVisualRules.resolveBurstImpactSpec
	local jumpWall = TelegraphVisualRules.computeJumpWaveWallSpec
	local aftermathAlpha = TelegraphVisualRules.computeAftermathAlpha

	t.test("burst impact scales shockwave, sparks, and light for normal and heavy footprints", function()
		local normal = burst(10, "Unblockable", false, false, false)
		assert.equal(normal.shockwaveDiameterStuds, 20)
		assert.equal(normal.shockwaveDurationSec, 0.34)
		assert.equal(normal.pillarHeightStuds, 0)
		assert.near(normal.pillarRadiusStuds, 3.0, 1e-9)
		assert.equal(normal.sparkCount, 14)
		assert.equal(normal.pointLightRange, 25)
		assert.equal(normal.pointLightBrightness, 2.4)
		assert.equal(normal.pointLightDurationSec, 0.18)
		assert.equal(normal.aftermathDurationSec, 1.5)
		assert.equal(normal.aftermathDiameterStuds, 20)
		assert.equal(normal.maxConcurrentAftermaths, 12)

		local heavy = burst(10, "Unblockable", true, false, false)
		assert.equal(heavy.shockwaveDiameterStuds, 20)
		assert.equal(heavy.shockwaveDurationSec, 0.45)
		assert.near(heavy.pillarHeightStuds, 18 + 10 * ((10 - 8) / 24), 1e-9)
		assert.truthy(heavy.pillarHeightStuds >= 18 and heavy.pillarHeightStuds <= 28)
		assert.equal(heavy.sparkCount, 20)
		assert.equal(heavy.pointLightBrightness, 3.4)
		assert.equal(heavy.aftermathDurationSec, 1.5)
	end)

	t.test("burst impact clamps diameters, skips SafeArea/Gimmick pillars, and defaults invalid radii", function()
		local tiny = burst(1, "Blockable", false, false, false)
		assert.equal(tiny.shockwaveDiameterStuds, 8)
		assert.equal(tiny.aftermathDiameterStuds, 8)
		assert.equal(tiny.pillarRadiusStuds, 2.5)

		local huge = burst(80, "Unblockable", true, false, false)
		assert.equal(huge.shockwaveDiameterStuds, 64)
		assert.equal(huge.aftermathDiameterStuds, 48)
		assert.equal(huge.pillarHeightStuds, 28)
		assert.equal(huge.pillarRadiusStuds, 10)
		assert.equal(huge.pointLightRange, 36)

		for _, radius in { NAN, math.huge, -math.huge, 0, -4 } do
			local spec = burst(radius, "Unblockable", false, false, false)
			assert.equal(spec.shockwaveDiameterStuds, 16)
			assert.equal(spec.aftermathDiameterStuds, 16)
		end

		local safe = burst(12, "SafeArea", true, false, false)
		assert.equal(safe.pillarHeightStuds, 0)
		assert.equal(safe.aftermathDurationSec, 0)
		assert.equal(safe.shockwaveDurationSec, 0.34)
		assert.equal(safe.sparkCount, 14)

		local gimmick = burst(12, "Gimmick", true, false, false)
		assert.equal(gimmick.pillarHeightStuds, 0)
		assert.equal(gimmick.aftermathDurationSec, 0)
	end)

	t.test("burst impact cuts mobile sparks and ReducedVfx pillar, light, aftermath, and spark budget", function()
		local mobile = burst(10, "Unblockable", true, false, true)
		assert.equal(mobile.sparkCount, 12)
		assert.equal(mobile.maxConcurrentAftermaths, 8)
		assert.equal(mobile.pillarHeightStuds > 0, true)

		local reduced = burst(10, "Unblockable", true, true, false)
		assert.equal(reduced.pillarHeightStuds, 0)
		assert.equal(reduced.pointLightRange, 0)
		assert.equal(reduced.pointLightBrightness, 0)
		assert.equal(reduced.aftermathDurationSec, 0)
		assert.truthy(reduced.sparkCount <= 4)
		assert.equal(reduced.shockwaveDiameterStuds, 20)
		assert.equal(reduced.shockwaveDurationSec, 0.45)

		local reducedMobile = burst(10, "Unblockable", false, true, true)
		assert.truthy(reducedMobile.sparkCount <= 4)
		assert.equal(reducedMobile.maxConcurrentAftermaths, 8)
	end)

	t.test("jump wave wall height tracks waveHeight * 0.78 and omits beams only under ReducedVfx", function()
		local pc = jumpWall(4.0, false, false)
		assert.near(pc.wallHeightStuds, 3.12, 1e-9)
		assert.equal(pc.crestThicknessStuds, 0.32)
		assert.equal(pc.textureScrollSpeed, 2.8)
		assert.equal(pc.wallSegments, 36)
		assert.equal(pc.showWallBeam, true)

		local mobile = jumpWall(4.0, false, true)
		assert.equal(mobile.wallSegments, 24)
		assert.equal(mobile.showWallBeam, true)

		local reduced = jumpWall(4.0, true, false)
		assert.equal(reduced.showWallBeam, false)
		assert.near(reduced.wallHeightStuds, 3.12, 1e-9)

		local tall = jumpWall(8.0, false, false)
		assert.equal(tall.wallHeightStuds, 3.8)

		local short = jumpWall(2.0, false, false)
		assert.equal(short.wallHeightStuds, 2.4)

		for _, height in { nil, NAN, math.huge, 0, -3 } do
			local spec = jumpWall(height :: any, false, false)
			assert.near(spec.wallHeightStuds, 3.12, 1e-9)
		end
	end)

	t.test("aftermath alpha holds for 35% then QuadOut-fades, with clamp edges", function()
		assert.equal(aftermathAlpha(0, 1.5), 1)
		assert.equal(aftermathAlpha(-0.2, 1.5), 1)
		assert.equal(aftermathAlpha(1.5 * 0.35, 1.5), 1)
		assert.equal(aftermathAlpha(1.5, 1.5), 0)
		assert.equal(aftermathAlpha(2.0, 1.5), 0)
		assert.equal(aftermathAlpha(0.2, 0), 0)
		assert.equal(aftermathAlpha(0.2, -1), 0)
		assert.equal(aftermathAlpha(NAN, 1.5), 1)
		assert.equal(aftermathAlpha(0.4, NAN), 0)

		local hold = 1.5 * 0.35
		local midAge = hold + (1.5 - hold) * 0.5
		local u = 0.5
		local expected = (1 - u) * (1 - u)
		assert.near(aftermathAlpha(midAge, 1.5), expected, 1e-9)
		assert.truthy(aftermathAlpha(midAge, 1.5) > 0 and aftermathAlpha(midAge, 1.5) < 1)
	end)

	local resolveTheme = TelegraphVisualRules.resolveBossElementTheme
	local resolveSpec = TelegraphVisualRules.resolveElementThemeSpec
	local coneMesh = TelegraphVisualRules.computeConeMeshTransform
	local flatMesh = TelegraphVisualRules.computeFlatMeshScale
	local donutMesh = TelegraphVisualRules.canUseDonutMesh
	local shockMesh = TelegraphVisualRules.computeShockwaveRingMeshScale

	local DEFENSE_TAG_RGB = {
		{ 239, 68, 68 }, -- Unblockable
		{ 245, 158, 11 }, -- Blockable
		{ 168, 85, 247 }, -- Jump
		{ 6, 182, 212 }, -- SafeArea
		{ 59, 130, 246 }, -- GazeBlue
	}

	local function rgbEquals(color: { r: number, g: number, b: number }, r: number, g: number, b: number): boolean
		return color.r == r and color.g == g and color.b == b
	end

	t.test("element themes follow floor biome ranges and default Lobby/nil to Physical", function()
		for _, floor in { 1, 2, 3 } do
			assert.equal(resolveTheme(floor, nil), "Physical")
		end
		for _, floor in { 4, 5, 6 } do
			assert.equal(resolveTheme(floor, nil), "Venom")
		end
		for _, floor in { 7, 8, 9 } do
			assert.equal(resolveTheme(floor, nil), "Earth")
		end
		for _, floor in { 10, 11, 12 } do
			assert.equal(resolveTheme(floor, nil), "Fire")
		end
		for _, floor in { 13, 14, 15 } do
			assert.equal(resolveTheme(floor, nil), "Frost")
		end
		for _, floor in { nil, 0, -2, NAN } do
			assert.equal(resolveTheme(floor :: any, nil), "Physical")
		end
	end)

	t.test("P042/P051 and P022/P025 override floor biome theme routing", function()
		assert.equal(resolveTheme(1, "P042"), "Venom")
		assert.equal(resolveTheme(11, "P051"), "Venom")
		assert.equal(resolveTheme(14, "P042"), "Venom")
		assert.equal(resolveTheme(5, "P022"), "Frost")
		assert.equal(resolveTheme(8, "P025"), "Frost")
		assert.equal(resolveTheme(nil, "P025"), "Frost")
		assert.equal(resolveTheme(11, "P001"), "Fire")
		assert.equal(resolveTheme(5, "unknown"), "Venom")
	end)

	t.test("element theme specs keep decals, sparks, and ForceField keys without DefenseTag hues", function()
		local physical = resolveSpec(1, nil)
		assert.equal(physical.theme, "Physical")
		assert.equal(physical.aftermathDecalKey, "DecalCrack")
		assert.truthy(rgbEquals(physical.burstAccentRgb, 255, 224, 150))
		assert.truthy(rgbEquals(physical.residualRgb, 255, 224, 150))
		assert.equal(physical.forceFieldTextureKey, "FillGridNoise")

		local venom = resolveSpec(5, nil)
		assert.equal(venom.theme, "Venom")
		assert.equal(venom.aftermathDecalKey, "DecalVenom")
		assert.truthy(rgbEquals(venom.burstAccentRgb, 132, 240, 96))
		assert.equal(venom.forceFieldTextureKey, "DiscRadial")

		local earth = resolveSpec(8, nil)
		assert.equal(earth.theme, "Earth")
		assert.equal(earth.aftermathDecalKey, "DecalCrack")
		assert.truthy(rgbEquals(earth.burstAccentRgb, 251, 191, 72))

		local fire = resolveSpec(11, nil)
		assert.equal(fire.theme, "Fire")
		assert.equal(fire.aftermathDecalKey, "DecalScorch")
		assert.truthy(rgbEquals(fire.burstAccentRgb, 255, 118, 42))

		local frost = resolveSpec(14, "P022")
		assert.equal(frost.theme, "Frost")
		assert.equal(frost.aftermathDecalKey, "DecalFrost")
		assert.truthy(rgbEquals(frost.burstAccentRgb, 165, 243, 252))
		assert.equal(frost.forceFieldTextureKey, "DiscRadial")

		local overrideVenom = resolveSpec(14, "P051")
		assert.equal(overrideVenom.theme, "Venom")
		assert.equal(overrideVenom.aftermathDecalKey, "DecalVenom")

		for _, spec in { physical, venom, earth, fire, frost } do
			for _, tag in DEFENSE_TAG_RGB do
				assert.falsy(rgbEquals(spec.burstAccentRgb, tag[1], tag[2], tag[3]))
				assert.falsy(rgbEquals(spec.residualRgb, tag[1], tag[2], tag[3]))
			end
		end

		physical.burstAccentRgb.r = 0
		assert.equal(resolveSpec(1, nil).burstAccentRgb.r, 255)
	end)

	t.test(
		"cone mesh transform matches canonical 45-deg sector within +/-2 deg and uses sin chord width + apex offset",
		function()
			local at45 = coneMesh(10, 45)
			assert.equal(at45.useMesh, true)
			assert.near(at45.scaleZ, 10, 1e-9)
			assert.near(at45.scaleX, 10 * math.sin(math.rad(45)), 1e-9)
			assert.near(at45.forwardOffset, 5, 1e-9)

			local at43 = coneMesh(8, 43)
			assert.equal(at43.useMesh, true)
			assert.near(at43.scaleX, 8 * math.sin(math.rad(43)), 1e-9)
			assert.near(at43.scaleZ, 8, 1e-9)
			assert.near(at43.forwardOffset, 4, 1e-9)

			local at47 = coneMesh(12, 47)
			assert.equal(at47.useMesh, true)
			assert.near(at47.scaleX, 12 * math.sin(math.rad(47)), 1e-9)
			assert.near(at47.forwardOffset, 6, 1e-9)

			-- Non-45 cones fall back to exact wedge fans so circular arcs never bulge into ellipses.
			for _, angle in { 10, 30, 42.9, 47.1, 60, 90, 0, 180 } do
				assert.equal(coneMesh(10, angle).useMesh, false)
			end

			local nanAngle = coneMesh(10, NAN)
			assert.equal(nanAngle.useMesh, false)
			assert.equal(nanAngle.scaleX, 0)
			assert.equal(nanAngle.scaleZ, 0)
			assert.equal(nanAngle.forwardOffset, 0)

			for _, radius in { 0, -4, NAN, math.huge } do
				local spec = coneMesh(radius, 45)
				assert.equal(spec.useMesh, false)
				assert.equal(spec.scaleX, 0)
				assert.equal(spec.scaleZ, 0)
				assert.equal(spec.forwardOffset, 0)
			end
		end
	)

	t.test("flat disc/donut scale, strict donut ratio gate, and shockwave ring expand 0.2x to 1.0x", function()
		local disc = flatMesh(10)
		assert.equal(disc.sizeX, 20)
		assert.equal(disc.sizeY, 0.06)
		assert.equal(disc.sizeZ, 20)

		local fallback = flatMesh(NAN)
		assert.equal(fallback.sizeX, 0.1)
		assert.equal(fallback.sizeY, 0.06)

		assert.equal(donutMesh(5, 10), true)
		assert.equal(donutMesh(4.7, 10), true)
		assert.equal(donutMesh(5.3, 10), true)
		assert.equal(donutMesh(4.6, 10), false)
		assert.equal(donutMesh(5.4, 10), false)
		assert.equal(donutMesh(3.5, 10), false)
		assert.equal(donutMesh(17.75, 22.25), false)
		assert.equal(donutMesh(NAN, 8), false)
		assert.equal(donutMesh(4, 0), false)

		local startRing = shockMesh(20, 0)
		assert.near(startRing.sizeX, 4, 1e-9)
		assert.near(startRing.sizeZ, 4, 1e-9)
		assert.near(startRing.sizeY, 0.65 * (4 / 2), 1e-9)

		local endRing = shockMesh(20, 1)
		assert.near(endRing.sizeX, 20, 1e-9)
		assert.near(endRing.sizeY, 0.65 * (20 / 2), 1e-9)

		local midRing = shockMesh(20, 0.5)
		assert.near(midRing.sizeX, 12, 1e-9)
	end)

	t.test("ground chevron beam local basis lies flat on XZ plane with skyward normal", function()
		local basis = TelegraphVisualRules.computeGroundChevronLocalBasis()
		assert.equal(basis.axisX, 0)
		assert.equal(basis.axisY, 0)
		assert.equal(basis.axisZ, -1)
		-- Width axis must be horizontal (Y == 0), never vertical (Y == 1)
		assert.equal(basis.secondaryAxisY, 0)
		assert.equal(basis.secondaryAxisX, -1)
		assert.equal(basis.secondaryAxisZ, 0)
		-- Orthonormal and right-handed skyward normal: axis x secondary == (0, 1, 0)
		local dot = basis.axisX * basis.secondaryAxisX
			+ basis.axisY * basis.secondaryAxisY
			+ basis.axisZ * basis.secondaryAxisZ
		assert.near(dot, 0, 1e-9)
		local nx = basis.axisY * basis.secondaryAxisZ - basis.axisZ * basis.secondaryAxisY
		local ny = basis.axisZ * basis.secondaryAxisX - basis.axisX * basis.secondaryAxisZ
		local nz = basis.axisX * basis.secondaryAxisY - basis.axisY * basis.secondaryAxisX
		assert.near(nx, 0, 1e-9)
		assert.near(ny, 1, 1e-9)
		assert.near(nz, 0, 1e-9)
		assert.equal(basis.normalY, 1)
	end)

	t.test("debug telegraph state covers pending aiming locked hit expired jump and safe tints", function()
		local pending = TelegraphVisualRules.resolveDebugTelegraphState(1, 2, 4, 5, false, "Unblockable", false)
		assert.equal(pending.phase, "Pending")
		assert.equal(pending.progress, 0)
		assert.near(pending.fillTransparency, 0.72, 1e-9)

		local aiming = TelegraphVisualRules.resolveDebugTelegraphState(3, 2, 4, 5, false, "Unblockable", false)
		assert.equal(aiming.phase, "Aiming")
		assert.near(aiming.progress, 0.5, 1e-9)
		assert.equal(aiming.rimRgb.r, 255)
		assert.equal(aiming.rimRgb.g, 190)
		assert.equal(aiming.fillRgb.r, 240)
		assert.near(aiming.fillTransparency, 0.72 - 0.34 * 0.5, 1e-9)

		local locked = TelegraphVisualRules.resolveDebugTelegraphState(3, 2, 4, 5, true, "Blockable", false)
		assert.equal(locked.phase, "Locked")
		assert.equal(locked.rimRgb.r, 255)
		assert.equal(locked.rimRgb.g, 55)
		assert.equal(locked.fillRgb.g, 35)

		local jump = TelegraphVisualRules.resolveDebugTelegraphState(3, 2, 4, 5, false, "Jump", false)
		assert.equal(jump.phase, "Aiming")
		assert.equal(jump.rimRgb.b, 255)
		assert.equal(jump.fillRgb.b, 235)

		local safe = TelegraphVisualRules.resolveDebugTelegraphState(3, 2, 4, 5, true, "Gimmick", true)
		assert.equal(safe.phase, "Locked")
		assert.equal(safe.rimRgb.g, 240)
		assert.equal(safe.fillRgb.g, 200)

		local hit = TelegraphVisualRules.resolveDebugTelegraphState(4.2, 2, 4, 5, true, "Unblockable", false)
		assert.equal(hit.phase, "ActiveHit")
		assert.equal(hit.progress, 1)
		assert.equal(hit.rimRgb.r, 255)
		assert.equal(hit.rimRgb.g, 255)
		assert.equal(hit.fillRgb.g, 235)
		assert.near(hit.fillTransparency, 0.25, 1e-9)
		assert.near(hit.rimTransparency, 0.05, 1e-9)

		local jumpHit = TelegraphVisualRules.resolveDebugTelegraphState(4.2, 2, 4, 5, true, "Jump", false)
		assert.equal(jumpHit.phase, "ActiveHit")
		assert.equal(jumpHit.fillRgb.r, 255)
		assert.equal(jumpHit.fillRgb.g, 64)
		assert.equal(jumpHit.fillRgb.b, 210)

		local expired = TelegraphVisualRules.resolveDebugTelegraphState(5.1, 2, 4, 5, true, "Unblockable", false)
		assert.equal(expired.phase, "Expired")
		assert.equal(expired.progress, 1)

		local nanState = TelegraphVisualRules.resolveDebugTelegraphState(NAN, 2, 4, 5, false, nil, nil)
		assert.equal(nanState.phase, "Pending")
		assert.equal(nanState.progress, 0)

		local zeroDur = TelegraphVisualRules.resolveDebugTelegraphState(3, 3, 3, 3.2, false, "Unblockable", false)
		assert.equal(zeroDur.phase, "ActiveHit")
		assert.equal(zeroDur.progress, 1)

		local nanTimes = TelegraphVisualRules.resolveDebugTelegraphState(3, NAN, NAN, NAN, false, "Unblockable", false)
		assert.equal(nanTimes.phase, "Pending")
		assert.equal(nanTimes.progress, 0)
	end)

	t.test("debug telegraph timing line stays compact and never errors on partial inputs", function()
		local full = TelegraphVisualRules.formatDebugTelegraphLine({
			patternCode = "P012",
			stageId = 2,
			shape = "Cone",
			radius = 8,
			halfAngleDeg = 45,
			elapsedFromStartSec = 0.4,
			castDurationSec = 1.2,
			hitWindowSec = 0.3,
			phase = "Locked",
			bossPhase = "Telegraph",
			bossAnimClip = "Boss_Slam",
			bossLastMarker = "HitStart",
		})
		assert.truthy(string.find(full, "P012", 1, true) ~= nil)
		assert.truthy(string.find(full, "#2", 1, true) ~= nil)
		assert.truthy(string.find(full, "Cone", 1, true) ~= nil)
		assert.truthy(string.find(full, "cast=0.40/1.20", 1, true) ~= nil)
		assert.truthy(string.find(full, "hit=0.30", 1, true) ~= nil)
		assert.truthy(string.find(full, "Locked", 1, true) ~= nil)
		assert.truthy(string.find(full, "anim=Boss_Slam", 1, true) ~= nil)
		assert.truthy(string.find(full, "mk=HitStart", 1, true) ~= nil)

		local partial = TelegraphVisualRules.formatDebugTelegraphLine({
			patternCode = nil :: any,
			stageId = NAN,
			shape = nil :: any,
			elapsedFromStartSec = NAN,
			castDurationSec = math.huge,
			hitWindowSec = nil :: any,
			phase = nil :: any,
		})
		assert.equal(type(partial), "string")
		assert.truthy(#partial > 0)
		assert.truthy(string.find(partial, "?", 1, true) ~= nil)
	end)

	local function assertRgb(actual: any, r: number, g: number, b: number)
		assert.equal(actual.r, r)
		assert.equal(actual.g, g)
		assert.equal(actual.b, b)
	end
	local function assertFinite(value: number)
		assert.truthy(value == value and math.abs(value) ~= math.huge)
	end

	t.test("threat palette maps patterns to amber, crimson, cyan and emerald", function()
		local resolve = TelegraphVisualRules.resolveThreatPalette
		local cases: { any } = {
			{ "NormalMelee", { 251, 168, 36 }, { "N01", "N04", "BasicAttack", "P065" } },
			{ "HeavyDanger", { 239, 48, 48 }, { "N02", "N03", "N05", "N06", "N07", "N08", "N10", "P059", "P062" } },
			{ "JumpRing", { 56, 210, 255 }, { "N09", "P010", "P047" } },
		}
		for _, case in cases do
			for _, code in case[3] do
				local spec = resolve(code, false)
				assert.equal(spec.tier, case[1])
				assertRgb(spec.fillRgb, case[2][1], case[2][2], case[2][3])
				assertRgb(spec.rimRgb, case[2][1], case[2][2], case[2][3])
				assertRgb(spec.lockFlashRgb, 255, 255, 255)
			end
		end
		for _, code in { "P006", "P035" } do
			assert.equal(resolve(code, false, "ExpandingJumpRing").tier, "JumpRing")
			assert.equal(resolve(code .. "_Ring").tier, "JumpRing")
			assert.equal(resolve(code, false, "Circle").tier, "HeavyDanger")
		end
		local safe = resolve("N07", true)
		assert.equal(safe.tier, "SafeZone")
		assertRgb(safe.fillRgb, 52, 211, 153)
		assertRgb(safe.rimRgb, 52, 211, 153)
		assert.equal(resolve(nil :: any).tier, "HeavyDanger")
		safe.fillRgb.r = 0
		assertRgb(resolve("N07", true).fillRgb, 52, 211, 153)
	end)

	t.test("leap slam fill grows to the exact rim and flashes for the final 0.25s", function()
		local leap = TelegraphVisualRules.computeLeapSlamTelegraphSpec
		local start, mid, full = leap(20, 0, 1), leap(20, 0.5, 0.5), leap(20, 1, 0)
		assert.equal(mid.outerRadiusStuds, 20)
		assert.near(start.fillRadiusStuds, 0, 1e-9)
		assert.near(mid.fillRadiusStuds, 10, 1e-9)
		assert.near(full.fillRadiusStuds, 20, 1e-9)
		assert.truthy(full.fillTransparency < start.fillTransparency)
		assert.falsy(leap(20, 0.7, 0.26).isLockFlash)
		assert.truthy(leap(20, 0.75, 0.25).isLockFlash)
		assert.truthy(leap(20, 0.95, 0.05).isLockFlash)
		assert.falsy(full.isLockFlash)
		assert.truthy(leap(20, 0.9, 0.1).rimThicknessStuds > mid.rimThicknessStuds)
		assert.near(leap(20, -3, 1).fillRadiusStuds, 0, 1e-9)
		assert.near(leap(20, 7, 1).fillRadiusStuds, 20, 1e-9)
		for _, bad in { NAN, math.huge, -math.huge, 0, -5 } do
			local spec = leap(bad, bad, bad)
			assert.truthy(spec.outerRadiusStuds > 0)
			for _, value in
				{ spec.outerRadiusStuds, spec.fillRadiusStuds, spec.fillTransparency, spec.rimThicknessStuds }
			do
				assertFinite(value)
			end
			assert.truthy(spec.fillRadiusStuds <= spec.outerRadiusStuds)
		end
	end)

	t.test("jump ring warning contracts over 0.90s and keeps seamless segments", function()
		local ring = TelegraphVisualRules.computeJumpRingPreLaunchSpec
		assert.falsy(ring(4, 0.2, 1.2).isWindup)
		local early, mid, late = ring(4, 0, 0.9), ring(4, 0.5, 0.45), ring(4, 0.99, 0.009)
		assert.truthy(early.isWindup and mid.isWindup and late.isWindup)
		assert.truthy(early.convergingRadiusStuds > mid.convergingRadiusStuds)
		assert.truthy(mid.convergingRadiusStuds > late.convergingRadiusStuds)
		assert.near(late.convergingRadiusStuds, 4, 0.01)
		assert.truthy(late.ringTransparency < early.ringTransparency)
		local launched = ring(4, 1, 0)
		assert.falsy(launched.isWindup)
		assert.near(launched.convergingRadiusStuds, 4, 1e-9)
		-- A 0.6s stage contracts across its full length.
		assert.near(ring(4, 0, 0.6).convergingRadiusStuds, early.convergingRadiusStuds, 1e-9)
		for i = 1, 18 do
			local spec = ring(4, i / 20, 0.9 * (1 - i / 20))
			assert.truthy(spec.pulseAlpha >= 0 and spec.pulseAlpha <= 1)
		end
		local mobile = ring(4, 0.5, 0.45, true)
		assert.truthy(mid.smoothSegmentCount >= 48)
		assert.truthy(mobile.smoothSegmentCount >= 32 and mobile.smoothSegmentCount <= mid.smoothSegmentCount)
		assert.truthy(mid.gapFillOverlap >= 1.18 and mobile.gapFillOverlap >= 1.18)
		assert.near(ring(4, -2, 0.45).convergingRadiusStuds, ring(4, 0, 0.45).convergingRadiusStuds, 1e-9)
		assert.near(ring(4, 5, 0.45).convergingRadiusStuds, ring(4, 1, 0.45).convergingRadiusStuds, 1e-9)
		for _, bad in { NAN, math.huge, -math.huge, 0, -5 } do
			local spec = ring(bad, bad, bad)
			assert.truthy(spec.convergingRadiusStuds > 0)
			for _, value in { spec.convergingRadiusStuds, spec.ringTransparency, spec.pulseAlpha } do
				assertFinite(value)
			end
		end
	end)

	t.test("boss highlights cap fill opacity and keep a crisp outline", function()
		local kinds: { any } = { "HitFlash", "StatusTint", "DamageReduction", "Afterimage", "Unknown" }
		for _, kind in kinds do
			for _, reduced in { false, true } do
				local spec = TelegraphVisualRules.resolveBossHighlightSpec(kind, reduced)
				assert.truthy(spec.fillTransparency >= 0.84 and spec.fillTransparency <= 1)
				assert.truthy(spec.outlineTransparency >= 0.05 and spec.outlineTransparency <= 0.35)
				assert.truthy(spec.durationSec > 0)
			end
		end
		assert.truthy(TelegraphVisualRules.resolveBossHighlightSpec("HitFlash").fillTransparency >= 0.85)

		local normalEcho = TelegraphVisualRules.resolveDashEchoSpec(false)
		local reducedEcho = TelegraphVisualRules.resolveDashEchoSpec(true)
		assert.truthy(normalEcho.startTransparency >= 0.35 and normalEcho.startTransparency <= 0.55)
		assert.truthy(reducedEcho.startTransparency > normalEcho.startTransparency)
		assert.truthy(normalEcho.durationSec >= 0.30 and reducedEcho.durationSec > 0)
	end)
end
