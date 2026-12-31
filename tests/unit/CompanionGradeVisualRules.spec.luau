--!strict
local Rules = require("../../src/ReplicatedStorage/Shared/Rules/CompanionGradeVisualRules")
local Csv = require("../../src/ReplicatedStorage/Core/CsvParser")
local fs = require("@lune/fs")

local function rgb(r: number, g: number, b: number): Rules.RgbColor
	return { r = r, g = g, b = b }
end

local function hex(color: Rules.RgbColor): string
	return string.format("#%02X%02X%02X", color.r, color.g, color.b)
end

local PALETTE = { "#B8C0CC", "#3B82F6", "#A855F7", "#F59E0B", "#EF4444" }
local SCALE_BONUS = { 1.00, 1.03, 1.06, 1.10, 1.14 }

return function(t: any)
	t.test("sanitizeGradeId clamps finite numbers and defaults invalid input to 1", function()
		for grade = 1, 5 do
			t.assert.equal(Rules.sanitizeGradeId(grade), grade)
		end
		t.assert.equal(Rules.sanitizeGradeId(3.7), 3)
		t.assert.equal(Rules.sanitizeGradeId(99), 5)
		t.assert.equal(Rules.sanitizeGradeId(nil), 1)
		for _, bad in { 0 / 0, math.huge, -math.huge, -1, 0, "3", "abc", true, {} } :: { any } do
			t.assert.equal(Rules.sanitizeGradeId(bad), 1)
			t.assert.equal(Rules.getEquipmentSkin(bad).gradeId, 1)
		end
	end)

	t.test("equipment skins map yellow accents to GradeDataSheet palette and preserve outer-grey finish", function()
		local rows = Csv.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/GradeDataSheet.txt") :: string)
		t.assert.equal(#rows, 5)
		local previous = 0
		for grade = 1, 5 do
			local skin = Rules.getEquipmentSkin(grade)
			t.assert.equal(skin.gradeId, grade)
			t.assert.equal(hex(skin.yellowAccentColor), PALETTE[grade])
			t.assert.equal(hex(skin.yellowAccentColor), rows[grade].ColorHex)
			t.assert.near(skin.plateScaleBonus, SCALE_BONUS[grade], 1e-6)
			t.assert.truthy(skin.plateScaleBonus > previous)
			previous = skin.plateScaleBonus
			t.assert.equal(skin.outerGreyMaterial, if grade == 1 then "Slate" else "Metal")
		end

		t.assert.deepEqual(Rules.getEquipmentSkin(1).outerGreyColor, rgb(74, 80, 92))
		t.assert.equal(hex(Rules.getEquipmentSkin(2).outerGreyColor), PALETTE[2])
		t.assert.equal(hex(Rules.getEquipmentSkin(3).outerGreyColor), PALETTE[3])
		t.assert.equal(hex(Rules.getEquipmentSkin(4).outerGreyColor), PALETTE[4])
		t.assert.deepEqual(Rules.getEquipmentSkin(5).outerGreyColor, rgb(32, 26, 36))
	end)

	t.test(
		"classifyPropParts keeps dark parts, recolors yellow parts, and targets outermost grey parts on Dumbbell, Barbell, and Kettlebell",
		function()
			-- Prop_GymDumbbell parts from Studio
			local dumbbellParts: { Rules.PropPartSample } = {
				{ r = 200, g = 205, b = 210, distFromPivot = 0.00 }, -- Handle
				{ r = 200, g = 205, b = 210, distFromPivot = 0.31 }, -- Handle_LeftCollar
				{ r = 45, g = 45, b = 48, distFromPivot = 1.10 }, -- LeftPlate_InnerPlate (dark)
				{ r = 45, g = 45, b = 48, distFromPivot = 1.70 }, -- LeftPlate_OuterPlate (dark)
				{ r = 200, g = 205, b = 210, distFromPivot = 1.50 }, -- LeftPlate_BarEnd (inner grey)
				{ r = 200, g = 205, b = 210, distFromPivot = 1.88 }, -- LeftPlate_HexNut (outermost grey)
				{ r = 200, g = 205, b = 210, distFromPivot = 1.88 }, -- RightPlate_HexNut (outermost grey)
				{ r = 220, g = 150, b = 20, distFromPivot = 1.45 }, -- LeftTrim_TrimBand (yellow)
				{ r = 220, g = 150, b = 20, distFromPivot = 1.45 }, -- RightTrim_TrimBand (yellow)
			}
			local dumbbellRoles = Rules.classifyPropParts(dumbbellParts)
			t.assert.deepEqual(dumbbellRoles, {
				"Keep",
				"Keep",
				"Keep",
				"Keep",
				"Keep",
				"OuterGrey",
				"OuterGrey",
				"YellowAccent",
				"YellowAccent",
			})

			-- Barbell parts from Studio
			local barbellParts: { Rules.PropPartSample } = {
				{ r = 177, g = 193, b = 210, distFromPivot = 0.00 }, -- Handle
				{ r = 86, g = 85, b = 104, distFromPivot = 4.95 }, -- Disc1 (dark)
				{ r = 177, g = 193, b = 210, distFromPivot = 6.35 }, -- Disc2 (inner grey)
				{ r = 33, g = 32, b = 45, distFromPivot = 6.90 }, -- Disc3 (dark)
				{ r = 246, g = 165, b = 45, distFromPivot = 7.35 }, -- Disc4 (yellow)
				{ r = 56, g = 62, b = 82, distFromPivot = 7.75 }, -- Disc5 (dark)
				{ r = 177, g = 193, b = 210, distFromPivot = 8.18 }, -- Disc6 (outermost grey)
				{ r = 33, g = 32, b = 45, distFromPivot = 8.58 }, -- Disc7 (dark)
			}
			local barbellRoles = Rules.classifyPropParts(barbellParts)
			t.assert.deepEqual(barbellRoles, {
				"Keep",
				"Keep",
				"Keep",
				"Keep",
				"YellowAccent",
				"Keep",
				"OuterGrey",
				"Keep",
			})

			-- Kettlebell parts from Studio
			local kettlebellParts: { Rules.PropPartSample } = {
				{ r = 177, g = 193, b = 210, distFromPivot = 0.00 }, -- Handle
				{ r = 33, g = 32, b = 45, distFromPivot = 3.00 }, -- HammeredIron (dark)
				{ r = 64, g = 69, b = 85, distFromPivot = 4.62 }, -- Foot (dark)
				{ r = 177, g = 193, b = 210, distFromPivot = 1.78 }, -- Bow L (outermost grey)
				{ r = 177, g = 193, b = 210, distFromPivot = 1.78 }, -- Bow R (outermost grey)
				{ r = 246, g = 165, b = 45, distFromPivot = 2.28 }, -- Socket (yellow)
				{ r = 246, g = 165, b = 45, distFromPivot = 3.51 }, -- RuneFrame (yellow)
				{ r = 33, g = 32, b = 45, distFromPivot = 3.59 }, -- Rune (dark)
				{ r = 54, g = 238, b = 255, distFromPivot = 3.67 }, -- Core (cyan neon, kept)
			}
			local kettlebellRoles = Rules.classifyPropParts(kettlebellParts)
			t.assert.deepEqual(kettlebellRoles, {
				"Keep",
				"Keep",
				"Keep",
				"OuterGrey",
				"OuterGrey",
				"YellowAccent",
				"YellowAccent",
				"Keep",
				"Keep",
			})

			-- Non-finite inputs degrade safely to Keep.
			local badRoles = Rules.classifyPropParts({
				{ r = 0 / 0, g = 150, b = 20, distFromPivot = 1.0 },
				{ r = 200, g = 205, b = 210, distFromPivot = 0 / 0 },
			})
			t.assert.deepEqual(badRoles, { "Keep", "Keep" })
		end
	)

	t.test(
		"getGearSpec assigns Common=none, Rare=blue wristbands, Epic=wristbands+powerlifting belt, Legendary/Mythic=wristbands+champion belt",
		function()
			local g1 = Rules.getGearSpec(1)
			t.assert.equal(g1.hasWristbands, false)
			t.assert.equal(g1.hasBelt, false)
			t.assert.equal(g1.beltStyle, "None")

			local g2 = Rules.getGearSpec(2)
			t.assert.equal(g2.hasWristbands, true)
			t.assert.equal(g2.hasBelt, false)
			t.assert.equal(g2.beltStyle, "None")
			t.assert.equal(g2.wristbandPrefabName, "Wristband")
			t.assert.equal(hex(g2.wristbandColor), PALETTE[2])

			local g3 = Rules.getGearSpec(3)
			t.assert.equal(g3.hasWristbands, true)
			t.assert.equal(g3.hasBelt, true)
			t.assert.equal(g3.beltStyle, "Powerlifting")
			t.assert.equal(g3.beltPrefabName, "PowerliftingBelt")
			t.assert.equal(hex(g3.wristbandColor), PALETTE[3])

			local g4 = Rules.getGearSpec(4)
			t.assert.equal(g4.hasWristbands, true)
			t.assert.equal(g4.hasBelt, true)
			t.assert.equal(g4.beltStyle, "Champion")
			t.assert.equal(g4.beltPrefabName, "ChampionBelt")
			t.assert.equal(hex(g4.wristbandColor), PALETTE[4])
			t.assert.equal(g4.hasMythicTrim, false)

			local g5 = Rules.getGearSpec(5)
			t.assert.equal(g5.hasWristbands, true)
			t.assert.equal(g5.hasBelt, true)
			t.assert.equal(g5.beltStyle, "Champion")
			t.assert.equal(g5.beltPrefabName, "ChampionBelt")
			t.assert.equal(hex(g5.wristbandColor), PALETTE[5])
			t.assert.equal(hex(g5.beltGemColor), PALETTE[5])
			t.assert.equal(g5.hasMythicTrim, true)

			-- Sizing helpers stay positive and safe on invalid inputs.
			local wLen, wDia = Rules.computeWristbandSize(3.5)
			t.assert.truthy(wLen > 0 and wDia > wLen)
			local badWLen, badWDia = Rules.computeWristbandSize(0 / 0)
			t.assert.truthy(badWLen > 0 and badWDia > 0)

			local bW, bH, bD = Rules.computeBeltSize(1.5, 16.0, 8.0)
			t.assert.truthy(bW > 0 and bH > 0 and bD > 0)
			local badBW, badBH, badBD = Rules.computeBeltSize(-1, math.huge, 0 / 0)
			t.assert.truthy(badBW > 0 and badBH > 0 and badBD > 0)

			-- Returned specs are independent copies.
			Rules.getGearSpec(4).wristbandColor.r = 0
			t.assert.equal(hex(Rules.getGearSpec(4).wristbandColor), PALETTE[4])
		end
	)

	t.test("getSpeciesGearFit returns TASK-274 overrides, defaults, and clamp bounds", function()
		local defaults = Rules.getSpeciesGearFit(nil)
		t.assert.near(defaults.beltScaleMult, 1.0, 1e-9)
		t.assert.near(defaults.beltYOffsetRatio, 0.35, 1e-9)
		t.assert.near(defaults.wristScaleMult, 1.0, 1e-9)
		t.assert.deepEqual(Rules.getSpeciesGearFit(""), defaults)
		t.assert.deepEqual(Rules.getSpeciesGearFit("Stage99/Boss"), defaults)
		t.assert.deepEqual(Rules.getSpeciesGearFit("  "), defaults)

		local expected = {
			["Tutorial/Boss"] = { belt = 1.35, y = 0.14, wrist = 1.59, forward = 0.034 },
			["Stage1/Boss"] = { belt = 1.22, y = 0.46, wrist = 1.88, forward = 0.012 },
			["Stage2/Boss"] = { belt = 1.025, y = 0.36, wrist = 1.63, forward = 0.034 },
			["Stage3/Boss"] = { belt = 1.07, y = 0.38, wrist = 1.83, forward = 0.019 },
			["Stage4/Boss"] = { belt = 1.09, y = 0.38, wrist = 1.89, forward = 0.01 },
			["Stage5/Boss"] = { belt = 1.01, y = 0.38, wrist = 1.73, forward = 0.03 },
			["Stage6/Boss"] = { belt = 1.18, y = 0.22, wrist = 1.94, forward = 0.023 },
			["Stage7/Boss"] = { belt = 1.17, y = 0.38, wrist = 1.73, forward = 0.053 },
			["Stage8/Boss"] = { belt = 1.01, y = 0.35, wrist = 1.57, forward = 0.03 },
			["Stage9/Boss"] = { belt = 1.23, y = 0.4, wrist = 1.78, forward = 0.06 },
			["Stage10/Boss"] = { belt = 1.16, y = 0.39, wrist = 1.77, forward = 0.065 },
			["Stage11/Boss"] = { belt = 1.18, y = 0.37, wrist = 2.06, forward = 0.026 },
			["Stage12/Boss"] = { belt = 1.02, y = 0.38, wrist = 1.62, forward = 0.045 },
			["Stage13/Boss"] = { belt = 1.07, y = 0.39, wrist = 1.97, forward = 0.025 },
			["Stage14/Boss"] = { belt = 1.19, y = 0.21, wrist = 2.24, forward = 0.031 },
			["Stage15/Boss"] = { belt = 1.19, y = 0.35, wrist = 1.79, forward = 0.052 },
		}
		for prefabName, fit in expected do
			local got = Rules.getSpeciesGearFit(prefabName)
			t.assert.near(got.beltScaleMult, fit.belt, 1e-9, prefabName)
			t.assert.near(got.beltYOffsetRatio, fit.y, 1e-9, prefabName)
			t.assert.near(got.wristScaleMult, fit.wrist, 1e-9, prefabName)
			t.assert.truthy(got.beltScaleMult >= 0.65 and got.beltScaleMult <= 1.45, prefabName)
			t.assert.truthy(got.beltYOffsetRatio >= 0.0 and got.beltYOffsetRatio <= 0.85, prefabName)
			t.assert.truthy(got.wristScaleMult >= 0.65 and got.wristScaleMult <= 2.5, prefabName)
			t.assert.near(got.beltForwardRatio, fit.forward, 1e-9)
			t.assert.deepEqual(Rules.getSpeciesGearFit((string.gsub(prefabName, "/", "_"))), got)
		end

		for _, scale in { 0.05, 0.48, 0.75, 1, 2 } do
			local length, diameter = Rules.computeWristbandSize(3 * scale, 2.24)
			t.assert.near(length, 3 * scale * 0.46 * 0.72, 1e-8)
			t.assert.near(diameter, 3 * scale * 0.46 * 2.24, 1e-8)
			local width, height, depth = Rules.computeBeltSize(1.5 * scale, 16 * scale, 8 * scale)
			t.assert.near(width, 5.44 * scale, 1e-8)
			t.assert.near(height, 1.425 * scale, 1e-8)
			t.assert.near(depth, 3.84 * scale, 1e-8)
		end

		local copy = Rules.getSpeciesGearFit("Stage2/Boss")
		copy.beltScaleMult = 0
		t.assert.near(Rules.getSpeciesGearFit("Stage2/Boss").beltScaleMult, 1.025, 1e-9)
	end)

	t.test("getGoldPopupOutlineColor returns distinct high-contrast colors for all five grades", function()
		local seen: { [string]: boolean } = {}
		for grade = 1, 5 do
			local c = Rules.getGoldPopupOutlineColor(grade)
			local key = hex(c)
			t.assert.falsy(seen[key], "duplicate outline color " .. key)
			seen[key] = true
		end
		t.assert.deepEqual(Rules.getGoldPopupOutlineColor(nil), Rules.getGoldPopupOutlineColor(1))
		t.assert.deepEqual(Rules.getGoldPopupOutlineColor(0 / 0), Rules.getGoldPopupOutlineColor(1))
		t.assert.deepEqual(Rules.getGoldPopupOutlineColor(99), Rules.getGoldPopupOutlineColor(5))

		local copy = Rules.getGoldPopupOutlineColor(3)
		copy.r = 0
		t.assert.truthy(Rules.getGoldPopupOutlineColor(3).r > 0)
	end)

	t.test("returned specs are independent copies", function()
		Rules.getEquipmentSkin(3).yellowAccentColor.r = 0
		Rules.getEquipmentSkin(3).outerGreyColor.r = 0
		t.assert.equal(hex(Rules.getEquipmentSkin(3).yellowAccentColor), PALETTE[3])
		t.assert.equal(hex(Rules.getEquipmentSkin(3).outerGreyColor), PALETTE[3])
	end)

	t.test("CompanionGradeVisualRules stays pure Luau with no Roblox globals", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Rules/CompanionGradeVisualRules.luau") :: string
		t.assert.equal(string.sub(source, 1, 9), "--!strict")
		local code = string.gsub(source, "%-%-[^\n]*", "")
		for _, banned in
			{
				"game",
				"workspace",
				"Workspace",
				"script",
				"RunService",
				"Players",
				"Instance",
				"Vector3",
				"CFrame",
				"Color3",
				"UDim",
				"UDim2",
				"Enum",
				"task",
				"tick",
				"os",
				"Random",
			}
		do
			t.assert.falsy(string.find(code, "%f[%w_]" .. banned .. "%f[^%w_]"), "forbidden global " .. banned)
		end
		t.assert.falsy(string.find(code, "math.random", 1, true))
	end)
end
