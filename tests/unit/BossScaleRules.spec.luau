--!strict
local Scale = require("../../src/ReplicatedStorage/Shared/Rules/BossScaleRules")
local fs = require("@lune/fs")
local Csv = require("../../src/ReplicatedStorage/Core/CsvParser")
local function rows(name: string)
	return Csv.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/" .. name .. "DataSheet.txt") :: string)
end
local Cutscene = require("../../src/ReplicatedStorage/Shared/Rules/BossCutsceneRules")
return function(t: any)
	t.test("gym scenes have valid weighted clips, props and cues in the live sheets", function()
		local scenes = rows("BossCutscene")
		local clips = rows("BossAnimation")
		local cues = {}
		for _, row in rows("Sound") do
			cues[row.SoundKey] = true
		end
		for _, situation in { "PreCombat", "BossEnter", "BossDefeat", "PenDumbbell", "PenSquat" } do
			local choice = Cutscene.select(scenes, clips, situation, 0, nil)
			t.assert.truthy(choice, situation)
			t.assert.truthy(cues[choice.SfxCue], choice.SfxCue)
			t.assert.equal(
				choice.PropType,
				if situation == "PenSquat" or situation == "BossDefeat" then "None" else "DualDumbbell"
			)
			if situation:match("^Pen") then
				t.assert.truthy(tonumber(choice.CycleSec) > 0)
			end
		end
	end)
	t.test("pen scale respects grade and original species", function()
		t.assert.equal(Scale.pen(false, 0.5, 0.9), 1)
		t.assert.near(Scale.pen(true, 0.75, 0.9), 0.675, 1e-6)
		t.assert.equal(Scale.factor(0 / 0), 1)
		t.assert.equal(Scale.factor(math.huge), 1)
		local last = 0
		local expected = { 0.40, 0.48, 0.56, 0.65, 0.75 }
		local grades = rows("Grade")
		t.assert.equal(#grades, #expected)
		for index, grade in grades do
			local value = Scale.factor(grade.PenBossScale)
			t.assert.truthy(value > last)
			t.assert.near(value, expected[index], 1e-6)
			last = value
		end
		for _, floor in rows("Dungeon") do
			t.assert.truthy(tonumber(floor.BossScale) and tonumber(floor.BossScale) > 0)
		end
	end)
	t.test("every boss awards only its own species while legacy 503 remains", function()
		local weights = {}
		for _, row in rows("Egg") do
			weights[row.Id] = row.MonsterWeights
		end
		t.assert.equal(weights["503"], "3:30;101:70")
		for _, m in rows("Monster") do
			if m.IsBoss == "TRUE" then
				t.assert.equal(weights[m.EggDropId], m.Id .. ":100")
			end
		end
	end)
end
