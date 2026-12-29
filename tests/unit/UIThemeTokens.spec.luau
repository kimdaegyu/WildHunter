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

	t.test("v2 display fonts, text gradients, modal themes, and motion tokens stay frozen SSOT", function()
		assert.equal(UIThemeTokens.FONTS.display, "FredokaOne")
		assert.equal(UIThemeTokens.FONTS.headline, "GothamBlack")
		assert.equal(UIThemeTokens.FONTS.body, "GothamBold")

		local function expectGradient(name: string, top: string, bottom: string, stroke: string, shadow: string)
			local palette = UIThemeTokens.getTextGradient(name)
			assert.equal(palette.top, top, name)
			assert.equal(palette.bottom, bottom, name)
			assert.equal(palette.stroke, stroke, name)
			assert.equal(palette.shadow, shadow, name)
			expectRgb(top)
			expectRgb(bottom)
			expectRgb(stroke)
			expectRgb(shadow)
			assert.deepEqual(palette, UIThemeTokens.TEXT_GRADIENTS[name])
		end

		expectGradient("Gold", "#FFF066", "#F59E0B", "#090D16", "#451A03")
		expectGradient("Exp", "#F5D0FE", "#C026D3", "#090D16", "#3B0764")
		expectGradient("Friend", "#86EFAC", "#16A34A", "#090D16", "#052E16")
		expectGradient("Mythic", "#FCA5A5", "#DC2626", "#090D16", "#450A0A")
		expectGradient("Legendary", "#FDE68A", "#D97706", "#090D16", "#451A03")
		expectGradient("Epic", "#E9D5FF", "#9333EA", "#090D16", "#2E1065")
		expectGradient("Rare", "#BAE6FD", "#2563EB", "#090D16", "#172554")
		expectGradient("Primary", "#FFFFFF", "#CBD5E1", "#090D16", "#020617")
		expectGradient("Danger", "#FECACA", "#EF4444", "#090D16", "#450A0A")

		for _, palette in UIThemeTokens.TEXT_GRADIENTS do
			expectRgb(palette.top)
			expectRgb(palette.bottom)
			expectRgb(palette.stroke)
			expectRgb(palette.shadow)
		end

		local function expectModal(
			name: string,
			headerTop: string,
			headerBottom: string,
			accentHex: string,
			stripeHex: string,
			stripeTransparency: number,
			rimHex: string
		)
			local palette = UIThemeTokens.getModalTheme(name)
			assert.equal(palette.headerTop, headerTop, name)
			assert.equal(palette.headerBottom, headerBottom, name)
			assert.equal(palette.accentHex, accentHex, name)
			assert.equal(palette.stripeHex, stripeHex, name)
			assert.equal(palette.stripeTransparency, stripeTransparency, name)
			assert.equal(palette.rimHex, rimHex, name)
			expectRgb(headerTop)
			expectRgb(headerBottom)
			expectRgb(accentHex)
			expectRgb(stripeHex)
			expectRgb(rimHex)
			assert.deepEqual(palette, UIThemeTokens.MODAL_THEMES[name])
		end

		expectModal("Gear", "#0EA5E9", "#0369A1", "#38BDF8", "#E0F2FE", 0.84, "#38BDF8")
		expectModal("Skills", "#F59E0B", "#B45309", "#FDE047", "#FEF3C7", 0.84, "#FBBF24")
		expectModal("Beasts", "#F97316", "#C2410C", "#FDBA74", "#FFEDD5", 0.84, "#FB923C")
		expectModal("Cages", "#10B981", "#047857", "#6EE7B7", "#D1FAE5", 0.84, "#34D399")
		expectModal("Dungeon", "#DC2626", "#7F1D1D", "#FCA5A5", "#FEE2E2", 0.84, "#EF4444")
		expectModal("Settings", "#475569", "#1E293B", "#94A3B8", "#E2E8F0", 0.88, "#64748B")
		expectModal("Reward", "#FACC15", "#CA8A04", "#FEF08A", "#FEF9C3", 0.82, "#FDE047")

		for _, palette in UIThemeTokens.MODAL_THEMES do
			expectRgb(palette.headerTop)
			expectRgb(palette.headerBottom)
			expectRgb(palette.accentHex)
			expectRgb(palette.stripeHex)
			expectRgb(palette.rimHex)
		end

		assert.equal(UIThemeTokens.MOTION.blurSize, 14)
		assert.equal(UIThemeTokens.MOTION.blurInSec, 0.18)
		assert.equal(UIThemeTokens.MOTION.blurOutSec, 0.14)
		assert.equal(UIThemeTokens.MOTION.modalOpenScale, 0.90)
		assert.equal(UIThemeTokens.MOTION.modalOpenSec, 0.22)
		assert.equal(UIThemeTokens.MOTION.modalCloseScale, 0.94)
		assert.equal(UIThemeTokens.MOTION.modalCloseSec, 0.12)
		assert.equal(UIThemeTokens.MOTION.hoverScale, 1.04)
		assert.equal(UIThemeTokens.MOTION.pressScale, 0.94)
		assert.equal(UIThemeTokens.MOTION.hoverSec, 0.08)
		assert.equal(UIThemeTokens.MOTION.pressSec, 0.06)
		assert.equal(UIThemeTokens.MOTION.sheenDurationSec, 0.55)
		assert.equal(UIThemeTokens.MOTION.sheenCooldownSec, 1.2)
		assert.equal(UIThemeTokens.MOTION.hoverSfxCooldownSec, 0.06)
	end)

	t.test("unknown and non-string gradient or modal keys fall back without throwing", function()
		assert.deepEqual(UIThemeTokens.getTextGradient("Unknown"), UIThemeTokens.TEXT_GRADIENTS.Primary)
		assert.deepEqual(UIThemeTokens.getTextGradient(""), UIThemeTokens.TEXT_GRADIENTS.Primary)
		assert.deepEqual((UIThemeTokens.getTextGradient :: any)(nil), UIThemeTokens.TEXT_GRADIENTS.Primary)
		assert.deepEqual((UIThemeTokens.getTextGradient :: any)(12), UIThemeTokens.TEXT_GRADIENTS.Primary)
		assert.equal(UIThemeTokens.getTextGradient("Gold").top, "#FFF066")

		assert.deepEqual(UIThemeTokens.getModalTheme("Unknown"), UIThemeTokens.MODAL_THEMES.Settings)
		assert.deepEqual(UIThemeTokens.getModalTheme(""), UIThemeTokens.MODAL_THEMES.Settings)
		assert.deepEqual((UIThemeTokens.getModalTheme :: any)(nil), UIThemeTokens.MODAL_THEMES.Settings)
		assert.deepEqual((UIThemeTokens.getModalTheme :: any)(false), UIThemeTokens.MODAL_THEMES.Settings)
		assert.equal(UIThemeTokens.getModalTheme("Gear").headerTop, "#0EA5E9")
	end)

	t.test("UIThemeTokens stays pure Luau with strict mode and no Roblox globals", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Config/UIThemeTokens.luau") :: string
		assert.equal(string.sub(source, 1, 9), "--!strict")
		local code = string.gsub(source, "%-%-[^\n]*", "")
		for _, banned in ipairs({
			"game",
			"workspace",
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
		}) do
			assert.falsy(string.find(code, "%f[%w_]" .. banned .. "%f[^%w_]"), "forbidden global " .. banned)
		end
	end)
end
