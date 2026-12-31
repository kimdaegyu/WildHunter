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
local STEAM = { 0, 3, 6, 9, 13 }
local SPARKS = { 0, 0, 2, 5, 8 }
local REDUCED_STEAM = { 0, 1, 2, 3, 5 }
local REDUCED_SPARKS = { 0, 0, 0, 1, 2 }
local STROKE = { 2.0, 2.5, 3.0, 3.5, 4.0 }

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
			t.assert.equal(Rules.getPumpingAura(bad).gradeId, 1)
			t.assert.equal(Rules.getOverheadBorder(bad).gradeId, 1)
		end
	end)

	t.test("equipment skins progress across all five grades", function()
		local previous = 0
		for grade = 1, 5 do
			local skin = Rules.getEquipmentSkin(grade)
			t.assert.equal(skin.gradeId, grade)
			t.assert.near(skin.plateScaleBonus, SCALE_BONUS[grade], 1e-6)
			t.assert.truthy(skin.plateScaleBonus > previous)
			previous = skin.plateScaleBonus
			t.assert.truthy(skin.handleMaterial == "Metal" or skin.handleMaterial == "Slate")
			t.assert.equal(skin.plateMaterial, if grade == 1 then "Slate" else "Metal")
			t.assert.equal(skin.hasAccentGlow, grade >= 3)
			t.assert.equal(skin.accentMaterial, if grade >= 3 then "Neon" else "Metal")
		end

		local common = Rules.getEquipmentSkin(1)
		t.assert.deepEqual(common.handleColor, rgb(92, 98, 110))
		t.assert.deepEqual(common.plateColor, rgb(74, 80, 92))

		local rare = Rules.getEquipmentSkin(2)
		t.assert.deepEqual(rare.handleColor, rgb(185, 200, 220))
		t.assert.equal(hex(rare.plateColor), PALETTE[2])

		local epic = Rules.getEquipmentSkin(3)
		t.assert.deepEqual(epic.handleColor, rgb(58, 64, 78))
		t.assert.equal(hex(epic.plateColor), PALETTE[3])

		local legendary = Rules.getEquipmentSkin(4)
		t.assert.equal(hex(legendary.plateColor), PALETTE[4])
		t.assert.deepEqual(legendary.handleColor, rgb(235, 190, 75))
		t.assert.equal(legendary.handleMaterial, "Metal")

		local mythic = Rules.getEquipmentSkin(5)
		t.assert.deepEqual(mythic.plateColor, rgb(32, 26, 36))
		t.assert.deepEqual(mythic.handleColor, rgb(240, 195, 80))
		t.assert.equal(hex(mythic.accentColor), PALETTE[5])
	end)

	t.test("pumping aura ramps from no aura on Common to intense Mythic steam", function()
		for grade = 1, 5 do
			local aura = Rules.getPumpingAura(grade)
			t.assert.equal(aura.gradeId, grade)
			t.assert.equal(aura.enabled, grade > 1)
			t.assert.equal(aura.steamRate, STEAM[grade])
			t.assert.equal(aura.sparkRate, SPARKS[grade])
			t.assert.truthy(aura.lightEmission >= 0 and aura.lightEmission <= 1)
			t.assert.truthy(aura.sizeScale > 0)
			t.assert.deepEqual(Rules.getPumpingAura(grade, false), aura)
		end
		t.assert.near(Rules.getPumpingAura(5).sizeScale, 1.25, 1e-6)
	end)

	t.test("reduced VFX thins steam and keeps sparks only on grades 4-5", function()
		for grade = 1, 5 do
			local aura = Rules.getPumpingAura(grade, true)
			t.assert.equal(aura.enabled, grade > 1)
			t.assert.equal(aura.steamRate, REDUCED_STEAM[grade])
			t.assert.equal(aura.sparkRate, REDUCED_SPARKS[grade])
			-- Reduced lookups never mutate the stored base rates.
			t.assert.equal(Rules.getPumpingAura(grade).steamRate, STEAM[grade])
		end
	end)

	t.test("overhead borders follow the GradeDataSheet palette and thicken per grade", function()
		local rows = Csv.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/GradeDataSheet.txt") :: string)
		t.assert.equal(#rows, 5)
		for grade, row in rows do
			local border = Rules.getOverheadBorder(grade)
			t.assert.equal(border.gradeId, grade)
			t.assert.equal(hex(border.strokeColor), PALETTE[grade])
			t.assert.equal(hex(border.strokeColor), row.ColorHex)
			t.assert.near(border.strokeThickness, STROKE[grade], 1e-6)
			t.assert.truthy(border.bgTransparency > 0 and border.bgTransparency < 1)
			t.assert.truthy(border.cornerRadiusScale > 0 and border.cornerRadiusScale <= 0.5)
			t.assert.truthy(math.max(border.bgColor.r, border.bgColor.g, border.bgColor.b) < 80)
		end
		t.assert.near(Rules.getOverheadBorder(1).bgTransparency, 0.42, 1e-6)
		local mythicBg = Rules.getOverheadBorder(5).bgColor
		t.assert.truthy(mythicBg.r > mythicBg.g * 2 and mythicBg.r > mythicBg.b * 2)
	end)

	t.test("returned specs are independent copies", function()
		Rules.getEquipmentSkin(3).plateColor.r = 0
		Rules.getPumpingAura(3).primaryColor.r = 0
		Rules.getOverheadBorder(3).strokeColor.r = 0
		t.assert.equal(hex(Rules.getEquipmentSkin(3).plateColor), PALETTE[3])
		t.assert.equal(hex(Rules.getPumpingAura(3).primaryColor), PALETTE[3])
		t.assert.equal(hex(Rules.getOverheadBorder(3).strokeColor), PALETTE[3])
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
