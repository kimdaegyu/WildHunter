--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")

return function(t: any)
	local assert = t.assert

	t.test("parses quoted commas, doubled quotes, and embedded newlines", function()
		local raw = 'Id,Name,Desc\n1,"Dragon, Red","Line1\n""Quoted"" Line2"\n'
		local rows = CsvParser.parseRows(raw)
		assert.equal(#rows, 1)
		assert.equal(rows[1].Id, "1")
		assert.equal(rows[1].Name, "Dragon, Red")
		assert.equal(rows[1].Desc, 'Line1\n"Quoted" Line2')
	end)

	t.test("strips UTF-8 BOM from first header", function()
		local bom = string.char(0xEF, 0xBB, 0xBF)
		local rows = CsvParser.parseRows(bom .. "Id,Code\n10,EGG_FIRE\n")
		assert.equal(#rows, 1)
		assert.equal(rows[1].Id, "10")
		assert.equal(rows[1].Code, "EGG_FIRE")
	end)

	t.test("parses serialized ItemDataSheet.txt generated from Excel", function()
		local content = fs.readFile("src/ReplicatedStorage/Shared/Table/ItemDataSheet.txt")
		local rows = CsvParser.parseRows(content)
		assert.truthy(#rows >= 2, "expected seeded items")
		assert.equal(rows[1].Id, "1")
		assert.equal(rows[1].Code, "GOLD")
		assert.equal(rows[1].NameKey, "Item.Gold.Name")
	end)
end
