--!strict
local fs = require("@lune/fs")
local Rules = require("../../src/ReplicatedStorage/Shared/Rules/FieldShotRules")
local Csv = require("../../src/ReplicatedStorage/Core/CsvParser")
local Sounds = require("../../src/ReplicatedStorage/Shared/Config/SoundTableLoader")

return function(t: any)
	local assert = t.assert
	t.test(
		"wand passes through the locked target in one line even with a high sideways muzzle and network delay",
		function()
			local vx, vy, vz = Rules.wandVelocity(0, 38, 19, 3, 2, 1, 0.05)
			for _, tSec in { 0, 0.1, 8 / 38, 0.3, 0.45, 0.6 } do
				local progress = tSec / 0.45
				assert.near(3 + vx * tSec, 3 * (1 - progress), 1e-6)
				assert.near(2 + vy * tSec, 2 * (1 - progress), 1e-6)
				assert.near(1 + vz * tSec, 1 + 18 * progress, 1e-6)
			end
			local x, y, z = Rules.wandVelocity(38, 0, nil, 0, 0, 0, 0)
			assert.equal(x, 38)
			assert.equal(y, 0)
			assert.equal(z, 0)
			local a, b, c = Rules.wandVelocity(38, 0, 1, 0, 2, 1, 1)
			assert.truthy(math.sqrt(a * a + b * b + c * c) <= 57.00001)
		end
	)
	t.test("crossbow starts on the muzzle and converges without extending server flight", function()
		for _, speed in { 58 } do
			local duration = 8 / speed
			assert.equal(Rules.muzzleWeight(0, 1, speed), 1)
			assert.near(Rules.muzzleWeight(duration / 2, 1, speed), 0.5, 1e-6)
			assert.equal(Rules.muzzleWeight(duration, 1, speed), 0)
			assert.equal(Rules.muzzleWeight(0.1, 0.05, speed), 0)
			assert.equal(Rules.muzzleWeight(0, 0, speed), 0)
		end
	end)
	t.test("three spatial releases and three local hits use six different non-looping assets", function()
		local catalog =
			Sounds.build(Csv.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/SoundDataSheet.txt")))
		local seen = {}
		for _, id in { 3, 4, 6 } do
			local cast = catalog.rowsByKey[Rules.launchSound(id) :: string]
			local hit = catalog.rowsByKey[Rules.damageSound(id) :: string]
			assert.equal(cast.SpatialMode, "World3D")
			assert.equal(hit.SpatialMode, "Global2D")
			for _, row in { cast, hit } do
				assert.truthy(row.Enabled and not row.Looped and row.Volume > 0)
				assert.falsy(seen[row.AssetId])
				seen[row.AssetId] = true
			end
		end
		for _, id in { 1, 2, 5, 7, 999 } do
			assert.equal(Rules.launchSound(id), nil)
			assert.equal(Rules.damageSound(id), nil)
		end
		assert.equal(Rules.damageSound(nil), nil)
	end)
end
