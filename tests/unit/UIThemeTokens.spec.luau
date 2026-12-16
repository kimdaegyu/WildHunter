--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local UIThemeTokens = require("../../src/ReplicatedStorage/Shared/Config/UIThemeTokens")

return function(t: any)
	local assert = t.assert

	local function expectRgb(hex: string)
		local rgb = UIThemeTokens.parseHex(hex)
		if rgb == nil then
			error("expected rgb for " .. hex, 2)
		end
		assert.truthy(rgb.r >= 0 and rgb.r <= 255 and rgb.r == math.floor(rgb.r), hex .. " r")
		assert.truthy(rgb.g >= 0 and rgb.g <= 255 and rgb.g == math.floor(rgb.g), hex .. " g")
		assert.truthy(rgb.b >= 0 and rgb.b <= 255 and rgb.b == math.floor(rgb.b), hex .. " b")
	end

	local function expectCommon(gradeId: number)
		local style = UIThemeTokens.getGradeStyle(gradeId)
		assert.equal(style.gradeId, 1)
		assert.equal(style.code, "Common")
		assert.equal(string.lower(style.borderHex), "#b8c0cc")
	end

	t.test("parseHex accepts #RRGGBB and RRGGBB and rejects malformed strings", function()
		local slate = UIThemeTokens.parseHex("#141B2D")
		if slate == nil then
			error("expected #141B2D to parse")
		end
		assert.equal(slate.r, 20)
		assert.equal(slate.g, 27)
		assert.equal(slate.b, 45)

		local lower = UIThemeTokens.parseHex("141b2d")
		if lower == nil then
			error("expected 141b2d to parse")
		end
		assert.equal(lower.r, 20)
		assert.equal(lower.g, 27)
		assert.equal(lower.b, 45)

		local white = UIThemeTokens.parseHex("#ffffff")
		if white == nil then
			error("expected #ffffff to parse")
		end
		assert.equal(white.r, 255)
		assert.equal(white.g, 255)
		assert.equal(white.b, 255)

		assert.equal(UIThemeTokens.parseHex(""), nil)
		assert.equal(UIThemeTokens.parseHex("#12345"), nil)
		assert.equal(UIThemeTokens.parseHex("#GGGGGG"), nil)
		assert.equal(UIThemeTokens.parseHex("#1234567"), nil)
	end)

	t.test("every theme hex parses to an integer RGB channel", function()
		local colors = UIThemeTokens.COLORS
		assert.equal(colors.SurfacePanel, "#141B2D")
		assert.equal(colors.SurfacePanelTop, "#1D2842")
		assert.equal(colors.SurfaceCard, "#1E293B")
		assert.equal(colors.SurfaceInset, "#0F172A")
		assert.equal(colors.StrokeDark, "#090D16")
		assert.equal(colors.StrokeRim, "#334155")
		assert.equal(colors.AccentEmerald, "#22C55E")
		assert.equal(colors.AccentGold, "#FFB800")
		assert.equal(colors.AccentCyan, "#06B6D4")
		assert.equal(colors.AccentCrimson, "#EF4444")
		assert.equal(colors.AccentAmber, "#F59E0B")
		assert.equal(colors.AccentOrange, "#FB923C")
		assert.equal(colors.TextPrimary, "#F8FAFC")
		assert.equal(colors.TextMuted, "#94A3B8")
		for _, hex in colors do
			expectRgb(hex)
		end

		assert.equal(UIThemeTokens.CORNERS.modal, 22)
		assert.equal(UIThemeTokens.CORNERS.panel, 16)
		assert.equal(UIThemeTokens.CORNERS.button, 16)
		assert.equal(UIThemeTokens.CORNERS.card, 16)
		assert.equal(UIThemeTokens.CORNERS.inset, 12)
		assert.equal(UIThemeTokens.CORNERS.badge, 8)
		assert.equal(UIThemeTokens.STROKES.outer, 3)
		assert.equal(UIThemeTokens.STROKES.rim, 2)
		assert.equal(UIThemeTokens.STROKES.text, 2)
		assert.equal(UIThemeTokens.STROKES.gradeBorder, 3.5)

		local function expectButton(name: string, top: string, mid: string, bottom: string, lip: string, text: string)
			local palette = UIThemeTokens.getButtonPalette(name)
			assert.equal(palette.top, top, name)
			assert.equal(palette.mid, mid, name)
			assert.equal(palette.bottom, bottom, name)
			assert.equal(palette.lip, lip, name)
			assert.equal(palette.text, text, name)
			expectRgb(top)
			expectRgb(mid)
			expectRgb(bottom)
			expectRgb(lip)
			expectRgb(text)
		end

		expectButton("Primary", "#4ADE80", "#22C55E", "#15803D", "#14532D", "#FFFFFF")
		expectButton("Reward", "#FDE047", "#FFB800", "#D97706", "#78350F", "#FFFFFF")
		expectButton("Action", "#67E8F9", "#06B6D4", "#0E7490", "#164E63", "#FFFFFF")
		expectButton("Danger", "#FCA5A5", "#EF4444", "#B91C1C", "#7F1D1D", "#FFFFFF")
		expectButton("Neutral", "#475569", "#334155", "#1E293B", "#0F172A", "#CBD5E1")

		local function expectBar(name: string, left: string, right: string, border: string)
			local palette = UIThemeTokens.getBarPalette(name)
			assert.equal(palette.left, left, name)
			assert.equal(palette.right, right, name)
			assert.equal(palette.border, border, name)
			expectRgb(left)
			expectRgb(right)
			expectRgb(border)
		end

		expectBar("PlayerHp", "#15803D", "#4ADE80", "#475569")
		expectBar("BossHp", "#B91C1C", "#F87171", "#475569")
		expectBar("CombatGauge", "#0E7490", "#67E8F9", "#06B6D4")
		expectBar("Stun", "#D97706", "#FFB800", "#334155")
		expectBar("PartBreak", "#EA580C", "#FB923C", "#334155")
		expectBar("HunterExp", "#D97706", "#FDE047", "#78350F")

		assert.equal(#UIThemeTokens.GRADES, 5)
		for _, style in ipairs(UIThemeTokens.GRADES) do
			expectRgb(style.borderHex)
			expectRgb(style.textHex)
		end
		assert.equal(UIThemeTokens.getGradeStyle(1).textHex, "#CBD5E1")
		assert.equal(UIThemeTokens.getGradeStyle(2).textHex, "#60A5FA")
		assert.equal(UIThemeTokens.getGradeStyle(3).textHex, "#C084FC")
		assert.equal(UIThemeTokens.getGradeStyle(4).textHex, "#FCD34D")
		assert.equal(UIThemeTokens.getGradeStyle(5).textHex, "#FCA5A5")
	end)

	t.test("grade border hex matches GradeDataSheet for all 5 grades", function()
		local content = fs.readFile("src/ReplicatedStorage/Shared/Table/GradeDataSheet.txt")
		local rows = CsvParser.parseRows(content)
		local count = 0
		for _, row in rows do
			count += 1
			local gradeId = tonumber(row.Id)
			if gradeId == nil then
				error("GradeDataSheet row is missing Id")
			end
			local style = UIThemeTokens.getGradeStyle(gradeId)
			assert.equal(style.gradeId, gradeId)
			assert.equal(style.code, row.Code)
			assert.equal(string.lower(style.borderHex), string.lower(row.ColorHex))
		end
		assert.equal(count, 5)
	end)

	t.test("getGradeStyle falls back to Common for invalid ids", function()
		expectCommon(0)
		expectCommon(-1)
		expectCommon(99)
		expectCommon(0 / 0)
		expectCommon(1.5)
		expectCommon(math.huge)
		assert.equal(UIThemeTokens.getGradeStyle(1).code, "Common")
		assert.equal(UIThemeTokens.getGradeStyle(5).code, "Mythic")
	end)

	t.test("unknown button and bar variants fall back without throwing", function()
		assert.deepEqual(UIThemeTokens.getButtonPalette("Unknown"), UIThemeTokens.BUTTONS.Neutral)
		assert.deepEqual(UIThemeTokens.getBarPalette("Unknown"), UIThemeTokens.BARS.PlayerHp)
		assert.equal(UIThemeTokens.getButtonPalette("Primary").top, "#4ADE80")
		assert.equal(UIThemeTokens.getBarPalette("BossHp").left, "#B91C1C")
		assert.deepEqual(UIThemeTokens.getOrbPalette("Unknown"), UIThemeTokens.ORBS.Health)
		assert.deepEqual(UIThemeTokens.getWeaponEnergyOrbPalette(nil), UIThemeTokens.ORBS.Greatsword)
		assert.deepEqual(UIThemeTokens.getWeaponEnergyOrbPalette("Bow"), UIThemeTokens.ORBS.Greatsword)
		assert.deepEqual(UIThemeTokens.getWeaponEnergyOrbPalette("Health"), UIThemeTokens.ORBS.Greatsword)
		assert.deepEqual(UIThemeTokens.getPvpBadgePalette(false), UIThemeTokens.PVP_BADGE.Off)
	end)

	t.test("orb and lobby pvp palettes match the confirmed hex tokens", function()
		local function expectOrb(name: string, top: string, mid: string, bottom: string, glow: string)
			local palette = UIThemeTokens.getOrbPalette(name)
			assert.equal(palette.top, top, name)
			assert.equal(palette.mid, mid, name)
			assert.equal(palette.bottom, bottom, name)
			assert.equal(palette.glow, glow, name)
			expectRgb(top)
			expectRgb(mid)
			expectRgb(bottom)
			expectRgb(glow)
		end

		expectOrb("Health", "#FCA5A5", "#EF4444", "#991B1B", "#DC2626")
		expectOrb("Greatsword", "#FDBA74", "#F97316", "#B91C1C", "#EF4444")
		expectOrb("Hammer", "#FEF08A", "#F59E0B", "#B45309", "#FDE047")
		expectOrb("DualBlades", "#67E8F9", "#06B6D4", "#0E7490", "#38BDF8")
		expectOrb("Staff", "#D8B4FE", "#A855F7", "#6B21A8", "#C084FC")
		assert.deepEqual(UIThemeTokens.getOrbPalette("Health"), UIThemeTokens.ORBS.Health)
		assert.deepEqual(UIThemeTokens.getOrbPalette("Greatsword"), UIThemeTokens.ORBS.Greatsword)
		assert.deepEqual(UIThemeTokens.getOrbPalette("Hammer"), UIThemeTokens.ORBS.Hammer)
		assert.deepEqual(UIThemeTokens.getOrbPalette("DualBlades"), UIThemeTokens.ORBS.DualBlades)
		assert.deepEqual(UIThemeTokens.getOrbPalette("Staff"), UIThemeTokens.ORBS.Staff)

		assert.deepEqual(UIThemeTokens.getWeaponEnergyOrbPalette("Greatsword"), UIThemeTokens.ORBS.Greatsword)
		assert.deepEqual(UIThemeTokens.getWeaponEnergyOrbPalette("Hammer"), UIThemeTokens.ORBS.Hammer)
		assert.deepEqual(UIThemeTokens.getWeaponEnergyOrbPalette("DualBlades"), UIThemeTokens.ORBS.DualBlades)
		assert.deepEqual(UIThemeTokens.getWeaponEnergyOrbPalette("Staff"), UIThemeTokens.ORBS.Staff)

		local function expectPvp(
			enabled: boolean,
			name: string,
			top: string,
			mid: string,
			bottom: string,
			rim: string,
			iconTint: string
		)
			local palette = UIThemeTokens.getPvpBadgePalette(enabled)
			assert.equal(palette.top, top, name)
			assert.equal(palette.mid, mid, name)
			assert.equal(palette.bottom, bottom, name)
			assert.equal(palette.rim, rim, name)
			assert.equal(palette.iconTint, iconTint, name)
			expectRgb(top)
			expectRgb(mid)
			expectRgb(bottom)
			expectRgb(rim)
			expectRgb(iconTint)
		end

		expectPvp(false, "Off", "#475569", "#334155", "#1E293B", "#64748B", "#CBD5E1")
		expectPvp(true, "On", "#FCA5A5", "#EF4444", "#991B1B", "#F87171", "#FFFFFF")
		assert.equal(UIThemeTokens.BARS.HunterExp.left, "#D97706")
		assert.equal(UIThemeTokens.BARS.HunterExp.right, "#FDE047")
		assert.equal(UIThemeTokens.BARS.HunterExp.border, "#78350F")
	end)
end
